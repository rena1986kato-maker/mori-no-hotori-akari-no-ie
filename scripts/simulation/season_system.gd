extends RefCounted
## Seasons, weather and feature unlocks (spec appendix V.1/V.2,
## implemented in V.5 step 1): calendar from the cumulative day
## count, deterministic daily weather from the world seed,
## seasonal work / gather / crop multipliers, seasonal events and
## the unlock table as pure logic over plain dictionaries.
## Numbers and wording live in data/seasons.json; the main
## controller owns timing, notifications and UI.

const CONFIG_PATH := "res://data/seasons.json"

var config: Dictionary = {}
var calendar_config: Dictionary = {}
var weather_config: Dictionary = {}
var messages: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("季節データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("季節データの形式が正しくない")
		return false
	config = data
	calendar_config = data.get("calendar", {})
	weather_config = data.get("weather", {})
	messages = data.get("messages", {})
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func days_per_season() -> int:
	return maxi(int(calendar_config.get("days_per_season", 28)), 1)


func seasons() -> Array:
	return calendar_config.get("seasons", [])


func season_data(season_index: int) -> Dictionary:
	var list := seasons()
	if list.is_empty():
		return {}
	return list[clampi(season_index, 0, list.size() - 1)]


## Calendar for a cumulative day index (day 0 = year 1, spring 1).
func calendar(total_day_index: int) -> Dictionary:
	var day := maxi(total_day_index, 0)
	var per_season := days_per_season()
	var season_count := maxi(seasons().size(), 1)
	var season_index := (day / per_season) % season_count
	var data := season_data(season_index)
	var year := day / (per_season * season_count) + 1
	var day_of_season := day % per_season + 1
	return {
		"year": year,
		"season_index": season_index,
		"season_id": str(data.get("id", "")),
		"season_name": str(data.get("name", "")),
		"day_of_season": day_of_season,
		"date_text": "%d年目 %s %d日目" % [
			year, str(data.get("name", "")), day_of_season],
	}


func is_dark(season_index: int, minute_of_day: int) -> bool:
	var data := season_data(season_index)
	return minute_of_day < int(data.get("sunrise_minute", 330)) \
		or minute_of_day >= int(data.get("sunset_minute", 1110))


## Deterministic 0..99 roll from the world seed and the day, so a
## reload never re-rolls the weather (appendix V.1). Integer mix
## (splitmix-style) with explicit masking; no RNG state is kept.
func _roll_percent(world_seed: int, total_day_index: int) -> int:
	var x := (world_seed * 0x9E3779B1 + total_day_index * 0x85EBCA6B \
		+ 0x27D4EB2F) & 0xFFFFFFFF
	x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF
	x = ((x ^ (x >> 12)) * 0x297A2D39) & 0xFFFFFFFF
	x = x ^ (x >> 15)
	return int(x % 100)


## Weather type id for one day. Rates are appendix V.1 / part 2
## section 1.3; winter rain is shown as snow.
func weather_for_day(world_seed: int, total_day_index: int) -> String:
	var cal := calendar(total_day_index)
	var rates: Dictionary = weather_config.get("rates_percent", {})
	var table: Dictionary = rates.get(
		"winter" if str(cal["season_id"]) == "winter" else "normal", {})
	var roll := _roll_percent(world_seed, total_day_index)
	var cumulative := 0
	for weather_id in ["clear", "cloudy", "rain", "snow", "storm"]:
		cumulative += int(table.get(weather_id, 0))
		if roll < cumulative:
			if weather_id == "rain" \
					and str(cal["season_id"]) == "winter":
				return "snow"
			return weather_id
	return "clear"


func weather_data(weather_id: String) -> Dictionary:
	return weather_config.get("types", {}).get(weather_id, {})


func weather_name(weather_id: String) -> String:
	return str(weather_data(weather_id).get("name", weather_id))


func forecast_minute() -> int:
	return int(weather_config.get("forecast_minute", 1080))


func default_seed() -> int:
	return int(weather_config.get("default_seed", 20261230))


## Outdoor work speed: weather first (storm stops outdoor work),
## then darkness unless near a fire / light (appendix V.1).
func work_multiplier(weather_id: String, season_index: int,
		minute_of_day: int, near_light: bool) -> float:
	var multiplier := float(
		weather_data(weather_id).get("work_multiplier", 1.0))
	if multiplier <= 0.0:
		return 0.0
	if is_dark(season_index, minute_of_day) and not near_light:
		multiplier *= float(config.get("darkness", {}).get(
			"work_multiplier", 0.7))
	return multiplier


func movement_multiplier(weather_id: String) -> float:
	return float(weather_data(weather_id).get(
		"movement_multiplier", 1.0))


## Cold increase speed: season and weather, halved by winter
## clothes (part 2 section 4, appendix V.2 winter handwork).
func cold_multiplier(weather_id: String, season_index: int,
		has_winter_clothes: bool) -> float:
	var multiplier := float(season_data(season_index).get(
		"cold_multiplier", 1.0)) \
		* float(weather_data(weather_id).get("cold_multiplier", 1.0))
	if has_winter_clothes:
		multiplier *= 0.5
	return multiplier


func gather_multiplier(season_index: int, item_id: String) -> float:
	var data := season_data(season_index)
	var multiplier := float(data.get("gather_multiplier", 1.0))
	var per_item: Dictionary = data.get("item_gather_multipliers", {})
	if per_item.has(item_id):
		multiplier *= float(per_item[item_id])
	return multiplier


## Crop growth speed by season; winter stops growth without
## withering (appendix J / V.1). Connected when crops land.
func crop_growth_multiplier(season_index: int) -> float:
	return float(season_data(season_index).get(
		"crop_growth_multiplier", 1.0))


func event_for_day(total_day_index: int) -> Dictionary:
	var cal := calendar(total_day_index)
	for entry in config.get("events", []):
		if str(entry.get("season", "")) == str(cal["season_id"]) \
				and int(entry.get("day_of_season", 0)) \
				== int(cal["day_of_season"]):
			return entry
	return {}


func unlock_entries() -> Array:
	return config.get("unlocks", [])


func unlock_entry(unlock_id: String) -> Dictionary:
	for entry in unlock_entries():
		if str(entry.get("id", "")) == unlock_id:
			return entry
	return {}


func locked_reason(unlock_id: String) -> String:
	return str(unlock_entry(unlock_id).get("locked_reason", ""))


## Whether one unlock condition is met. Context keys: total_day,
## residents, buildings, vacant_house_ready, yona_resident.
## Conditions stay single-axis (day count or one action, V.2);
## new crops may come early in winter once Yona has moved in.
func unlock_due(entry: Dictionary, context: Dictionary) -> bool:
	var condition: Dictionary = entry.get("condition", {})
	match str(condition.get("type", "")):
		"total_day":
			return int(context.get("total_day", 0)) \
				>= int(condition.get("day", 0))
		"vacant_house":
			return bool(context.get("vacant_house_ready", false))
		"residents":
			return int(context.get("residents", 1)) \
				>= int(condition.get("count", 0))
		"buildings":
			return int(context.get("buildings", 0)) \
				>= int(condition.get("count", 0))
		"new_crops":
			if int(context.get("total_day", 0)) \
					>= int(condition.get("day", 0)):
				return true
			return bool(context.get("yona_resident", false)) \
				and int(context.get("total_day", 0)) \
				>= int(condition.get("early_day", 0))
	return false
