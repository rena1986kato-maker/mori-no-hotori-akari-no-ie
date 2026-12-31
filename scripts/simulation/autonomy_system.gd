extends RefCounted
## Resident autonomy logic (spec appendix R, R.5 step 1): life-action
## thresholds, evening no-new-work rule and auto-craft planning as
## pure logic over plain dictionaries. Numbers and wording live in
## data/autonomy.json; the main controller owns movement and timing.

const CONFIG_PATH := "res://data/autonomy.json"

var config: Dictionary = {}
var life: Dictionary = {}
var auto_craft: Dictionary = {}
var messages: Dictionary = {}
var evening_from_minute: int = 1080


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("自律行動データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("自律行動データの形式が正しくない")
		return false
	config = data
	life = data.get("life", {})
	auto_craft = data.get("auto_craft", {})
	messages = data.get("messages", {})
	evening_from_minute = int(data.get("evening_no_new_work_from_minute", 1080))
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


## R.3: from 18:00 no new work (priorities 5-8) is started; urgent
## orders are the exception. Work already started may finish.
func evening_blocks_new_work(minute_of_day: int, urgent: bool = false) -> bool:
	return minute_of_day >= evening_from_minute and not urgent


func sleep_quality(place_kind: String) -> float:
	var qualities: Dictionary = life.get("sleep_quality", {})
	return float(qualities.get(place_kind, qualities.get("ground", 0.7)))


## Planks still missing for material-waiting ghosts, beyond the
## inventory (R.2). `remaining_list` holds each ghost's remaining
## materials dictionary.
func plank_deficit(remaining_list: Array, inventory: Dictionary) -> int:
	var needed := 0
	for remaining in remaining_list:
		if remaining is Dictionary:
			needed += int(remaining.get("plank", 0))
	return maxi(needed - int(inventory.get("plank", 0)), 0)


func _available(inventory: Dictionary, reserve: Dictionary, item_id: String) -> int:
	return int(inventory.get(item_id, 0)) - int(reserve.get(item_id, 0))


func _can_afford(costs: Dictionary, inventory: Dictionary, reserve: Dictionary) -> bool:
	for item_id in costs:
		if _available(inventory, reserve, str(item_id)) < int(costs[item_id]):
			return false
	return true


## Next auto-craft job for an idle resident (R.2): torches up to the
## stock target, then planks only for the ghost deficit. Reserved
## (locked) materials are never used. Returns {} when nothing to do.
func plan_auto_craft(inventory: Dictionary, remaining_list: Array,
		reserve: Dictionary = {}, enabled: bool = true) -> Dictionary:
	if not enabled:
		return {}
	if int(inventory.get("torch", 0)) < int(auto_craft.get("torch_stock_target", 3)):
		var torch_costs: Dictionary = auto_craft.get("torch_costs", {})
		if _can_afford(torch_costs, inventory, reserve):
			return {"item_id": "torch", "costs": torch_costs.duplicate(true)}
	if plank_deficit(remaining_list, inventory) > 0:
		var plank_costs: Dictionary = auto_craft.get("plank_costs", {})
		if _can_afford(plank_costs, inventory, reserve):
			return {"item_id": "plank", "costs": plank_costs.duplicate(true)}
	return {}


func craft_minutes() -> int:
	return int(auto_craft.get("craft_minutes", 30))


## --- R.5 step 2: leisure, reserve, conversation (pure logic) ---

func leisure_activities() -> Array:
	return config.get("leisure", {}).get("activities", [])


## Activities possible with the furniture present (R.3). An activity
## with no place_kinds (a walk) is always possible; a nap only when
## energy is below its ceiling, so a rested resident does other things.
func available_leisure(present_kinds: Array, energy: float = 100.0) -> Array:
	var result: Array = []
	for activity in leisure_activities():
		if not activity is Dictionary:
			continue
		if activity.has("max_energy") and energy >= float(activity["max_energy"]):
			continue
		var kinds: Array = activity.get("place_kinds", [])
		if kinds.is_empty():
			result.append(activity)
			continue
		for kind in kinds:
			if present_kinds.has(str(kind)):
				result.append(activity)
				break
	return result


## Rotate through the available activities so idle time varies
## instead of repeating one action; deterministic for tests.
func choose_leisure(present_kinds: Array, rotation: int, energy: float = 100.0) -> Dictionary:
	var options := available_leisure(present_kinds, energy)
	if options.is_empty():
		return {}
	return options[abs(rotation) % options.size()]


## One leisure session lasts 30-60 game minutes (R.3); the exact
## length rotates inside the activity's range.
func leisure_minutes(activity: Dictionary, rotation: int) -> int:
	var span: Array = activity.get("minutes", [30, 60])
	var low := int(span[0]) if span.size() > 0 else 30
	var high := int(span[1]) if span.size() > 1 else low
	if high <= low:
		return low
	return low + (abs(rotation) * 15) % (high - low + 1)


func leisure_bubble_interval_seconds() -> float:
	return float(config.get("leisure", {}).get("bubble_min_interval_seconds", 60))


func reserve_items() -> Array:
	return config.get("reserve", {}).get("items", [])


func clamp_reserve(amount: int) -> int:
	return clampi(amount, 0, int(config.get("reserve", {}).get("max", 99)))


## Conversation bubbles (3.4/R.3): only when another resident is
## within the radius, and at most once per cooldown per pair.
func can_converse(distance_tiles: float, last_absolute_minute: int,
		now_absolute_minute: int) -> bool:
	var conv: Dictionary = config.get("conversation", {})
	if distance_tiles > float(conv.get("radius_tiles", 3)):
		return false
	if last_absolute_minute < 0:
		return true
	return now_absolute_minute - last_absolute_minute \
		>= int(conv.get("cooldown_minutes", 120))


func conversation_line(rotation: int, partner_name: String) -> String:
	var lines: Array = config.get("conversation", {}).get("lines", [])
	if lines.is_empty():
		return ""
	return str(lines[abs(rotation) % lines.size()]).replace("{name}", partner_name)
