package main

import (
	"context"
	"encoding/json"
	"math"
	"time"
)

// Story rooms replicate the existing Godot world. Physics, tasks and achievements
// continue to run in that game; the inspection demo remains a separate protocol mode.
func (r *room) mapVersion(s *server) string {
	if r.mode == "story" {
		return "story-v1/" + r.topic
	}
	return s.layout.Version
}
func (r *room) matchPayload(s *server, role int, resume bool) map[string]any {
	m := r.players[role]
	return map[string]any{"id": r.id, "map": r.mapVersion(s), "role": role, "resume": resume, "seq": m.seq, "mode": r.mode, "discipline": r.discipline, "topic": r.topic, "code": r.code, "x": m.x, "y": m.y}
}
func (s *server) storyAction(p *peer, msg command, now time.Time) {
	r := p.room
	role := r.role(p.account.ID)
	m := r.players[role]
	switch msg.Type {
	case "start_match":
		if r.state != lobby || !now.Before(r.expires) || role != 0 || !r.all(func(v *player) bool { return v.peer != nil }) {
			p.reject(msg.ID, "not_ready")
			return
		}
		r.state = starting
		r.broadcastRoom()
		go s.start(r, p, msg.ID)
	case "map_loaded":
		var body struct {
			Map string `json:"map"`
		}
		if !payload(msg.Payload, &body) || body.Map != r.mapVersion(s) {
			p.reject(msg.ID, "incompatible_map")
			return
		}
		if r.state != loading && r.state != playing {
			p.reject(msg.ID, "invalid_action")
			return
		}
		m.loaded = true
		if r.state == loading && r.all(func(v *player) bool { return v.loaded && v.peer != nil }) {
			r.state = playing
		}
		r.broadcastRoom()
		s.snapshot(r)
	case "world_state":
		s.worldState(p, msg.Payload, now)
	case "leave":
		if r.state == starting {
			p.reject(msg.ID, "invalid_action")
			return
		}
		p.room = nil
		m.peer = nil
		if role == 0 {
			if r.state == lobby {
				s.closeLobby(r, "room_closed")
			} else {
				s.finish(r, "abandoned")
			}
		} else {
			r.players[1] = nil
			r.broadcastRoom()
		}
		p.respond("left", msg.ID, nil)
	default:
		p.reject(msg.ID, "invalid_action")
	}
}
func (s *server) joinStory(p *peer, r *room, id string, now time.Time) {
	if r.state != lobby && r.state != playing {
		p.reject(id, "match_started")
		return
	}
	if r.players[1] != nil {
		p.reject(id, "room_full")
		return
	}
	if r.state == playing {
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		_, err := s.db.Exec(ctx, "INSERT INTO match_players VALUES ($1,$2,1) ON CONFLICT (match_id,user_id) DO UPDATE SET role=1", r.id, p.account.ID)
		cancel()
		if err != nil {
			p.reject(id, "unavailable")
			return
		}
	}
	m := &player{account: p.account, peer: p}
	if r.state == playing {
		m.x, m.y = r.players[0].x, r.players[0].y
	}
	r.players[1] = m
	p.room = r
	// A guest joining an active world receives its map and current positions immediately.
	if r.state == playing {
		p.respond("match_started", id, r.matchPayload(s, 1, false))
	}
	r.broadcastRoom()
	if r.state == playing {
		s.snapshot(r)
	}
}
func (s *server) worldState(p *peer, raw json.RawMessage, now time.Time) {
	r := p.room
	if r == nil || r.mode != "story" || r.state != playing || now.Sub(p.lastInput) < 40*time.Millisecond {
		return
	}
	m := r.players[r.role(p.account.ID)]
	if !m.loaded {
		return
	}
	var body struct {
		Seq  int               `json:"seq"`
		X    float64           `json:"x"`
		Y    float64           `json:"y"`
		Skin map[string]string `json:"skin"`
	}
	if !payload(raw, &body) || body.Seq <= m.seq || math.IsNaN(body.X) || math.IsInf(body.X, 0) || math.IsNaN(body.Y) || math.IsInf(body.Y, 0) || math.Abs(body.X) > 10000 || math.Abs(body.Y) > 10000 {
		return
	}
	// Bound replication speed; wall collisions remain the original CharacterBody2D's responsibility.
	elapsed := math.Max(.2, math.Min(1, now.Sub(m.inputAt).Seconds()))
	if math.Hypot(body.X-m.x, body.Y-m.y) > elapsed*600+32 {
		return
	}
	if len(body.Skin) > 6 {
		return
	}
	for key, value := range body.Skin {
		switch key {
		case "visor", "flame", "chassis", "material", "horse", "accessory":
		default:
			return
		}
		if len(value) > 24 {
			return
		}
	}
	p.lastInput = now
	m.inputAt = now
	m.seq = body.Seq
	m.applied = body.Seq
	m.x = body.X
	m.y = body.Y
	if body.Skin != nil {
		m.skin = body.Skin
	}
}
func (s *server) stepStory(r *room, now time.Time) {
	if r.state == loading && !now.Before(r.expires) {
		s.finish(r, "abandoned")
		return
	}
	for role, m := range r.players {
		if m == nil || m.peer != nil || now.Before(m.lostUntil) {
			continue
		}
		if role == 0 {
			s.finish(r, "abandoned")
			return
		}
		r.players[role] = nil
		r.broadcastRoom()
	}
	if r.state == playing {
		r.tick++
		if r.tick%2 == 0 {
			s.snapshot(r)
		}
	}
}
