extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var audio_settings := root.get_node("AudioSettings")
	for bus_name in [&"Master", &"Music", &"SFX"]:
		assert(AudioServer.get_bus_index(bus_name) >= 0, "Bus de áudio ausente: %s" % bus_name)
	var original_sfx_volume: float = audio_settings.get_volume(&"SFX")
	audio_settings.set_volume(&"SFX", 0.42)
	var saved_config := ConfigFile.new()
	assert(saved_config.load("user://settings.cfg") == OK, "Configurações de áudio não foram persistidas.")
	assert(is_equal_approx(float(saved_config.get_value("audio", "sfx_volume")), 0.42), "Volume SFX salvo incorretamente.")
	audio_settings.set_volume(&"SFX", original_sfx_volume)

	var menu_scene := load("res://scenes/menu.tscn") as PackedScene
	assert(menu_scene != null, "Menu principal não carregou.")
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	await process_frame
	assert(menu.get_node("%SingleplayerButton") != null, "Singleplayer ausente.")
	var multiplayer := menu.get_node("Center/Panel/Content/ModeButtons/MultiplayerColumn/MultiplayerButton") as Button
	assert(not multiplayer.disabled, "O multiplayer LAN deve estar disponível.")
	multiplayer.pressed.emit()
	var lan: VBoxContainer = menu._lan
	assert(lan != null and lan.is_visible_in_tree(), "A tela LAN deve abrir pelo menu.")
	var login_form: VBoxContainer = lan._body
	var address := login_form.get_child(0) as LineEdit
	assert(address != null, "O login LAN deve oferecer o endereço do servidor.")
	var suap_button := login_form.get_child(1) as Button
	assert(suap_button != null and "SUAP" in suap_button.text, "O login LAN deve oferecer entrada com SUAP.")
	assert(lan._net.normalize_origin(" 10.38.0.90/ ") == "http://10.38.0.90")
	assert(lan._net.normalize_origin("http://servidor:8080") == "http://servidor:8080")
	assert(lan._net.normalize_origin("https://servidor") == "https://servidor")
	lan._login("ftp://servidor")
	assert(lan._phase == "login" and "endereço" in lan._status.text, "O endereço inválido deve manter a tela de login.")
	lan.go_back()
	assert(menu._lan == null and multiplayer.is_visible_in_tree(), "Voltar deve reabrir o menu.")
	assert(multiplayer.has_focus(), "Voltar da LAN deve devolver o foco ao botão Multiplayer.")
	var profile_button := menu.get_node("%ProfileButton") as Button
	profile_button.pressed.emit()
	var customize_button := menu.find_child("CustomizeCharacter", true, false) as Button
	assert(customize_button != null and customize_button.is_visible_in_tree())
	customize_button.pressed.emit()
	var customizer := menu.find_child("PlayerCustomizer", true, false) as Control
	assert(customizer != null and customizer.is_visible_in_tree(), "A personalização deve abrir pelo perfil.")
	_send_cancel_to(menu)
	assert(not customizer.is_visible_in_tree() and customize_button.has_focus(), "ESC deve voltar da personalização ao perfil.")
	_send_cancel_to(menu)
	assert(profile_button.is_visible_in_tree() and profile_button.has_focus(), "ESC deve voltar do perfil ao menu.")
	menu._on_singleplayer_pressed()
	assert(menu.find_child("Discipline_redes", true, false) is Button,
		"A tela de história deve abrir os cards de disciplina.")
	menu.queue_free()
	await process_frame
	var settings_scene := load("res://scenes/configurações.tscn") as PackedScene
	assert(settings_scene != null, "Configurações standalone não carregaram.")
	var settings := settings_scene.instantiate()
	root.add_child(settings)
	await process_frame
	assert(settings.get_node("Volume").visible, "Configurações de áudio standalone não abriram.")
	settings.queue_free()
	await process_frame

	var world_scene := load("res://scenes/world/world.tscn") as PackedScene
	assert(world_scene != null, "Mundo não carregou.")
	var world := world_scene.instantiate()
	root.add_child(world)
	current_scene = world
	await process_frame

	assert(world.get_node_or_null("MapSprite") == null, "O mapa único ainda está ativo.")
	assert((world.get_node("MapLayout/Walls") as TileMapLayer).get_used_cells().size() > 0,
		"As paredes modulares não carregaram.")
	var tablet := world.get_node("CanvasLayer/TabletUi")
	var pause_menu := world.get_node("CanvasLayer/Pause")
	var ui_controller := world.get_node("CanvasLayer/UiController")

	tablet.open_ui()
	assert(tablet.visible, "Tablet não abriu.")
	_send_cancel_to(ui_controller)
	assert(not tablet.visible, "ESC deve fechar o tablet antes de pausar.")
	assert(not pause_menu.visible, "Fechar o tablet não deve abrir o pause.")

	_send_cancel_to(ui_controller)
	assert(pause_menu.visible and paused, "ESC deve abrir e pausar o jogo.")
	pause_menu._on_settings_pressed()
	assert(pause_menu.get_node("%VolumeScreen").visible, "Configurações de áudio não abriram.")
	_send_cancel_to(ui_controller)
	assert(not pause_menu.get_node("%VolumeScreen").visible, "ESC deve voltar do áudio às ações.")
	_send_cancel_to(ui_controller)
	assert(not pause_menu.visible and not paused, "ESC deve continuar o jogo a partir do pause.")

	print("UI runtime checks passed.")
	quit(0)

func _send_cancel_to(ui_controller: Node) -> void:
	var event := InputEventAction.new()
	event.action = "ui_cancel"
	event.pressed = true
	ui_controller._unhandled_input(event)
