extends SceneTree
## Validates the save format and storage (spec v1.13, appendix M.4 / M.5
## step 1): manual 3 slots + autosave, atomic write with one ".bak"
## generation, version checks and migration, corrupt data left in place,
## and settings stored separately from saves.

const SaveSystem = preload("res://scripts/save/save_system.gd")

var _failures := 0
var _dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)

func _world(wood: int) -> Dictionary:
	return {
		"clock": {"year": 1, "season_index": 0, "day_of_season": 3, "minute_of_day": 600},
		"inventory": {"wood": wood, "berries": 2},
		"residents": [{"id": "gard", "x": 10, "y": 12}],
	}

func _write_raw(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()

func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))

func _run() -> void:
	_dir = "user://test_saves_%d" % Time.get_ticks_msec()
	var saves = SaveSystem.new(_dir)

	# The data definition matches the code constants (appendix M).
	var format = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem.FORMAT_PATH))
	_check(format is Dictionary, "save_format.json should parse")
	_check(int(format.get("schema_version", 0)) == SaveSystem.SCHEMA_VERSION,
		"schema_version matches save_format.json")
	_check(format.get("slots", []) == ["auto", "slot1", "slot2", "slot3"],
		"slots are autosave + 3 manual")
	_check(int(format.get("manual_slot_count", 0)) == 3, "3 manual slots")
	_check(int(format.get("backup_generations", 0)) == 1, "one backup generation")
	_check(bool(format.get("settings_stored_separately", false)),
		"settings are stored separately")

	# Empty state: nothing to continue from, slots listed in display order.
	_check(saves.latest_slot_id() == "", "no save yet, latest is empty")
	var slots: Array = saves.list_slots()
	_check(slots.size() == 4, "four slots listed")
	_check(str(slots[0]["slot_id"]) == "auto" and str(slots[3]["slot_id"]) == "slot3",
		"slot order is auto, slot1, slot2, slot3")
	_check(not bool(slots[0]["exists"]), "autosave slot starts empty")
	_check(str(saves.load_game("slot1")["error"]) == "empty", "empty slot reports empty")

	# Round trip, with display meta rebuilt from the world (world wins).
	_check(bool(saves.save_game("slot1", _world(5), {"resident_count": 99})["ok"]),
		"save to slot1 succeeds")
	var loaded: Dictionary = saves.load_game("slot1")
	_check(bool(loaded["ok"]), "slot1 loads")
	_check(int(loaded["world"]["inventory"]["wood"]) == 5, "inventory round-trips")
	_check(int(loaded["meta"]["resident_count"]) == 1,
		"resident_count is rebuilt from the world, not stale meta")
	_check(int(loaded["meta"]["day_of_season"]) == 3, "game date is in meta")
	_check(str(loaded["saved_at"]) != "", "saved_at is recorded")
	_check(saves.latest_slot_id() == "slot1", "latest is slot1")

	# Overwriting keeps the previous generation as ".bak".
	_check(bool(saves.save_game("slot1", _world(9))["ok"]), "overwrite succeeds")
	_check(FileAccess.file_exists(saves.backup_path("slot1")), "backup file exists")
	var backup = JSON.parse_string(FileAccess.get_file_as_string(saves.backup_path("slot1")))
	_check(int(backup["world"]["inventory"]["wood"]) == 5, "backup holds previous save")
	_check(int(saves.load_game("slot1")["world"]["inventory"]["wood"]) == 9,
		"slot1 holds the new save")

	# Corrupt data is reported, left in place, and restorable from ".bak".
	_write_raw(saves.slot_path("slot1"), "{not json")
	var corrupt: Dictionary = saves.load_game("slot1")
	_check(not bool(corrupt["ok"]) and str(corrupt["error"]) == "corrupted",
		"corrupt slot reports corrupted")
	_check(FileAccess.file_exists(saves.slot_path("slot1")),
		"corrupt file is not deleted")
	_check(bool(corrupt["backup_available"]), "backup is offered for corrupt slot")
	var restored: Dictionary = saves.restore_backup("slot1")
	_check(bool(restored["ok"]) and int(restored["world"]["inventory"]["wood"]) == 5,
		"restore_backup brings back the previous save")

	# Unknown newer version and missing keys are reported, not deleted.
	_write_raw(saves.slot_path("slot2"), JSON.stringify(
		{"schema_version": 999, "saved_at": "2999-01-01", "world": _world(1)}))
	var future: Dictionary = saves.load_game("slot2")
	_check(str(future["error"]) == "unsupported_version", "newer version is refused")
	_check(FileAccess.file_exists(saves.slot_path("slot2")),
		"unmigratable file is not deleted")
	_check(not bool(saves.save_game("slot2", {"clock": {}})["ok"]),
		"saving a world without required keys is refused")

	# Older versions migrate step by step (v0 had no meta / saved_at).
	_write_raw(saves.slot_path("slot3"), JSON.stringify(
		{"schema_version": 0, "world": _world(7)}))
	var migrated: Dictionary = saves.load_game("slot3")
	_check(bool(migrated["ok"]) and int(migrated["schema_version"]) == SaveSystem.SCHEMA_VERSION,
		"v0 save migrates to the current version")
	_check(int(migrated["world"]["inventory"]["wood"]) == 7, "migrated world is intact")

	# Slot rules: autosave cannot be deleted, manual slots can.
	_check(bool(saves.save_game("auto", _world(3))["ok"]), "autosave slot saves")
	_check(not bool(saves.delete_slot("auto")["ok"]), "autosave slot cannot be deleted")
	_check(bool(saves.delete_slot("slot3")["ok"]), "manual slot can be deleted")
	_check(str(saves.load_game("slot3")["error"]) == "empty", "deleted slot is empty")
	_check(not bool(saves.save_game("slot9", _world(1))["ok"]), "unknown slot is refused")

	# Settings live apart from saves and survive loading a slot.
	_check(bool(saves.save_settings({"raid_enabled": false})["ok"]), "settings save")
	_check(bool(saves.load_game("auto")["ok"]), "autosave loads")
	_check(not bool(saves.load_settings().get("raid_enabled", true)),
		"loading a slot does not roll back settings")

	_cleanup()
	if _failures > 0:
		push_error("Save system tests failed: %d" % _failures)
		quit(1)
		return
	print("Save system (v1.13 appendix M) tests passed")
	quit(0)
