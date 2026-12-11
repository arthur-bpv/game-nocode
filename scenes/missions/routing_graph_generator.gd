class_name RoutingGraphGenerator
extends RefCounted

## Gera rotas visualmente distintas e as valida antes de disponibilizá-las.
## Nenhuma coluna visual representa, por si só, uma rota correta.
const HOP_LIMIT := 128
const DIFFICULTIES := ["Fácil", "Médio", "Difícil"]

var _rng := RandomNumberGenerator.new()
var _used_hops: Dictionary = {}
var _map_hops: Dictionary = {}

func _init() -> void:
	_rng.randomize()

func generate(difficulty_index: int) -> Dictionary:
	_map_hops.clear()
	var difficulty := clampi(difficulty_index, 0, DIFFICULTIES.size() - 1)
	var nodes: Array[Dictionary] = [
		{"id": "client", "label": "CLIENTE", "kind": "client", "position": Vector2(0.50, 0.91)},
		{"id": "server", "label": "SERVIDOR", "kind": "server", "position": Vector2(0.50, 0.07)}
	]
	var edges: Array[Dictionary] = []
	var next_label := 1
	var left_route := [Vector2(0.25, 0.76), Vector2(0.40, 0.47), Vector2(0.25, 0.19)]
	var right_route := [Vector2(0.75, 0.76), Vector2(0.60, 0.47), Vector2(0.75, 0.19)]
	# A rota com três roteadores alterna a cada mapa: não há mais uma "rota
	# central" ou um lado que indique antecipadamente a solução.
	var long_route_on_left := _rng.randi_range(0, 1) == 0
	# O operador condicional perde a tipagem de Array[Vector2] no Godot 4.7.
	# Copiamos explicitamente para manter o tipo esperado por _add_route_nodes.
	var long_route: Array[Vector2] = []
	var short_route: Array[Vector2] = []
	if long_route_on_left:
		long_route.assign(left_route)
		short_route.assign(right_route)
	else:
		long_route.assign(right_route)
		short_route.assign(left_route)
	var main_count := 2 + (1 if difficulty > 0 else 0)
	var alternate_count := 2 + (1 if difficulty == 2 and _rng.randi_range(0, 1) == 0 else 0)
	var main_ids := _add_route_nodes(nodes, "a", next_label, long_route.slice(0, main_count))
	next_label += main_ids.size()
	var alternate_ids := _add_route_nodes(nodes, "b", next_label, short_route.slice(0, alternate_count))
	next_label += alternate_ids.size()
	_append_route(edges, _path(main_ids), false)
	_append_route(edges, _path(alternate_ids), false)

	# As rotas de erro ficam nas bordas e podem ter um, ou dois, desvios. Elas
	# usam custos variados, mas são sempre pelo menos 14 saltos acima do limite.
	var invalid_count := 1 if difficulty < 2 else 2
	for index in invalid_count:
		var side := 0.07 if index == 0 else 0.93
		var invalid_positions: Array[Vector2] = [Vector2(side, 0.70), Vector2(side, 0.27)]
		var invalid_ids := _add_route_nodes(nodes, "x%d" % index, next_label, invalid_positions)
		next_label += invalid_ids.size()
		_append_route(edges, _path(invalid_ids), true)

	var graph := {"difficulty": DIFFICULTIES[difficulty], "nodes": nodes, "edges": edges}
	assert(_valid_route_count(graph) >= 2)
	assert(_invalid_route_count(graph) == invalid_count)
	return graph

func _add_route_nodes(nodes: Array[Dictionary], prefix: String, first_label: int, positions: Array[Vector2]) -> Array[String]:
	var ids: Array[String] = []
	for index in positions.size():
		var id := "%s_%d" % [prefix, index]
		ids.append(id)
		var jitter := Vector2(_rng.randf_range(-0.007, 0.007), _rng.randf_range(-0.006, 0.006))
		nodes.append({"id": id, "label": "R%d" % (first_label + index), "kind": "router", "position": positions[index] + jitter})
	return ids

func _path(router_ids: Array[String]) -> Array[String]:
	var result: Array[String] = ["client"]
	result.append_array(router_ids)
	result.append("server")
	return result

func _append_route(edges: Array[Dictionary], path: Array[String], invalid: bool) -> void:
	var hops := _route_hops(path.size() - 1, invalid)
	for index in hops.size():
		edges.append(_edge(path[index], path[index + 1], hops[index]))

func _route_hops(edge_count: int, invalid: bool) -> Array[int]:
	# Sorteia a rota inteira e só confirma os valores quando o custo total é
	# válido. Assim uma rota correta pode conter enlaces caros, e uma rota
	# incorreta não é previsível por um único número.
	for attempt in 80:
		var candidate: Array[int] = []
		var total := 0
		for _index in edge_count:
			var value := _rng.randi_range(8, 38) if not invalid else _rng.randi_range(25, 60)
			candidate.append(value)
			total += value
		if (not invalid and total > HOP_LIMIT - 10) or (invalid and total < HOP_LIMIT + 14):
			continue
		if _has_repeated_or_used(candidate):
			continue
		_commit_hops(candidate)
		return candidate
	# A faixa de valores usada na sessão foi esgotada. A unicidade do mapa
	# atual continua garantida; reinicia-se apenas a memória entre mapas.
	_used_hops.clear()
	return _route_hops(edge_count, invalid)

func _has_repeated_or_used(values: Array[int]) -> bool:
	var local := {}
	for value in values:
		if local.has(value) or _map_hops.has(value) or _used_hops.has(value): return true
		local[value] = true
	return false

func _commit_hops(values: Array[int]) -> void:
	for value in values:
		_map_hops[value] = true
		_used_hops[value] = true

func _edge(from: String, to: String, hops: int) -> Dictionary:
	return {"from": from, "to": to, "hops": hops, "id": "%s>%s" % [from, to]}

func _valid_route_count(graph: Dictionary) -> int:
	var count := 0
	for edge in graph["edges"]:
		if String(edge["from"]) == "client":
			var total := _cost_to_server(graph, String(edge["to"]), int(edge["hops"]))
			if total <= HOP_LIMIT: count += 1
	return count

func _invalid_route_count(graph: Dictionary) -> int:
	var count := 0
	for edge in graph["edges"]:
		if String(edge["from"]) == "client" and String(edge["to"]).begins_with("x"):
			count += 1
	return count

func _cost_to_server(graph: Dictionary, start: String, initial_cost: int) -> int:
	var current := start
	var total := initial_cost
	while current != "server":
		var found := false
		for edge in graph["edges"]:
			if String(edge["from"]) == current:
				total += int(edge["hops"])
				current = String(edge["to"])
				found = true
				break
		if not found: return HOP_LIMIT + 1
	return total
