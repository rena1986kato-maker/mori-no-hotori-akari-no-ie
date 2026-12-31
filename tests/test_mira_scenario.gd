extends SceneTree
## Appendix S.5 step 1: Mira's appearance (stove next morning or
## spring day 5, whichever first), candidate panel, visit and
## delivery as walked orders without auto-consumption, old nails
## (6 placed, replenished next morning), and save/restore.

const MiraScript = preload("res://scripts/simulation/mira_system.gd")
const SaveSystem = preload("res://scripts/save/save_system.gd")

var failures: Array[String] = []
var _dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _notification_count(main: Node, text: String) -> int:
	var count := 0
	for entry in main._notifications.visible_entries():
		if str(entry.get("text", "")) == text:
			count += 1
	return count


func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))


func _run() -> void:
	# --- Pure logic (data/mira.json is canonical, S.5) ---
	var mira = MiraScript.new()
	_check(mira.load_config(), "mira.json loads")
	_check(mira.appearance_tile() == Vector2i(39, 75),
		"beast-trail entrance tile is (39,75)")
	var state: Dictionary = mira.default_state()
	_check(not mira.appearance_due(state, 3, 540),
		"not due on spring day 4 without a stove")
	_check(not mira.appearance_due(state, 4, 539),
		"not due before 9:00 on spring day 5")
	_check(mira.appearance_due(state, 4, 540),
		"due at 9:00 on spring day 5 without a stove")
	state["stove_completed_day"] = 1
	_check(mira.appearance_absolute_minute(state) == 2 * 1440 + 540,
		"stove finished day 2 -> appears day 3 morning")
	_check(not mira.appearance_due(state, 1, 1200),
		"not due on the stove completion day itself")
	_check(mira.appearance_due(state, 2, 540),
		"due the morning after the stove")
	state["stove_completed_day"] = 9
	_check(mira.appearance_absolute_minute(state) == 4 * 1440 + 540,
		"spring day 5 wins when the stove is later")
	_check(mira.normalize_state({})["state"] == "not_appeared",
		"old save without immigrants reads as not_appeared")
	_check(mira.normalize_state({"state": "bogus"})["state"]
		== "not_appeared", "unknown state reads as not_appeared")
	var rows: Array = mira.request_rows(
		{"wood": 5, "old_nail": 1}, {"wood": 3})
	var wood_row: Dictionary = {}
	for row in rows:
		if str(row["item_id"]) == "wood":
			wood_row = row
	_check(int(wood_row.get("current", -1)) == 2
		and int(wood_row.get("deficit", -1)) == 1,
		"request counts exclude reserved materials")
	_check(not mira.request_fulfilled(
		{"wood": 5, "old_nail": 3}, {"wood": 3}),
		"reserved wood does not fulfil the request")
	_check(mira.request_fulfilled({"wood": 3, "old_nail": 3}, {}),
		"wood x3 + old nails x3 fulfil the request")
	_check(mira.nail_replenishment(1, 1) == 1,
		"nails replenish up to inventory + unharvested = 3")
	_check(mira.nail_replenishment(3, 0) == 0,
		"no replenishment when 3 nails are in stock")

	# --- Scene: stove route to appearance ---
	_dir = "user://test_mira_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	var area = main.get_node("AreaView")
	var settler = main.get_node("AreaView/Settler")
	main.start_new_game()
	_check(main.mira_state_id() == "not_appeared",
		"Mira has not appeared at game start")
	_check(not main._mira_node.visible, "Mira hidden before appearance")
	_check(area.total_resource_amount("old_nail") == 6,
		"6 old nails lie around the hut")
	_check(area.get_available_resource_ids("old_nail").size() == 6,
		"old nails are gatherable spots")
	var mira_tile: Vector2i = main._mira.appearance_tile()
	_check(area.is_tile_walkable(mira_tile),
		"beast-trail entrance tile is walkable")
	_check(not area.find_path(main._settler_cell(), mira_tile).is_empty(),
		"Gard can path to the beast-trail entrance")
	_check(not area.find_path(main._settler_cell(),
		main._mira_visit_cell()).is_empty(),
		"Gard can path beside Mira")

	_check(area.place_object(main._crafting.get_recipe("stove"),
		Vector2i(44, 34)), "stove placed for the appearance test")
	main.check_mira_events()
	_check(int(main.get_mira_state()["stove_completed_day"]) == 0,
		"stove completion day recorded")
	_check(main.mira_state_id() == "not_appeared",
		"Mira does not appear on the completion day")
	main._clock.total_day_index = 1
	main._clock.day_of_season = 2
	main._clock.minute_of_day = 539
	main.check_mira_events()
	_check(main.mira_state_id() == "not_appeared",
		"Mira does not appear before 9:00 next morning")
	main._clock.minute_of_day = 540
	main.check_mira_events()
	_check(main.mira_state_id() == "awaiting_meeting",
		"Mira appears the morning after the stove")
	_check(main._mira_node.visible and main._mini_mira_node.visible,
		"Mira shown in main view and mini window")
	var appear_text := str(main._mira.appearance["notification_text"])
	_check(_notification_count(main, appear_text) == 1,
		"appearance notification shown once")
	main.check_mira_events()
	_check(_notification_count(main, appear_text) == 1,
		"appearance notification not repeated")

	# Candidate panel: name / job / specialty / state / next step.
	main.open_mira_panel()
	_check(main.is_mira_panel_visible(), "candidate panel opens")
	var panel_text: String = main.mira_panel_text()
	_check(panel_text.contains("ミラ") and panel_text.contains("職人"),
		"panel shows name and job")
	_check(panel_text.contains("出会い待ち")
		and panel_text.contains("会いに行く"),
		"panel shows state and next operation")

	# Visit: a walked order, meeting on arrival, autosave after.
	main._inventory["wood"] = 2
	main._inventory["old_nail"] = 1
	_check(main.order_mira_visit(), "visit order accepted")
	_check(settler.is_moving, "Gard walks to Mira")
	_check(main.mira_state_id() == "awaiting_meeting",
		"still awaiting meeting while walking")
	settler.stop_moving()
	settler.position = area.tile_center(main._mira_visit_cell())
	main._on_settler_arrived()
	_check(main.mira_state_id() == "request",
		"meeting starts the request")
	panel_text = main.mira_panel_text()
	_check(panel_text.contains("お願い中")
		and panel_text.contains("木材 2/3")
		and panel_text.contains("古い釘 1/3"),
		"panel shows request counts: " + panel_text)
	var auto: Dictionary = main._saves.load_game("auto")
	_check(str(auto.get("world", {}).get("immigrants", {}).get(
		"mira", {}).get("state", "")) == "request",
		"autosave right after the meeting")

	# Gather button queues a target order for the deficit only.
	var gather_id: int = main.order_mira_material("old_nail")
	_check(gather_id > 0, "gather order for old nails queued")
	var orders: Array = main.get_harvest_order_snapshots()
	_check(orders.size() == 1
		and int(orders[0].get("quantity", 0)) == 3,
		"gather target is the request amount")
	main.cancel_harvest_order(gather_id)

	# No auto-consumption; reserve blocks delivery; arrival deducts.
	main._inventory["wood"] = 3
	main._inventory["old_nail"] = 3
	main.set_reserve("wood", 1)
	_check(not main.order_mira_delivery(),
		"delivery blocked while wood is reserved")
	main.set_reserve("wood", 0)
	main.check_mira_events()
	_check(int(main._inventory["wood"]) == 3
		and int(main._inventory["old_nail"]) == 3,
		"materials are not auto-consumed when ready")
	settler.stop_moving()
	settler.position = area.tile_center(Vector2i(40, 35))
	_check(main.order_mira_delivery(), "delivery order accepted")
	_check(settler.is_moving, "Gard walks to deliver")
	_check(int(main._inventory["wood"]) == 3
		and int(main._inventory["old_nail"]) == 3,
		"materials not deducted before arrival")
	settler.stop_moving()
	settler.position = area.tile_center(main._mira_visit_cell())
	main._on_settler_arrived()
	_check(main.mira_state_id() == "awaiting_one_day_stay",
		"delivery moves to awaiting one-day stay")
	_check(int(main._inventory["wood"]) == 0
		and int(main._inventory["old_nail"]) == 0,
		"materials deducted on arrival")
	auto = main._saves.load_game("auto")
	_check(str(auto.get("world", {}).get("immigrants", {}).get(
		"mira", {}).get("state", "")) == "awaiting_one_day_stay",
		"autosave right after the request completes")

	# Save/restore keeps the state; an old save reads not_appeared.
	var snapshot: Dictionary = main.snapshot_world()
	_check(str(snapshot["immigrants"]["mira"]["state"])
		== "awaiting_one_day_stay", "state rides in the save")
	var old_world: Dictionary = snapshot.duplicate(true)
	old_world["immigrants"] = {}
	main.apply_world(old_world)
	_check(main.mira_state_id() == "not_appeared",
		"old save without immigrants loads as not_appeared")
	_check(not main._mira_node.visible,
		"Mira hidden after loading an old save")
	main.apply_world(snapshot)
	_check(main.mira_state_id() == "awaiting_one_day_stay",
		"state restored from save")
	_check(main._mira_node.visible, "Mira shown after restore")

	# Old-nail replenishment next morning, never respawning alone.
	main._mira_state()["state"] = "request"
	main._mira_state()["last_nail_check_day"] = 1
	main._inventory["old_nail"] = 0
	for nail_id in area.get_available_resource_ids("old_nail"):
		area.harvest_one(str(nail_id), 1)
	_check(area.total_resource_amount("old_nail") == 0,
		"all old nails harvested for the replenishment test")
	main._clock.total_day_index = 2
	main._clock.day_of_season = 3
	main._clock.minute_of_day = 359
	main.check_mira_events()
	_check(area.total_resource_amount("old_nail") == 0,
		"no replenishment before the morning")
	main._clock.minute_of_day = 360
	main.check_mira_events()
	_check(area.total_resource_amount("old_nail") == 3,
		"deficit replenished next morning up to 3 total")
	main.check_mira_events()
	_check(area.total_resource_amount("old_nail") == 3,
		"replenishment checked once per morning")
	area.advance_day(30)
	_check(area.total_resource_amount("old_nail") == 3,
		"old nails do not respawn on their own")
	var nail_order: int = main.enqueue_harvest_order(
		str(area.get_available_resource_ids("old_nail")[0]), 1)
	_check(nail_order > 0, "replenished nails gatherable by order")
	main.cancel_harvest_order(nail_order)

	# --- Spring day 5 fallback + evening carry-over (fresh world) ---
	var main2: Node = packed_scene.instantiate()
	root.add_child(main2)
	await process_frame
	await process_frame
	main2._clock.total_day_index = 4
	main2._clock.day_of_season = 5
	main2._clock.minute_of_day = 539
	main2.check_mira_events()
	_check(main2.mira_state_id() == "not_appeared",
		"fallback: not before spring day 5, 9:00")
	main2._clock.minute_of_day = 540
	main2.check_mira_events()
	_check(main2.mira_state_id() == "awaiting_meeting",
		"fallback: appears spring day 5, 9:00 without a stove")
	main2._clock.minute_of_day = 1140
	_check(main2.order_mira_visit(), "evening visit order accepted")
	_check(str(main2.get_mira_state()["pending_phase"]) == "waiting",
		"evening visit waits instead of starting")
	main2._clock.total_day_index = 5
	main2._clock.day_of_season = 6
	main2._clock.minute_of_day = 600
	_check(main2._dispatch_mira_action(),
		"visit dispatched next morning")
	_check(str(main2.get_mira_state()["pending_phase"]) == "walking",
		"visit walking next morning")

	# --- S.5 step 2: stay, axe, migration, resident (main) ---
	var check: Dictionary = mira.migration_check(true, true, 0, 1)
	_check(bool(check["ready"]) and bool(check["food_warning"]),
		"food shortage warns but never blocks migration")
	check = mira.migration_check(false, false, 99, 1)
	_check(not bool(check["ready"])
		and (check["missing"] as Array).size() == 2,
		"house and stove are both required")
	_check(mira.axe_speed_multiplier({"axe_sharpened": true}) == 1.2,
		"sharpened axe felling speed x1.2")
	_check(mira.axe_speed_multiplier({}) == 1.0,
		"unsharpened axe speed x1.0")

	main._mira_state()["state"] = "awaiting_one_day_stay"
	main._mira_state()["request_done_day"] = 2
	main._inventory["berries"] = 2
	main._clock.total_day_index = 3
	main._clock.day_of_season = 4
	main._clock.minute_of_day = 539
	main.check_mira_events()
	_check(main.mira_state_id() == "awaiting_one_day_stay",
		"stay does not start before 9:00")
	main._clock.minute_of_day = 540
	main.check_mira_events()
	_check(main.mira_state_id() == "one_day_stay",
		"one-day stay starts next morning 9:00")
	_check(bool(main.get_mira_state()["axe_sharpened"]),
		"axe sharpened during the stay")
	main._clock.minute_of_day = 720
	main.check_mira_events()
	_check(int(main._inventory["berries"]) == 1,
		"shared meal consumes one food")
	main._clock.minute_of_day = 1080
	main.check_mira_events()
	_check(main.mira_state_id() == "awaiting_migration",
		"no house: evening return, stay complete, awaiting migration")
	_check(not main.order_mira_invite(),
		"invite blocked while conditions are missing")
	_check(area.place_object(main._crafting.get_recipe("bed"),
		Vector2i(39, 28)), "bed placed inside the hut")
	_check(area.place_object(
		main._crafting.get_recipe("vacant_house"), Vector2i(42, 27)),
		"vacant house placed beside the bed")
	_check(not main.ready_vacant_house_id().is_empty(),
		"house with a bed beside it is move-in ready")
	main.open_mira_panel()
	_check(main.mira_panel_text().contains("入居可能な空き家：あり"),
		"panel shows migration conditions")
	_check(main.order_mira_invite(), "invite accepted when ready")
	main._clock.total_day_index = 4
	main._clock.day_of_season = 5
	main._clock.minute_of_day = 540
	main.check_mira_events()
	_check(main.mira_state_id() == "resident",
		"Mira moves in the morning after the invite")
	_check(_notification_count(main, "ミラが移り住んだ") == 1,
		"migration notification shown")
	_check(str(main.snapshot_world()["immigrants"]["mira"]["state"])
		== "resident", "resident state rides in the save")
	_check(not str(main.get_mira_state()["vacant_house_id"]).is_empty(),
		"her house id is recorded")

	# Alone path: scenario freezes, no appearance, then resumes.
	main2.set_accept_immigrants(false)
	main2._mira_state()["state"] = "not_appeared"
	main2._mira_state()["appearance_notified"] = false
	main2._clock.total_day_index = 10
	main2._clock.minute_of_day = 600
	main2.check_mira_events()
	_check(main2.mira_state_id() == "not_appeared",
		"alone path: no appearance while immigrants are off")
	main2.set_accept_immigrants(true)
	_check(main2.mira_state_id() == "awaiting_meeting",
		"turning immigrants back on resumes the scenario")

	main2.queue_free()
	main.queue_free()
	await process_frame
	_cleanup()
	if failures.is_empty():
		print("Appendix S Mira scenario tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
