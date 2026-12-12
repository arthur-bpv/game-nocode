package main

import (
	"context"
	"encoding/json"
	"github.com/gorilla/websocket"
	"net/http"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
)

func storyTestPeer(id string) *peer {
	return &peer{account: account{ID: id, Nickname: id, Expires: time.Now().Add(time.Hour)}, queue: make(chan packet, 128), snapshot: make(chan packet, 1), seen: make(map[string][]packet)}
}
func storyCommand(kind string, value any) command {
	raw, _ := json.Marshal(value)
	return command{Version: protocol, Type: kind, ID: kind, Payload: raw}
}
func storyReceive(t *testing.T, p *peer, kind string) packet {
	t.Helper()
	deadline := time.After(5 * time.Second)
	for {
		select {
		case msg := <-p.queue:
			if msg.Type == "error" {
				t.Fatalf("unexpected error: %v", msg.Payload)
			}
			if msg.Type == kind {
				return msg
			}
		case <-deadline:
			t.Fatalf("missing %s", kind)
			return packet{}
		}
	}
}
func TestStoryRoomSelectionAndSoloLobby(t *testing.T) {
	s := &server{rooms: make(map[string]*room), limits: make(map[string]window)}
	p := storyTestPeer("host")
	s.enter(p, storyCommand("create_room", map[string]string{"name": "Turma", "mode": "story", "discipline": "redes", "topic": "routing"}), time.Now())
	msg := storyReceive(t, p, "room_state")
	data := msg.Payload.(map[string]any)
	if data["mode"] != "story" || data["topic"] != "routing" {
		t.Fatalf("story selection lost: %v", data)
	}
	if !p.room.all(func(v *player) bool { return v.peer != nil }) {
		t.Fatal("solo host must be able to start")
	}
}
func TestStoryRejectsUnknownTopic(t *testing.T) {
	s := &server{rooms: make(map[string]*room), limits: make(map[string]window)}
	p := storyTestPeer("host")
	s.enter(p, storyCommand("create_room", map[string]string{"name": "Turma", "mode": "story", "discipline": "redes", "topic": "invalid"}), time.Now())
	msg := <-p.queue
	if msg.Type != "error" || p.room != nil {
		t.Fatal("unknown scene accepted")
	}
}
func TestStorySoloLateJoinAndGuestLeaves(t *testing.T) {
	ctx := context.Background()
	db := storyDatabase(t)
	s := &server{db: db, rooms: make(map[string]*room), peers: make(map[string]*peer), limits: make(map[string]window)}
	host, guest := storyTestPeer("host"), storyTestPeer("guest")
	for _, p := range []*peer{host, guest} {
		must(t, db.QueryRow(ctx, "INSERT INTO users(issuer,identity_hash,nickname) VALUES ('test',$1,$2) RETURNING id", []byte(p.account.ID), p.account.Nickname).Scan(&p.account.ID))
		s.peers[p.account.ID] = p
	}
	s.enter(host, storyCommand("create_room", map[string]string{"name": "Turma", "mode": "story", "discipline": "redes", "topic": "tcp_ip_modelo_osi"}), time.Now())
	r := host.room
	s.action(host, storyCommand("start_match", nil), time.Now())
	started := storyReceive(t, host, "match_started").Payload.(map[string]any)
	s.mu.Lock()
	s.action(host, storyCommand("map_loaded", map[string]string{"map": started["map"].(string)}), time.Now())
	if r.state != playing {
		t.Fatal("solo match did not start")
	}
	s.enter(guest, storyCommand("join_room", map[string]string{"code": r.code}), time.Now())
	s.mu.Unlock()
	joined := storyReceive(t, guest, "match_started").Payload.(map[string]any)
	if joined["id"] != started["id"] {
		t.Fatal("late join created a different match")
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.action(guest, storyCommand("map_loaded", map[string]string{"map": joined["map"].(string)}), time.Now())
	s.action(host, storyCommand("world_state", map[string]any{"seq": 1, "x": 15, "y": 0, "skin": map[string]string{"chassis": "horse"}}), time.Now())
	s.snapshot(r)
	snapshot := (<-guest.snapshot).Payload.(map[string]any)
	positions := snapshot["positions"].([]map[string]any)
	if positions[0]["x"] != float64(15) || positions[0]["nickname"] != "host" {
		t.Fatalf("world state missing: %v", positions)
	}
	s.action(guest, storyCommand("leave", nil), time.Now())
	if guest.room != nil || r.state != playing || r.players[1] != nil {
		t.Fatal("guest departure stopped host")
	}
	s.stepStory(r, time.Now().Add(time.Second))
	if r.state != playing {
		t.Fatal("solo match was abandoned")
	}
	s.enter(guest, storyCommand("join_room", map[string]string{"code": r.code}), time.Now())
	if guest.room != r {
		t.Fatal("guest could not rejoin")
	}
}

func storyDatabase(t *testing.T) *pgxpool.Pool {
	t.Helper()
	dsn := os.Getenv("NETBOT_TEST_DATABASE_URL")
	if dsn == "" {
		t.Skip("NETBOT_TEST_DATABASE_URL required")
	}
	ctx := context.Background()
	admin, err := pgxpool.New(ctx, dsn)
	must(t, err)
	t.Cleanup(admin.Close)
	schema := "story_" + strings.ToLower(roomCode())
	_, err = admin.Exec(ctx, "CREATE SCHEMA "+schema)
	must(t, err)
	t.Cleanup(func() { admin.Exec(ctx, "DROP SCHEMA "+schema+" CASCADE") })
	cfg, err := pgxpool.ParseConfig(dsn)
	must(t, err)
	cfg.ConnConfig.RuntimeParams["search_path"] = schema
	db, err := pgxpool.NewWithConfig(ctx, cfg)
	must(t, err)
	t.Cleanup(db.Close)
	must(t, migrate(ctx, db))

	return db
}

func TestStoryWebsocketSoloAndLateJoin(t *testing.T) {
	db := storyDatabase(t)
	s := &server{db: db, rooms: make(map[string]*room), peers: make(map[string]*peer), limits: make(map[string]window), tickets: make(map[string]ticket)}
	api := httptest.NewServer(s.routes())
	defer api.Close()
	connect := func(name string) *websocket.Conn {
		t.Helper()
		var id string
		must(t, db.QueryRow(context.Background(), "INSERT INTO users(issuer,identity_hash,nickname) VALUES ('test',$1,$2) RETURNING id", []byte(name), name).Scan(&id))
		token := randomToken()
		_, err := db.Exec(context.Background(), "INSERT INTO sessions(token_hash,user_id) VALUES ($1,$2)", digest(token), id)
		must(t, err)
		req, err := http.NewRequest("POST", api.URL+"/v1/tickets", nil)
		must(t, err)
		req.Header.Set("Authorization", "Bearer "+token)
		response, err := http.DefaultClient.Do(req)
		must(t, err)
		var result map[string]string
		must(t, json.NewDecoder(response.Body).Decode(&result))
		response.Body.Close()
		conn, _, err := websocket.DefaultDialer.Dial("ws"+strings.TrimPrefix(api.URL, "http")+"/v1/ws", http.Header{"Authorization": []string{"Bearer " + result["ticket"]}})
		must(t, err)
		t.Cleanup(func() { conn.Close() })
		must(t, conn.WriteJSON(packet{protocol, "hello", "hello", nil}))
		return conn
	}
	receive := func(conn *websocket.Conn, kind string) map[string]any {
		t.Helper()
		must(t, conn.SetReadDeadline(time.Now().Add(4*time.Second)))
		for {
			var msg struct {
				Type    string
				Payload map[string]any
			}
			must(t, conn.ReadJSON(&msg))
			if msg.Type == "error" {
				t.Fatalf("websocket error: %v", msg.Payload)
			}
			if msg.Type == kind {
				return msg.Payload
			}
		}
	}
	host := connect("host")
	receive(host, "welcome")
	must(t, host.WriteJSON(packet{protocol, "create_room", "create", map[string]string{"name": "Turma", "mode": "story", "discipline": "redes", "topic": "routing"}}))
	code := receive(host, "room_state")["code"].(string)
	must(t, host.WriteJSON(packet{protocol, "start_match", "start", nil}))
	started := receive(host, "match_started")
	if started["map"] != "story-v1/routing" {
		t.Fatal("original routing map was not selected")
	}
	must(t, host.WriteJSON(packet{protocol, "map_loaded", "load", map[string]any{"map": started["map"]}}))
	for receive(host, "room_state")["state"] != playing {
	}
	guest := connect("guest")
	receive(guest, "welcome")
	must(t, guest.WriteJSON(packet{protocol, "join_room", "join", map[string]string{"code": code}}))
	joined := receive(guest, "match_started")
	if joined["id"] != started["id"] || joined["topic"] != "routing" {
		t.Fatal("guest did not join the host's world")
	}
	must(t, guest.WriteJSON(packet{protocol, "map_loaded", "load", map[string]any{"map": joined["map"]}}))
	receive(guest, "room_state")
	must(t, host.WriteJSON(packet{protocol, "world_state", "", map[string]any{"seq": 1, "x": 40, "y": 15, "skin": map[string]string{"chassis": "horse", "accessory": "pirate"}}}))
	must(t, host.WriteJSON(packet{protocol, "ping", "probe", nil}))
	receive(host, "pong")
	s.mu.Lock()
	s.snapshot(s.rooms[code])
	s.mu.Unlock()
	for {
		data := receive(guest, "snapshot")
		positions := data["positions"].([]any)
		first := positions[0].(map[string]any)
		if first["ack"] == float64(1) {
			if first["x"] != float64(40) || first["skin"].(map[string]any)["accessory"] != "pirate" {
				t.Fatal("appearance or movement was lost")
			}
			break
		}
	}
	must(t, guest.WriteJSON(packet{protocol, "leave", "leave", nil}))
	receive(guest, "left")
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.rooms[code].state != playing || s.rooms[code].players[1] != nil {
		t.Fatal("host stopped after guest left")
	}
}

func TestStoryWorldStateValidation(t *testing.T) {
	s := &server{}
	p := storyTestPeer("host")
	r := &room{mode: "story", state: playing}
	p.room = r
	r.players[0] = &player{account: p.account, peer: p, loaded: true}
	m := r.players[0]
	now := time.Now()
	invalid := []any{
		map[string]any{"seq": 1, "x": 9000, "y": 0},
		map[string]any{"seq": 1, "x": 10001, "y": 0},
		map[string]any{"seq": 1, "x": 5, "y": 0, "skin": map[string]string{"path": "evil"}},
		map[string]any{"seq": 1, "x": 5, "y": 0, "skin": map[string]string{"chassis": strings.Repeat("x", 25)}},
		map[string]any{"seq": 1, "x": 5, "y": 0, "extra": true},
	}
	for _, value := range invalid {
		raw, _ := json.Marshal(value)
		s.worldState(p, raw, now)
		if m.seq != 0 {
			t.Fatalf("invalid world state accepted: %v", value)
		}
	}
	raw, _ := json.Marshal(map[string]any{"seq": 1, "x": 5, "y": 0})
	s.worldState(p, raw, now)
	if m.seq != 1 || m.x != 5 {
		t.Fatal("valid movement rejected")
	}
	raw, _ = json.Marshal(map[string]any{"seq": 1, "x": 10, "y": 0})
	s.worldState(p, raw, now.Add(time.Second))
	if m.x != 5 {
		t.Fatal("replayed movement applied")
	}
}

// Run with NETBOT_GODOT_BIN to exercise two actual Godot clients against HTTP,
// WebSocket and PostgreSQL, including the existing routing scene and its avatar renderer.
func TestStoryGodotClients(t *testing.T) {
	binary := os.Getenv("NETBOT_GODOT_BIN")
	if binary == "" {
		t.Skip("NETBOT_GODOT_BIN required for Godot end-to-end test")
	}
	db := storyDatabase(t)
	s := &server{db: db, rooms: make(map[string]*room), peers: make(map[string]*peer), limits: make(map[string]window), tickets: make(map[string]ticket)}
	credentials := make(map[string]map[string]any)
	for _, name := range []string{"host", "guest"} {
		var id string
		must(t, db.QueryRow(context.Background(), "INSERT INTO users(issuer,identity_hash,nickname) VALUES ('test',$1,$2) RETURNING id", []byte(name), name).Scan(&id))
		token := randomToken()
		_, err := db.Exec(context.Background(), "INSERT INTO sessions(token_hash,user_id) VALUES ($1,$2)", digest(token), id)
		must(t, err)
		credentials[name] = map[string]any{"token": token, "account": map[string]string{"id": id, "nickname": name}}
	}
	ready := map[string]bool{}
	mux := http.NewServeMux()
	mux.Handle("/", s.routes())
	mux.HandleFunc("/fixture/credentials", func(w http.ResponseWriter, r *http.Request) { reply(w, 200, credentials[r.URL.Query().Get("role")]) })
	mux.HandleFunc("/fixture/room", func(w http.ResponseWriter, r *http.Request) {
		s.mu.Lock()
		defer s.mu.Unlock()
		for _, room := range s.rooms {
			if room.state == playing {
				reply(w, 200, map[string]string{"code": room.code})
				return
			}
		}
		w.WriteHeader(404)
	})
	mux.HandleFunc("/fixture/ready", func(w http.ResponseWriter, r *http.Request) {
		s.mu.Lock()
		defer s.mu.Unlock()
		if r.Method == "POST" {
			ready[r.URL.Query().Get("role")] = true
		}
		reply(w, 200, map[string]int{"count": len(ready)})
	})
	api := httptest.NewServer(mux)
	defer api.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 45*time.Second)
	defer cancel()
	done := make(chan struct{})
	go func() {
		defer close(done)
		ticker := time.NewTicker(50 * time.Millisecond)
		defer ticker.Stop()
		for {
			select {
			case now := <-ticker.C:
				s.step(now)
			case <-ctx.Done():
				return
			}
		}
	}()
	defer func() { cancel(); <-done }()
	project, err := filepath.Abs("..")
	must(t, err)
	type result struct {
		name, output string
		err          error
	}
	results := make(chan result, 2)
	for _, role := range []string{"host", "guest"} {
		userdir := t.TempDir()
		go func(role string) {
			cmd := exec.CommandContext(ctx, binary, "--headless", "--path", project, "--script", "tests/lan_network_test.gd")
			cmd.Env = append(os.Environ(), "NETBOT_TEST_ROLE="+role, "NETBOT_TEST_API="+api.URL, "XDG_DATA_HOME="+userdir)
			output, err := cmd.CombinedOutput()
			_ = os.WriteFile(filepath.Join(os.TempDir(), "netbot-godot-"+role+".log"), output, 0600)
			results <- result{role, string(output), err}
		}(role)
	}
	for range 2 {
		result := <-results
		if result.err != nil || (!strings.Contains(result.output, "LAN network "+result.name+" passed.") || strings.Contains(result.output, "SCRIPT ERROR")) {
			cancel()
			output := result.output
			if len(output) > 10000 {
				output = output[:5000] + "\n[log truncated]\n" + output[len(output)-5000:]
			}
			t.Errorf("%s: %v\n%s", result.name, result.err, output)
		}
	}
}

func TestStoryLifecycleGuards(t *testing.T) {
	now := time.Now()
	for _, tc := range []struct {
		name, state, kind string
		role              int
		body              any
	}{
		{"guest start", lobby, "start_match", 1, nil},
		{"wrong map", playing, "map_loaded", 0, map[string]string{"map": "other"}},
		{"loading outside match", lobby, "map_loaded", 0, map[string]string{"map": "story-v1/routing"}},
		{"legacy terminal", playing, "submit_answer", 0, map[string]string{"answer": "cabo"}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			host, guest := storyTestPeer("host"), storyTestPeer("guest")
			r := &room{mode: "story", topic: "routing", state: tc.state, expires: now.Add(time.Hour)}
			for role, p := range []*peer{host, guest} {
				r.players[role] = &player{account: p.account, peer: p}
				p.room = r
			}
			p := r.players[tc.role].peer
			s := &server{}
			s.storyAction(p, storyCommand(tc.kind, tc.body), now)
			if msg := <-p.queue; msg.Type != "error" {
				t.Fatal("invalid transition was accepted")
			}
		})
	}
	host := storyTestPeer("host")
	r := &room{mode: "story", state: playing, players: [2]*player{{account: host.account, peer: host}, {account: account{ID: "guest"}, lostUntil: now.Add(-time.Second)}}}
	host.room = r
	s := &server{}
	s.stepStory(r, now)
	if r.players[1] != nil || r.state != playing {
		t.Fatal("expired guest stopped solo play")
	}
	s.stepStory(r, now.Add(time.Second))
	if r.tick != 2 {
		t.Fatal("solo world did not keep ticking")
	}
	r.state = lobby
	r.code = "ABC234"
	s.rooms = map[string]*room{r.code: r}
	s.storyAction(host, storyCommand("leave", nil), now)
	if host.room != nil || len(s.rooms) != 0 {
		t.Fatal("host departure did not close lobby")
	}
}

func TestStoryResumeAndHostExit(t *testing.T) {
	db := storyDatabase(t)
	s := &server{db: db, rooms: make(map[string]*room), peers: make(map[string]*peer), limits: make(map[string]window)}
	host, guest := storyTestPeer("host"), storyTestPeer("guest")
	for _, p := range []*peer{host, guest} {
		must(t, db.QueryRow(context.Background(), "INSERT INTO users(issuer,identity_hash,nickname) VALUES ('test',$1,$2) RETURNING id", []byte(p.account.ID), p.account.Nickname).Scan(&p.account.ID))
		s.peers[p.account.ID] = p
	}
	s.enter(host, storyCommand("create_room", map[string]string{"name": "Turma", "mode": "story", "discipline": "redes", "topic": "routing"}), time.Now())
	s.enter(guest, storyCommand("join_room", map[string]string{"code": host.room.code}), time.Now())
	s.action(host, storyCommand("start_match", nil), time.Now())
	started := storyReceive(t, host, "match_started").Payload.(map[string]any)
	s.mu.Lock()
	r := host.room
	for _, p := range []*peer{host, guest} {
		s.action(p, storyCommand("map_loaded", map[string]string{"map": started["map"].(string)}), time.Now())
	}
	s.disconnect(guest)
	returning := storyTestPeer(guest.account.ID)
	s.peers[returning.account.ID] = returning
	s.resume(returning, "resume", r.id, time.Now())
	resumed := storyReceive(t, returning, "match_started").Payload.(map[string]any)
	if resumed["id"] != r.id || resumed["topic"] != "routing" || resumed["resume"] != true {
		t.Fatal("resume lost original world")
	}
	s.action(host, storyCommand("leave", nil), time.Now())
	s.mu.Unlock()
	result := storyReceive(t, returning, "match_finished").Payload.(map[string]any)
	if result["persisted"] != true || result["outcome"] != "abandoned" {
		t.Fatal("host exit did not persist room closure")
	}
}

func TestStoryLobbyDisconnectFreesSeat(t *testing.T) {
	host, guest := storyTestPeer("host"), storyTestPeer("guest")
	r := &room{code: "ABC234", mode: "story", state: lobby}
	s := &server{rooms: map[string]*room{r.code: r}, peers: map[string]*peer{host.account.ID: host, guest.account.ID: guest}}
	for role, p := range []*peer{host, guest} {
		r.players[role] = &player{account: p.account, peer: p}
		p.room = r
	}
	s.disconnect(guest)
	if r.players[1] != nil || !r.all(func(v *player) bool { return v.peer != nil }) {
		t.Fatal("disconnected lobby guest blocked solo start")
	}
	s.disconnect(host)
	if len(s.rooms) != 0 {
		t.Fatal("disconnected lobby host left an inaccessible room")
	}
}
