extends SceneTree
## Appendix U.5 step 2: candidate slots on move-in-ready vacant
## houses, next-morning rumors presenting at most two candidates
## (not-chosen deprioritized, never lost), invite / meeting /
## request hand-over and field work, decline and re-hear, and
## save/restore including old saves.

const ImmigrantScript = preload(
	"res://scripts/simulation/immigrant_system.gd")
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


func _run() -> void:
	# --- Pure logic (data/immigrants.json is canonical, U.3) ---
	var immigrants = ImmigrantScript.new()
	_check(immigrants.load_config(), "immigrants.json loads")
	_check(immigrants.candidate_ids().size() == 7
		and not immigrants.candidate_ids().has("mira"),
		"seven candidates besides fixed Mira")
	var state: Dictionary = immigrants.normalize_state({})
	_check(state["slots"].is_empty()
		and str(state["candidates"]["sedo"]["state"]).is_empty(),
		"old save reads as nobody presented")
	var eligible := immigrants.eligible_ids(state,
		["base", "bright_forest"])
	_check(eligible == ["toruba", "sedo"],
		"only known-area candidates are presented: " + str(eligible))
	state["candidates"]["toruba"]["deprioritized"] = true
	_check(immigrants.eligible_ids(state,
		["base", "bright_forest"]) == ["sedo", "toruba"],
		"not-chosen candidate goes to the back once")
	_check(immigrants.has_unknown_candidate(state,
		["base", "bright_forest"]),
		"unknown-area candidates stay unnamed")
	var rows := immigrants.request_rows("sedo",
		{"mushroom": 3, "berries": 6}, {"berries": 2})
	_check(int(rows[1]["current"]) == 4
		and int(rows[1]["deficit"]) == 1,
		"reserve stock does not count toward the request")
	_check(not immigrants.request_items_fulfilled("sedo",
		{"mushroom": 3, "berries": 6}, {"berries": 2}),
		"request unfulfilled while reserve covers the deficit")
	var toruba_entry := immigrants.default_candidate_state()
	toruba_entry["field_work_done"] = true
	_check(not immigrants.request_complete("toruba", toruba_entry),
		"field work alone does not finish Toruba's request")
	toruba_entry["items_done"] = true
	_check(immigrants.request_complete("toruba", toruba_entry),
		"items plus field work finish the request")
	_check(immigrants.reward_items("dan").get("wood", 0) == 5,
		"Dan's carried-out wood joins the stockpile")
	_check(immigrants.migration_facilities("yona") == ["field_plot"]
		and immigrants.migration_facilities("toruba").is_empty(),
		"migration facilities beyond the house")
	_check(immigrants.food_warning(2, 1)
		and not immigrants.food_warning(3, 1),
		"food below residents x3 only warns")

	# --- Scene: rumor next morning, invite Sedo, request ---
	_dir = "user://test_immigrant_rumors_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	var area: Node = main.get_node("AreaView")
	_check(area.place_object(main._crafting.get_recipe("bed"),
		Vector2i(39, 28)), "bed placed inside the hut")
	_check(area.place_object(
		main._crafting.get_recipe("vacant_house"), Vector2i(42, 27)),
		"vacant house placed beside the bed")
	_check(main.ready_vacant_house_ids().size() == 1,
		"one move-in-ready house, one slot")
	main._clock.total_day_index = 0
	main._clock.minute_of_day = 540
	main.check_immigrant_events()
	var slots: Array = main.get_immigrant_state()["slots"]
	_check(slots.size() == 1
		and str(slots[0]["state"]) == "waiting",
		"slot waits on the day the house became ready")
	main._clock.total_day_index = 1
	main._clock.minute_of_day = 359
	main.check_immigrant_events()
	_check(str(main.get_immigrant_state()["slots"][0]["state"])
		== "waiting", "no rumor before 6:00")
	main._clock.minute_of_day = 360
	main.check_immigrant_events()
	slots = main.get_immigrant_state()["slots"]
	_check(str(slots[0]["state"]) == "rumor"
		and slots[0]["presented"] == ["toruba", "sedo"],
		"next-morning rumor presents two: " + str(slots))
	var house_id := str(slots[0]["house_id"])
	main.open_immigrant_panel(house_id)
	_check(main.is_immigrant_panel_visible()
		and main.immigrant_panel_text().contains("トルバ")
		and main.immigrant_panel_text().contains("セド"),
		"rumor panel shows both candidates")
	_check(main.immigrant_panel_text().contains("かまど"),
		"Sedo's missing stove is shown before inviting")
	_check(main.invite_immigrant("sedo"), "invite Sedo")
	_check(main.immigrant_candidate_state("sedo") == "invited",
		"Sedo awaits the meeting")
	_check(main.immigrant_candidate_state("toruba").is_empty()
		and bool(main.get_immigrant_state()["candidates"]["toruba"]
			["deprioritized"]),
		"Toruba is deprioritized, not lost")
	main._clock.minute_of_day = 540
	_check(main.order_immigrant_action("sedo", "visit"),
		"visit order queued")
	_finish_action(main, "sedo")
	_check(main.immigrant_candidate_state("sedo") == "request",
		"meeting starts the request")
	main._inventory["mushroom"] = 3
	main._inventory["berries"] = 5
	main.set_reserve("berries", 1)
	_check(not main.order_immigrant_action("sedo", "deliver"),
		"reserve stock cannot be handed over")
	main.set_reserve("berries", 0)
	_check(int(main._inventory["mushroom"]) == 3,
		"nothing is consumed before pressing deliver")
	_check(main.order_immigrant_action("sedo", "deliver"),
		"deliver order queued")
	_finish_action(main, "sedo")
	_check(int(main._inventory["mushroom"]) == 0
		and int(main._inventory["berries"]) == 0,
		"items are consumed on arrival only")
	_check(main.immigrant_candidate_state("sedo") == "stay_wait",
		"finished request waits for the one-day stay")
	_check(main.save_to_slot("slot1"), "manual save succeeds")
	_check(main.load_from_slot("slot1"), "load succeeds")
	_check(main.immigrant_candidate_state("sedo") == "stay_wait"
		and str(main.get_immigrant_state()["slots"][0]["state"])
			== "active",
		"candidate and slot state survive save/load")

	# --- Scene 2: decline, re-hear, Toruba's field work ---
	var main2: Node = packed_scene.instantiate()
	main2._saves = SaveSystem.new(_dir)
	root.add_child(main2)
	await process_frame
	await process_frame
	main2.start_new_game()
	var area2: Node = main2.get_node("AreaView")
	area2.place_object(main2._crafting.get_recipe("bed"),
		Vector2i(39, 28))
	area2.place_object(main2._crafting.get_recipe("vacant_house"),
		Vector2i(42, 27))
	main2._clock.total_day_index = 0
	main2._clock.minute_of_day = 540
	main2.check_immigrant_events()
	main2._clock.total_day_index = 1
	main2._clock.minute_of_day = 360
	main2.check_immigrant_events()
	var house2 := str(main2.get_immigrant_state()["slots"][0]
		["house_id"])
	_check(main2.decline_rumor(house2), "decline the rumor")
	_check(str(main2.get_immigrant_state()["slots"][0]["state"])
		== "closed", "rumor closed without penalty")
	_check(main2.hear_rumor(house2), "hear the rumor again")
	_check(str(main2.get_immigrant_state()["slots"][0]["state"])
		== "rumor", "rumor re-presented from the house")
	_check(main2.invite_immigrant("toruba"), "invite Toruba")
	main2._clock.minute_of_day = 540
	_check(main2.order_immigrant_action("toruba", "visit"),
		"visit Toruba")
	_finish_action(main2, "toruba")
	_check(main2.immigrant_candidate_state("toruba") == "request",
		"Toruba's request starts")
	main2._clock.minute_of_day = 600
	_check(main2.order_immigrant_action("toruba", "help"),
		"help order queued")
	_finish_action(main2, "toruba")
	_check(main2.immigrant_candidate_state("toruba") == "request",
		"rope still owed after the field work")
	main2._inventory["rope"] = 2
	main2._clock.minute_of_day = 600
	_check(main2.order_immigrant_action("toruba", "deliver"),
		"deliver the rope")
	_finish_action(main2, "toruba")
	_check(main2.immigrant_candidate_state("toruba") == "stay_wait"
		and int(main2._inventory["rope"]) == 0,
		"both halves done: stay_wait")

	main2.queue_free()
	main.queue_free()
	await process_frame
	_cleanup()
	if failures.is_empty():
		print("Appendix U immigrant rumor tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
