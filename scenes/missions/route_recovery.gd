extends Control

signal completed
signal mentor_message(message: String, duration: float)

const HOP_LIMIT := 128
const GraphGenerator = preload("res://scenes/missions/routing_graph_generator.gd")
const MapCanvas = preload("res://scenes/missions/route_map_canvas.gd")

var _generator := GraphGenerator.new()
var _graph: Dictionary = {}
var _current_node := "client"
var _used_hops := 0
var _visited: Dictionary = {"client": true}
var _selected_edges: Dictionary = {}
var _node_buttons: Dictionary = {}
var _map: Control
var _canvas: RouteMapCanvas
var _used_label: Label
var _remaining_label: Label
var _difficulty_label: Label
var _feedback: Label
var _completed := false
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	_build_ui()
	_new_map()

func mentor_intro() -> String:
	return "Trace uma rota de pacotes: cada ligação representa vários saltos. Escolha apenas roteadores conectados e chegue ao servidor com no máximo 128 saltos."

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("101137")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var content := VBoxContainer.new()
	add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	content.add_theme_constant_override("separation", 9)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	content.add_child(header)
	var title := Label.new()
	title.text = "CONVERGÊNCIA DE ROTAS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color("16b8eb"))
	header.add_child(title)
	var restart := Button.new()
	restart.text = "Reiniciar"
	restart.add_theme_font_size_override("font_size", 10)
	restart.pressed.connect(_restart_route)
	header.add_child(restart)
	var new_map := Button.new()
	new_map.text = "Novo mapa"
	new_map.add_theme_font_size_override("font_size", 10)
	new_map.pressed.connect(_new_map)
	header.add_child(new_map)

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 24)
	content.add_child(stats)
	_difficulty_label = _header_value()
	_difficulty_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats.add_child(_difficulty_label)
	_used_label = _header_value()
	stats.add_child(_used_label)
	_remaining_label = _header_value()
	stats.add_child(_remaining_label)

	var map_margin := MarginContainer.new()
	map_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_margin.add_theme_constant_override("margin_left", 24)
	map_margin.add_theme_constant_override("margin_right", 24)
	map_margin.add_theme_constant_override("margin_bottom", 6)
	content.add_child(map_margin)
	_map = Control.new()
	map_margin.add_child(_map)
	var map_background := ColorRect.new()
	map_background.color = Color("0b0c2c")
	map_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.add_child(map_background)
	_canvas = MapCanvas.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map.add_child(_canvas)
	_map.resized.connect(_layout_nodes)
	_feedback = Label.new()
	_feedback.custom_minimum_size.y = 36
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback.add_theme_font_size_override("font_size", 12)
	content.add_child(_feedback)

func _header_value() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _new_map() -> void:
	_completed = false
	_graph = _generator.generate(_rng.randi_range(0, 2))
	_restart_route()
	_feedback.text = "Escolha o primeiro roteador conectado ao cliente. Linhas pontilhadas indicam enlaces disponíveis."
	_feedback.add_theme_color_override("font_color", Color("d5f2ff"))

func _restart_route() -> void:
	_current_node = "client"; _used_hops = 0; _visited = {"client": true}; _selected_edges.clear()
	for button in _node_buttons.values(): button.queue_free()
	_node_buttons.clear()
	for node in _graph.get("nodes", []):
		if String(node["kind"]) != "client": _create_node_button(node)
	_update_view()

func _create_node_button(node: Dictionary) -> void:
	var button := Button.new()
	var is_server := String(node["kind"]) == "server"
	button.text = "▣\n%s" % String(node["label"]) if is_server else "●\n%s" % String(node["label"])
	button.tooltip_text = "Servidor de destino" if is_server else "Roteador %s" % String(node["label"])
	button.custom_minimum_size = Vector2(74, 44) if is_server else Vector2(58, 42)
	button.add_theme_font_size_override("font_size", 11)
	button.pressed.connect(func() -> void: _select_node(String(node["id"])))
	button.mouse_entered.connect(func() -> void: _show_hover(String(node["id"])))
	_map.add_child(button)
	_node_buttons[String(node["id"])] = button

func _layout_nodes() -> void:
	_canvas.queue_redraw()
	if _graph.is_empty(): return
	for node in _graph["nodes"]:
		var id := String(node["id"])
		if not _node_buttons.has(id): continue
		var button: Button = _node_buttons[id]
		button.position = Vector2(node["position"]) * _map.size - button.size * 0.5

func _select_node(node_id: String) -> void:
	if _completed: return
	var edge := _edge_to(node_id)
	if edge.is_empty():
		_feedback.text = "Esse ponto não está conectado à rota atual. Escolha um enlace disponível."
		_feedback.add_theme_color_override("font_color", Color("ffcf70")); return
	if _visited.has(node_id):
		_feedback.text = "Não é possível voltar a um roteador já percorrido. Complete a rota atual até o servidor."
		_feedback.add_theme_color_override("font_color", Color("ffcf70")); return
	_current_node = node_id; _visited[node_id] = true; _selected_edges[String(edge["id"])] = true; _used_hops += int(edge["hops"])
	if node_id == "server": _finish_route()
	else:
		_feedback.text = "Enlace percorrido: %d saltos. Selecione o próximo roteador conectado." % int(edge["hops"])
		_feedback.add_theme_color_override("font_color", Color("d5f2ff"))
	_update_view()

func _finish_route() -> void:
	if _used_hops <= HOP_LIMIT:
		_completed = true
		_feedback.text = "Rota entregue com sucesso! %d saltos utilizados e %d restantes." % [_used_hops, HOP_LIMIT - _used_hops]
		_feedback.add_theme_color_override("font_color", Color("7ff0a4"))
		mentor_message.emit("Excelente! Você encontrou uma rota válida dentro do limite de saltos.", 3.5)
		completed.emit()
		return
	_feedback.text = "Rota inválida: o pacote chegou ao servidor, mas consumiu %d saltos — o limite é 128. Reiniciando a rota..." % _used_hops
	_feedback.add_theme_color_override("font_color", Color("ff8a8a"))
	set_process_input(false)
	await get_tree().create_timer(2.2).timeout
	set_process_input(true); _restart_route()
	_feedback.text = "Escolha outra rota: o caminho anterior ultrapassava o limite de 128 saltos."

func _edge_to(node_id: String) -> Dictionary:
	for edge in _graph["edges"]:
		if String(edge["from"]) == _current_node and String(edge["to"]) == node_id: return edge
	return {}

func _available_nodes() -> Dictionary:
	var available := {}
	for edge in _graph["edges"]:
		if String(edge["from"]) == _current_node: available[String(edge["to"])] = true
	return available

func _update_view() -> void:
	_used_label.text = "Saltos usados: %d" % _used_hops
	_remaining_label.text = "Saltos restantes: %d" % maxi(0, HOP_LIMIT - _used_hops)
	_difficulty_label.text = "Dificuldade: %s" % String(_graph.get("difficulty", ""))
	var available := _available_nodes()
	for id in _node_buttons:
		var button: Button = _node_buttons[id]
		var visited := _visited.has(id)
		var active := available.has(id) and not visited and not _completed
		button.disabled = _completed
		button.modulate = Color("72e89d") if visited else (Color.WHITE if active else Color("7291a8"))
	_layout_nodes()
	_canvas.configure(_graph, _selected_edges)

func _show_hover(node_id: String) -> void:
	if _available_nodes().has(node_id) and not _visited.has(node_id):
		_feedback.text = "Roteador disponível para o próximo salto."
