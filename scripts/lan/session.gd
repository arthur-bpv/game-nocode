extends Node

const AVATAR := preload("res://scripts/lan/world_avatar.gd")

var active := false
var _net: Node
var _account: Dictionary = {}
var _match: Dictionary = {}
var _world: Node
var _player: CharacterBody2D
var _avatars: Dictionary = {}
var _status: Label
var _room: Dictionary = {}
var _positions: Array = []
var _seq := 0
var _elapsed := 0.0
var _retry_at := 0
var _deadline := 0
var _connecting := false
var _connected := true
var _notice := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	SceneTransition.transition_failed.connect(_on_transition_failed)

func begin(client: Node, account: Dictionary, match_data: Dictionary, launch := true) -> void:
	_net = client
	if _net.get_parent() != self:
		_net.reparent(self)
	_net.process_mode = Node.PROCESS_MODE_ALWAYS
	_net.received.connect(_on_message)
	_net.disconnected.connect(_on_disconnect)
	_account = account
	_match = match_data
	_seq = int(match_data.get("seq", 0))
	active = true
	_connected = true
	if launch:
		_launch_world()

func _launch_world() -> void:
	if not StudySession.select(StringName(_match.get("discipline", "")), StringName(_match.get("topic", ""))):
		_end("O assunto da sala não está disponível nesta versão.")
		return
	PlayerData.story_discipline = StudySession.discipline_id
	PlayerData.story_topic = StudySession.topic_id
	var topic := StudySession.current_topic()
	var scene := topic.map_scene if not topic.map_scene.is_empty() else StudySession.current_discipline().map_scene
	SceneTransition.change_scene(scene)

func attach_world(world: Node) -> void:
	if not active:
		return
	_world = world
	_avatars.clear()
	_player = world.get_node("Entities/player/Player") as CharacterBody2D
	_player.global_position = Vector2(float(_match.get("x", 0)), float(_match.get("y", 0)))
	var panel := PanelContainer.new()
	panel.name = "LanRoomStatus"
	panel.theme = preload("res://assets/ui/netbot_theme.tres")
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -600
	panel.offset_right = -24
	panel.offset_top = 20
	panel.offset_bottom = 95
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	_status = Label.new()
	_status.add_theme_font_override("font", ThemeDB.fallback_font)
	_status.add_theme_font_size_override("font_size", 20)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(_status)
	var copy := Button.new()
	copy.text = "Copiar código"
	copy.pressed.connect(func(): DisplayServer.clipboard_set(str(_match.get("code", ""))))
	content.add_child(copy)
	world.get_node("CanvasLayer").add_child(panel)
	_refresh_status()
	_net.send_action("map_loaded", {"map": _match.map})
	_ingest(_positions)

func _refresh_status() -> void:
	if not is_instance_valid(_status):
		return
	var count := 1
	for entry in _room.get("players", []):
		if int(entry.role) != int(_match.role) and entry.connected:
			count += 1
	var state := "Sozinho · convide alguém" if count == 1 else "2 jogadores"
	if not _connected:
		state = "Reconectando…"
	_status.text = "Sala %s · %s" % [_match.get("code", ""), state]
	_status.tooltip_text = "As atividades e conquistas continuam no seu perfil. Outro jogador pode entrar com este código."

func _on_message(message: Dictionary) -> void:
	var data: Dictionary = message.get("payload", {}) if message.get("payload") is Dictionary else {}
	match message.get("type"):
		"welcome":
			_net.send_action("resume_match", {"match_id": _match.id})
		"match_started":
			_match = data
			_seq = int(data.get("seq", 0))
			_connected = true
			_connecting = false
			_retry_at = 0
			_deadline = 0
			if is_instance_valid(_player):
				_player.global_position = Vector2(float(data.get("x", 0)), float(data.get("y", 0)))
				_net.send_action("map_loaded", {"map": data.map})
			else:
				_launch_world()
			_refresh_status()
		"room_state":
			_room = data
			_refresh_status()
		"snapshot":
			_positions = data.get("positions", [])
			_ingest(_positions)
		"match_finished":
			_end("A sala foi encerrada. Suas atividades concluídas continuam salvas.")
		"error":
			var code := str(data.get("code", ""))
			if code in ["match_unavailable", "session_expired", "incompatible_map", "incompatible_version"]:
				_end("Não foi possível continuar na sala. Suas atividades continuam salvas.")
			elif not _connected:
				_connecting = false
				_retry_at = Time.get_ticks_msec() + 2500

func _ingest(positions: Array) -> void:
	if not is_instance_valid(_world):
		return
	var present: Array[int] = []
	for entry in positions:
		var role := int(entry.role)
		if role == int(_match.role) or not entry.get("connected", true):
			continue
		present.append(role)
		if not _avatars.has(role):
			var avatar := AVATAR.new()
			_world.get_node("Entities").add_child(avatar)
			_avatars[role] = avatar
		_avatars[role].ingest(entry)
	for role in _avatars.keys():
		if not role in present:
			_avatars[role].queue_free()
			_avatars.erase(role)

func _process(delta: float) -> void:
	if not active:
		return
	var now := Time.get_ticks_msec()
	if not _connected:
		if _deadline > 0 and now >= _deadline:
			_end("A conexão expirou. Suas atividades concluídas continuam salvas.")
		elif not _connecting and now >= _retry_at:
			_reconnect()
		return
	if not is_instance_valid(_player):
		return
	_elapsed += delta
	if _elapsed < 0.05:
		return
	_elapsed = 0.0
	_seq += 1
	_net.send_action("world_state", {"seq": _seq, "x": _player.global_position.x, "y": _player.global_position.y, "skin": PlayerData.get_skin()})

func _on_disconnect() -> void:
	if not active:
		return
	_connected = false
	_connecting = false
	if _deadline == 0:
		_deadline = Time.get_ticks_msec() + 36000
	_retry_at = Time.get_ticks_msec() + 2000
	_refresh_status()

func _reconnect() -> void:
	_connecting = true
	var result: Dictionary = await _net.request("/v1/tickets", HTTPClient.METHOD_POST, _net.session)
	if not active:
		return
	if result.status == 401:
		_end("Sessão encerrada. Entre novamente pelo menu.")
		return
	if result.status != 201 or _net.open_socket(result.get("ticket", "")) != OK:
		_connecting = false
		_retry_at = Time.get_ticks_msec() + 2500

func leave() -> void:
	if not active:
		return
	active = false
	_retry_at = 0
	_deadline = 0
	_connecting = false
	if is_instance_valid(_net):
		_net.send_action("leave")
		_net.received.disconnect(_on_message)
		_net.disconnected.disconnect(_on_disconnect)
		_net.close_socket()
		_net.queue_free()
	_net = null
	for avatar in _avatars.values():
		if is_instance_valid(avatar):
			avatar.queue_free()
	_avatars.clear()
	_positions.clear()
	_room.clear()
	_world = null
	_player = null
	_status = null

func _end(message: String) -> void:
	_notice = message
	PlayerData.story_discipline = &""
	PlayerData.story_topic = &""
	leave()
	get_tree().paused = false
	SceneTransition.change_scene("res://scenes/menu.tscn")

func take_notice() -> String:
	var message := _notice
	_notice = ""
	return message

func _on_transition_failed(_path: String, _error: Error) -> void:
	if active:
		_end("Não foi possível carregar o mapa da sala.")
