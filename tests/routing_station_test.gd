extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var session := root.get_node("StudySession")
	var protocols: StudyTopic = session.current_topic()
	assert(session.select(&"redes", &"routing"))
	var routing: StudyTopic = session.current_topic()
	assert(routing.tasks.size() == protocols.tasks.size())
	var world := (load(routing.map_scene) as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	var floor_layer := world.get_node("MapLayout/Floor") as TileMapLayer
	var walls := world.get_node("MapLayout/Walls") as TileMapLayer
	var guide := world.get_node("TcpIpRoute")
	var tablet := world.get_node("CanvasLayer/TabletUi")
	var player := world.get_node("Entities/player/Player") as Node2D
	var spawn := floor_layer.local_to_map(floor_layer.to_local(player.global_position))
	var used_slots := {}
	for index in routing.tasks.size():
		var task := routing.tasks[index]
		for future in routing.tasks.slice(index + 1):
			assert(session.task_state(future.id) == &"locked", future.title)
			assert(not session.complete(future.id), future.title)
			for door in guide._gates[future.map_slot]:
				assert(door.locked and not door.collision.disabled, future.title)
		assert(session.task_state(task.id) == &"available", task.title)
		assert(not used_slots.has(task.map_slot))
		used_slots[task.map_slot] = true
		var slot := world.get_node("Entities/" + String(task.map_slot))
		var base := slot.get_node("TaskFloor") as Polygon2D
		assert(guide._gates.has(task.map_slot))
		for door in guide._gates[task.map_slot]:
			assert(not door.locked and door.collision.disabled, task.title)
		var terminal_cell := floor_layer.local_to_map(floor_layer.to_local(slot.get_node("TerminalInteraction").global_position))
		assert(not guide._grid.get_id_path(spawn, terminal_cell).is_empty(), task.title)
		for vertex in base.polygon:
			var cell := floor_layer.local_to_map(floor_layer.to_local(base.to_global(vertex)))
			assert(floor_layer.get_cell_source_id(cell) >= 0 and walls.get_cell_source_id(cell) == -1, task.title)
		if not slot._mission.has_method("_test_ping"):
			assert(session.complete(task.id))
			await process_frame
			continue
		tablet.open_mission(slot._mission)
		await process_frame
		await process_frame
		var mission: Control = slot._mission
		_assert_fit(mission, mission.get_global_rect().grow(1))
		match task.id:
			&"routing_prefix_dispatch":
				_press(mission, "Usar /0")
				assert(mission._packet_index == 0)
				for prefix in [24, 16, 0, 24]:
					_press(mission, "Usar /%d" % prefix)
			&"routing_return_link":
				_press(mission, "Testar ping")
				_press(mission, "Editar rota no Norte")
				_press(mission, "Editar rota no Norte")
				_press(mission, "Testar ping")
				assert(not mission._done)
				_press(mission, "Editar rota no Sul")
				_press(mission, "Testar ping")
			&"routing_cost_delivery":
				_press(mission, "Enviar a D (+8)")
				assert(not mission._done)
				_press(mission, "Reiniciar")
				_press(mission, "Enviar a C (+2)")
				_press(mission, "Enviar a B (+1)")
				_press(mission, "Enviar a D (+2)")
			&"routing_ttl_loop":
				for hop in 4:
					_press(mission, "Próximo salto")
				assert(mission._ttl == 0 and not mission._done)
				_press(mission, "Alterar rota de R2")
				_press(mission, "Novo pacote")
				_press(mission, "Próximo salto")
				_press(mission, "Próximo salto")
		assert(session.task_state(task.id) == &"completed", task.title)
		await process_frame
		await process_frame
		_assert_fit(mission, mission.get_global_rect().grow(1))
		tablet.close_ui()
		await process_frame
	assert(session.topic_summary(session.current_discipline(), routing).completed == routing.tasks.size())
	print("Routing station checks passed.")
	quit()

func _press(mission: Control, label: String) -> void:
	for button: Button in mission._actions.get_children():
		if button.text == label and not button.disabled:
			button.pressed.emit()
			return
	assert(false, "Ação indisponível: " + label)

func _assert_fit(container: Control, bounds: Rect2) -> void:
	for child in container.get_children():
		if child is Control and child.is_visible_in_tree():
			assert(bounds.encloses(child.get_global_rect()), "%s: %s outside %s" % [child.get_path(), child.get_global_rect(), bounds])
			_assert_fit(child, bounds)
