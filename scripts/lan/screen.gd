extends VBoxContainer

signal back_requested

const CLIENT := preload("res://scripts/lan/client.gd")
const STORY_BROWSER := preload("res://scripts/ui/story_browser.gd")
const PROFILE_SCREEN := preload("res://scripts/ui/player_profile.gd")
const ERRORS := {
	"unreachable": "Servidor inacessível. Confira o endereço e a rede.",
	"certificate": "Falha ao validar o certificado HTTPS do servidor.",
	"incompatible_version": "Servidor e jogo usam versões incompatíveis.",
	"incompatible_map": "O mapa do servidor é incompatível.",
	"unavailable": "Serviço temporariamente indisponível. Tente novamente.",
	"invalid_message": "Ação inválida. Confira os dados.",
	"login_denied": "Login recusado. Você pode tentar novamente.",
	"attempt_expired": "O login expirou. Tente novamente.",
	"session_expired": "Sessão encerrada. Entre novamente.",
	"nickname_required": "Informe um apelido.",
	"invalid_nickname": "Use um apelido de 1 a 24 caracteres.",
	"invalid_room_name": "Informe um nome para a sala.",
	"invalid_code": "Informe o código de seis caracteres.",
	"room_missing": "Sala inexistente ou expirada.",
	"room_expired": "O convite expirou.",
	"room_closed": "A sala foi fechada pelo anfitrião ou perdeu a conexão durante o início.",
	"room_full": "A sala já está cheia.",
	"match_started": "A sala já iniciou uma partida.",
	"not_ready": "O anfitrião pode iniciar a partida, mesmo sozinho.",
	"already_in_room": "Sua conta já ocupa um lugar em outra sala.",
	"account_connected": "Sua conta ainda está conectada. Aguarde alguns segundos.",
	"match_unavailable": "Não foi possível recuperar o resultado da partida.",
	"terminal_unavailable": "Aproxime-se do terminal com a atividade em andamento.",
	"invalid_action": "Esta ação não está disponível nesta etapa ou para seu papel.",
	"wrong_answer": "O diagnóstico não corresponde à leitura. Confira com seu colega.",
	"rate_limit": "Muitas tentativas. Aguarde e tente novamente.",
}

var _net: Node
var _body: VBoxContainer
var _status: Label
var _generation := 0
var _attempt := {}
var _account := {}
var _room := {}
var _match := ""
var _phase := ""
var _reconnect_deadline := 0
var _connect_deadline := 0
var _retry_at := 0
var _ready_button: Button
var _start_button: Button
var _roster: Label
var _browser: Control
var _profile: Control
var _chosen_name := ""

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_net = CLIENT.new()
	add_child(_net)
	_net.received.connect(_on_message)
	_net.disconnected.connect(_on_disconnect)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	add_child(_body)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	var config := ConfigFile.new()
	if config.load("user://netbot_lan.cfg") == OK:
		_net.origin = config.get_value("lan", "server", "")
	if _net.origin.is_empty():
		_net.origin = OS.get_environment("NETBOT_LAN_URL")
	_login_form()

func _change(phase: String, status := "") -> void:
	_phase = phase
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_status.text = status

func _label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_child(label)
	return label

func _field(hint: String, length: int, value := "") -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.tooltip_text = hint
	field.text = value
	field.max_length = length
	_body.add_child(field)
	return field

func _button(title: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(pressed)
	_body.add_child(button)
	return button

func _error(code: String) -> String:
	return ERRORS.get(code, "Não foi possível concluir a ação.")

func _login_form(status := "") -> void:
	_change("login", status)
	var address := _field("IP ou endereço do servidor", 255, _net.origin)
	_button("ENTRAR COM SUAP IFRN", func(): _login(address.text))
	_button("VOLTAR", go_back)
	address.grab_focus()

func _login(value: String) -> void:
	value = _net.normalize_origin(value)
	if value.is_empty():
		_status.text = "Informe um IP ou endereço válido do laboratório."
		return
	_generation += 1
	var generation := _generation
	_net.origin = value
	_change("waiting", "Conectando ao servidor…")
	_button("CANCELAR", _cancel_login)
	var health: Dictionary = await _net.request("/healthz", HTTPClient.METHOD_GET)
	if generation != _generation:
		return
	if health.status != 200 or health.get("version") != _net.VERSION:
		_login_form(_error(health.get("code", "incompatible_version")))
		return
	var attempt: Dictionary = await _net.request("/v1/auth/attempts", HTTPClient.METHOD_POST)
	if generation != _generation:
		if attempt.status == 201:
			_net.request("/v1/auth/attempts/" + str(attempt.id), HTTPClient.METHOD_DELETE, attempt.redeem_token)
		return
	if attempt.status != 201:
		_login_form(_error(attempt.get("code", "unavailable")))
		return
	_attempt = attempt
	var config := ConfigFile.new()
	config.set_value("lan", "server", _net.origin)
	config.save("user://netbot_lan.cfg")
	if not str(attempt.browser_url).begins_with(_net.origin + "/v1/auth/browser?") or OS.shell_open(attempt.browser_url) != OK:
		_cancel_login()
		_status.text = "Não foi possível abrir o navegador."
		return
	_status.text = "Conclua o login SUAP no navegador e volte ao NETBOT."
	var deadline := Time.get_ticks_msec() + int(attempt.expires_in) * 1000
	while generation == _generation and Time.get_ticks_msec() < deadline:
		await get_tree().create_timer(2).timeout
		if generation != _generation:
			return
		var result: Dictionary = await _net.request("/v1/auth/attempts/" + str(attempt.id) + "/redeem", HTTPClient.METHOD_POST, attempt.redeem_token)
		if generation != _generation:
			return
		if result.status == 202:
			continue
		_attempt.clear()
		if result.status != 200:
			_login_form(_error(result.get("code", "unavailable")))
			return
		_net.session = result.token
		_account = result.account
		if str(_account.nickname).is_empty():
			_nickname()
		else:
			_open_connection()
		return
	_attempt.clear()
	_login_form(_error("attempt_expired"))

func _cancel_login() -> void:
	_generation += 1
	if not _attempt.is_empty():
		_net.request("/v1/auth/attempts/" + str(_attempt.id), HTTPClient.METHOD_DELETE, _attempt.redeem_token)
		_attempt.clear()
	_login_form("Login cancelado.")

func _nickname(status := "") -> void:
	_change("nickname", status)
	var field := _field("Apelido no NETBOT", 24, str(_account.nickname))
	_button("SALVAR APELIDO", func(): _save_nickname(field.text))
	_button("ENCERRAR SESSÃO", _logout)
	field.grab_focus()

func _save_nickname(value: String) -> void:
	_change("busy", "Salvando apelido…")
	var result: Dictionary = await _net.request("/v1/profile", HTTPClient.METHOD_PUT, _net.session, {"nickname": value})
	if result.status == 200:
		_account = result
		_open_connection()
	elif result.status == 401:
		_session_expired()
	else:
		_nickname(_error(result.get("code", "unavailable")))

func _open_connection() -> void:
	_change("connecting", "Conectando à partida…" if not _match.is_empty() else "Conectando ao lobby…")
	_retry_at = 0
	_connect_deadline = 0
	var generation := _generation
	var result: Dictionary = await _net.request("/v1/tickets", HTTPClient.METHOD_POST, _net.session)
	if generation != _generation:
		return
	if result.status == 401:
		_session_expired()
		return
	if result.status != 201 or _net.open_socket(result.get("ticket", "")) != OK:
		_schedule_retry(result.get("code", "unreachable"))
		return
	_connect_deadline = Time.get_ticks_msec() + 7000

func _schedule_retry(code: String) -> void:
	_connect_deadline = 0
	if not _match.is_empty() and Time.get_ticks_msec() < _reconnect_deadline:
		_change("retry", "Conexão perdida. Tentando recuperar seu lugar…")
		_retry_at = Time.get_ticks_msec() + 2500
		return
	_change("offline", _error(code))
	_button("RECONECTAR", _open_connection)
	_button("ENCERRAR SESSÃO", _logout)

func _on_disconnect() -> void:
	if _phase in ["login", "waiting", "busy", "result", "offline", "retry", "nickname"]:
		return
	if _phase != "connecting" and not _match.is_empty():
		_reconnect_deadline = Time.get_ticks_msec() + 36000
	_room.clear()
	_schedule_retry("unreachable")

func _session_expired() -> void:
	_net.close_socket()
	_net.session = ""
	_room.clear()
	_login_form(_error("session_expired"))

func _logout() -> void:
	_generation += 1
	_change("busy", "Encerrando sessão…")
	var response: Dictionary = await _net.request("/v1/session", HTTPClient.METHOD_DELETE, _net.session)
	if response.status != 204 and response.status != 401:
		_change("offline", _error(response.get("code", "unavailable")))
		_button("TENTAR ENCERRAR SESSÃO", _logout)
		_button("VOLTAR SEM CONFIRMAR ENCERRAMENTO", _exit_to_menu)
		return
	_exit_to_menu()

func _exit_to_menu() -> void:
	_net.close_socket()
	_net.session = ""
	_match = ""
	_room.clear()
	back_requested.emit()

func _rooms(status := "") -> void:
	_room.clear()
	_change("rooms", status)
	_label("Jogador: " + str(_account.nickname))
	_label("Jogue nos mapas do modo história com seu personagem. Comece sozinho ou convide alguém.")
	var name := _field("Nome da sala", 32)
	_button("CRIAR SALA · ESCOLHER ASSUNTO", func(): _choose_topic(name.text.strip_edges()))
	_button("PERSONAGEM E CONQUISTAS", _open_profile)
	var code := _field("Código de seis caracteres", 6)
	_button("ENTRAR COM CÓDIGO", func(): _net.send_action("join_room", {"code": code.text.strip_edges().to_upper()}))
	_button("ALTERAR APELIDO", func(): _net.close_socket(); _nickname())
	_button("ENCERRAR SESSÃO E VOLTAR", _logout)

func _choose_topic(room_name: String) -> void:
	if room_name.is_empty():
		_status.text = "Informe um nome para a sala."
		return
	_chosen_name = room_name
	_browser = STORY_BROWSER.new()
	_browser.launch_title = "CRIAR SALA NESTE ASSUNTO"
	_browser.breadcrumb_title = "NETBOT  /  MULTIPLAYER  /  ESCOLHER ASSUNTO"
	get_tree().current_scene.add_child(_browser)
	_browser.back_requested.connect(_close_browser)
	_browser.launch_requested.connect(_create_story_room)
	get_parent().get_parent().get_parent().hide()
	_browser.open()

func _close_browser() -> void:
	if is_instance_valid(_browser):
		_browser.queue_free()
	_browser = null
	get_parent().get_parent().get_parent().show()

func _create_story_room(discipline: StudyDiscipline, topic: StudyTopic) -> void:
	_close_browser()
	_status.text = "Criando sala…"
	_net.send_action("create_room", {"name": _chosen_name, "mode": "story", "discipline": str(discipline.id), "topic": str(topic.id)})

func _open_profile() -> void:
	_profile = PROFILE_SCREEN.new()
	get_tree().current_scene.add_child(_profile)
	get_parent().get_parent().get_parent().hide()
	_profile.back_requested.connect(func():
		_profile.queue_free()
		_profile = null
		get_parent().get_parent().get_parent().show()
	)
	_profile.open()

func _lobby() -> void:
	_change("lobby")
	_label("%s · Código %s" % [_room.name, _room.code])
	var discipline := StudySession.catalog.find_discipline(StringName(_room.get("discipline", "redes")))
	var topic := discipline.find_topic(StringName(_room.get("topic", "tcp_ip_modelo_osi"))) if discipline != null else null
	if topic != null:
		_label(topic.title)
	_label("Você pode começar sozinho. Compartilhe o código para alguém entrar durante a partida.")
	_roster = _label("")
	_ready_button = null
	_start_button = _button("INICIAR PARTIDA", func(): _net.send_action("start_match"))
	_button("COPIAR CÓDIGO", func(): DisplayServer.clipboard_set(str(_room.code)))
	_button("SAIR DA SALA", func(): _net.send_action("leave"))
	_update_lobby()

func _update_lobby() -> void:
	var roster := PackedStringArray()
	var host := false
	for entry in _room.players:
		roster.append("%s · %s" % [entry.nickname, "anfitrião" if int(entry.role) == 0 else "convidado"])
		if entry.id == _account.id:
			host = int(entry.role) == 0
	_roster.text = "\n".join(roster)
	_start_button.visible = host
	_start_button.disabled = _room.state != "lobby"
	if not host:
		_status.text = "Aguardando o anfitrião iniciar."

func _start_map(data: Dictionary) -> void:
	if data.get("mode", "") != "story":
		_status.text = "Atualize o servidor para jogar nos mapas do modo história."
		_net.send_action("leave")
		return
	_match = data.id
	_net.received.disconnect(_on_message)
	_net.disconnected.disconnect(_on_disconnect)
	LanSession.begin(_net, _account, data)

func _result(data: Dictionary) -> void:
	var outcomes := {"completed": "Inspeção concluída em cooperação.", "abandoned": "Partida abandonada.", "interrupted": "Partida interrompida pelo reinício do servidor."}
	_change("result")
	_label(outcomes.get(data.outcome, "Partida encerrada."))
	if not data.persisted:
		_label("O servidor não conseguiu gravar o resultado.")
	_button("ENCERRAR SESSÃO E VOLTAR AO MENU", _logout)

func _on_message(message: Dictionary) -> void:
	var data: Dictionary = message.get("payload", {})
	match message.get("type"):
		"welcome":
			_connect_deadline = 0
			_account = data
			if _match.is_empty():
				_rooms()
			else:
				_net.send_action("resume_match", {"match_id": _match})
				_connect_deadline = Time.get_ticks_msec() + 7000
		"room_state":
			_room = data
			if _phase == "lobby":
				_update_lobby()
			elif _phase == "rooms":
				_lobby()
			elif _phase == "game":
				_status.text = "Gravando resultado…" if data.state == "saving" else ""
				for entry in data.players:
					if not entry.connected and data.state == "playing":
						_status.text = "Partida pausada. Aguardando reconexão."
		"match_started":
			_connect_deadline = 0
			_start_map(data)
		"peer_disconnected":
			_status.text = "Partida pausada. Aguardando reconexão."
		"match_finished":
			_connect_deadline = 0
			_result(data)
		"left":
			if _match.is_empty():
				_rooms()
		"error":
			var code: String = data.get("code", "")
			if code in ["room_closed", "room_expired"]:
				_rooms(_error(code))
			elif _phase == "connecting":
				_net.close_socket()
				if code in ["account_connected", "unavailable"]:
					_schedule_retry(code)
				else:
					_connect_deadline = 0
					_change("offline", _error(code))
					_button("ENCERRAR SESSÃO", _logout)
			else:
				_status.text = _error(code)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _retry_at > 0 and now >= _retry_at:
		_open_connection()
	if _connect_deadline > 0 and now >= _connect_deadline:
		_net.close_socket()
		_schedule_retry("unreachable")

func go_back() -> void:
	if is_instance_valid(_profile):
		_profile.go_back()
		return
	if is_instance_valid(_browser):
		_browser.go_back()
		return
	match _phase:
		"login":
			back_requested.emit()
		"waiting":
			_cancel_login()
		"lobby":
			_net.send_action("leave")
		"game", "busy":
			pass
		_:
			if not _net.session.is_empty():
				_logout()
