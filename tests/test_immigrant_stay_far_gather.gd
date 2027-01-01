extends SceneTree
## Appendix U.5 step 3: one-day stay and migration judgement for
## immigrant candidates (stay meal, evening return without a
## house, move_wait invite, resident life, occupied house gets
## no new slot), and far gathering from visited areas (carry
## capacity, spot stock, 18:00 deferral, danger-area light).

const ImmigrantScript = preload(
	"res://scripts/simulation/immigrant_system.gd")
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


func _finish_action(main: Node, candidate_id: String) -> void:
	main._begin_immigrant_work(candidate_id)
	main.advance_immigrant_orders(100000)


func _make_ready_house(main: Node) -> String:
	var area: Node = main.get_node("AreaView")
	area.place_object(main._crafting.get_recipe("bed"),
		Vector2i(39, 28))
	area.place_object(main._crafting.get_recipe("vacant_house"),
		Vector2i(42, 27))
	main._clock.total_day_index = 0
	main._clock.minute_of_day = 540
	main.check_immigrant_events()
	main._clock.total_day_index = 1
	main._clock.minute_of_day = 360
	main.check_immigrant_events()
	return str(main.get_immigrant_state()["slots"][0]["house_id"])


func _run() -> void:
	# --- Pure logic ---
	var immigrants = ImmigrantScript.new()
	_check(immigrants.load_config(), "immigrants.json loads")
	var entry := immigrants.default_candidate_state()
	entry["state"] = "stay_wait"
	entry["request_done_day"] = 3
	_check(not immigrants.stay_due(entry, 3, 540),
		"stay is not on the request day")
	_check(not immigrants.stay_due(entry, 4, 539),
		"stay waits for 9:00")
	_check(immigrants.stay_due(entry, 4, 540),
		"stay arrives next morning 9:00")
	var check := immigrants.migration_check(true, [], 0, 1)
	_check(bool(check["ready"]) and bool(check["food_warning"]),
		"food shortage warns but never blocks migration")
	check = immigrants.migration_check(false, ["かまど"], 99, 1)
	_check(not bool(check["ready"])
		and check["missing"].size() == 2,
		"house and facility are the requirements")
	var areas = AreaScript.new()
	_check(areas.load_config(), "areas.json loads")
	_check(areas.gather_minutes("bright_forest", 5, false) == 50,
		"far gather is 10 minutes per item")
	_check(areas.gather_minutes("dark_forest", 5, false) == 100,
		"danger area without light is half speed")
	_check(areas.gather_minutes("dark_forest", 5, true) == 50,
		"a light restores danger-area speed")
	_check(areas.gather_minutes("cave", 5, false) == 100,
		"cave without light is entrance-only half speed")
	_check(not areas.can_finish_by(17 * 60, "gather", 1, 50),
		"round trip plus gathering defers past 18:00")
	_check(areas.can_finish_by(15 * 60, "gather", 1, 50),
		"afternoon far gather returns by 18:00")

	# --- Scene: Sedo stays, waits for the stove, then migrates ---
	_dir = "user://test_immigrant_stay_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	var house_id := _make_ready_house(main)
	_check(main.invite_immigrant("sedo"), "invite Sedo")
	main._clock.minute_of_day = 540
	main.order_immigrant_action("sedo", "visit")
	_finish_action(main, "sedo")
	main._inventory["mushroom"] = 3
	main._inventory["berries"] = 8
	main.order_immigrant_action("sedo", "deliver")
	_finish_action(main, "sedo")
	_check(main.immigrant_candidate_state("sedo") == "stay_wait",
		"request done: stay_wait")
	main._clock.total_day_index = 2
	main._clock.minute_of_day = 539
	main.check_immigrant_events()
	_check(main.immigrant_candidate_state("sedo") == "stay_wait",
		"no stay before 9:00")
	main._clock.minute_of_day = 540
	main.check_immigrant_events()
	_check(main.immigrant_candidate_state("sedo") == "stay"
		and main.is_immigrant_present("sedo"),
		"Sedo arrives for the one-day stay")
	main._clock.minute_of_day = 720
	main.check_immigrant_events()
	_check(int(main._inventory["berries"]) == 2,
		"stay meal eats one shared food")
	# House is ready but the stove is missing: overnight, then
	# the next-morning judgement sends him to move_wait.
	main._clock.minute_of_day = 1080
	main.check_immigrant_events()
	_check(main.immigrant_candidate_state("sedo") == "stay",
		"ready house means an overnight stay")
	main._clock.total_day_index = 3
	main._clock.minute_of_day = 540
	main.check_immigrant_events()
	_check(main.immigrant_candidate_state("sedo") == "move_wait"
		and not main.is_immigrant_present("sedo"),
		"missing stove: move_wait, stay not repeated")
	_check(not main.order_immigrant_invite("sedo"),
		"invite refused while conditions are missing")
	var area: Node = main.get_node("AreaView")
	_check(area.place_object(main._crafting.get_recipe("stove"),
		Vector2i(44, 34)), "stove placed")
	_check(main.order_immigrant_invite("sedo"),
		"invite accepted once conditions are ready")
	main._clock.total_day_index = 4
	main._clock.minute_of_day = 540
	main.check_immigrant_events()
	_check(main.immigrant_candidate_state("sedo") == "resident"
		and main.is_immigrant_present("sedo"),
		"Sedo migrates the next morning")
	_check(main.resident_count() == 2, "two residents now")
	_check(main.ready_vacant_house_ids().is_empty(),
		"occupied house is not vacant")
	main.check_immigrant_events()
	_check(main.get_immigrant_state()["slots"].size() == 1
		and str(main.get_immigrant_state()["slots"][0]["state"])
			== "active",
		"occupied house gets no new rumor slot")
	_check(main.save_to_slot("slot1"), "manual save succeeds")
	_check(main.load_from_slot("slot1"), "load succeeds")
	_check(main.immigrant_candidate_state("sedo") == "resident"
		and str(main.get_immigrant_state()["candidates"]["sedo"]
			["house_id"]) == house_id,
		"resident and house survive save/load")

	# --- Far gathering from the bright forest ---
	var graph: Dictionary = main._area_state()
	var forest_id := ""
	for node in graph["nodes"]:
		if str(node.get("kind", "")) == "bright_forest" \
				and int(node.get("distance", 0)) == 1:
			forest_id = str(node["id"])
	_check(not forest_id.is_empty(), "bright forest exists")
	_check(not main.order_far_gather(forest_id, "wood"),
		"known but unvisited area cannot be gathered")
	main._areas.advance_state(graph, forest_id, "visited")
	graph["selected_field"] = forest_id
	main._clock.total_day_index = 5
	main._clock.minute_of_day = 17 * 60
	_check(main.order_far_gather(forest_id, "wood"),
		"far gather queued")
	main._dispatch_area_order()
	_check(bool(main._area_orders()[0].get("deferred", false)),
		"evening far gather defers to tomorrow")
	main._clock.total_day_index = 6
	main._clock.minute_of_day = 540
	var wood_before := int(main._inventory.get("wood", 0))
	main._dispatch_area_order()
	main._begin_area_work()
	_check(int(main._area_orders()[0]["remaining"]) == 140,
		"distance 1 round trip 90 + gathering 50")
	main.advance_area_orders(100000)
	_check(int(main._inventory["wood"]) == wood_before + 5,
		"carry capacity of 5 brought home")
	var forest: Dictionary = main.area_node(forest_id)
	_check(int(main._areas.spot_for(forest, "wood")["remaining"])
		== 25, "spot stock decreased by the haul")
	_check(main.save_to_slot("slot1"), "save after far gather")
	_check(main.load_from_slot("slot1"), "load after far gather")
	forest = main.area_node(forest_id)
	_check(int(main._areas.spot_for(forest, "wood")["remaining"])
		== 25, "spot stock survives save/load")
	# Danger area: torch consumed, half speed without one.
	var dark_id := ""
	for node in main._area_state()["nodes"]:
		if str(node.get("kind", "")) == "dark_forest":
			dark_id = str(node["id"])
	main._areas.advance_state(main._area_state(), dark_id, "visited")
	main._clock.minute_of_day = 540
	main._inventory["torch"] = 1
	_check(main.order_far_gather(dark_id, "wood"),
		"danger far gather queued")
	main._dispatch_area_order()
	main._begin_area_work()
	_check(int(main._inventory["torch"]) == 0,
		"torch consumed as the danger-area light")
	var dark: Dictionary = main.area_node(dark_id)
	var dark_distance := int(dark.get("distance", 2))
	_check(int(main._area_orders()[0]["remaining"])
		== main._areas.travel_minutes(dark_distance) * 2 + 50,
		"with light, gathering is full speed")
	main.advance_area_orders(100000)
	main._clock.minute_of_day = 540
	_check(main.order_far_gather(dark_id, "wood"),
		"second danger trip queued")
	main._dispatch_area_order()
	main._begin_area_work()
	_check(int(main._area_orders()[0]["remaining"])
		== main._areas.travel_minutes(dark_distance) * 2 + 100,
		"without light, gathering is half speed")
	main.advance_area_orders(100000)
	# Regenerating spots refill on the day change.
	var rocky_id := ""
	for node in main._area_state()["nodes"]:
		if str(node.get("kind", "")) == "rocky_mountain":
			rocky_id = str(node["id"])
			break
	if not rocky_id.is_empty():
		var rocky: Dictionary = main._areas.node_by_id(
			main._area_state(), rocky_id)
		var spot: Dictionary = main._areas.spot_for(rocky, "stone")
		spot["remaining"] = 3
		main._areas.regenerate_spots(main._area_state())
		_check(int(spot["remaining"]) == int(spot["max"]),
			"regenerating spot refills")

	main.queue_free()
	await process_frame
	_cleanup()
	if failures.is_empty():
		print("Appendix U stay and far-gather tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
