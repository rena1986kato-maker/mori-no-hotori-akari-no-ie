extends RefCounted
## First immigrant Mira scenario logic (spec appendix S):
## appearance, request, one-day stay, migration judgement and
## resident state as pure logic over plain dictionaries. Numbers
## and wording live in data/mira.json; the main controller owns
## movement, UI and timing.

const CONFIG_PATH := "res://data/mira.json"

var config: Dictionary = {}
var candidate: Dictionary = {}
var appearance: Dictionary = {}
var request: Dictionary = {}
var old_nails: Dictionary = {}
var messages: Dictionary = {}
var stay: Dictionary = {}
var migration: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("ミラのシナリオデータを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("ミラのシナリオデータの形式が正しくない")
		return false
	config = data
	candidate = data.get("candidate", {})
	appearance = data.get("appearance", {})
	request = data.get("request", {})
	old_nails = data.get("old_nails", {})
	messages = data.get("messages", {})
	stay = data.get("stay", {})
	migration = data.get("migration", {})
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func states() -> Array:
	return config.get("states", ["not_appeared"])


func state_label(state_id: String) -> String:
	return str(config.get("state_labels", {}).get(state_id, state_id))


func next_operation(state_id: String) -> String:
	return str(config.get("next_operations", {}).get(state_id, ""))


## Beast-trail entrance tile (south end of the initial area, S.1).
func appearance_tile() -> Vector2i:
	var tile: Array = appearance.get("tile", [39, 75])
	if tile.size() != 2:
		return Vector2i(39, 75)
	return Vector2i(int(tile[0]), int(tile[1]))


func request_items() -> Dictionary:
	return (request.get("items", {}) as Dictionary).duplicate(true)


func item_name(item_id: String) -> String:
	return str(request.get("item_names", {}).get(item_id, item_id))


## Default scenario state. `axe_sharpened` and `vacant_house_id`
## belong to S.3/S.4 (step 2) but are saved from now on (S.5).
func default_state() -> Dictionary:
	return {
		"state": "not_appeared",
		"appearance_notified": false,
		"stove_completed_day": -1,
		"appeared_day": -1,
		"pending_action": "",
		"pending_phase": "",
		"last_nail_check_day": -1,
		"axe_sharpened": false,
		"vacant_house_id": "",
		"request_done_day": -1,
		"stay_day": -1,
		"stay_ate": false,
		"invite_day": -1,
		"resident_day": -1,
	}


## Fill missing fields from the default (old saves without the
## immigrants section read as not_appeared, S.5) and validate the
## state name. Unknown extra fields are kept for later stages.
func normalize_state(saved: Variant) -> Dictionary:
	var result := default_state()
	if saved is Dictionary:
		for key in saved:
			result[key] = saved[key]
	if not states().has(str(result.get("state", ""))):
		result["state"] = "not_appeared"
	for key in ["stove_completed_day", "appeared_day", "last_nail_check_day",
			"request_done_day", "stay_day", "invite_day", "resident_day"]:
		result[key] = int(result.get(key, -1))
	result["appearance_notified"] = bool(result.get("appearance_notified", false))
	result["axe_sharpened"] = bool(result.get("axe_sharpened", false))
	result["stay_ate"] = bool(result.get("stay_ate", false))
	if not str(result.get("pending_action", "")) in ["visit", "deliver"]:
		result["pending_action"] = ""
		result["pending_phase"] = ""
	elif not str(result.get("pending_phase", "")) in ["waiting", "walking"]:
		result["pending_phase"] = "waiting"
	return result


func is_present(state: Dictionary) -> bool:
	return str(state.get("state", "not_appeared")) != "not_appeared"


## Absolute minute (total_day_index * 1440 + minute) at which Mira
## appears: the morning after the stove is finished, or spring
## day 5 morning, whichever comes first (S.1). The game starts on
## spring day 1 (total_day_index 0), so spring day 5 is index 4.
func appearance_absolute_minute(state: Dictionary) -> int:
	var fallback_day := int(appearance.get("fallback_day_of_season", 5)) - 1
	var due := fallback_day * 1440 \
		+ int(appearance.get("fallback_minute", 540))
	var stove_day := int(state.get("stove_completed_day", -1))
	if stove_day >= 0:
		var stove_due := (stove_day + 1) * 1440 \
			+ int(appearance.get("stove_next_morning_minute", 540))
		due = mini(due, stove_due)
	return due


func appearance_due(state: Dictionary, total_day_index: int,
		minute_of_day: int) -> bool:
	if str(state.get("state", "not_appeared")) != "not_appeared":
		return false
	return total_day_index * 1440 + minute_of_day \
		>= appearance_absolute_minute(state)


## Request progress rows for the candidate panel (S.2): required
## count and current count excluding reserved (locked) materials,
## plus the deficit a gather order would cover.
func request_rows(inventory: Dictionary, reserve: Dictionary) -> Array:
	var rows: Array = []
	var items := request_items()
	for item_id in items:
		var required := int(items[item_id])
		var current := maxi(int(inventory.get(str(item_id), 0))
			- int(reserve.get(str(item_id), 0)), 0)
		rows.append({
			"item_id": str(item_id),
			"name": item_name(str(item_id)),
			"required": required,
			"current": current,
			"deficit": maxi(required - current, 0),
		})
	return rows


func request_fulfilled(inventory: Dictionary, reserve: Dictionary) -> bool:
	for row in request_rows(inventory, reserve):
		if int(row["deficit"]) > 0:
			return false
	return true


## Old nails to put back around the hut next morning (S.2): while
## the request is open, inventory + unharvested nails must not drop
## below the request amount, so gathering can never dead-end.
func nail_replenishment(inventory_old_nails: int,
		unharvested_old_nails: int) -> int:
	var floor_total := int(old_nails.get("replenish_below_total", 3))
	return maxi(floor_total - inventory_old_nails
		- unharvested_old_nails, 0)


## One-day stay is due the morning after the request completes
## (S.3). Old saves in awaiting_one_day_stay without the day
## field start the stay on the next morning check.
func stay_due(state: Dictionary, total_day_index: int,
		minute_of_day: int) -> bool:
	if str(state.get("state", "")) != "awaiting_one_day_stay":
		return false
	if minute_of_day < int(stay.get("arrive_minute", 540)):
		return false
	return total_day_index > int(state.get("request_done_day", -1))


## Sharpened shared axe: felling speed multiplier, once only,
## whoever uses it (S.3, appendix F value in data/mira.json).
func axe_speed_multiplier(state: Dictionary) -> float:
	if bool(state.get("axe_sharpened", false)):
		return float(stay.get("axe_speed_multiplier", 1.2))
	return 1.0


## Migration judgement (S.4): a move-in-ready vacant house and a
## stove are required; food below residents x 3 only warns and
## never blocks. `missing` holds "house" / "stove" in that order.
func migration_check(has_house: bool, has_stove: bool,
		food: int, resident_count: int) -> Dictionary:
	var missing: Array[String] = []
	if not has_house:
		missing.append("house")
	if not has_stove:
		missing.append("stove")
	var food_needed := maxi(resident_count, 1) \
		* int(migration.get("food_per_resident", 3))
	return {
		"ready": missing.is_empty(),
		"missing": missing,
		"food_warning": food < food_needed,
		"food_needed": food_needed,
	}
