extends SceneTree
## Appendix V.5 step 3: exploration. Danger levels and required
## preparation per area kind, missing preparation shown but never
## blocking, departure consuming one meal and a torch (lantern /
## ward lamp reusable, rope and herbs brought back), deep versus
## entrance-only discoveries, danger 3 needing a companion or full
## equipment, the 18:00 return, storm and raid-omen deferral, the
## report, record and new gathering spot, and save / restore
## including old saves without an exploration section.

const ExplorationScript = preload(
	"res://scripts/simulation/exploration_system.gd")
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
	# --- Pure logic: preparation and discoveries ---
	var exploration = ExplorationScript.new()
	_check(exploration.load_config(), "exploration.json loads")
	_check(exploration.danger_for("cave") == 3, "cave is danger 3")
	_check(exploration.danger_for("dark_forest") == 2,
		"dark forest is danger 2")
	_check(exploration.is_explorable("ruined_village")
		and not exploration.is_explorable("bright_forest"),
		"only danger / ruin kinds are explorable")
	var bare := exploration.preparation("dark_forest", {}, 0)
	_check((bare["missing"] as Array).size() == 4,
		"bare hands miss food, light, rope and herbs")
	_check(not exploration.can_go_deep("dark_forest", bare, 1),
		"no light means entrance only in the dark forest")
	var ready := exploration.preparation("cave", {
		"berries": 2, "torch": 1, "rope": 1, "herb": 1}, 0)
	_check(bool(ready["has_food"]) and bool(ready["consume_torch"]),
		"food found and torch will be consumed")
	_check(not exploration.can_go_deep("cave", ready, 1),
		"danger 3 alone without ward equipment stays at entrance")
	_check(exploration.can_go_deep("cave", ready, 2),
		"a companion opens danger 3")
	var equipped := exploration.preparation("cave", {
		"berries": 1, "rope": 1, "medicinal_herb": 1}, 1)
	_check(bool(equipped["reusable_light"])
		and not bool(equipped["consume_torch"]),
		"ward lamp is a reusable light")
	_check(exploration.can_go_deep("cave", equipped, 1),
		"ward lamp, rope and herbs open danger 3 alone")
	var deep_result := exploration.discoveries("cave", ready, 2,
		42, 0, "node_cave")
	_check(bool(deep_result["deep"])
		and int(deep_result["count"]) == 5,
		"deep danger 3 brings back a full carry of 5")
	_check(deep_result == exploration.discoveries("cave", ready, 2,
		42, 0, "node_cave"), "discoveries never re-roll")
	var entrance := exploration.discoveries("cave", bare, 1,
		42, 0, "node_cave")
	_check(not bool(entrance["deep"])
		and int(entrance["count"]) == 1,
		"entrance only, and no food trims the haul")
	for item_id in entrance["items"]:
		_check(str(item_id) in ["stone", "iron_ore"],
			"entrance finds come from the entrance table")

	# --- Scene: order, trip, report, record ---
	_dir = "user://test_exploration_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	main._clock.minute_of_day = 360
	# Make a dark forest node visited and selected.
	var graph: Dictionary = main._area_state()
	var dark_id := ""
	for node in graph.get("nodes", []):
		if str(node.get("kind", "")) == "dark_forest":
			node["state"] = "visited"
			dark_id = str(node.get("id", ""))
	_check(not dark_id.is_empty(), "world has a dark forest")
	graph["selected_field"] = dark_id
	main.open_map_panel()
	_check(main._map_panel_text.contains("探索する"),
		"map offers exploration for the selected danger area")
	_check(main._map_panel_text.contains("足りない備え"),
		"map shows missing preparation before ordering")
	# Prepare fully; rope and herbs must come back.
	main._inventory["berries"] = 3
	main._inventory["torch"] = 2
	main._inventory["rope"] = 1
	main._inventory["herb"] = 1
	var before: int = main._notifications.count()
	_check(main.order_exploration(dark_id), "exploration queued")
	_check(not main.order_exploration(dark_id),
		"same exploration is not queued twice")
	_check(main._status_label.text.contains("探索指示を予約"),
		"order confirms with danger level")
	# Walk to the signpost may take frames; force the work phase
	# the way arrival would, then run the timer out.
	var orders: Array = main._area_orders()
	_check(orders.size() == 1
		and str(orders[0].get("kind", "")) == "explore",
		"explore order rides the area queue")
	if str(orders[0].get("phase", "")) == "waiting":
		main._dispatch_area_order()
	main._begin_area_work()
	_check(int(main._inventory["berries"]) == 2,
		"one meal is consumed on departure")
	_check(int(main._inventory["torch"]) == 1,
		"one torch is consumed on departure")
	_check(int(main._inventory["rope"]) == 1
		and int(main._inventory["herb"]) == 1,
		"rope and herbs are carried, not consumed")
	var remaining := int(orders[0].get("remaining", 0))
	_check(remaining > 0
		and 360 + remaining <= 1080,
		"trip returns by 18:00")
	main.advance_area_orders(remaining)
	_check(main._area_orders().is_empty(), "trip completes")
	_check(main._notifications.count() > before,
		"return report notifies")
	_check(main._status_label.text.contains("探索から帰った"),
		"report names the return")
	var state: Dictionary = main.get_exploration_state()
	_check(int(state["count"]) == 1
		and (state["log"] as Array).size() == 1,
		"trip is logged")
	_check(bool((state["log"] as Array)[0].get("deep", false)),
		"prepared danger 2 trip went deep")
	_check((state["explored_nodes"] as Array).has(dark_id),
		"first deep exploration is remembered")
	var gallery: Array = main.get_records().get("gallery", [])
	var has_record := false
	for entry in gallery:
		if str(entry.get("id", "")) == "exploration_" + dark_id:
			has_record = true
	_check(has_record, "first deep trip adds a gallery record")
	var dark_node: Dictionary = main.area_node(dark_id)
	_check(not main._areas.spot_for(dark_node,
		"medicinal_herb").is_empty(),
		"first deep trip finds a new gathering spot")

	# --- Deferral: evening, storm, raid omen ---
	main._clock.minute_of_day = 1000
	_check(main.order_exploration(dark_id),
		"evening exploration still queues")
	orders = main._area_orders()
	_check(bool(orders[0].get("deferred", false)),
		"trip that cannot return by 18:00 defers")
	_check(main.cancel_area_order(0), "queued exploration cancels")
	_check(main._status_label.text.contains("探索の指示を取り消"),
		"cancel message names exploration")
	main._clock.minute_of_day = 360
	var weather: Dictionary = main._weather_state()
	weather["type"] = "storm"
	weather["day"] = main._clock.total_day_index
	_check(main.order_exploration(dark_id),
		"storm exploration queues for tomorrow")
	orders = main._area_orders()
	_check(bool(orders[0].get("deferred", false))
		and str(orders[0].get("deferred_reason", "")) == "storm",
		"storm defers departure")
	main.cancel_area_order(0)
	weather["type"] = "clear"
	var raid_state: Dictionary = main._raid_state()
	raid_state["next_day"] = main._clock.total_day_index + 1
	_check(main.order_exploration(dark_id),
		"omen-day exploration queues")
	orders = main._area_orders()
	_check(bool(orders[0].get("deferred", false))
		and str(orders[0].get("deferred_reason", "")) == "omen",
		"raid omen defers departure")
	main.cancel_area_order(0)
	raid_state["next_day"] = -1

	# --- Save / restore and old saves ---
	_check(main.save_to_slot("slot1"), "manual save succeeds")
	_check(main.load_from_slot("slot1"), "load succeeds")
	_check(int(main.get_exploration_state()["count"]) == 1,
		"exploration log survives save and load")
	var world: Dictionary = main.snapshot_world()
	_check(world.has("exploration"),
		"snapshot carries the exploration section")
	world.erase("exploration")
	main.apply_world(world)
	_check(int(main.get_exploration_state()["count"]) == 0
		and (main.get_exploration_state()["log"] as Array).is_empty(),
		"old save without exploration reads as no trips yet")

	if failures.is_empty():
		print("Exploration (appendix V.5 step 3) tests passed")
		_cleanup()
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		_cleanup()
		quit(1)
