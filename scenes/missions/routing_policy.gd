extends Control

signal completed
signal mentor_message(message: String, duration: float)

const CASES := [
	{
		"title": "FILIAL REMOTA",
		"topology": "HQ ─── enlace único ─── Filial",
		"context": "A rede 172.20.4.0/24 nunca muda.",
		"goal": "Escolha como instalar a rota para a filial.",
		"answer": "Rota estática",
		"explanation": "Uma rota estática é simples e previsível quando há um único caminho estável."
	},
	{
		"title": "CAMPUS COM REDUNDÂNCIA",
		"topology": "R1 ─── R2\n  ╲   ╱\n    R3",
		"context": "Há vários caminhos entre os prédios.",
		"goal": "Escolha a estratégia que reage a falhas automaticamente.",
		"answer": "OSPF dinâmico",
		"explanation": "OSPF troca informações entre roteadores e recalcula caminhos quando a topologia muda."
	},
	{
		"title": "LINK PRINCIPAL INDISPONÍVEL",
		"topology": "R1 ── enlace principal ── R2\nR1 ────── backup ─────── R2",
		"context": "O enlace principal caiu, mas o caminho de backup está disponível.",
		"goal": "Qual abordagem evita editar manualmente cada roteador após uma falha?",
		"answer": "Protocolo dinâmico",
		"explanation": "Protocolos dinâmicos convergem para uma rota alternativa após detectar a falha."
	}
]

const CHOICES := ["Rota estática", "OSPF dinâmico", "Protocolo dinâmico"]
const TOPOLOGY_FONT := preload("res://assets/fonts/press_start_2p/PressStart2P-Regular.ttf")

var _case_index := 0
var _case_order: Array = []
var _choice_order: Array = []
var _step_label: Label
var _case_label: Label
var _topology_label: Label
var _context_label: Label
var _goal_label: Label
var _feedback: Label
var _buttons: Array[Button] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_case_order = ChallengeSession.shuffled(&"routing_policy/cases", [0, 1, 2])
	_build_ui()
	_show_case()

func mentor_intro() -> String:
	return "Use o console do roteador para decidir quando uma rota estática basta e quando a rede exige roteamento dinâmico."

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("08131c")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var inset := MarginContainer.new()
	inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 18)
	add_child(inset)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	inset.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)
	var title := Label.new()
	title.text = "CONSOLE DE ROTAS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("40e4ff"))
	header.add_child(title)
	_step_label = _readable_label(16, Color("8fb6bf"))
	_step_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	header.add_child(_step_label)

	var scenario := PanelContainer.new()
	scenario.custom_minimum_size.y = 128
	scenario.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scenario.add_theme_stylebox_override("panel", _panel_style(Color("10232e"), Color("265260")))
	content.add_child(scenario)
	var scenario_content := VBoxContainer.new()
	scenario_content.alignment = BoxContainer.ALIGNMENT_CENTER
	scenario_content.add_theme_constant_override("separation", 5)
	scenario.add_child(scenario_content)
	_case_label = _readable_label(20, Color("74ddea"))
	scenario_content.add_child(_case_label)
	_topology_label = _readable_label(12, Color("d5f2ff"))
	_topology_label.add_theme_font_override("font", TOPOLOGY_FONT)
	scenario_content.add_child(_topology_label)
	_context_label = _readable_label(16, Color("a9c5d1"))
	scenario_content.add_child(_context_label)

	_goal_label = _readable_label(18, Color("e8fcff"))
	_goal_label.custom_minimum_size.y = 42
	content.add_child(_goal_label)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	content.add_child(buttons)
	for index in CHOICES.size():
		var button := Button.new()
		button.custom_minimum_size.y = 48
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_override("font", ThemeDB.fallback_font)
		button.add_theme_font_size_override("font_size", 17)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(func() -> void: _configure(index))
		buttons.add_child(button)
		_buttons.append(button)
	var feedback_panel := PanelContainer.new()
	feedback_panel.custom_minimum_size.y = 58
	feedback_panel.add_theme_stylebox_override("panel", _panel_style(Color("0b1b24"), Color("213c49")))
	content.add_child(feedback_panel)
	_feedback = _readable_label(16, Color("a9c5d1"))
	feedback_panel.add_child(_feedback)

func _readable_label(point_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.add_theme_font_override("font", ThemeDB.fallback_font)
	label.add_theme_font_size_override("font_size", point_size)
	label.add_theme_color_override("font_color", color)
	return label

func _panel_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 8)
	return style

func _show_case() -> void:
	var current: Dictionary = CASES[int(_case_order[_case_index])]
	_choice_order = ChallengeSession.shuffled(&"routing_policy/choices", CHOICES, _case_index)
	_step_label.text = "Cenário %d de %d" % [_case_index + 1, CASES.size()]
	_case_label.text = String(current["title"])
	_topology_label.text = String(current["topology"])
	_context_label.text = String(current["context"])
	_goal_label.text = String(current["goal"])
	_feedback.text = "Selecione a configuração mais adequada."
	_feedback.add_theme_color_override("font_color", Color("a9c5d1"))
	for index in _buttons.size():
		var button := _buttons[index]
		button.text = String(_choice_order[index])
		button.disabled = false

func _configure(index: int) -> void:
	var current: Dictionary = CASES[int(_case_order[_case_index])]
	if String(_choice_order[index]) != String(current["answer"]):
		_feedback.text = "Essa decisão não atende ao cenário. Reavalie a estabilidade e a redundância da topologia."
		_feedback.add_theme_color_override("font_color", Color("ff8a8a"))
		return
	_feedback.text = String(current["explanation"])
	_feedback.add_theme_color_override("font_color", Color("7ff0a4"))
	for button in _buttons:
		button.disabled = true
	await get_tree().create_timer(1.4).timeout
	_case_index += 1
	if _case_index < CASES.size():
		_show_case()
		return
	_case_label.text = "POLÍTICA APLICADA"
	_topology_label.hide()
	_context_label.hide()
	_goal_label.text = "Você distinguiu cenários de roteamento estático e dinâmico."
	_feedback.text = "Console concluído."
	mentor_message.emit("Você configurou a estratégia certa para cada topologia!", 3.0)
	completed.emit()
