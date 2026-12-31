extends RefCounted
## First immigrant Mira scenario logic (spec appendix S, S.5 step 1):
## appearance timing, request amounts and save-state shape as pure
## logic over plain dictionaries. Numbers and wording live in
## data/mira.json; the main controller owns movement, UI and timing.
## One-day stay / migration / resident (S.3-S.4) arrive in step 2;
## their state names are already reserved here.

const CONFIG_PATH := "res://data/mira.json"

var config: Dictionary = {}
var candidate: Dictionary = {}
var appearance: Dictionary = {}
var request: Dictionary = {}
var old_nails: Dictionary = {}
var messages: Dictionary = {}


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
	for key in ["stove_completed_day", "appeared_day", "last_nail_check_day"]:
		result[key] = int(result.get(key, -1))
	result["appearance_notified"] = bool(result.get("appearance_notified", false))
	result["axe_sharpened"] = bool(result.get("axe_sharpened", false))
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
