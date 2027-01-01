extends RefCounted
## Immigrant candidates beyond Mira (spec appendix U.3 / H):
## candidate slots tied to move-in-ready vacant houses, rumors
## presenting at most two candidates, invite / meeting / request,
## one-day stay and migration judgement (U.5 step 3) as pure logic
## over plain dictionaries. Numbers and wording live in
## data/immigrants.json; the main controller owns timing,
## movement and UI.

const CONFIG_PATH := "res://data/immigrants.json"

var config: Dictionary = {}
var rules: Dictionary = {}
var candidates: Array = []
var messages: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("移民候補データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("移民候補データの形式が正しくない")
		return false
	config = data
	rules = data.get("rules", {})
	candidates = data.get("immigrants", [])
	messages = data.get("messages", {})
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func candidate_data(candidate_id: String) -> Dictionary:
	for entry in candidates:
		if str(entry.get("id", "")) == candidate_id:
			return entry
	return {}


## Candidates handled here: everyone except the fixed first
## immigrant Mira, who keeps her own scenario (appendix S).
func candidate_ids() -> Array[String]:
	var ids: Array[String] = []
	var fixed := str(rules.get("first_immigrant_fixed", "mira"))
	for entry in candidates:
		var candidate_id := str(entry.get("id", ""))
		if not candidate_id.is_empty() and candidate_id != fixed:
			ids.append(candidate_id)
	return ids


func state_label(state_id: String) -> String:
	return str(config.get("state_labels", {}).get(state_id, state_id))


func next_operation(state_id: String) -> String:
	return str(config.get("next_operations", {}).get(state_id, ""))


func item_name(item_id: String) -> String:
	return str(config.get("item_names", {}).get(item_id, item_id))


func facility_label(facility_id: String) -> String:
	return str(config.get("facility_labels", {}).get(
		facility_id, facility_id))


func presented_max() -> int:
	return int(rules.get("candidates_presented_per_vacant_house", 2))


func max_concurrent() -> int:
	return int(rules.get("max_concurrent_scenarios", 2))


func rumor_minute() -> int:
	return int(rules.get("rumor_minute", 360))


func field_work_minutes() -> int:
	return int(rules.get("field_work_minutes", 240))


func meeting_minutes() -> int:
	return int(rules.get("meeting_minutes", 30))


func deliver_minutes() -> int:
	return int(rules.get("deliver_minutes", 30))


func stay_arrive_minute() -> int:
	return int(rules.get("stay_arrive_minute", 540))


func stay_meal_minute() -> int:
	return int(rules.get("stay_meal_minute", 720))


func stay_leave_minute() -> int:
	return int(rules.get("stay_leave_minute", 1080))


func migration_judge_minute() -> int:
	return int(rules.get("migration_judge_minute", 540))


func default_candidate_state() -> Dictionary:
	return {
		"state": "",
		"house_id": "",
		"presented_count": 0,
		"deprioritized": false,
		"request_done_day": -1,
		"stay_done": false,
		"items_done": false,
		"field_work_done": false,
		"pending_action": "",
		"pending_phase": "",
		"remaining": 0,
		"stay_day": -1,
		"stay_ate": false,
		"invite_day": -1,
		"resident_day": -1,
	}


## Fill missing fields from defaults (old saves without the
## candidate system read as nobody presented yet, U.4). Unknown
## extra fields are kept for later stages.
func normalize_state(saved: Variant) -> Dictionary:
	# The saved dictionary itself is filled in place and returned,
	# so references the controller already holds (including a
	# slots array it just assigned) stay the stored ones even
	# when normalize runs again re-entrantly.
	var result: Dictionary = saved if saved is Dictionary else {}
	if not result.has("slots"):
		result["slots"] = []
	if not result.has("candidates"):
		result["candidates"] = {}
	if not result.get("slots") is Array:
		result["slots"] = []
	if not result.get("candidates") is Dictionary:
		result["candidates"] = {}
	var states: Array = rules.get("states", [])
	for candidate_id in candidate_ids():
		var entry = result["candidates"].get(candidate_id, {})
		if not entry is Dictionary:
			entry = {}
		var defaults := default_candidate_state()
		for key in defaults:
			if not entry.has(key):
				entry[key] = defaults[key]
		if not str(entry.get("state", "")).is_empty() \
				and not states.has(str(entry["state"])):
			entry["state"] = ""
		entry["presented_count"] = int(entry.get("presented_count", 0))
		entry["request_done_day"] = int(entry.get("request_done_day", -1))
		entry["remaining"] = int(entry.get("remaining", 0))
		entry["stay_day"] = int(entry.get("stay_day", -1))
		entry["invite_day"] = int(entry.get("invite_day", -1))
		entry["resident_day"] = int(entry.get("resident_day", -1))
		for flag in ["deprioritized", "stay_done", "items_done",
				"field_work_done", "stay_ate"]:
			entry[flag] = bool(entry.get(flag, false))
		if not str(entry.get("pending_action", "")) \
				in ["visit", "deliver", "help"]:
			entry["pending_action"] = ""
			entry["pending_phase"] = ""
			entry["remaining"] = 0
		elif not str(entry.get("pending_phase", "")) \
				in ["waiting", "walking", "working"]:
			entry["pending_phase"] = "waiting"
		result["candidates"][candidate_id] = entry
	# Filter in place: the slots array itself must stay the same
	# object, or references held by the controller go stale.
	var slots: Array = result["slots"]
	for index in range(slots.size() - 1, -1, -1):
		var slot = slots[index]
		if not slot is Dictionary \
				or str(slot.get("house_id", "")).is_empty():
			slots.remove_at(index)
			continue
		if not slot.get("presented") is Array:
			slot["presented"] = []
		slot["candidate_id"] = str(slot.get("candidate_id", ""))
		slot["ready_day"] = int(slot.get("ready_day", -1))
		slot["rumor_day"] = int(slot.get("rumor_day", -1))
		if not str(slot.get("state", "waiting")) in ["waiting",
				"rumor", "closed", "active"]:
			slot["state"] = "waiting"
	return result


## Scenarios in progress (invited through move_wait). Rumors do
## not count; at most max_concurrent() may run at once (H.1).
func active_count(state: Dictionary) -> int:
	var count := 0
	for candidate_id in candidate_ids():
		var entry: Dictionary = state.get("candidates", {}).get(
			candidate_id, {})
		if str(entry.get("state", "")) in ["invited", "request",
				"stay_wait", "stay", "move_wait"]:
			count += 1
	return count


## Candidates whose rumor may be presented now (H.1): not moved
## in, not in progress or presented in another slot, and their
## meeting area kind is known or better. Candidates presented
## last time but not chosen go to the back once, then by how
## often they were presented, then roster order.
func eligible_ids(state: Dictionary, known_kinds: Array) -> Array[String]:
	var presented_elsewhere: Array[String] = []
	for slot in state.get("slots", []):
		for candidate_id in slot.get("presented", []):
			presented_elsewhere.append(str(candidate_id))
	var scored: Array = []
	var order := 0
	for candidate_id in candidate_ids():
		order += 1
		var entry: Dictionary = state.get("candidates", {}).get(
			candidate_id, {})
		if not str(entry.get("state", "")).is_empty():
			continue
		if presented_elsewhere.has(candidate_id):
			continue
		var kind := str(candidate_data(candidate_id).get(
			"meeting_area_kind", ""))
		if not known_kinds.has(kind):
			continue
		scored.append({
			"id": candidate_id,
			"deprioritized": 1 if bool(entry.get(
				"deprioritized", false)) else 0,
			"presented_count": int(entry.get("presented_count", 0)),
			"order": order,
		})
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["deprioritized"]) != int(b["deprioritized"]):
			return int(a["deprioritized"]) < int(b["deprioritized"])
		if int(a["presented_count"]) != int(b["presented_count"]):
			return int(a["presented_count"]) < int(b["presented_count"])
		return int(a["order"]) < int(b["order"]))
	var ids: Array[String] = []
	for row in scored:
		ids.append(str(row["id"]))
	return ids


## Whether anyone is still waiting in an unknown area, for the
## gentle H.2 guidance that never names them.
func has_unknown_candidate(state: Dictionary,
		known_kinds: Array) -> bool:
	for candidate_id in candidate_ids():
		var entry: Dictionary = state.get("candidates", {}).get(
			candidate_id, {})
		if not str(entry.get("state", "")).is_empty():
			continue
		var kind := str(candidate_data(candidate_id).get(
			"meeting_area_kind", ""))
		if not known_kinds.has(kind):
			return true
	return false


func request_items(candidate_id: String) -> Dictionary:
	return (candidate_data(candidate_id).get("request", {}).get(
		"items", {}) as Dictionary).duplicate(true)


func has_field_work(candidate_id: String) -> bool:
	return bool(candidate_data(candidate_id).get("request", {}).get(
		"field_work", false))


func reward_items(candidate_id: String) -> Dictionary:
	return (candidate_data(candidate_id).get("request", {}).get(
		"reward_items", {}) as Dictionary).duplicate(true)


## Request progress rows for the candidate panel (H.4): required
## and current counts excluding reserved materials, plus the
## deficit a gather order would cover.
func request_rows(candidate_id: String, inventory: Dictionary,
		reserve: Dictionary) -> Array:
	var rows: Array = []
	var items := request_items(candidate_id)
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


func request_items_fulfilled(candidate_id: String,
		inventory: Dictionary, reserve: Dictionary) -> bool:
	for row in request_rows(candidate_id, inventory, reserve):
		if int(row["deficit"]) > 0:
			return false
	return true


## The request is complete once the handed-over items and the
## field work are both done, in either order (H.4).
func request_complete(candidate_id: String,
		entry: Dictionary) -> bool:
	if not request_items(candidate_id).is_empty() \
			and not bool(entry.get("items_done", false)):
		return false
	if has_field_work(candidate_id) \
			and not bool(entry.get("field_work_done", false)):
		return false
	return true


## Migration facilities beyond the house itself (H.5), shown at
## rumor time so nobody is surprised after inviting.
func migration_facilities(candidate_id: String) -> Array[String]:
	var facilities: Array[String] = []
	for facility_id in candidate_data(candidate_id).get(
			"migration_conditions", []):
		if str(facility_id) != "vacant_house":
			facilities.append(str(facility_id))
	return facilities


## Food below residents x 3 only warns; it never blocks (H.5).
func food_warning(food: int, resident_count: int) -> bool:
	var needed := maxi(resident_count, 1) \
		* int(rules.get("food_warning_threshold_per_resident", 3))
	return food < needed


## One-day stay is due the morning after the request finished,
## at 9:00 (U.3/H.3, same shape as Mira's appendix S).
func stay_due(entry: Dictionary, today: int, minute: int) -> bool:
	return str(entry.get("state", "")) == "stay_wait" \
		and today > int(entry.get("request_done_day", -1)) \
		and minute >= stay_arrive_minute()


## Migration judgement (H.5): the bound move-in-ready house and
## the candidate's facilities are the only requirements. Food
## only warns, water is not a condition. `missing` holds display
## labels for whatever is short.
func migration_check(house_ready: bool,
		missing_facilities: Array, food: int,
		resident_count: int) -> Dictionary:
	var missing: Array[String] = []
	if not house_ready:
		missing.append(message("migration_missing_house",
			"入居可能な空き家"))
	for label in missing_facilities:
		missing.append(str(label))
	return {
		"ready": missing.is_empty(),
		"missing": missing,
		"food_warning": food_warning(food, resident_count),
	}
