extends RefCounted
## Travelers (spec appendix L / T.4-T.5): six groups visiting one
## at a time, deterministic spacing saved in the state so a reload
## cannot redraw it, rotation with Elma/Sana timing guarantees.
## Numbers and wording live in data/travelers.json; the main
## controller owns UI, timing and applying dinners/thanks/letters.

const CONFIG_PATH := "res://data/travelers.json"
const DAYS_PER_SEASON := 28
## Rita visit days, mirrored only to shift a traveler arrival off
## them (T.4); merchant_rita.json stays canonical for her visits.
const RITA_FIRST_DAY := 2
const RITA_INTERVAL_DAYS := 7

var config: Dictionary = {}
var rules: Dictionary = {}
var messages: Dictionary = {}
var groups: Array = []


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("旅人のデータを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("旅人のデータの形式が正しくない")
		return false
	config = data
	rules = data.get("rules", {})
	messages = data.get("messages", {})
	groups = data.get("groups", [])
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func group_row(group_id: String) -> Dictionary:
	for group in groups:
		if str(group.get("id", "")) == group_id:
			return group
	return {}


func group_ids() -> Array:
	var ids: Array = []
	for group in groups:
		ids.append(str(group.get("id", "")))
	return ids


func stay_nights(group_id: String) -> int:
	return maxi(int(group_row(group_id).get("stay_nights", 1)), 1)


func arrive_minute() -> int:
	return int(rules.get("arrive_minute", 600))


func choose_deadline_minute() -> int:
	return int(rules.get("choose_deadline_minute", 1080))


func dinner_minute() -> int:
	return int(rules.get("dinner_minute", 1020))


func thanks_minute() -> int:
	return int(rules.get("thanks_minute", 1020))


func depart_minute() -> int:
	return int(rules.get("depart_minute", 540))


func bento_start_minute() -> int:
	return int(rules.get("bento_start_minute", 360))


func cell() -> Vector2i:
	var tile: Array = rules.get("cell", [39, 75])
	if tile.size() != 2:
		return Vector2i(39, 75)
	return Vector2i(int(tile[0]), int(tile[1]))


func season_index_of(total_day_index: int) -> int:
	return int(total_day_index / DAYS_PER_SEASON) % 4


func is_rita_visit_day(total_day_index: int) -> bool:
	if total_day_index < RITA_FIRST_DAY:
		return false
	return (total_day_index - RITA_FIRST_DAY) % RITA_INTERVAL_DAYS == 0


## Deterministic spacing (L.1): 5-9 days, 7-11 in winter, derived
## from the arrival day and visit count so it is stable across
## saves; the controller stores the resulting day in the state.
func interval_days(arrival_day: int, visit_total: int) -> int:
	var winter := season_index_of(arrival_day) == 3
	var low := int(rules.get("winter_interval_min_days", 7)) \
		if winter else int(rules.get("interval_min_days", 5))
	var high := int(rules.get("winter_interval_max_days", 11)) \
		if winter else int(rules.get("interval_max_days", 9))
	var span := maxi(high - low + 1, 1)
	var seed_value := absi(arrival_day * 31 + visit_total * 17 + 7)
	return low + seed_value % span


## Next arrival day after one on `arrival_day`, shifted off Rita's
## visit days (T.4).
func next_arrival_day(arrival_day: int, visit_total: int) -> int:
	var day := arrival_day + interval_days(arrival_day, visit_total)
	while is_rita_visit_day(day):
		day += 1
	return day


## Pick the group for an arrival on `day` (L.1): groups not yet
## welcomed in this rotation first, Elma only from spring day 14
## and guaranteed by summer day 7, Sana guaranteed in the first
## 14 days of year-2 spring. Deterministic in day + visit total.
func choose_group(day: int, cycle_done: Array,
		welcomed_counts: Dictionary, visit_total: int) -> String:
	var elma_guarantee := int(rules.get("elma_guarantee_day_index", 34))
	if day >= elma_guarantee \
			and int(welcomed_counts.get("elma", 0)) == 0 \
			and not cycle_done.has("elma"):
		return "elma"
	var sana_start := int(rules.get(
		"sana_guarantee_start_day_index", 112))
	if day >= sana_start \
			and int(welcomed_counts.get("sana", 0)) == 0 \
			and not cycle_done.has("sana"):
		return "sana"
	var candidates: Array = []
	for group_id in group_ids():
		if cycle_done.has(group_id):
			continue
		if group_id == "elma" and day < int(rules.get(
				"elma_earliest_day_index", 13)):
			continue
		candidates.append(group_id)
	if candidates.is_empty():
		for group_id in group_ids():
			if group_id == "elma" and day < int(rules.get(
					"elma_earliest_day_index", 13)):
				continue
			candidates.append(group_id)
	# Sana comes readily in spring and autumn (L.1): keep her in
	# the draw then, hold her back in summer/winter while others
	# remain, without ever removing her from the rotation.
	var season := season_index_of(day)
	if candidates.size() > 1 and candidates.has("sana") \
			and season != 0 and season != 2:
		candidates.erase("sana")
	if candidates.is_empty():
		return "finn"
	var seed_value := absi(day * 13 + visit_total * 29 + 3)
	return str(candidates[seed_value % candidates.size()])


## Default traveler state (T.6). The first visit is Finn on
## spring day 7 (index 6); after that the next day and group are
## always stored here, never redrawn on load.
func default_state() -> Dictionary:
	return {
		"next_visit_day": int(rules.get("first_day_index", 6)),
		"next_group_id": str(rules.get("first_group_id", "finn")),
		"visit_total": 0,
		"cycle_done": [],
		"welcomed_counts": {},
		"learned": {},
		"current": {},
		"pending_letters": [],
		"reply_pending_group_id": "",
		"letters_received": 0,
	}


## Fill missing fields from the default (old saves carry an empty
## travelers section) and keep unknown fields for later stages.
func normalize_state(saved: Variant) -> Dictionary:
	var result := default_state()
	if saved is Dictionary:
		for key in saved:
			result[key] = saved[key]
	result["next_visit_day"] = int(result.get("next_visit_day",
		default_state()["next_visit_day"]))
	result["visit_total"] = int(result.get("visit_total", 0))
	result["letters_received"] = int(result.get("letters_received", 0))
	if not result.get("cycle_done") is Array:
		result["cycle_done"] = []
	if not result.get("welcomed_counts") is Dictionary:
		result["welcomed_counts"] = {}
	if not result.get("learned") is Dictionary:
		result["learned"] = {}
	if not result.get("current") is Dictionary:
		result["current"] = {}
	if not result.get("pending_letters") is Array:
		result["pending_letters"] = []
	return result
