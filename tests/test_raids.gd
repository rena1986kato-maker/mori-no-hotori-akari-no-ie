extends SceneTree
## Appendix V.5 step 2: raids. Deterministic scheduling (no
## raids in year 1 spring, first raid in summer at threat 1),
## omen the evening before, defence total from part 2 section
## 8.3 (fence enclosure, all-night fire, ward lamp cap,
## watchtower, residents, solo-path equipment), outcome and
## damage limits, monster material on a full defence, fence
## breakage and automatic repair, raid OFF, shifting around
## storm / lantern night / visit days, the defence panel, and
## save / restore including old saves without a raids section.

const RaidScript = preload("res://scripts/simulation/raid_system.gd")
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


func _set_day(main: Node, total_day: int, minute: int) -> void:
	var cal: Dictionary = main._seasons.calendar(total_day)
	main._clock.total_day_index = total_day
	main._clock.year = int(cal["year"])
	main._clock.season_index = int(cal["season_index"])
	main._clock.day_of_season = int(cal["day_of_season"])
	main._clock.minute_of_day = minute


func _run() -> void:
	# --- Pure logic: schedule and threat ---
	var raids = RaidScript.new()
	_check(raids.load_config(), "raids.json loads")
	for seed_value in [1, 42, 777, 20261230]:
		var first := raids.first_raid_day(seed_value)
		_check(first >= 34 and first <= 41,
			"first raid lands in summer with preparation days")
		_check(first == raids.first_raid_day(seed_value),
			"first raid day never re-rolls")
	_check(raids.threat_for(42, 0, 1, "summer", 0) == 1,
		"first raid threat is 1")
	_check(raids.threat_for(42, 1, 1, "summer", 0) == 1,
		"summer threat stays 1")
	var autumn_threat := raids.threat_for(42, 2, 1, "autumn", 0)
	_check(autumn_threat >= 1 and autumn_threat <= 2,
		"autumn threat is 1-2")
	_check(raids.threat_for(42, 3, 1, "winter", 0) == 2,
		"winter threat is 2")
	for count in range(1, 30):
		_check(raids.threat_for(42, count, 2, "spring", 0) <= 2,
			"a small base never draws threat 3 in year 2")
	var rich_max := 0
	for count in range(1, 60):
		rich_max = maxi(rich_max,
			raids.threat_for(42, count, 2, "spring", 500))
	_check(rich_max == 3, "a rich base can draw threat 3")
	for count in range(1, 20):
		var interval := raids.interval_days(42, count, 1, "autumn")
		_check(interval >= 8 and interval <= 12,
			"autumn interval is about 10 days")
		interval = raids.interval_days(42, count, 2, "spring")
		_check(interval >= 7 and interval <= 14,
			"year 2 interval is 7-14 days")
		var minute := raids.raid_minute(42, count)
		_check(minute >= 0 and minute <= 240,
			"raid arrives between 0:00 and 4:00")

	# --- Pure logic: defence, outcome, loot ---
	var breakdown := raids.defense_breakdown({
		"fence_count": 10, "fence_enclosed": true,
		"campfire_present": true, "firewood_available": 2,
		"ward_lamp_count": 3, "watchtower_present": true,
		"residents": 3, "dog_present": true, "solo_path": false})
	_check(is_equal_approx(float(breakdown["fence"]), 2.0),
		"enclosed fence is +2")
	_check(is_equal_approx(float(breakdown["ward_lamp"]), 2.0),
		"ward lamps cap at +2 however many stand")
	_check(is_equal_approx(float(breakdown["total"]),
		2.0 + 1.0 + 2.0 + 1.0 + 2.0 + 1.0),
		"defence total sums section 8.3")
	breakdown = raids.defense_breakdown({
		"fence_count": 3, "fence_enclosed": false,
		"campfire_present": true, "firewood_available": 1,
		"ward_lamp_count": 0, "watchtower_present": false,
		"residents": 1, "dog_present": false, "solo_path": true})
	_check(is_equal_approx(float(breakdown["fence"]), 1.0),
		"partial fence is +1")
	_check(is_equal_approx(float(breakdown["campfire"]), 0.0),
		"no firewood, no all-night fire bonus")
	_check(is_equal_approx(float(breakdown["total"]), 1.5 + 1.0),
		"solo path boosts equipment x1.5, not people")
	_check(raids.outcome_for(3.0, 2) == "full",
		"defence +1 over threat is a full defence")
	_check(raids.outcome_for(2.0, 2) == "skirmish",
		"even defence is a skirmish")
	_check(raids.outcome_for(2.5, 2) == "skirmish",
		"half-step defence still skirmishes")
	_check(raids.outcome_for(1.0, 2) == "damage",
		"defence -1 under threat takes damage")
	var loot := raids.loot_for("damage",
		{"berries": 20, "wood": 20}, {"berries": 18})
	_check(int(loot.get("berries", 0)) == 2
		and int(loot.get("wood", 0)) == 13,
		"loot respects reserve, food first, capped at 15")
	loot = raids.loot_for("skirmish", {"berries": 9, "wood": 9}, {})
	_check(int(loot.get("berries", 0)) == 5 and not loot.has("wood"),
		"skirmish without a fence takes at most 5 food")
	_check(raids.fences_broken_for("damage", 1) == 1,
		"broken fences never exceed standing fences")

	# --- Scene: scheduling, omen, resolution ---
	_dir = "user://test_raids_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	# Spring of year 1: nothing scheduled, no omen.
	_set_day(main, 10, 1080)
	main.check_raid_events()
	_check(int(main.get_raid_state()["next_day"]) == -1,
		"no raid is scheduled in year 1 spring")
	# Summer: first raid scheduled, threat fixed at the omen.
	_set_day(main, 28, 360)
	main.check_raid_events()
	var next_day := int(main.get_raid_state()["next_day"])
	_check(next_day >= 34 and next_day <= 48,
		"first raid is scheduled in summer")
	_check(not main._raid_day_blocked(next_day),
		"raid day avoids storm, lantern night and visit days")
	var before: int = main._notifications.count()
	_set_day(main, next_day - 1, 1080)
	main.check_raid_events()
	main.check_raid_events()
	_check(main._notifications.count() == before + 1,
		"omen notifies once the evening before")
	_check(int(main.get_raid_state()["threat"]) == 1,
		"first raid threat is 1 at the omen")
	# Defence panel shows the breakdown.
	main.open_defense_panel()
	_check(main.is_defense_panel_visible()
		and main.defense_panel_text().contains("防衛値の合計"),
		"defence panel shows the total")
	_check(main.defense_panel_text().contains("脅威度1"),
		"defence panel shows tonight's threat after the omen")
	main.close_defense_panel()
	# Gard alone (+1) against threat 1 skirmishes; with no
	# fence, food is taken instead.
	main._inventory["berries"] = 8
	_set_day(main, next_day, 300)
	main.check_raid_events()
	var result: Dictionary = main.get_raid_state()["last_result"]
	_check(str(result.get("outcome", "")) == "skirmish",
		"Gard alone skirmishes against threat 1")
	_check(int(main._inventory["berries"]) == 3,
		"skirmish takes 5 food when no fence stands")
	_check(int(main.get_raid_state()["raid_count"]) == 1,
		"raid count advances")
	_check(int(main.get_raid_state()["next_day"]) > next_day,
		"next raid is scheduled after resolution")
	# Morning report at 6:00.
	before = main._notifications.count()
	_set_day(main, next_day, 360)
	main.check_raid_events()
	_check(main._notifications.count() == before + 1,
		"morning report notifies at 6:00")

	# --- Full defence: campfire firewood and monster material ---
	var area: Node = main.get_node("AreaView")
	_check(area.place_object(main._crafting.get_recipe("campfire"),
		Vector2i(44, 34)), "campfire placed")
	main._inventory["wood"] = 5
	main._inventory["monster_material"] = 0
	var state: Dictionary = main._raid_state()
	# The world seed is random, so pin this raid the way the fence
	# test below does: an unblocked day and threat 1, instead of
	# re-rolling threat / storm shifting at the omen.
	var full_raid_day: int = main._shift_raid_day(next_day + 14)
	state["next_day"] = full_raid_day
	state["omen_for_day"] = full_raid_day
	state["threat"] = 1
	_set_day(main, full_raid_day - 1, 1080)
	main.check_raid_events()
	_set_day(main, full_raid_day, 300)
	main.check_raid_events()
	result = main.get_raid_state()["last_result"]
	_check(str(result.get("outcome", "")) == "full",
		"campfire plus Gard fully defends threat 1")
	_check(int(main._inventory["wood"]) == 3,
		"all-night fire burns 2 wood")
	_check(int(main._inventory["monster_material"]) == 1,
		"a repelled raid leaves monster material")

	# --- Fence breakage and automatic repair ---
	_check(area.place_object(main._crafting.get_recipe("fence"),
		Vector2i(44, 38)), "fence placed")
	_check(area.place_object(main._crafting.get_recipe("gate"),
		Vector2i(45, 38)), "gate placed")
	_check(area.is_tile_walkable(Vector2i(45, 38)),
		"residents walk through the gate")
	_check(not main.fence_enclosed(),
		"a short fence does not enclose the base")
	state = main._raid_state()
	var raid_day: int = int(state["next_day"])
	state["threat"] = 5
	state["omen_for_day"] = raid_day
	_set_day(main, raid_day, 300)
	main.check_raid_events()
	result = main.get_raid_state()["last_result"]
	_check(str(result.get("outcome", "")) == "damage",
		"overwhelming threat damages the base")
	_check(int(result.get("fences_broken", 0)) == 1,
		"the standing fence breaks")
	_check((main.get_raid_state()["broken_fences"] as Array).size() == 1,
		"broken fence is remembered for repair")
	# Repair next morning when materials are at hand.
	main._inventory["branch"] = 10
	main._inventory["rope"] = 3
	_set_day(main, raid_day + 1, 360)
	main.check_raid_events()
	_check(int(main._inventory["branch"]) == 6
		and int(main._inventory["rope"]) == 2,
		"repair consumes branch x4 and rope x1")
	_set_day(main, raid_day + 1, 430)
	main.check_raid_events()
	_check((main.get_raid_state()["broken_fences"] as Array).is_empty(),
		"fence is repaired after the repair time")
	_check(main._object_kind_count("fence") == 1,
		"repaired fence stands again")

	# --- Raid OFF: no omen, no raid, schedule does not advance ---
	main.set_raid_enabled(false)
	_check(not main.is_raid_enabled(), "raid OFF is stored")
	state = main._raid_state()
	var off_next := int(state["next_day"])
	state["omen_for_day"] = -1
	before = main._notifications.count()
	_set_day(main, off_next - 1, 1080)
	main.check_raid_events()
	_set_day(main, off_next, 300)
	main.check_raid_events()
	_check(int(main.get_raid_state()["next_day"]) == off_next,
		"OFF keeps the next raid day where it was")
	_check(main._notifications.count() == before,
		"OFF gives no omen")
	# Turning it back on reschedules into the future.
	main.set_raid_enabled(true)
	_check(int(main.get_raid_state()["next_day"])
		> main._clock.total_day_index,
		"re-enabling reschedules ahead, never without an omen")

	# --- Ward lamp gate and recipe chain ---
	main._inventory["lantern"] = 1
	main._inventory["monster_material"] = 1
	main._on_recipe_pressed("ward_lamp")
	_check(main._status_label.text.contains("エルマ"),
		"ward lamp waits for Elma's teaching or winter handwork")
	var traveler_state: Dictionary = main._traveler_state()
	traveler_state["learned"] = {"ward_lamp": true}
	main._on_recipe_pressed("ward_lamp")
	_check(main._selected_recipe_id == "ward_lamp",
		"ward lamp can be ordered after learning it")
	main._selected_recipe_id = ""

	# --- Save / restore and old saves ---
	_check(main.save_to_slot("slot1"), "manual save succeeds")
	var saved_next := int(main.get_raid_state()["next_day"])
	var saved_count := int(main.get_raid_state()["raid_count"])
	_check(main.load_from_slot("slot1"), "load succeeds")
	_check(int(main.get_raid_state()["next_day"]) == saved_next
		and int(main.get_raid_state()["raid_count"]) == saved_count,
		"raid schedule survives save and load")
	var world: Dictionary = main.snapshot_world()
	_check(world.has("raids"), "snapshot carries the raids section")
	world.erase("raids")
	main.apply_world(world)
	_check(int(main.get_raid_state()["next_day"]) == -1,
		"old save without raids reads as not set yet")
	_set_day(main, 60, 360)
	main.check_raid_events()
	_check(int(main.get_raid_state()["next_day"]) > 60,
		"old save schedules the next raid from today")

	if failures.is_empty():
		print("Raids (appendix V.5 step 2) tests passed")
		_cleanup()
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		_cleanup()
		quit(1)
