extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr("FALHA: " + message)
		quit(1)

func _run() -> void:
	var session := root.get_node("StudySession")
	var player_data := root.get_node("PlayerData")
	var transition := root.get_node("SceneTransition")
	session._save_path = "user://topic_dialog_test.cfg"
	session.reset_progress()
	_check(session.select(&"redes", &"seguranca"), "tema indisponível")
	player_data.story_discipline = &"redes"
	player_data.story_topic = &"seguranca"
	change_scene_to_file("res://scenes/world/world.tscn")
	await scene_changed
	await process_frame

	var dialog := await _finish_topic()
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("SHOTS") + "/conclusao.png")
	_check(dialog.badge_icon.texture == session.current_topic().icon and "Segurança" in dialog.badge_text.text, "sem distintivo do assunto")
	await _click(dialog.stay_button)
	_check(not dialog.visible and not paused, "clique em Ficar no mapa não respondeu")
	dialog.open()
	await process_frame
	await _click(dialog.next_button)
	_check(session.topic_id == &"redes_sem_fio" and not paused, "não seguiu para o próximo assunto")

	dialog = await _finish_topic()
	await _click(dialog.menu_button)
	await process_frame
	_check(current_scene.scene_file_path == "res://scenes/menu.tscn" and not paused, "não voltou ao menu")
	_check(current_scene.find_child("Topic_routing", true, false) != null, "não abriu a escolha de assunto")
	print("Topic complete dialog checks passed.")
	quit()

# Clique real do mouse: emitir o sinal não detecta botão travado pela pausa.
func _click(button: Button) -> void:
	await process_frame
	var clicked := [false]
	button.pressed.connect(func() -> void: clicked[0] = true, CONNECT_ONE_SHOT)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_rect().get_center()
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	_check(clicked[0], "o botão não respondeu ao clique: " + button.text)
	# Aguarda a troca de cena, quando o botão inicia uma.
	var transition := root.get_node("SceneTransition")
	if transition._loading:
		await transition.transition_finished

func _finish_topic() -> Control:
	var session := root.get_node("StudySession")
	var tablet := current_scene.get_node("CanvasLayer/TabletUi")
	tablet.open_ui()
	for task in session.current_topic().tasks:
		_check(session.complete(task.id), "não concluiu " + task.title)
	await process_frame
	var dialog := current_scene.get_node("CanvasLayer/TopicCompleteDialog") as Control
	_check(not dialog.visible, "apareceu por cima do tablet")
	tablet.close_ui()
	await process_frame
	await process_frame
	_check(dialog.visible and paused, "a mensagem de conclusão não apareceu")
	return dialog
