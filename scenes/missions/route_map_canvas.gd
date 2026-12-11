class_name RouteMapCanvas
extends Control

var graph: Dictionary = {}
var selected_edges: Dictionary = {}

func configure(new_graph: Dictionary, new_selected_edges: Dictionary) -> void:
	graph = new_graph
	selected_edges = new_selected_edges
	queue_redraw()

func _draw() -> void:
	if graph.is_empty(): return
	var positions := {}
	for node in graph["nodes"]: positions[String(node["id"])] = Vector2(node["position"]) * size
	var font := get_theme_default_font()
	for edge in graph["edges"]:
		var start: Vector2 = positions[String(edge["from"])]
		var finish: Vector2 = positions[String(edge["to"])]
		var selected := selected_edges.has(String(edge["id"]))
		if selected: draw_line(start, finish, Color("63e6ff"), 3.0, true)
		else: _draw_dotted_line(start, finish, Color.WHITE)
		var middle := start.lerp(finish, 0.5)
		var normal := Vector2(-(finish - start).y, (finish - start).x).normalized()
		# Rótulos ficam fora do corredor do enlace, alternando de lado para que
		# arestas paralelas não usem a mesma região visual.
		var side := 1.0 if String(edge["id"]).hash() % 2 == 0 else -1.0
		var label_position := middle + normal * 19.0 * side
		draw_circle(label_position, 11.0, Color("101137"))
		draw_string(font, label_position + Vector2(-5, 4), str(edge["hops"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	var client_position: Vector2 = positions["client"]
	draw_rect(Rect2(client_position - Vector2(28, 15), Vector2(56, 30)), Color("16b8eb"), true)
	draw_rect(Rect2(client_position - Vector2(28, 15), Vector2(56, 30)), Color("b7c4cc"), false, 2.0)
	draw_line(client_position + Vector2(0, 15), client_position + Vector2(0, 24), Color("b7c4cc"), 3.0)
	draw_string(font, client_position + Vector2(-25, 39), "CLIENTE", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)

func _draw_dotted_line(start: Vector2, finish: Vector2, color: Color) -> void:
	var distance := start.distance_to(finish)
	var direction := start.direction_to(finish)
	for offset in range(12, int(distance) - 10, 12): draw_circle(start + direction * offset, 2.0, color)
