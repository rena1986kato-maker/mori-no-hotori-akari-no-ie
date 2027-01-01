extends RefCounted
## Exploration (spec part 2 section 9, appendix V.4, implemented
## in V.5 step 3): danger levels, preparation and deterministic
## discoveries as pure logic over plain dictionaries. Numbers and
## wording live in data/exploration.json; the main controller owns
## timing, the map UI, consumption and the report. Nobody ever
## dies, goes missing or loses carried items (V.4).

const CONFIG_PATH := "res://data/exploration.json"

var config: Dictionary = {}
var rules: Dictionary = {}
var kinds: Dictionary = {}
var messages: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("探索データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("探索データの形式が正しくない")
		return false
	config = data
	rules = data.get("rules", {})
	kinds = data.get("kinds", {})
	messages = data.get("messages", {})
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func item_name(item_id: String) -> String:
	return str(config.get("item_names", {}).get(item_id, item_id))


func is_explorable(kind_id: String) -> bool:
	return kinds.has(kind_id)


func danger_for(kind_id: String) -> int:
	return int(kinds.get(kind_id, {}).get("danger", 0))


func onsite_minutes() -> int:
	return int(rules.get("onsite_minutes", 120))


func carry_capacity() -> int:
	return int(rules.get("carry_capacity", 5))


## Preparation from what is actually at hand (reserve excluded by
## the caller). Food and a torch are consumed on departure; a
## lantern or ward lamp is a reusable light, and rope / herbs are
## carried and brought back (V.4).
func preparation(kind_id: String, available: Dictionary,
		ward_lamp_count: int) -> Dictionary:
	var food_item := ""
	for item_id in rules.get("food_items", []):
		if int(available.get(str(item_id), 0)) >= int(
				rules.get("food_count", 1)):
			food_item = str(item_id)
			break
	var reusable_light := ward_lamp_count > 0
	for item_id in rules.get("reusable_light_items", []):
		if int(available.get(str(item_id), 0)) > 0:
			reusable_light = true
	var torch_item := str(rules.get("light_item", "torch"))
	var has_torch := int(available.get(torch_item, 0)) > 0
	var rope_item := str(rules.get("rope_item", "rope"))
	var has_rope := int(available.get(rope_item, 0)) > 0
	var has_herb := false
	for item_id in rules.get("herb_items", []):
		if int(available.get(str(item_id), 0)) > 0:
			has_herb = true
	var prep := {
		"food_item": food_item,
		"has_food": not food_item.is_empty(),
		"has_light": reusable_light or has_torch,
		"reusable_light": reusable_light,
		"ward_light": ward_lamp_count > 0,
		"consume_torch": has_torch and not reusable_light,
		"has_rope": has_rope,
		"has_herb": has_herb,
	}
	prep["missing"] = missing_preparation(kind_id, prep)
	return prep


## Missing preparation in display order. Required items for the
## area kind come first in the list the player reads, but every
## gap is shown and none of them blocks departure (V.4).
func missing_preparation(kind_id: String, prep: Dictionary) -> Array:
	var missing: Array = []
	if not bool(prep.get("has_food", false)):
		missing.append("food")
	if not bool(prep.get("has_light", false)):
		missing.append("light")
	if not bool(prep.get("has_rope", false)):
		missing.append("rope")
	if not bool(prep.get("has_herb", false)):
		missing.append("herb")
	return missing


func missing_text(prep: Dictionary) -> String:
	var names: Array[String] = []
	for key in prep.get("missing", []):
		names.append(message("missing_" + str(key), str(key)))
	return "・".join(names)


## Whether the explorer can go deep: required preparation for the
## kind is met, and danger 3 needs a companion (village path) or
## full equipment - ward lamp, rope and herbs (alone path, 9.3).
## Gard alone handles danger 2 (former soldier).
func can_go_deep(kind_id: String, prep: Dictionary,
		residents: int) -> bool:
	for required in kinds.get(kind_id, {}).get("requires", []):
		if str(required) == "light" \
				and not bool(prep.get("has_light", false)):
			return false
		if str(required) == "rope" \
				and not bool(prep.get("has_rope", false)):
			return false
	if danger_for(kind_id) <= int(rules.get("solo_max_danger", 2)):
		return true
	if residents >= 2:
		return true
	return bool(prep.get("ward_light", false)) \
		and bool(prep.get("has_rope", false)) \
		and bool(prep.get("has_herb", false))


## Deterministic roll from the world seed and a salt (the
## exploration count and node), so a reload never re-rolls what
## was found (V.4).
func _roll(world_seed: int, salt: int, span: int) -> int:
	if span <= 1:
		return 0
	var x := (world_seed * 0x9E3779B1 + salt * 0x85EBCA6B \
		+ 0x27D4EB2F) & 0xFFFFFFFF
	x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF
	x = ((x ^ (x >> 12)) * 0x297A2D39) & 0xFFFFFFFF
	x = x ^ (x >> 15)
	return int(x % span)


func _node_salt(node_id: String) -> int:
	var salt := 0
	for i in range(node_id.length()):
		salt = (salt * 31 + node_id.unicode_at(i)) & 0xFFFF
	return salt


## What one trip brings home: the deep table when preparation and
## danger allow it, the entrance table otherwise; missing food
## trims the haul. Capped by the carry capacity (V.4).
func discoveries(kind_id: String, prep: Dictionary, residents: int,
		world_seed: int, exploration_count: int,
		node_id: String) -> Dictionary:
	var deep := can_go_deep(kind_id, prep, residents)
	var table: Array = kinds.get(kind_id, {}).get(
		"deep" if deep else "entrance", [])
	var count := int(rules.get("deep_count_base", 2)) \
		+ danger_for(kind_id) if deep \
		else int(rules.get("entrance_count", 2))
	if not bool(prep.get("has_food", false)):
		count -= int(rules.get("no_food_count_penalty", 1))
	count = clampi(count, int(rules.get("min_count", 1)),
		carry_capacity())
	var items: Dictionary = {}
	if table.is_empty():
		return {"deep": deep, "items": items, "count": 0}
	var salt := exploration_count * 1009 + _node_salt(node_id)
	for i in range(count):
		var item_id := str(table[_roll(world_seed,
			salt + i * 37, table.size())])
		items[item_id] = int(items.get(item_id, 0)) + 1
	return {"deep": deep, "items": items, "count": count}
