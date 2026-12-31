extends RefCounted
## Notification list logic (spec appendix N.2, building on appendix C):
## quiet stacking at the screen edge, no sound or blinking. Pure logic so
## it can be tested headless; the HUD only renders entries().

const CONFIG_PATH := "res://data/ui.json"

var max_stored: int = 20
var max_visible: int = 5
var dedupe_same_day: bool = true

var _entries: Array[Dictionary] = []
var _next_id: int = 1


static func load_config() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	return parsed if parsed is Dictionary else {}


func _init() -> void:
	var config: Dictionary = load_config().get("notifications", {})
	max_stored = int(config.get("max_stored", max_stored))
	max_visible = int(config.get("max_visible", max_visible))
	dedupe_same_day = bool(config.get("dedupe_same_day", dedupe_same_day))


## Adds a notification. Returns the entry id, or -1 when the same
## kind+text was already reported on the same game day (appendix F:
## the same shortage is reported at most once a day). Important
## notifications are never deduped and never evicted by newer ones.
func add(kind: String, text: String, day_index: int, minute_of_day: int, actions: Array = []) -> int:
	if dedupe_same_day and kind != "important":
		for entry in _entries:
			if entry["kind"] == kind and entry["text"] == text \
					and int(entry["day_index"]) == day_index:
				return -1
	var entry := {
		"id": _next_id,
		"kind": kind,
		"text": text,
		"day_index": day_index,
		"minute_of_day": minute_of_day,
		"actions": actions.duplicate(true),
	}
	_next_id += 1
	_entries.push_front(entry)
	_trim()
	return int(entry["id"])


func _trim() -> void:
	while _entries.size() > max_stored:
		# Evict the oldest non-important entry first.
		var removed := false
		for i in range(_entries.size() - 1, -1, -1):
			if _entries[i]["kind"] != "important":
				_entries.remove_at(i)
				removed = true
				break
		if not removed:
			_entries.pop_back()


func dismiss(entry_id: int) -> bool:
	for i in _entries.size():
		if int(_entries[i]["id"]) == entry_id:
			_entries.remove_at(i)
			return true
	return false


func clear() -> void:
	_entries.clear()


## Newest first, capped at max_visible for display.
func visible_entries() -> Array[Dictionary]:
	return _entries.slice(0, mini(max_visible, _entries.size()))


func count() -> int:
	return _entries.size()


static func time_text(entry: Dictionary) -> String:
	var minute := int(entry.get("minute_of_day", 0))
	return "%d:%02d" % [minute / 60, minute % 60]
