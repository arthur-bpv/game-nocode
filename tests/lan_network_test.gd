extends SceneTree

const CLIENT := preload("res://scripts/lan/client.gd")
var _net: Node
var _welcome := false
var _started: Dictionary = {}
var _code := ""
var _role := ""

func _initialize() -> void:
	_run.call_deferred()

func _message(message: Dictionary) -> void:
	var data: Dictionary = message.get("payload", {}) if message.get("payload") is Dictionary else {}
	match message.get("type"):
		"welcome": _welcome = true
		"match_started": _started = data
		"room_state": _code = str(data.code)
		"error":
			if not _started.is_empty() and data.get("code", "") in ["account_connected", "unavailable"]:
				return
			push_error("Network test error: " + str(data))
			quit(1)

func _until(check: Callable) -> void:
	while not check.call():
		await create_timer(0.05).timeout

func _run() -> void:
	_role = OS.get_environment("NETBOT_TEST_ROLE")
	_net = CLIENT.new()
	root.add_child(_net)
	_net.origin = OS.get_environment("NETBOT_TEST_API")
	var credentials: Dictionary = await _net.request("/fixture/credentials?role=" + _role, HTTPClient.METHOD_GET)
	assert(credentials.status == 200)
	_net.session = credentials.token
	_net.received.connect(_message)
	var ticket: Dictionary = await _net.request("/v1/tickets", HTTPClient.METHOD_POST, _net.session)
	assert(ticket.status == 201 and _net.open_socket(ticket.ticket) == OK)
	await _until(func(): return _welcome)
	if _role == "host":
		_net.send_action("create_room", {"name": "Turma", "mode": "story", "discipline": "redes", "topic": "routing"})
		await _until(func(): return not _code.is_empty())
		_net.send_action("start_match")
	else:
		var room: Dictionary = await _net.request("/fixture/room", HTTPClient.METHOD_GET)
		while room.status != 200:
			await create_timer(0.1).timeout
			room = await _net.request("/fixture/room", HTTPClient.METHOD_GET)
		_net.send_action("join_room", {"code": room.code})
	await _until(func(): return not _started.is_empty())
	var data := root.get_node("PlayerData")
	data._skin = data._validated_skin({"chassis": "horse" if _role == "host" else "feminine", "visor": "amber", "accessory": "pirate"})
	var lan := root.get_node("LanSession")
	lan.begin(_net, credentials.account, _started)
	await root.get_node("SceneTransition").transition_finished
	await process_frame
	assert(current_scene.scene_file_path == "res://scenes/world/world_routing.tscn")
	assert(current_scene.get_node("CanvasLayer/TabletUi") != null)
	assert(current_scene.get_node("CanvasLayer/TaskProgressHud") != null)
	if _role == "host":
		Input.action_press("move_right")
		await create_timer(0.25).timeout
		Input.action_release("move_right")
		assert(lan._player.global_position.x > 30)
	await _until(func(): return lan._avatars.size() == 1)
	var chassis := "feminine" if _role == "host" else "horse"
	await _until(func(): return not lan._avatars.is_empty() and lan._avatars.values()[0]._skin.get("chassis", "") == chassis)
	assert(lan._avatars.values()[0].get_node("Nickname").text == ("guest" if _role == "host" else "host"))
	if _role == "guest":
		await _until(func(): return not lan._avatars.is_empty() and lan._avatars.values()[0]._target.x > 30)
	var ready: Dictionary = await _net.request("/fixture/ready?role=" + _role, HTTPClient.METHOD_POST)
	while ready.count < 2:
		await create_timer(0.1).timeout
		ready = await _net.request("/fixture/ready", HTTPClient.METHOD_GET)
	if _role == "guest":
		var original_world := current_scene
		_net.close_socket()
		_net.disconnected.emit()
		await _until(func(): return lan._connected)
		assert(current_scene == original_world, "Reconnect must preserve the original world and local tasks.")
	ready = await _net.request("/fixture/ready?role=" + _role + "_reconnected", HTTPClient.METHOD_POST)
	while ready.count < 4:
		await create_timer(0.1).timeout
		ready = await _net.request("/fixture/ready", HTTPClient.METHOD_GET)
	if _role == "host":
		await _until(func(): return lan._avatars.is_empty())
		assert(lan.active and current_scene.scene_file_path == "res://scenes/world/world_routing.tscn")
	lan.leave()
	print("LAN network ", _role, " passed.")
	quit(0)
