extends Control

signal completed
signal mentor_message(message: String, duration: float)

@export_enum("prefix", "return_link", "cost", "ttl") var lab := "prefix"

const HEADING_FONT := preload("res://assets/fonts/press_start_2p/PressStart2P-Regular.ttf")
const TITLES := {
	"prefix": "CENTRAL DE DESPACHO",
	"return_link": "PONTE DE IDA E VOLTA",
	"cost": "CORREIO DE MENOR CUSTO",
	"ttl": "CAÇA AO LOOP",
}
const INSTRUCTIONS := {
	"prefix": "Leia o destino de cada pacote e escolha o prefixo correspondente mais longo.",
	"return_link": "Instale uma rota estática em cada base e verifique se o ping consegue ir e voltar.",
	"cost": "Mova o pacote de A até D pelo caminho de menor custo acumulado.",
	"ttl": "Avance um salto por vez para observar o TTL. Corrija o próximo salto de R2 e entregue o pacote.",
}
const PREFIXES := [
	["10.42.8.0/24", "R2 · Laboratório", 24],
	["10.42.0.0/16", "R1 · Campus", 16],
	["0.0.0.0/0", "R3 · Saída padrão", 0],
]
const PACKETS := ["10.42.8.71", "10.42.30.20", "203.0.113.17", "10.42.8.203"]
# Grafo com enlaces simétricos. O caminho A → C → B → D custa 5.
const LINKS := {
	"A": {"B": 5, "C": 2, "D": 8},
	"B": {"A": 5, "C": 1, "D": 2},
	"C": {"A": 2, "B": 1, "D": 6},
	"D": {"A": 8, "B": 2, "C": 6},
}
const TARGET_COST := 5

var _board: Label
var _cost_map: Control
var _actions: HBoxContainer
var _feedback: Label
var _done := false

var _packet_index := 0
var _outbound := 0
var _return := 0
var _node := "A"
var _path: Array[String] = ["A"]
var _cost := 0
var _packet_at := "R1"
var _ttl := 4
var _loop_fixed := false
var _trace: Array[String] = ["R1 [4]"]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("08131c")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var inset := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 16)
	add_child(inset)
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	inset.add_child(content)

	var heading := _label(TITLES[lab], 17, Color("40e4ff"))
	heading.add_theme_font_override("font", HEADING_FONT)
	content.add_child(heading)
	content.add_child(_label(mentor_intro(), 18, Color("d5f2ff")))
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color("10232e")
	style.border_color = Color("265260")
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 9)
	panel.add_theme_stylebox_override("panel", style)
	content.add_child(panel)
	var display := VBoxContainer.new()
	display.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(display)
	if lab == "cost":
		_cost_map = Control.new()
		_cost_map.custom_minimum_size.y = 154
		_cost_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cost_map.draw.connect(_draw_cost_map)
		display.add_child(_cost_map)
	_board = _label("", 20, Color("dff8ff"))
	display.add_child(_board)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	content.add_child(_actions)
	_feedback = _label(" ", 16, Color("a9c5d1"))
	_feedback.custom_minimum_size.y = 54
	content.add_child(_feedback)
	_render()

func mentor_intro() -> String:
	return INSTRUCTIONS[lab]

func _label(copy: String, point_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = copy
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", ThemeDB.fallback_font)
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", color)
	return label

func _action(copy: String, handler: Callable, disabled := false) -> void:
	var button := Button.new()
	button.text = copy
	button.custom_minimum_size.y = 50
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_override("font", ThemeDB.fallback_font)
	button.add_theme_font_size_override("font_size", 16)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.disabled = disabled
	button.pressed.connect(handler)
	_actions.add_child(button)

func _clear_actions() -> void:
	for button in _actions.get_children():
		_actions.remove_child(button)
		button.queue_free()

func _render() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var restore_focus := focus != null and _actions.is_ancestor_of(focus)
	_clear_actions()
	match lab:
		"prefix":
			_board.text = "Pacote %d/%d   ·   Destino %s\n\n%s  →  %s\n%s  →  %s\n%s  →  %s" % [
				_packet_index + 1, PACKETS.size(), PACKETS[_packet_index],
				PREFIXES[0][0], PREFIXES[0][1], PREFIXES[1][0], PREFIXES[1][1], PREFIXES[2][0], PREFIXES[2][1],
			]
			for index in PREFIXES.size():
				_action("Usar /%d" % PREFIXES[index][2], _dispatch.bind(index))
		"return_link":
			_board.text = (
				"Base Norte (10.10.1.0/24)  ↔  enlace  ↔  Base Sul (10.10.2.0/24)\n"
				+ "Norte no enlace: 192.0.2.1  ·  Sul no enlace: 192.0.2.2\n\n"
				+ "No Norte:  10.10.2.0/24  via  %s\nNo Sul:  10.10.1.0/24  via  %s"
			) % [_gateway(_outbound), _gateway(_return)]
			_action("Editar rota no Norte", _edit_route.bind(true))
			_action("Editar rota no Sul", _edit_route.bind(false))
			_action("Testar ping", _test_ping)
		"cost":
			_cost_map.queue_redraw()
			_board.text = "Pacote em %s   ·   Custo acumulado %d\n%s" % [_node, _cost, " → ".join(_path)]
			if _cost < TARGET_COST and _node != "D":
				for neighbor: String in LINKS[_node]:
					_action("Enviar a %s (+%d)" % [neighbor, LINKS[_node][neighbor]], _send_to.bind(neighbor))
			_action("Reiniciar", _reset_path, _path.size() == 1)
		"ttl":
			var next_hop := "Destino" if _loop_fixed else "R1"
			_board.text = "R1  →  R2   ·   R2  →  %s\n\nPacote em %s   ·   TTL %d\n%s" % [
				next_hop, _packet_at, _ttl, "  →  ".join(_trace),
			]
			_action("Próximo salto", _advance_ttl, _ttl == 0)
			_action("Alterar rota de R2", _toggle_hop)
			_action("Novo pacote", _reset_packet)
	if restore_focus:
		for button: Button in _actions.get_children():
			if not button.disabled:
				button.grab_focus()
				break

func _ipv4(address: String) -> int:
	var value := 0
	for octet in address.split("."):
		value = (value << 8) | int(octet)
	return value

func _dispatch(index: int) -> void:
	var destination := _ipv4(PACKETS[_packet_index])
	# A tabela está ordenada da rota mais específica à rota padrão.
	var winner := 0
	for entry in PREFIXES:
		var shift: int = 32 - entry[2]
		var network := _ipv4(String(entry[0]).get_slice("/", 0))
		if (destination >> shift) == (network >> shift):
			break
		winner += 1
	if index != winner:
		_message("Procure a rota correspondente com o prefixo mais longo. A rota /0 é a última opção.", false)
		return
	_packet_index += 1
	if _packet_index == PACKETS.size():
		_finish("Todos os pacotes chegaram ao próximo salto correto.")
	else:
		_message("Pacote entregue a %s." % PREFIXES[index][1])
		_render()

func _gateway(index: int) -> String:
	return ["Sem rota", "192.0.2.1 (Norte)", "192.0.2.2 (Sul)"][index]

func _edit_route(north: bool) -> void:
	if north:
		_outbound = (_outbound + 1) % 3
	else:
		_return = (_return + 1) % 3
	_message("Rota atualizada. Pressione Testar ping para conferir a ida e a volta.")
	_render()

func _test_ping() -> void:
	if _outbound != 2:
		_message("O pedido não saiu do Norte. Na rota de ida, use o IP do vizinho Sul no enlace.", false)
	elif _return != 1:
		_message("O pedido chegou ao Sul, mas a resposta não voltou. Corrija o próximo salto no Sul.", false)
	else:
		_finish("Ping concluído. A ida e a volta usam os próximos saltos corretos.")

func _send_to(neighbor: String) -> void:
	_cost += LINKS[_node][neighbor]
	_node = neighbor
	_path.append(neighbor)
	_cost_map.queue_redraw()
	if _node == "D" and _cost == TARGET_COST:
		_finish("Caminho de menor custo: %s. Custo total: %d." % [" → ".join(_path), _cost])
		return
	if _node == "D" or _cost >= TARGET_COST:
		_message("Esse caminho não é o mais econômico. Reinicie e compare a soma dos enlaces.", false)
	else:
		_message("Pacote em %s. Some os custos que ainda faltam até D." % _node)
	_render()

func _reset_path() -> void:
	_node = "A"
	_path.assign(["A"])
	_cost = 0
	_message("Pacote de volta ao ponto A. Escolha o primeiro enlace.")
	_render()

func _draw_cost_map() -> void:
	var width := _cost_map.size.x
	var points := {
		"A": Vector2(width * 0.17, 116), "B": Vector2(width * 0.5, 20),
		"C": Vector2(width * 0.5, 86), "D": Vector2(width * 0.83, 116),
	}
	# Os deslocamentos mantêm os custos legíveis junto a cada enlace.
	var edges := [
		["A", "B", Vector2(-8, -7)], ["A", "C", Vector2(0, -4)],
		["A", "D", Vector2(0, 19)], ["B", "C", Vector2(17, 0)],
		["B", "D", Vector2(8, -7)], ["C", "D", Vector2(0, -4)],
	]
	for edge in edges:
		var from: String = edge[0]
		var to: String = edge[1]
		var a: Vector2 = points[from]
		var b: Vector2 = points[to]
		var used := false
		for index in range(1, _path.size()):
			used = used or (_path[index - 1] == from and _path[index] == to) or (_path[index - 1] == to and _path[index] == from)
		var ink := Color("ffd45b") if used else Color("608391")
		_cost_map.draw_line(a, b, ink, 3.0, true)
		var badge: Vector2 = (a + b) * 0.5 + edge[2]
		_cost_map.draw_circle(badge, 9, Color("10232e"))
		_cost_map.draw_string(ThemeDB.fallback_font, badge + Vector2(-10, 5), str(LINKS[from][to]), HORIZONTAL_ALIGNMENT_CENTER, 20, 15, Color("e8fcff"))
	for router in points:
		var point: Vector2 = points[router]
		var fill := Color("ffd45b") if router == _node else Color("265260")
		var ink := Color("08131c") if router == _node else Color("e8fcff")
		_cost_map.draw_circle(point, 15, fill)
		_cost_map.draw_string(ThemeDB.fallback_font, point + Vector2(-15, 6), router, HORIZONTAL_ALIGNMENT_CENTER, 30, 17, ink)

func _advance_ttl() -> void:
	_ttl -= 1
	if _ttl == 0:
		_trace.append("Descartado [0]")
		_message("TTL esgotado: o roteador descartou o pacote. Corrija o próximo salto e envie outro.", false)
	else:
		_packet_at = "R2" if _packet_at == "R1" else ("Destino" if _loop_fixed else "R1")
		_trace.append("%s [%d]" % [_packet_at, _ttl])
		if _packet_at == "Destino":
			_finish("Pacote entregue com TTL %d. A rota de R2 saiu do loop." % _ttl)
			return
		_message("Um salto consumiu uma unidade de TTL.")
	_render()

func _toggle_hop() -> void:
	_loop_fixed = not _loop_fixed
	_message("Próximo salto de R2 alterado para %s." % ("Destino" if _loop_fixed else "R1"))
	_render()

func _reset_packet() -> void:
	_packet_at = "R1"
	_ttl = 4
	_trace.assign(["R1 [4]"])
	_message("Novo pacote em R1. A tabela de rotas foi mantida.")
	_render()

func _message(copy: String, positive := true) -> void:
	_feedback.text = copy
	_feedback.add_theme_color_override("font_color", Color("bdebd3") if positive else Color("ff9c9c"))

func _finish(copy: String) -> void:
	if _done:
		return
	_done = true
	_clear_actions()
	_board.text = "ATIVIDADE CONCLUÍDA\n\n" + copy
	_message("Você pode fechar o tablet e voltar à sala.")
	mentor_message.emit(copy, 4.0)
	completed.emit()
