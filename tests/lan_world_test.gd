extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var lan := root.get_node_or_null("LanSession")
	assert(lan != null, "Multiplayer must persist while the original world is loaded.")
	var net := preload("res://tests/lan_fake_client.gd").new()
	root.add_child(net)
	var account := {"id": "host", "nickname": "Ana"}
	var match_data := {"id": "match", "mode": "story", "map": "story-v1/tcp_ip_modelo_osi", "discipline": "redes", "topic": "tcp_ip_modelo_osi", "role": 0, "code": "ABC234", "x": 0, "y": 0}
	lan.begin(net, account, match_data, false)
	assert(change_scene_to_file("res://scenes/world/world.tscn") == OK)
	await scene_changed
	await process_frame
	assert(current_scene.get_node("MapLayout") != null)
	assert(current_scene.get_node("CanvasLayer/TabletUi") != null)
	assert(current_scene.get_node("CanvasLayer/TaskProgressHud") != null)
	assert(lan._player == current_scene.get_node("Entities/player/Player"))
	assert("ABC234" in lan._status.text)
	var original_skin: Dictionary = root.get_node("PlayerData").get_skin()
	net.received.emit({"type": "snapshot", "payload": {"positions": [
		{"role": 0, "x": 0, "y": 0, "nickname": "Ana", "connected": true},
		{"role": 1, "x": 50, "y": 20, "nickname": "Bia", "connected": true, "skin": {"chassis": "feminine", "visor": "amber"}}
	]}})
	assert(lan._avatars.size() == 1, "Guest must appear in the main game's world.")
	assert(lan._avatars[1].get_node("Nickname").text == "Bia")
	assert(root.get_node("PlayerData").get_skin() == original_skin, "Remote appearance must not change the local profile.")
	var before: Dictionary = root.get_node("StudySession").progress.snapshot()
	net.received.emit({"type": "snapshot", "payload": {"positions": [{"role": 0, "x": 0, "y": 0, "connected": true}]}})
	assert(lan._avatars.is_empty(), "Departed guest must disappear without stopping the host.")
	assert(root.get_node("StudySession").progress.snapshot() == before)
	paused = true
	lan._process(0.1)
	assert(lan.process_mode == Node.PROCESS_MODE_ALWAYS, "Pause must not disconnect the room.")
	paused = false
	lan.leave()
	assert(not lan.active and lan._avatars.is_empty())
	current_scene.queue_free()
	await process_frame
	var screen: VBoxContainer = (load("res://scripts/lan/screen.gd") as GDScript).new()
	root.add_child(screen)
	screen._account = account
	screen._room = {"name": "Turma", "code": "ABC234", "state": "lobby", "mode": "story", "topic": "routing", "players": [{"id": "host", "nickname": "Ana", "role": 0, "ready": false, "connected": true}]}
	screen._lobby()
	assert(not screen._start_button.disabled, "Host must be allowed to start alone without ready toggles.")
	assert(screen._ready_button == null, "Story lobby must not require a ready toggle.")
	screen.queue_free()
	await process_frame
	var reconnecting := preload("res://tests/lan_fake_client.gd").new()
	root.add_child(reconnecting)
	root.get_node("PlayerData").story_topic = &"routing"
	lan.begin(reconnecting, account, match_data, false)
	lan._end("A sala foi encerrada.")
	await root.get_node("SceneTransition").transition_finished
	assert(current_scene.scene_file_path == "res://scenes/menu.tscn")
	assert(current_scene.get_node("%ProgressFeedback").visible)
	assert(current_scene.get_node("%ProgressFeedback").text == "A sala foi encerrada.")
	assert(root.get_node("StudySession").progress.snapshot() == before)
	current_scene.queue_free()
	await process_frame
	print("LAN original-world checks passed.")
	quit(0)
