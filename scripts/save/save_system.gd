extends RefCounted
## Save data definition and read/write (spec v1.13, appendix M.4 / M.5 step 1).
##
## Slots are the autosave slot plus three manual slots. Each save is a
## versioned JSON document written atomically: the new data is written to a
## temporary file first, the previous file becomes the single ".bak"
## generation, and only then is the temporary file moved into place.
## Corrupt or unmigratable data is never deleted; load_game reports the
## problem and whether a readable backup exists. Global settings live in a
## separate file so loading a slot never rolls them back (appendix M.4).
##
## The title screen and slot picker (M.5 step 2) and the full world
## state wiring (step 3) live in the main controller and title screen.

const SCHEMA_VERSION := 1
const SLOT_IDS: Array[String] = ["auto", "slot1", "slot2", "slot3"]
const MANUAL_SLOT_IDS: Array[String] = ["slot1", "slot2", "slot3"]
const AUTOSAVE_SLOT := "auto"
const REQUIRED_WORLD_KEYS: Array[String] = ["clock", "inventory", "residents"]
const FORMAT_PATH := "res://data/save_format.json"

var base_dir: String

func _init(save_dir: String = "user://saves") -> void:
	base_dir = save_dir

func is_valid_slot(slot_id: String) -> bool:
	return slot_id in SLOT_IDS

func is_manual_slot(slot_id: String) -> bool:
	return slot_id in MANUAL_SLOT_IDS

func slot_path(slot_id: String) -> String:
	return base_dir.path_join(slot_id + ".json")

func backup_path(slot_id: String) -> String:
	return slot_path(slot_id) + ".bak"

func settings_path() -> String:
	return base_dir.path_join("settings.json")

## Save `world` into a slot. `meta` is display-only data for the slot
## picker; values that can be rebuilt from `world` (resident count, game
## date) are rebuilt here so the world always wins over stale meta (M.4).
## Returns {"ok": bool, "error": String, ...}.
func save_game(slot_id: String, world: Dictionary, meta: Dictionary = {}) -> Dictionary:
	if not is_valid_slot(slot_id):
		return _fail("invalid_slot")
	var missing := _missing_world_keys(world)
	if not missing.is_empty():
		return _fail("missing_keys", {"missing_keys": missing})
	var payload := {
		"schema_version": SCHEMA_VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"slot_id": slot_id,
		"meta": _rebuild_meta(world, meta),
		"world": world,
	}
	if not _write_json_atomic(slot_path(slot_id), payload):
		return _fail("write_failed")
	return {"ok": true, "error": "", "slot_id": slot_id, "saved_at": payload["saved_at"]}

## Load a slot. On failure the file is left untouched and the result says
## why ("empty", "corrupted", "missing_keys", "unsupported_version") and
## whether a readable ".bak" is available for restore_backup().
func load_game(slot_id: String) -> Dictionary:
	if not is_valid_slot(slot_id):
		return _fail("invalid_slot")
	var result := _read_save_file(slot_path(slot_id))
	result["slot_id"] = slot_id
	result["backup_available"] = _read_save_file(backup_path(slot_id)).get("ok", false)
	return result

## Replace a slot's data with its ".bak" generation, keeping the backup.
## Used for the "前の保存に戻す" choice when the main file is corrupt (M.4).
func restore_backup(slot_id: String) -> Dictionary:
	if not is_valid_slot(slot_id):
		return _fail("invalid_slot")
	var backup := _read_save_file(backup_path(slot_id))
	if not backup.get("ok", false):
		return _fail("no_backup", {"slot_id": slot_id})
	var dest := ProjectSettings.globalize_path(slot_path(slot_id))
	var source := ProjectSettings.globalize_path(backup_path(slot_id))
	if FileAccess.file_exists(slot_path(slot_id)):
		DirAccess.remove_absolute(dest)
	if DirAccess.copy_absolute(source, dest) != OK:
		return _fail("write_failed", {"slot_id": slot_id})
	return load_game(slot_id)

## Delete a manual slot and its backup. The autosave slot cannot be
## deleted (M.2). Callers must confirm with the player first.
func delete_slot(slot_id: String) -> Dictionary:
	if not is_valid_slot(slot_id):
		return _fail("invalid_slot")
	if not is_manual_slot(slot_id):
		return _fail("autosave_not_deletable")
	for path in [slot_path(slot_id), backup_path(slot_id)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return {"ok": true, "error": "", "slot_id": slot_id}

## Slot summaries in display order: autosave, slot1, slot2, slot3 (M.2).
func list_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for slot_id in SLOT_IDS:
		var result := load_game(slot_id)
		slots.append({
			"slot_id": slot_id,
			"exists": FileAccess.file_exists(slot_path(slot_id)),
			"ok": result.get("ok", false),
			"error": result.get("error", ""),
			"saved_at": result.get("saved_at", ""),
			"schema_version": result.get("schema_version", 0),
			"meta": result.get("meta", {}),
			"backup_available": result.get("backup_available", false),
			"migrated_from": result.get("migrated_from", -1),
		})
	return slots

## The most recently saved readable slot, for "つづきから" (M.1).
## Returns "" when no readable save exists.
func latest_slot_id() -> String:
	var best_id := ""
	var best_saved_at := ""
	for slot in list_slots():
		if slot["ok"] and str(slot["saved_at"]) > best_saved_at:
			best_saved_at = str(slot["saved_at"])
			best_id = str(slot["slot_id"])
	return best_id

## Global settings are stored apart from saves (M.4): loading any slot
## must not roll them back.
func save_settings(settings: Dictionary) -> Dictionary:
	if not _write_json_atomic(settings_path(), settings):
		return _fail("write_failed")
	return {"ok": true, "error": ""}

func load_settings() -> Dictionary:
	if not FileAccess.file_exists(settings_path()):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(settings_path()))
	return parsed if parsed is Dictionary else {}

func _read_save_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("empty")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return _fail("corrupted")
	var payload: Dictionary = parsed
	if not payload.has("schema_version") or not payload.get("world") is Dictionary:
		return _fail("corrupted")
	var version := int(payload["schema_version"])
	var original_version := version
	if version > SCHEMA_VERSION:
		return _fail("unsupported_version", {"schema_version": version})
	while version < SCHEMA_VERSION:
		payload = _migrate(payload, version)
		if payload.is_empty():
			return _fail("unsupported_version", {"schema_version": version})
		version = int(payload["schema_version"])
	var world: Dictionary = payload["world"]
	var missing := _missing_world_keys(world)
	if not missing.is_empty():
		return _fail("missing_keys", {"missing_keys": missing})
	return {
		"ok": true,
		"error": "",
		"schema_version": version,
		"saved_at": str(payload.get("saved_at", "")),
		"meta": _rebuild_meta(world, payload.get("meta", {})),
		"migrated_from": original_version if original_version < SCHEMA_VERSION else -1,
		"world": world,
	}

## One migration step, from `from_version` to the next. Returns {} when no
## migration path exists; the caller then reports the data as unloadable
## and leaves the file in place (M.4).
func _migrate(payload: Dictionary, from_version: int) -> Dictionary:
	match from_version:
		0:
			# v0 drafts had no meta / saved_at; both are rebuilt on load.
			var migrated := payload.duplicate(true)
			migrated["schema_version"] = 1
			if not migrated.has("meta"):
				migrated["meta"] = {}
			if not migrated.has("saved_at"):
				migrated["saved_at"] = ""
			return migrated
	return {}

func _missing_world_keys(world: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	for key in REQUIRED_WORLD_KEYS:
		if not world.has(key):
			missing.append(key)
	return missing

func _rebuild_meta(world: Dictionary, meta: Dictionary) -> Dictionary:
	var rebuilt := meta.duplicate(true) if meta is Dictionary else {}
	var residents = world.get("residents", [])
	rebuilt["resident_count"] = residents.size() if residents is Array else 0
	var clock: Dictionary = world.get("clock", {}) if world.get("clock") is Dictionary else {}
	for key in ["year", "season_index", "day_of_season", "minute_of_day"]:
		if clock.has(key):
			rebuilt[key] = clock[key]
	if not rebuilt.has("play_seconds"):
		rebuilt["play_seconds"] = 0
	return rebuilt

## Write JSON via a temporary file, keeping the previous file as the one
## ".bak" generation. On failure the previous file is restored.
func _write_json_atomic(path: String, data: Dictionary) -> bool:
	var dir_error := DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path(path.get_base_dir()))
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		return false
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	file.close()

	var dest := ProjectSettings.globalize_path(path)
	var temp := ProjectSettings.globalize_path(temp_path)
	var backup := ProjectSettings.globalize_path(path + ".bak")
	var had_previous := FileAccess.file_exists(path)
	if had_previous:
		if FileAccess.file_exists(path + ".bak"):
			DirAccess.remove_absolute(backup)
		if DirAccess.rename_absolute(dest, backup) != OK:
			DirAccess.remove_absolute(temp)
			return false
	if DirAccess.rename_absolute(temp, dest) != OK:
		if had_previous:
			DirAccess.rename_absolute(backup, dest)
		return false
	return true

func _fail(error: String, extra: Dictionary = {}) -> Dictionary:
	var result := {"ok": false, "error": error}
	result.merge(extra)
	return result
