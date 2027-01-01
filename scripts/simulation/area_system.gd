extends RefCounted
## Area graph logic (spec appendix G / U.1-U.2): 13 areas in
## distance layers 1/3/5/4, generated deterministically from a
## saved seed, with guaranteed kinds so every immigrant meeting
## place exists, plus far gathering from visited areas (U.5
## step 3). States only move forward:
## undiscovered -> known -> visited. Numbers and wording live in
## data/areas.json; the main controller owns movement, UI and timing.

const CONFIG_PATH := "res://data/areas.json"
const STATE_RANK := {"undiscovered": 0, "known": 1, "visited": 2}

var config: Dictionary = {}
var rules: Dictionary = {}
var graph_config: Dictionary = {}
var kinds: Dictionary = {}
var messages: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("エリアデータを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("エリアデータの形式が正しくない")
		return false
	config = data
	rules = data.get("rules", {})
	graph_config = data.get("graph", {})
	kinds = data.get("kinds", {})
	messages = data.get("messages", {})
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func kind_name(kind_id: String) -> String:
	return str(kinds.get(kind_id, {}).get("name", kind_id))


func kind_materials_text(kind_id: String) -> String:
	var parts: PackedStringArray = []
	for material in kinds.get(kind_id, {}).get("materials", []):
		parts.append(str(material))
	return "、".join(parts)


func survey_minutes() -> int:
	return int(rules.get("survey_signpost_minutes", 30))


## One-way minutes; snow is 1.25x and the unlocked shortcut
## saves 30 minutes at distance 2+ (appendix G.3 / V.2).
func travel_minutes(distance: int, snow: bool = false,
		shortcut: bool = false) -> int:
	var table: Dictionary = rules.get("one_way_minutes_by_distance", {})
	var minutes := int(table.get(str(maxi(distance, 1)), 45))
	var shortcut_rules: Dictionary = rules.get("shortcut", {})
	if shortcut and distance >= int(
			shortcut_rules.get("applies_from_distance", 2)):
		minutes -= int(shortcut_rules.get("saving_minutes", 30))
	if snow:
		minutes = int(ceil(float(minutes) * float(
			rules.get("snow_travel_multiplier", 1.25))))
	return minutes


func return_by_minute() -> int:
	return int(rules.get("return_by_minute", 1080))


## Minutes an order occupies before the resident is back: surveying
## is the 30 minutes at the signpost; a visit or far gather must
## allow the round trip (plus the gathering itself) so the 18:00
## return cutoff (G.3) can defer it.
func order_minutes(kind: String, target_distance: int,
		gather_minutes: int = 0, snow: bool = false,
		shortcut: bool = false) -> int:
	if kind == "survey":
		return survey_minutes()
	return travel_minutes(target_distance, snow, shortcut) * 2 \
		+ gather_minutes


func can_finish_by(minute_of_day: int, kind: String,
		target_distance: int, gather_minutes: int = 0,
		snow: bool = false, shortcut: bool = false) -> bool:
	return minute_of_day + order_minutes(kind, target_distance,
		gather_minutes, snow, shortcut) <= return_by_minute()


func carry_capacity() -> int:
	return int(rules.get("carry_capacity", 5))


func item_name(item_id: String) -> String:
	return str(config.get("item_names", {}).get(item_id, item_id))


func is_danger_kind(kind_id: String) -> bool:
	return bool(kinds.get(kind_id, {}).get("danger", false))


## Far-gather time for `count` items (U.2): 10 minutes each from
## data/areas.json; danger areas (dark forest, cave, marsh) take
## twice as long without a light, with no injury or loss. The
## cave is entrance-only without a light, at the same half speed.
func gather_minutes(kind_id: String, count: int,
		has_light: bool) -> int:
	var far: Dictionary = rules.get("far_gather", {})
	var minutes := int(far.get("minutes_per_item", 10)) \
		* maxi(count, 0)
	if is_danger_kind(kind_id) and not has_light:
		var speed := float(far.get(
			"danger_without_light_speed_multiplier", 0.5))
		if speed > 0.0 and speed < 1.0:
			minutes = int(ceil(float(minutes) / speed))
	return minutes


## The gathering spot for one item in a node, or {} when the
## area has none. Spots are fixed at generation (U.1) and their
## remaining amount is saved with the graph.
func spot_for(node: Dictionary, item_id: String) -> Dictionary:
	for spot in node.get("spots", []):
		if spot is Dictionary \
				and str(spot.get("item", "")) == item_id:
			return spot
	return {}


func signpost_tile() -> Vector2i:
	var tile: Array = graph_config.get("signpost_tile", [39, 75])
	if tile.size() != 2:
		return Vector2i(39, 75)
	return Vector2i(int(tile[0]), int(tile[1]))


## Deterministic generation (U.1): same seed, same world. Kinds are
## drawn from the per-distance pools with the guarantees placed
## first; edges only join neighbouring or equal layers, so the BFS
## distance from base always matches the assigned layer.
func generate(seed_value: int) -> Dictionary:
	if config.is_empty():
		load_config()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var counts: Dictionary = graph_config.get("counts_by_distance",
		{"0": 1, "1": 3, "2": 5, "3": 4})
	var pools: Dictionary = graph_config.get("pools", {})
	var layers: Dictionary = {0: ["base"], 1: [], 2: [], 3: []}
	# Guarantees first: bright forest at distance 1, old road /
	# ruined field / dark forest within distance 2, cave at 3.
	(layers[1] as Array).append("bright_forest")
	for kind_id in ["old_road", "ruined_field", "dark_forest"]:
		(layers[2] as Array).append(kind_id)
	(layers[3] as Array).append("cave")
	for distance in [1, 2, 3]:
		var pool: Array = (pools.get(str(distance), []) as Array).duplicate()
		_shuffle(pool, rng)
		var wanted := int(counts.get(str(distance), 0))
		var index := 0
		while (layers[distance] as Array).size() < wanted \
				and not pool.is_empty():
			(layers[distance] as Array).append(
				str(pool[index % pool.size()]))
			index += 1
	# Nodes with stable ids (kind, kind_2, ...) and map coordinates
	# fixed at generation time (U.1). The bright forest sits south
	# of base, past the beast trail.
	var nodes: Array = []
	var used_ids: Dictionary = {}
	var layer_ids: Dictionary = {0: [], 1: [], 2: [], 3: []}
	for distance in [0, 1, 2, 3]:
		var layer_kinds: Array = layers[distance]
		for slot in range(layer_kinds.size()):
			var kind_id := str(layer_kinds[slot])
			var node_id := kind_id
			var suffix := 2
			while used_ids.has(node_id):
				node_id = "%s_%d" % [kind_id, suffix]
				suffix += 1
			used_ids[node_id] = true
			(layer_ids[distance] as Array).append(node_id)
			var angle := _slot_angle(distance, slot,
				layer_kinds.size(), rng)
			var radius: float = [0.0, 0.19, 0.33, 0.45][distance]
			var x: float = 0.5 + cos(angle) * radius
			var y: float = 0.5 + sin(angle) * radius
			var initial: Dictionary = graph_config.get(
				"initial_states", {})
			var state_id := str(initial.get(kind_id, "undiscovered")) \
				if slot == 0 or kind_id == "base" else "undiscovered"
			if kind_id == "bright_forest" and slot != 0:
				state_id = "undiscovered"
			nodes.append({
				"id": node_id,
				"kind": kind_id,
				"distance": distance,
				"state": state_id,
				"x": clampf(x, 0.06, 0.94),
				"y": clampf(y, 0.06, 0.94),
				"spots": _spots_for(kind_id),
			})
	# Edges: every area links back toward base (1-2 parents), plus a
	# few same-layer links so gathering areas have a second exit.
	var edges: Array = []
	var edge_keys: Dictionary = {}
	for distance in [1, 2, 3]:
		var parents: Array = layer_ids[distance - 1]
		for node_id in layer_ids[distance]:
			var parent_count := 1
			if parents.size() > 1 and rng.randf() < 0.45:
				parent_count = 2
			var shuffled: Array = parents.duplicate()
			_shuffle(shuffled, rng)
			for i in range(mini(parent_count, shuffled.size())):
				_add_edge(edges, edge_keys, str(shuffled[i]),
					str(node_id))
	for distance in [1, 2, 3]:
		var ids: Array = layer_ids[distance]
		for i in range(ids.size()):
			if ids.size() > 2 and rng.randf() < 0.4:
				_add_edge(edges, edge_keys, str(ids[i]),
					str(ids[(i + 1) % ids.size()]))
	var selected := ""
	for node in nodes:
		if str(node.get("kind", "")) == "bright_forest" \
				and int(node.get("distance", 0)) == 1:
			selected = str(node.get("id", ""))
			break
	return {
		"seed": seed_value,
		"nodes": nodes,
		"edges": edges,
		"selected_field": selected,
		"orders": [],
	}


func _slot_angle(distance: int, slot: int, layer_size: int,
		rng: RandomNumberGenerator) -> float:
	if distance == 0:
		return 0.0
	if distance == 1 and slot == 0:
		return PI / 2.0  # south, past the beast trail
	var base_angle := TAU * float(slot) / float(maxi(layer_size, 1)) \
		+ float(distance) * 0.7
	return base_angle + rng.randf_range(-0.18, 0.18)


func _spots_for(kind_id: String) -> Array:
	var spots: Array = []
	for spot in kinds.get(kind_id, {}).get("spots", []):
		if spot is Dictionary:
			spots.append({
				"item": str(spot.get("item", "")),
				"remaining": int(spot.get("amount", 0)),
				"max": int(spot.get("amount", 0)),
				"regenerates": bool(spot.get("regenerates", false)),
			})
	return spots


func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for i in range(values.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = values[i]
		values[i] = values[j]
		values[j] = tmp


func _add_edge(edges: Array, keys: Dictionary, a: String,
		b: String) -> void:
	if a == b or a.is_empty() or b.is_empty():
		return
	var key := a + "|" + b if a < b else b + "|" + a
	if keys.has(key):
		return
	keys[key] = true
	edges.append([a, b])


## Old saves without a graph read as the initial world (U.4): base
## visited, bright forest known, everything else undiscovered.
func normalize_state(saved) -> Dictionary:
	if config.is_empty():
		load_config()
	if saved is Dictionary:
		var nodes: Array = saved.get("nodes", [])
		if nodes.size() == int(graph_config.get("total", 13)) \
				and saved.get("edges", []) is Array:
			var state: Dictionary = saved.duplicate(true)
			if not state.has("orders"):
				state["orders"] = []
			# Spots saved before far gathering have no "max";
			# refill it from the kind definition (U.4).
			for node in state.get("nodes", []):
				if not node is Dictionary:
					continue
				var defined := _spots_for(str(node.get("kind", "")))
				for spot in node.get("spots", []):
					if not spot is Dictionary:
						continue
					if int(spot.get("max", 0)) <= 0:
						var fallback := int(spot.get("remaining", 0))
						for entry in defined:
							if str(entry.get("item", "")) \
									== str(spot.get("item", "")):
								fallback = maxi(fallback,
									int(entry.get("max", 0)))
						spot["max"] = fallback
					spot["remaining"] = clampi(
						int(spot.get("remaining", 0)), 0,
						maxi(int(spot.get("max", 0)),
							int(spot.get("remaining", 0))))
			if str(state.get("selected_field", "")).is_empty() \
					or node_by_id(state,
						str(state.get("selected_field", ""))).is_empty():
				state["selected_field"] = _default_selected(state)
			return state
	return generate(int(graph_config.get("default_seed", 1)))


func _default_selected(state: Dictionary) -> String:
	for node in state.get("nodes", []):
		if str(node.get("kind", "")) == "bright_forest":
			return str(node.get("id", ""))
	return ""


func node_by_id(state: Dictionary, node_id: String) -> Dictionary:
	for node in state.get("nodes", []):
		if node is Dictionary and str(node.get("id", "")) == node_id:
			return node
	return {}


func neighbors(state: Dictionary, node_id: String) -> Array:
	var result: Array = []
	for edge in state.get("edges", []):
		if edge is Array and edge.size() == 2:
			if str(edge[0]) == node_id:
				result.append(str(edge[1]))
			elif str(edge[1]) == node_id:
				result.append(str(edge[0]))
	return result


func are_neighbors(state: Dictionary, a: String, b: String) -> bool:
	return neighbors(state, a).has(b)


## Frontier orders available from visited areas (U.2): survey an
## undiscovered neighbour, or go and see a known one.
func frontier_actions(state: Dictionary) -> Array:
	var actions: Array = []
	var seen: Dictionary = {}
	for node in state.get("nodes", []):
		if str(node.get("state", "")) != "visited":
			continue
		var from_id := str(node.get("id", ""))
		for neighbor_id in neighbors(state, from_id):
			var target := node_by_id(state, str(neighbor_id))
			var target_state := str(target.get("state", ""))
			if target_state == "visited":
				continue
			var kind := "survey" if target_state == "undiscovered" \
				else "visit"
			var key := kind + "|" + str(neighbor_id)
			if seen.has(key):
				continue
			seen[key] = true
			actions.append({"kind": kind, "from": from_id,
				"to": str(neighbor_id)})
	return actions


func can_order(state: Dictionary, kind: String, from_id: String,
		to_id: String) -> bool:
	var from_node := node_by_id(state, from_id)
	var to_node := node_by_id(state, to_id)
	if from_node.is_empty() or to_node.is_empty():
		return false
	if str(from_node.get("state", "")) != "visited":
		return false
	if not are_neighbors(state, from_id, to_id):
		return false
	var target_state := str(to_node.get("state", ""))
	if kind == "survey":
		return target_state == "undiscovered"
	if kind == "visit":
		return target_state == "known"
	return false


## Far gathering needs a visited area with stock left (U.2);
## base uses its own resource markers instead.
func can_far_gather(state: Dictionary, node_id: String,
		item_id: String) -> bool:
	var node := node_by_id(state, node_id)
	if node.is_empty() or node_id == "base":
		return false
	if str(node.get("state", "")) != "visited":
		return false
	return int(spot_for(node, item_id).get("remaining", 0)) > 0


## Regenerating spots (rocky places etc.) refill on the day
## change (U.1); everything else keeps its remaining amount.
func regenerate_spots(state: Dictionary) -> void:
	for node in state.get("nodes", []):
		if not node is Dictionary:
			continue
		for spot in node.get("spots", []):
			if spot is Dictionary \
					and bool(spot.get("regenerates", false)):
				spot["remaining"] = int(spot.get("max",
					spot.get("remaining", 0)))


## Advance a node's state; never moves backward (U.1).
func advance_state(state: Dictionary, node_id: String,
		new_state: String) -> bool:
	var node := node_by_id(state, node_id)
	if node.is_empty():
		return false
	if int(STATE_RANK.get(new_state, -1)) \
			<= int(STATE_RANK.get(str(node.get("state", "")), -1)):
		return false
	node["state"] = new_state
	return true


func display_name(state: Dictionary, node_id: String) -> String:
	var node := node_by_id(state, node_id)
	if node.is_empty():
		return message("unknown_name", "？")
	if str(node.get("state", "")) == "undiscovered":
		return message("unknown_name", "？")
	return kind_name(str(node.get("kind", "")))


func ids_in_state(state: Dictionary, state_id: String) -> Array:
	var result: Array = []
	for node in state.get("nodes", []):
		if str(node.get("state", "")) == state_id:
			result.append(str(node.get("id", "")))
	return result
