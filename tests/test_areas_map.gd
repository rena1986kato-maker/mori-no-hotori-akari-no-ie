extends SceneTree
## Appendix U.5 step 1: area graph generation (13 areas, guaranteed
## kinds, deterministic seed), signpost survey / visit orders with
## the 18:00 deferral, the node-diagram map, mini-window field
## selection, and save/restore including old saves.

const AreaScript = preload("res://scripts/simulation/area_system.gd")
const SaveSystem = preload("res://scripts/save/save_system.gd")

var failures: Array[String] = []
var _dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))


func _run() -> void:
	# --- Pure logic: generation (data/areas.json, U.1) ---
	var areas = AreaScript.new()
	_check(areas.load_config(), "areas.json loads")
	var state: Dictionary = areas.generate(12345)
	_check(state["nodes"].size() == 13, "13 areas in total")
	var counts := {0: 0, 1: 0, 2: 0, 3: 0}
	var kinds_by_distance := {1: [], 2: [], 3: []}
	for node in state["nodes"]:
		counts[int(node["distance"])] += 1
		if int(node["distance"]) > 0:
			kinds_by_distance[int(node["distance"])].append(
				str(node["kind"]))
	_check(counts == {0: 1, 1: 3, 2: 5, 3: 4},
		"layers are 1/3/5/4: " + str(counts))
	_check(kinds_by_distance[1].has("bright_forest"),
		"bright forest guaranteed at distance 1")
	for kind_id in ["old_road", "ruined_field", "dark_forest"]:
		_check(kinds_by_distance[1].has(kind_id)
			or kinds_by_distance[2].has(kind_id),
			kind_id + " guaranteed within distance 2")
	_check(kinds_by_distance[3].has("cave"),
		"cave guaranteed at distance 3")
	_check(areas.generate(12345) == state,
		"same seed generates the same world")
	_check(areas.generate(999) != state,
		"a different seed changes the world")
	var base := areas.node_by_id(state, "base")
	_check(str(base["state"]) == "visited", "base starts visited")
	var bright_id := str(state["selected_field"])
	_check(str(areas.node_by_id(state, bright_id)["kind"])
		== "bright_forest"
		and str(areas.node_by_id(state, bright_id)["state"]) == "known",
		"bright forest starts known and selected")
	_check(areas.are_neighbors(state, "base", bright_id),
		"bright forest neighbours base")
	_check(areas.ids_in_state(state, "undiscovered").size() == 11,
		"everything else starts undiscovered")
	# BFS distance from base matches the assigned layer.
	var seen := {"base": 0}
	var queue := ["base"]
	while not queue.is_empty():
		var current: String = queue.pop_front()
		for neighbor_id in areas.neighbors(state, current):
			if not seen.has(str(neighbor_id)):
				seen[str(neighbor_id)] = int(seen[current]) + 1
				queue.append(str(neighbor_id))
	_check(seen.size() == 13, "graph is connected")
	for node in state["nodes"]:
		_check(int(seen[str(node["id"])]) == int(node["distance"]),
			"distance matches BFS for " + str(node["id"]))
	# States never move backward; frontier offers visit, not survey,
	# for the known bright forest.
	_check(not areas.advance_state(state, "base", "known"),
		"visited never goes back to known")
	var actions: Array = areas.frontier_actions(state)
	_check(actions.size() >= 1
		and str(actions[0].get("kind", "")) in ["survey", "visit"],
		"frontier actions exist")
	_check(areas.can_order(state, "visit", "base", bright_id),
		"known neighbour can be visited")
	_check(not areas.can_order(state, "survey", "base", bright_id),
		"known neighbour is not surveyed again")
	_check(areas.survey_minutes() == 30, "survey takes 30 minutes")
	_check(areas.travel_minutes(1) == 45
		and areas.travel_minutes(2) == 90
		and areas.travel_minutes(3) == 135,
		"one-way times follow appendix G.3")
	_check(areas.can_finish_by(17 * 60, "survey", 1)
		and not areas.can_finish_by(17 * 60 + 31, "survey", 1),
		"18:00 return cutoff defers late orders")
	_check(areas.normalize_state({})["nodes"].size() == 13,
		"old save reads as the initial graph")

	# --- Scene: visit the bright forest, survey beyond it ---
	_dir = "user://test_areas_map_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	main._clock.total_day_index = 0
	main._clock.minute_of_day = 540
	# Deterministic graph for the scene checks.
	main._area_graph = areas.generate(12345)
	main._refresh_map_panel()
	main._update_mini_title()
	var selected: String = main.get_selected_field()
	_check(selected == bright_id, "selected field is bright forest")
	_check(main._mini_title_label.text.contains("明るい林"),
		"mini window names the selected field")
	main.open_map_panel()
	_check(main.is_map_panel_visible()
		and main._map_panel_text.contains("明るい林")
		and main._map_panel_text.contains("？")
		and main._map_panel_text.contains("行ってみる"),
		"map shows nodes, unknowns and signpost actions")
	_check(not main.select_field_area(selected),
		"known area cannot be selected before visiting")
	_check(main.order_visit("base", selected),
		"visit order queued")
	_check(not main.order_visit("base", selected),
		"duplicate visit order refused")
	# Walk phase: teleport to the signpost arrival, then the
	# one-way travel timer runs (distance 1 = 45 minutes).
	main._begin_area_work()
	_check(not main.advance_area_orders(44),
		"still travelling at 44 minutes")
	_check(main.advance_area_orders(1), "arrives at 45 minutes")
	_check(str(main.area_node(selected)["state"]) == "visited",
		"visit marks the area visited")
	_check(main.get_selected_field() == selected,
		"visited area becomes the selected field")
	_check(main.select_field_area(selected),
		"visited area can be re-selected from the map")
	# Survey an undiscovered neighbour of the bright forest.
	var survey_to := ""
	for action in areas.frontier_actions(main.get_area_state()):
		if str(action.get("kind", "")) == "survey":
			survey_to = str(action.get("to", ""))
			_check(main.order_survey(str(action.get("from", "")),
				survey_to), "survey order queued")
			break
	_check(not survey_to.is_empty(), "an undiscovered neighbour exists")
	main._begin_area_work()
	_check(main.advance_area_orders(30), "survey finishes in 30")
	_check(str(main.area_node(survey_to)["state"]) == "known",
		"survey makes the neighbour known")
	# Evening deferral: a late visit stays queued with the reason.
	var visit_to := survey_to
	main._clock.minute_of_day = 17 * 60 + 30
	var from_id := ""
	for action in areas.frontier_actions(main.get_area_state()):
		if str(action.get("to", "")) == visit_to:
			from_id = str(action.get("from", ""))
	_check(main.order_visit(from_id, visit_to),
		"evening visit order queued")
	_check(str(main.get_area_state()["orders"][0].get("phase", ""))
		== "waiting", "evening visit deferred, not started")
	_check(main._status_label.text.contains("明日に持ち越す"),
		"deferral reason shown")
	# Save / restore keeps graph, selection and the queued order.
	var snapshot: Dictionary = main.snapshot_world()
	_check(snapshot["areas"]["graph"]["nodes"].size() == 13
		and snapshot["areas"]["selected_field"] == selected
		and snapshot["areas"]["visited"].has(selected),
		"snapshot carries the graph")
	main.apply_world(snapshot)
	_check(str(main.area_node(selected)["state"]) == "visited"
		and str(main.area_node(survey_to)["state"]) == "known"
		and main.get_selected_field() == selected
		and main.get_area_state()["orders"].size() == 1,
		"load restores states, selection and queue")
	# Old save without a graph: initial world, no crash.
	var old_world: Dictionary = snapshot.duplicate(true)
	old_world["areas"].erase("graph")
	main.apply_world(old_world)
	_check(main.get_area_state()["nodes"].size() == 13
		and str(main.area_node("base")["state"]) == "visited",
		"old save reads as the initial graph")
	main.close_map_panel()
	_check(not main.is_map_panel_visible(), "map closes")
	main.queue_free()
	await process_frame
	_cleanup()
	if failures.is_empty():
		print("Areas and map (appendix U.5 step 1) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
