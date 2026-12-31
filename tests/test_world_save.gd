extends SceneTree
## Validates the full world-state save/load (spec appendix M.4 / M.5
## step 3): every world key round-trips, buildings / placed objects /
## resource amounts / harvest orders are restored, crossing 6:00 updates
## the autosave, and corrupt or newer-format slots are shown without
## being deleted, with 前の保存に戻す available from the ".bak".

const SaveSystem = preload("res://scripts/save/save_system.gd")
const TitleScreen = preload("res://scripts/ui/title_screen.gd")

var _failures := 0
var _dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)

func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))

func _run() -> void:
	_dir = "user://test_world_save_%d" % Time.get_ticks_msec()
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	await process_frame

	# Snapshot carries every world key from the data definition (M.4).
	var format = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem.FORMAT_PATH))
	var snapshot: Dictionary = main.snapshot_world()
	for key in format.get("world_keys", []):
		_check(snapshot.has(str(key)), "snapshot has world key " + str(key))
	_check(int(snapshot["money"].get("copper", 0)) == 30,
		"starting money is copper 30 (appendix K)")

	# Change the world: inventory, roof, a placed campfire, a harvested
	# tree, a queued harvest order, extras, clock.
	main._inventory["wood"] = 9
	main.area_view.repair_roof("hunter_hut")
	var campfire: Dictionary = main._crafting.get_recipe("campfire")
	_check(main.area_view.place_object(campfire, Vector2i(30, 34)),
		"campfire placement for the save test")
	main.area_view.harvest_one("tree_01", 0)
	main.area_view.harvest_one("tree_01", 0)
	var order_id: int = main.enqueue_harvest_order("tree_02", 3)
	_check(order_id > 0, "harvest order queued")
	main._world_extras["money"] = {"copper": 47}
	main._world_extras["unlocks"] = {"simple_handwork": true}
	main._clock.minute_of_day = 720
	main._clock.day_of_season = 5
	main._clock.total_day_index = 4
	_check(main.save_to_slot("slot1"), "manual save of full world succeeds")

	# Scramble the live world, then load and compare.
	main._inventory["wood"] = 0
	main._world_extras["money"] = {"copper": 0}
	main._harvest_orders.clear()
	main._clock.minute_of_day = 360
	main._clock.day_of_season = 1
	_check(main.load_from_slot("slot1"), "load of full world succeeds")
	_check(int(main._inventory["wood"]) == 9, "inventory restored")
	_check(main._clock.minute_of_day == 720 and main._clock.day_of_season == 5,
		"clock restored")
	_check(bool(main.area_view.get_building_snapshot()[0].get("roof_repaired", false)),
		"roof repair restored")
	var objects: Array = main.area_view.get_object_snapshot()
	_check(objects.size() == 1 and str(objects[0].get("kind", "")) == "campfire",
		"placed campfire restored")
	_check(main.area_view.get_resource_remaining("tree_01") == 3,
		"resource amount restored")
	_check(main.get_harvest_order_snapshots().size() == 1
		and int(main.get_harvest_order_snapshots()[0].get("quantity", 0)) == 3,
		"harvest order restored")
	_check(int(main._world_extras["money"].get("copper", 0)) == 47,
		"money restored")
	_check(bool(main._world_extras["unlocks"].get("simple_handwork", false)),
		"unlock flags restored")

	# Crossing 6:00 updates the autosave (M.3). Drive _process manually
	# with the clock just before morning; the settler may sleep, which
	# is fine, the autosave must still be written for the new day.
	main._clock.total_day_index = 5
	main._clock.day_of_season = 6
	main._clock.minute_of_day = 359
	main._clock.paused = false
	main._inventory["stone"] = 4
	main._process(1.0)  # 2 game minutes: 05:59 -> 06:01
	var auto: Dictionary = main._saves.load_game("auto")
	_check(bool(auto.get("ok", false)), "autosave readable after 6:00")
	_check(int(auto.get("world", {}).get("clock", {}).get("minute_of_day", 0)) >= 360,
		"autosave written at/after 6:00")
	_check(int(auto.get("world", {}).get("inventory", {}).get("stone", 0)) == 4,
		"autosave carries the current world")
	_check(main.autosave_now("important_event"), "important-event autosave hook works")

	# Corrupt slot with a readable backup: shown, not deleted, restorable.
	main.save_to_slot("slot2")
	main._inventory["wood"] = 11
	main.save_to_slot("slot2")  # previous save becomes slot2.json.bak
	var corrupt := FileAccess.open(main._saves.slot_path("slot2"), FileAccess.WRITE)
	corrupt.store_string("{broken")
	corrupt.close()
	var slot2: Dictionary = main._saves.list_slots()[2]
	_check(not bool(slot2.get("ok", true)), "corrupt slot is not ok")
	_check(bool(slot2.get("backup_available", false)), "backup reported for corrupt slot")
	var summary := TitleScreen.slot_summary(slot2)
	_check(summary.contains("読み込めません") and summary.contains("前の保存に戻せます"),
		"corrupt summary offers restore: " + summary)
	_check(FileAccess.file_exists(main._saves.slot_path("slot2")),
		"corrupt file is left in place")
	_check(bool(main._saves.restore_backup("slot2").get("ok", false)),
		"restore_backup brings the previous save back")

	# Newer format: shown as unreadable in this version, left in place.
	var future := FileAccess.open(main._saves.slot_path("slot3"), FileAccess.WRITE)
	future.store_string(JSON.stringify({
		"schema_version": 99, "saved_at": "2099-01-01T00:00:00",
		"meta": {}, "world": {"clock": {}, "inventory": {}, "residents": []}}))
	future.close()
	var slot3: Dictionary = main._saves.list_slots()[3]
	_check(TitleScreen.slot_summary(slot3).contains("この版では読み込めません"),
		"newer format shown as unreadable")
	_check(not main.load_from_slot("slot3"), "newer format does not load")
	_check(FileAccess.file_exists(main._saves.slot_path("slot3")),
		"newer format file is left in place")

	# Old-format (v0) data migrates and says so in the summary.
	var old := FileAccess.open(main._saves.slot_path("slot3"), FileAccess.WRITE)
	old.store_string(JSON.stringify({
		"schema_version": 0,
		"world": {"clock": {"year": 1, "season_index": 0, "day_of_season": 2,
			"minute_of_day": 600}, "inventory": {"wood": 1},
			"residents": [{"id": "gard"}]}}))
	old.close()
	slot3 = main._saves.list_slots()[3]
	_check(bool(slot3.get("ok", false)), "v0 save migrates")
	_check(TitleScreen.slot_summary(slot3).contains("旧形式"),
		"migrated summary says so: " + TitleScreen.slot_summary(slot3))

	main.queue_free()
	await process_frame
	_cleanup()
	if _failures > 0:
		quit(1)
		return
	print("World save tests passed")
	quit(0)
