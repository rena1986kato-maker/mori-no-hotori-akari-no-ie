extends RefCounted
## Loader for the specification data added from the detailed spec v1.11
## (docs/森のほとり、灯りの家_詳細仕様書_v1.11.md, appendices F-K).
## These definitions are data-only for now: loading them does not change
## any M1-M4 gameplay behaviour.

const PATHS := {
	"tools": "res://data/tools.json",
	"buildings_furniture": "res://data/buildings_furniture.json",
	"crops": "res://data/crops.json",
	"merchant_rita": "res://data/merchant_rita.json",
	"immigrants": "res://data/immigrants.json",
	"areas": "res://data/areas.json",
}

var _data: Dictionary = {}

func load_all() -> bool:
	_data.clear()
	for key in PATHS:
		var parsed := _load_json(PATHS[key])
		if parsed.is_empty():
			return false
		_data[key] = parsed
	return true

func _load_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("仕様データを開けない: " + path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("仕様データの形式が正しくない: " + path)
		return {}
	return parsed

func get_section(key: String) -> Dictionary:
	return _data.get(key, {})

func get_rules(key: String) -> Dictionary:
	return get_section(key).get("rules", {})

## Find one entry by id in a list field (tools / items / crops / immigrants / buy / sell).
func find_by_id(section: String, list_field: String, entry_id: String) -> Dictionary:
	for entry in get_section(section).get(list_field, []):
		if str(entry.get("id", "")) == entry_id:
			return entry
	return {}

func get_tool(tool_id: String) -> Dictionary:
	return find_by_id("tools", "tools", tool_id)

func get_building_or_furniture(item_id: String) -> Dictionary:
	return find_by_id("buildings_furniture", "items", item_id)

func get_crop(crop_id: String) -> Dictionary:
	return find_by_id("crops", "crops", crop_id)

func get_immigrant(immigrant_id: String) -> Dictionary:
	return find_by_id("immigrants", "immigrants", immigrant_id)

## One-way travel minutes from the base (Appendix G.3).
## Snow makes travel 1.25x; the signpost shortcut saves 30 minutes
## at distance 2 or more once unlocked.
func travel_minutes(distance: int, snow: bool = false, shortcut: bool = false) -> int:
	var rules := get_rules("areas")
	var table: Dictionary = rules.get("one_way_minutes_by_distance", {})
	var minutes := int(table.get(str(distance), 0))
	if minutes == 0:
		return 0
	var shortcut_rules: Dictionary = rules.get("shortcut", {})
	if shortcut and distance >= int(shortcut_rules.get("applies_from_distance", 2)):
		minutes -= int(shortcut_rules.get("saving_minutes", 30))
	if snow:
		minutes = int(ceil(minutes * float(rules.get("snow_travel_multiplier", 1.25))))
	return minutes
