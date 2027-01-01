extends RefCounted
## Raids (spec part 2 section 8, appendix V.3, implemented in
## V.5 step 2): deterministic scheduling, threat, defence total,
## outcome and loot as pure logic over plain dictionaries.
## Numbers and wording live in data/raids.json; the main
## controller owns timing, notifications, UI and applying damage.
## No resident ever dies, is badly hurt or leaves (V.3).

const CONFIG_PATH := "res://data/raids.json"

var config: Dictionary = {}
var schedule: Dictionary = {}
var defense_config: Dictionary = {}
var outcome_config: Dictionary = {}
var repair_config: Dictionary = {}
var messages: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("襲撃データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("襲撃データの形式が正しくない")
		return false
	config = data
	schedule = data.get("schedule", {})
	defense_config = data.get("defense", {})
	outcome_config = data.get("outcome", {})
	repair_config = data.get("repair", {})
	messages = data.get("messages", {})
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func item_name(item_id: String) -> String:
	return str(config.get("item_names", {}).get(item_id, item_id))


## Deterministic roll from the world seed and a salt (the raid
## count), so a reload never re-rolls the schedule (V.3).
func _roll(world_seed: int, salt: int, span: int) -> int:
	if span <= 1:
		return 0
	var x := (world_seed * 0x9E3779B1 + salt * 0x85EBCA6B \
		+ 0x27D4EB2F) & 0xFFFFFFFF
	x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF
	x = ((x ^ (x >> 12)) * 0x297A2D39) & 0xFFFFFFFF
	x = x ^ (x >> 15)
	return int(x % span)


## First raid of a world: in year 1 summer, threat 1 (V.3).
## Summer starts on day 28; the offset leaves days to prepare
## after the season turns, and the omen comes the day before.
func first_raid_day(world_seed: int) -> int:
	var start := int(schedule.get("first_raid_season_start_day", 28))
	var offset := int(schedule.get("first_raid_offset_min_days", 6)) \
		+ _roll(world_seed, 101,
			int(schedule.get("first_raid_offset_span_days", 8)))
	return start + offset


## Interval until the next raid, by the season the previous
## raid fell in (part 2 section 8.2: summer/winter about 14
## days, autumn about 10, year 2 onward 7-14).
func interval_days(world_seed: int, raid_count: int,
		year: int, season_id: String) -> int:
	var table: Dictionary = schedule.get("interval_days", {})
	var key := "year2_plus" if year >= 2 else season_id
	var range_data: Array = table.get(key, [7, 14])
	var low := int(range_data[0]) if range_data.size() > 0 else 7
	var high := int(range_data[1]) if range_data.size() > 1 else low
	return low + _roll(world_seed, 200 + raid_count,
		maxi(high - low + 1, 1))


## Threat for one raid. The first raid is always 1; later raids
## follow the season table, and from year 2 the cap follows the
## base's wealth so a small base never draws the strongest
## enemies (V.3). Wealth is stored items plus residents.
func threat_for(world_seed: int, raid_count: int, year: int,
		season_id: String, wealth: int) -> int:
	var table: Dictionary = schedule.get("threat", {})
	if raid_count <= 0:
		return int(table.get("first", 1))
	var key := "year2_plus" if year >= 2 else season_id
	var range_data: Array = table.get(key, [1, 1])
	var low := int(range_data[0]) if range_data.size() > 0 else 1
	var high := int(range_data[1]) if range_data.size() > 1 else low
	var threat := low + _roll(world_seed, 300 + raid_count,
		maxi(high - low + 1, 1))
	if year >= 2:
		var cap := high
		for row in table.get("wealth_cap_thresholds", []):
			if wealth >= int(row.get("min_wealth", 0)):
				cap = int(row.get("cap", high))
				break
		threat = mini(threat, cap)
	return maxi(threat, 1)


## Minute of the night the raid arrives, 0:00-4:00 (V.3).
func raid_minute(world_seed: int, raid_count: int) -> int:
	return int(schedule.get("raid_minute_min", 0)) \
		+ _roll(world_seed, 400 + raid_count,
			int(schedule.get("raid_minute_span", 241)))


func omen_minute() -> int:
	return int(schedule.get("omen_minute", 1080))


func report_minute() -> int:
	return int(schedule.get("report_minute", 360))


## Defence total and its breakdown (part 2 section 8.3).
## Context keys: fence_count, fence_enclosed, campfire_present,
## firewood_available, ward_lamp_count, watchtower_present,
## residents (including Gard), dog_present, solo_path.
## On the solo path equipment defence counts x1.5 (section
## 11.1); people and the dog are not equipment.
func defense_breakdown(context: Dictionary) -> Dictionary:
	var fence := 0.0
	if int(context.get("fence_count", 0)) > 0:
		fence = float(defense_config.get(
			"fence_enclosed" if bool(context.get("fence_enclosed", false))
			else "fence_partial", 1.0))
	var campfire := 0.0
	var firewood_needed := int(defense_config.get(
		"campfire_firewood_count", 2))
	if bool(context.get("campfire_present", false)) \
			and int(context.get("firewood_available", 0)) \
				>= firewood_needed:
		campfire = float(defense_config.get("campfire", 1.0))
	var ward_lamp := minf(
		float(int(context.get("ward_lamp_count", 0))) \
			* float(defense_config.get("ward_lamp_each", 2.0)),
		float(defense_config.get("ward_lamp_cap", 2.0)))
	var watchtower := float(defense_config.get("watchtower", 1.0)) \
		if bool(context.get("watchtower_present", false)) else 0.0
	var equipment := fence + campfire + ward_lamp + watchtower
	var solo := bool(context.get("solo_path", false))
	if solo:
		equipment *= float(defense_config.get(
			"solo_equipment_multiplier", 1.5))
	var residents := maxi(int(context.get("residents", 1)), 1)
	var people := float(defense_config.get("protagonist", 1.0)) \
		+ float(residents - 1) \
			* float(defense_config.get("resident_each", 0.5))
	var dog := float(defense_config.get("dog", 1.0)) \
		if bool(context.get("dog_present", false)) else 0.0
	return {
		"fence": fence,
		"campfire": campfire,
		"ward_lamp": ward_lamp,
		"watchtower": watchtower,
		"equipment": equipment,
		"people": people,
		"dog": dog,
		"solo_path": solo,
		"total": equipment + people + dog,
	}


## Outcome from defence minus threat (part 2 section 8.4).
## Defence moves in half steps (residents), so the table's
## 0 row covers the in-between values: at least +1 is a full
## defence, at most -1 is damage, anything between is a
## skirmish.
func outcome_for(defense_total: float, threat: int) -> String:
	var diff := defense_total - float(threat)
	if diff >= float(outcome_config.get("full_min_diff", 1.0)):
		return "full"
	if diff <= float(outcome_config.get("damage_max_diff", -1.0)):
		return "damage"
	return "skirmish"


## Items taken in a skirmish without a fence to break (food
## first, at most 5) or in a damaging raid (food first, then
## materials, at most 15). Reserved stock is never taken and
## the choice is deterministic in table order (V.3). Returns
## item_id -> count; the caller applies it to the inventory.
func loot_for(outcome: String, inventory: Dictionary,
		reserve: Dictionary) -> Dictionary:
	var cap := 0
	var pools: Array = []
	if outcome == "skirmish":
		cap = int(outcome_config.get("skirmish_food_max", 5))
		pools = [outcome_config.get("food_items", [])]
	elif outcome == "damage":
		cap = int(outcome_config.get("damage_loot_max", 15))
		pools = [outcome_config.get("food_items", []),
			outcome_config.get("material_items", [])]
	var loot: Dictionary = {}
	var taken := 0
	for pool in pools:
		for item_id in pool:
			if taken >= cap:
				return loot
			var available := int(inventory.get(str(item_id), 0)) \
				- int(reserve.get(str(item_id), 0))
			var count := mini(maxi(available, 0), cap - taken)
			if count > 0:
				loot[str(item_id)] = count
				taken += count
	return loot


func fences_broken_for(outcome: String, fence_count: int) -> int:
	if outcome == "skirmish":
		return mini(int(outcome_config.get(
			"skirmish_fences_broken", 1)), maxi(fence_count, 0))
	if outcome == "damage":
		return mini(int(outcome_config.get(
			"damage_fences_broken", 2)), maxi(fence_count, 0))
	return 0


func repair_costs() -> Dictionary:
	return repair_config.get("costs", {}).duplicate(true)


func repair_minutes() -> int:
	return int(repair_config.get("minutes", 60))


func repair_start_minute() -> int:
	return int(repair_config.get("start_minute", 360))
