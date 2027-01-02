extends RefCounted
## The immigrant candidate scenario as one system (appendix
## U.3 / H), moved out of main_controller.gd in the large-unit
## controller split (2027-01-02): candidate slots on ready
## vacant houses, rumors of at most two candidates, the
## one-day stay, the migration judgement, resident presence
## in both views, and the visit / deliver / help orders with
## their walking and timers all live here. The candidate
## panel (construction, refresh, buttons) stays in
## scripts/ui/immigrant_panel.gd (split step 17) and the pure
## candidate logic in immigrant_system.gd; this module is the
## running scenario between them.
##
## The controller keeps the world state and passes it in
## through setup(): the immigrant / area system objects, the
## clock, needs, both views' drawn nodes, the shared harvest
## queue and resident auto-craft switches, plus Callables for
## the save's world extras, the inventory, Mira's state and
## cell, area state, notifications, autosave, panel refresh
## and the other systems the scenario touches. Candidate
## state itself stays in the save's immigrants section.
## Nothing on screen or in the save changes.

var _ctx: Dictionary = {}
var _immigrants = null
var _areas = null
var _clock = null
var _needs = null
var _area_view: Node
var _settler: Node
var _status_label: Label
var _immigrant_nodes: Dictionary = {}
var _mini_immigrant_nodes: Dictionary = {}
var _immigrant_cells: Dictionary = {}
var _resident_auto_craft: Dictionary = {}
var _harvest_orders: Array = []


func setup(context: Dictionary) -> void:
	_ctx = context
	_immigrants = context["immigrants"]
	_areas = context["areas"]
	_clock = context["clock"]
	_needs = context["needs"]
	_area_view = context["area_view"]
	_settler = context["settler"]
	_status_label = context["status_label"]
	_immigrant_nodes = context["immigrant_nodes"]
	_mini_immigrant_nodes = context["mini_immigrant_nodes"]
	_resident_auto_craft = context["resident_auto_craft"]
	_harvest_orders = context["harvest_orders"]


func _world_extras_ref() -> Dictionary:
	return (_ctx["world_extras"] as Callable).call()


func _inventory_dict() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _notify(kind: String, text: String,
		actions: Array = []) -> void:
	(_ctx["notify"] as Callable).call(kind, text, actions)


func _autosave(trigger: String) -> void:
	(_ctx["autosave"] as Callable).call(trigger)


func _refresh_inventory_ui() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _refresh_panel() -> void:
	(_ctx["refresh_panel"] as Callable).call()


func _accept_immigrants_call() -> bool:
	return bool((_ctx["accept_immigrants"] as Callable).call())


func _mira_state_id() -> String:
	return str((_ctx["mira_state_id"] as Callable).call())


func _mira_state_call() -> Dictionary:
	return (_ctx["mira_state"] as Callable).call()


func _stove_present_call() -> bool:
	return bool((_ctx["stove_present"] as Callable).call())


func _mira_base_cell_call() -> Vector2i:
	return (_ctx["mira_base_cell"] as Callable).call()


func _mira_walking_call() -> bool:
	return bool((_ctx["mira_walking"] as Callable).call())


func _present_object_kinds_call() -> Array:
	return (_ctx["present_object_kinds"] as Callable).call()


func _area_state_call() -> Dictionary:
	return (_ctx["area_state"] as Callable).call()


func _area_order_active_call() -> bool:
	return bool((_ctx["area_order_active"] as Callable).call())


func _try_conversation(partner_name: String,
		partner_cell: Vector2i) -> void:
	(_ctx["try_conversation"] as Callable).call(
		partner_name, partner_cell)


func _check_season_events() -> void:
	(_ctx["check_season_events"] as Callable).call()


func _reserve_settings() -> Dictionary:
	return (_ctx["reserve_settings"] as Callable).call()


func _life_action_empty() -> bool:
	return bool((_ctx["life_action_empty"] as Callable).call())


func _has_pending_placement() -> bool:
	return bool((_ctx["has_pending_placement"] as Callable).call())


func _clear_idle_actions() -> void:
	(_ctx["clear_idle_actions"] as Callable).call()


func _signpost_cell_call() -> Vector2i:
	return (_ctx["signpost_cell"] as Callable).call()


func _settler_cell_call() -> Vector2i:
	return (_ctx["settler_cell"] as Callable).call()


func _dispatch_harvest() -> void:
	(_ctx["dispatch_harvest"] as Callable).call()


## --- Immigrant candidates (appendix U.3) ---
## Slots on move-in-ready vacant houses, rumors of at most two
## candidates the next morning, invite / meeting / request
## hand-over and field work (U.5 step 2), then the one-day stay,
## migration judgement and resident life (step 3). State lives
## under immigrants["candidate_system"].

## Candidate-system state, stored in the save's immigrants
## section beside Mira (U.4). The returned dictionary is the
## stored one; mutate it in place.
func _immigrant_state() -> Dictionary:
	if _immigrants.config.is_empty():
		_immigrants.load_config()
	var immigrants: Dictionary = _world_extras_ref().get("immigrants", {})
	if not immigrants is Dictionary:
		immigrants = {}
	var normalized: Dictionary = _immigrants.normalize_state(
		immigrants.get("candidate_system", {}))
	immigrants["candidate_system"] = normalized
	_world_extras_ref()["immigrants"] = immigrants
	return normalized


func get_immigrant_state() -> Dictionary:
	return _immigrant_state().duplicate(true)


func immigrant_candidate_state(candidate_id: String) -> String:
	return str(_immigrant_state().get("candidates", {}).get(
		candidate_id, {}).get("state", ""))


func _immigrant_entry(candidate_id: String) -> Dictionary:
	var candidates: Dictionary = _immigrant_state()["candidates"]
	if not candidates.has(candidate_id):
		candidates[candidate_id] = \
			_immigrants.default_candidate_state()
	return candidates[candidate_id]


func _immigrant_name(candidate_id: String) -> String:
	return str(_immigrants.candidate_data(candidate_id).get(
		"name", candidate_id))


## Houses already lived in (Mira or a migrated candidate) are
## not vacant, so they get no candidate slot (H.1/H.3).
func _occupied_house_ids() -> Array[String]:
	var ids: Array[String] = []
	if _mira_state_id() == "resident":
		var mira_house := str(_mira_state_call().get(
			"vacant_house_id", ""))
		if not mira_house.is_empty():
			ids.append(mira_house)
	for candidate_id in _immigrants.candidate_ids():
		var entry := _immigrant_entry(candidate_id)
		if str(entry.get("state", "")) == "resident":
			var house_id := str(entry.get("house_id", ""))
			if not house_id.is_empty() and not ids.has(house_id):
				ids.append(house_id)
	return ids


## Gard + Mira + migrated candidates, for the food warning (H.5).
func resident_count() -> int:
	var count := 1
	if _mira_state_id() == "resident":
		count += 1
	for candidate_id in _immigrants.candidate_ids():
		if immigrant_candidate_state(candidate_id) == "resident":
			count += 1
	return count


## All move-in-ready vacant houses (finished + bed, appendix E),
## excluding houses somebody already lives in.
func ready_vacant_house_ids() -> Array[String]:
	var beds: Array = []
	for object_data in _area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) == "bed":
			beds.append(object_data)
	var occupied := _occupied_house_ids()
	var ids: Array[String] = []
	for object_data in _area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) != "vacant_house":
			continue
		var house_id := str(object_data.get("id", ""))
		if house_id.is_empty() or occupied.has(house_id):
			continue
		var anchor_data: Array = object_data.get("anchor", [0, 0])
		var size_data: Array = object_data.get("footprint", [6, 5])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		for bed in beds:
			var bed_anchor: Array = bed.get("anchor", [0, 0])
			var bed_size: Array = bed.get("footprint", [2, 1])
			var bx := int(bed_anchor[0])
			var by := int(bed_anchor[1])
			if bx + int(bed_size[0]) >= anchor.x - 1 \
					and bx <= anchor.x + size.x + 1 \
					and by + int(bed_size[1]) >= anchor.y - 1 \
					and by <= anchor.y + size.y + 1:
				ids.append(house_id)
				break
	return ids


func _known_area_kinds() -> Array[String]:
	var kinds: Array[String] = []
	for node in _area_state_call().get("nodes", []):
		if str(node.get("state", "")) in ["known", "visited"]:
			var kind := str(node.get("kind", ""))
			if not kinds.has(kind):
				kinds.append(kind)
	return kinds


## One-way minutes to a candidate's meeting area (appendix G.3),
## from the nearest known area of that kind; base is on site.
func _immigrant_travel_minutes(candidate_id: String) -> int:
	var kind := str(_immigrants.candidate_data(candidate_id).get(
		"meeting_area_kind", "base"))
	if kind == "base":
		return 0
	var best := -1
	for node in _area_state_call().get("nodes", []):
		if str(node.get("kind", "")) != kind:
			continue
		if not str(node.get("state", "")) in ["known", "visited"]:
			continue
		var distance := int(node.get("distance", 1))
		if best < 0 or distance < best:
			best = distance
	return _areas.travel_minutes(maxi(best, 1))


func _facility_present(facility_id: String) -> bool:
	if facility_id == "stove":
		return _stove_present_call()
	return _present_object_kinds_call().has(facility_id)


func _immigrant_missing_facilities(candidate_id: String) -> Array[String]:
	var missing: Array[String] = []
	for facility_id in _immigrants.migration_facilities(candidate_id):
		if not _facility_present(facility_id):
			missing.append(_immigrants.facility_label(facility_id))
	return missing


func _immigrant_food_warning() -> bool:
	return _immigrants.food_warning(
		int(_inventory_dict().get("berries", 0)), resident_count())


## Slot bookkeeping (H.1/H.3): a ready house without a slot gets
## one; a slot whose house stops being ready is dropped, and an
## in-progress candidate keeps their stage unbound until a new
## ready house rebinds them. Paused candidates claim a new slot
## before any new rumor.
func _sync_immigrant_slots() -> void:
	var state := _immigrant_state()
	var ready := ready_vacant_house_ids()
	var kept: Array = []
	for slot in state["slots"]:
		var house_id := str(slot.get("house_id", ""))
		if ready.has(house_id):
			kept.append(slot)
			continue
		var candidate_id := str(slot.get("candidate_id", ""))
		if not candidate_id.is_empty():
			var entry := _immigrant_entry(candidate_id)
			# A migrated candidate keeps their house and slot;
			# the house is occupied, so no new rumor uses it (H.3).
			if str(entry.get("state", "")) == "resident":
				kept.append(slot)
				continue
			if str(entry.get("house_id", "")) == house_id:
				entry["house_id"] = ""
				entry["pending_action"] = ""
				entry["pending_phase"] = ""
				entry["remaining"] = 0
				entry["invite_day"] = -1
				if str(entry.get("state", "")) == "stay":
					# House lost mid-stay: keep the stage, the
					# stay runs again once a house rebinds (H.3).
					entry["state"] = "stay_wait"
					entry["request_done_day"] = \
						_clock.total_day_index
					entry["stay_ate"] = false
				_status_label.text = _immigrants.message(
					"house_paused", "%sのシナリオは保持される。") \
					% _immigrant_name(candidate_id)
				_notify("info", _status_label.text)
		for presented_id in slot.get("presented", []):
			var presented := _immigrant_entry(str(presented_id))
			if str(presented.get("state", "")) == "rumor":
				presented["state"] = ""
				presented["deprioritized"] = true
	state["slots"] = kept
	var slotted: Array[String] = []
	for slot in kept:
		slotted.append(str(slot.get("house_id", "")))
	for house_id in ready:
		if slotted.has(house_id):
			continue
		var slot := {"house_id": house_id, "state": "waiting",
			"presented": [], "candidate_id": "",
			"ready_day": _clock.total_day_index, "rumor_day": -1}
		for candidate_id in _immigrants.candidate_ids():
			var entry := _immigrant_entry(candidate_id)
			if str(entry.get("state", "")) in ["invited", "request",
					"stay_wait", "stay", "move_wait"] \
					and str(entry.get("house_id", "")).is_empty():
				entry["house_id"] = house_id
				slot["state"] = "active"
				slot["candidate_id"] = candidate_id
				_status_label.text = _immigrants.message(
					"house_rebound", "%sのシナリオが再開する。") \
					% _immigrant_name(candidate_id)
				_notify("info", _status_label.text)
				break
		kept.append(slot)


## Present a rumor on one slot now: at most two eligible
## candidates (H.1). Returns how many were presented.
func _present_rumor(slot: Dictionary) -> int:
	var state := _immigrant_state()
	var eligible: Array = _immigrants.eligible_ids(state, _known_area_kinds())
	var presented: Array = []
	for candidate_id in eligible:
		if presented.size() >= _immigrants.presented_max():
			break
		presented.append(candidate_id)
	if presented.is_empty():
		return 0
	for candidate_id in presented:
		var entry := _immigrant_entry(str(candidate_id))
		entry["state"] = "rumor"
		entry["presented_count"] = int(entry.get(
			"presented_count", 0)) + 1
		entry["deprioritized"] = false
	slot["state"] = "rumor"
	slot["presented"] = presented
	slot["rumor_day"] = _clock.total_day_index
	var names: Array[String] = []
	for candidate_id in presented:
		names.append(_immigrant_name(str(candidate_id)))
	_status_label.text = _immigrants.message("rumor_notification",
		"空き家の噂が届いた：%s") % "と".join(names)
	_notify("info", _status_label.text)
	_autosave("immigrant_rumor")
	_refresh_panel()
	return presented.size()


## Time-driven candidate events: slots sync with the ready
## houses, stay / migration events run (U.5 step 3), and a house
## that became ready yesterday or earlier gets its rumor at 6:00
## (H.1), unless two scenarios already run. On the alone path
## scenarios freeze in place; residents keep living (U.3).
func check_immigrant_events() -> void:
	_sync_immigrant_slots()
	_refresh_immigrant_presence()
	for candidate_id in _immigrants.candidate_ids():
		if immigrant_candidate_state(candidate_id) == "resident":
			_try_conversation(_immigrant_name(candidate_id),
				_immigrant_cells.get(candidate_id,
					Vector2i(-1, -1)))
	if not _accept_immigrants_call():
		return
	_check_immigrant_stay_and_migration()
	if _clock.minute_of_day < _immigrants.rumor_minute():
		return
	var state := _immigrant_state()
	for slot in state["slots"]:
		if str(slot.get("state", "")) != "waiting":
			continue
		if _clock.total_day_index <= int(slot.get("ready_day", -1)):
			continue
		if _immigrants.active_count(state) \
				>= _immigrants.max_concurrent():
			continue
		_present_rumor(slot)


## Where a staying / resident candidate spends the day: beside
## the fire, stove or storage box, offset per candidate so
## several residents do not stack (U.3, same shape as Mira).
func _immigrant_base_cell(candidate_id: String) -> Vector2i:
	var base := _mira_base_cell_call()
	var index: int = _immigrants.candidate_ids().find(candidate_id)
	var offsets := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(2, 0),
		Vector2i(-2, 0)]
	for step in range(offsets.size()):
		var candidate: Vector2i = base \
			+ offsets[(index + step) % offsets.size()]
		if _area_view.is_tile_walkable(candidate):
			return candidate
	return base


func is_immigrant_present(candidate_id: String) -> bool:
	return immigrant_candidate_state(candidate_id) \
		in ["stay", "resident"]


## Mirror staying / resident candidates into both views (U.3).
## Drawn figures in per-candidate colors until dedicated
## sprites arrive in stage 4.
func _refresh_immigrant_presence() -> void:
	if _immigrants.config.is_empty():
		_immigrants.load_config()
	for candidate_id in _immigrants.candidate_ids():
		var present := is_immigrant_present(candidate_id)
		var cell := _immigrant_base_cell(candidate_id)
		_immigrant_cells[candidate_id] = cell
		var center: Vector2 = _area_view.tile_center(cell)
		var data: Dictionary = _immigrants.candidate_data(candidate_id)
		var color := Color(str(data.get("color", "8a6c48")))
		for node in [_immigrant_nodes.get(candidate_id),
				_mini_immigrant_nodes.get(candidate_id)]:
			if not is_instance_valid(node):
				continue
			node.position = center
			node.call("set_present", present, color,
				_immigrant_name(candidate_id))


func _immigrant_bubble(candidate_id: String, text: String) -> void:
	for node in [_immigrant_nodes.get(candidate_id),
			_mini_immigrant_nodes.get(candidate_id)]:
		if is_instance_valid(node):
			node.call("show_bubble", text)


## Migration judgement inputs for one candidate (H.5): the bound
## house must still be move-in-ready; facilities per candidate.
func immigrant_migration_check(candidate_id: String) -> Dictionary:
	var entry := _immigrant_entry(candidate_id)
	var house_ready := ready_vacant_house_ids().has(
		str(entry.get("house_id", "")))
	return _immigrants.migration_check(house_ready,
		_immigrant_missing_facilities(candidate_id),
		int(_inventory_dict().get("berries", 0)), resident_count())


## U.5 step 3: stay arrival at 9:00 the morning after the
## request, the shared meal, evening return when no house is
## ready, next-morning judgement, and the invited arrival from
## move_wait. Nobody is assigned work during the stay (H.3).
func _check_immigrant_stay_and_migration() -> void:
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	for candidate_id in _immigrants.candidate_ids():
		var entry := _immigrant_entry(candidate_id)
		var state_id := str(entry.get("state", ""))
		if _immigrants.stay_due(entry, today, minute):
			entry["state"] = "stay"
			entry["stay_day"] = today
			entry["stay_ate"] = false
			_refresh_immigrant_presence()
			_status_label.text = _immigrants.message(
				"stay_arrived", "%sが一日滞在に来た。") \
				% _immigrant_name(candidate_id)
			_notify("info", _status_label.text)
			_immigrant_bubble(candidate_id, str(_immigrants
				.candidate_data(candidate_id).get("stay_text", "")))
			_refresh_panel()
			continue
		if state_id == "stay":
			if not bool(entry.get("stay_ate", false)) \
					and minute >= _immigrants.stay_meal_minute():
				entry["stay_ate"] = true
				var food_item := str(_immigrants.rules.get(
					"stay_meal_food_item", "berries"))
				var food_amount := int(_immigrants.rules.get(
					"stay_meal_food_amount", 1))
				if int(_inventory_dict().get(food_item, 0)) >= food_amount:
					_inventory_dict()[food_item] = int(
						_inventory_dict()[food_item]) - food_amount
					_refresh_inventory_ui()
					_immigrant_bubble(candidate_id,
						_immigrants.message("stay_meal_bubble",
							"一緒に食べよう"))
			if today > int(entry.get("stay_day", -1)) \
					and minute >= _immigrants \
						.migration_judge_minute():
				_judge_immigrant_migration(candidate_id)
			elif minute >= _immigrants.stay_leave_minute() \
					and not ready_vacant_house_ids().has(
						str(entry.get("house_id", ""))):
				# No house to stay in: back in the evening, the
				# stay still counts as complete (H.3).
				entry["state"] = "move_wait"
				entry["stay_done"] = true
				entry["invite_day"] = -1
				_refresh_immigrant_presence()
				_status_label.text = _immigrants.message(
					"stay_leave_no_house",
					"%sは夕方、元の場所へ帰った。") \
					% _immigrant_name(candidate_id)
				_notify("info", _status_label.text)
				_refresh_panel()
			continue
		if state_id == "move_wait" \
				and int(entry.get("invite_day", -1)) >= 0 \
				and today >= int(entry["invite_day"]) \
				and minute >= _immigrants.migration_judge_minute():
			entry["invite_day"] = -1
			_judge_immigrant_migration(candidate_id)


## Shared judgement (H.5): ready -> resident with the house as
## theirs, missing -> move_wait with one line about what is
## short. The request and stay are never repeated.
func _judge_immigrant_migration(candidate_id: String) -> void:
	var entry := _immigrant_entry(candidate_id)
	var check := immigrant_migration_check(candidate_id)
	entry["stay_done"] = true
	if bool(check.get("ready", false)):
		entry["state"] = "resident"
		entry["resident_day"] = _clock.total_day_index
		entry["invite_day"] = -1
		_resident_auto_craft[candidate_id] = bool(
			_resident_auto_craft.get(candidate_id, true))
		_sync_immigrant_slots()
		_refresh_immigrant_presence()
		_status_label.text = _immigrants.message("moved_in",
			"%sが移り住んだ") % _immigrant_name(candidate_id)
		_notify("important", _status_label.text)
		if bool(check.get("food_warning", false)):
			_notify("info", _immigrants.message(
				"migration_food_warning", "食料が少し心配だ。"))
		_settler.show_bubble(_immigrants.message("welcome_bubble",
			"今夜は歓迎の夕食だ"))
		_immigrant_bubble(candidate_id, str(_immigrants
			.candidate_data(candidate_id).get("resident_text", "")))
		_refresh_panel()
		_autosave("immigrant_resident")
		_check_season_events()
		return
	entry["state"] = "move_wait"
	var missing: Array = check.get("missing", [])
	_status_label.text = _immigrants.message("migration_missing",
		"%sはまだ移り住めない：%s") % [
		_immigrant_name(candidate_id), "、".join(missing)]
	_notify("info", _status_label.text)
	_refresh_immigrant_presence()
	_refresh_panel()




func _immigrant_action_minutes(candidate_id: String,
		action: String) -> int:
	var minutes := _immigrant_travel_minutes(candidate_id) * 2
	if action == "visit":
		minutes += _immigrants.meeting_minutes()
	elif action == "deliver":
		minutes += _immigrants.deliver_minutes()
	elif action == "help":
		minutes += _immigrants.field_work_minutes()
	return minutes


func _immigrant_pending_id() -> String:
	for candidate_id in _immigrants.candidate_ids():
		var entry := _immigrant_entry(candidate_id)
		if not str(entry.get("pending_action", "")).is_empty():
			return candidate_id
	return ""


func _immigrant_action_active() -> bool:
	var candidate_id := _immigrant_pending_id()
	if candidate_id.is_empty():
		return false
	return str(_immigrant_entry(candidate_id).get(
		"pending_phase", "")) in ["walking", "working"]


## Start a queued candidate action when the resident is free:
## behind harvest orders, Mira and signpost orders, and only
## when the round trip still returns by 18:00 (H.4/G.3);
## otherwise it stays queued for tomorrow with the reason shown.
func _dispatch_immigrant_action() -> bool:
	var candidate_id := _immigrant_pending_id()
	if candidate_id.is_empty():
		return false
	var entry := _immigrant_entry(candidate_id)
	if str(entry.get("pending_phase", "")) != "waiting":
		return true
	if _needs.sleeping or not _life_action_empty() \
			or not _harvest_orders.is_empty() or _mira_walking_call() \
			or _area_order_active_call() \
			or _has_pending_placement():
		return false
	var action := str(entry.get("pending_action", ""))
	if _clock.minute_of_day + _immigrant_action_minutes(
			candidate_id, action) > _areas.return_by_minute():
		_status_label.text = _immigrants.message("deferred_evening",
			"18:00までに戻れないため、明日に持ち越す。")
		return false
	_clear_idle_actions()
	entry["pending_phase"] = "walking"
	var cell := _signpost_cell_call()
	if cell.x < 0 or cell == _settler_cell_call():
		_begin_immigrant_work(candidate_id)
		return true
	var path: Array[Vector2i] = _area_view.find_path(
		_settler_cell_call(), cell)
	if path.is_empty():
		_begin_immigrant_work(candidate_id)
		return true
	_settler.follow_path(path, _area_view.tile_size)
	_refresh_panel()
	return true


func _begin_immigrant_work(candidate_id: String) -> void:
	var entry := _immigrant_entry(candidate_id)
	entry["pending_phase"] = "working"
	entry["remaining"] = _immigrant_action_minutes(candidate_id,
		str(entry.get("pending_action", "")))
	_refresh_panel()


## Advance the working candidate-action timer by game minutes.
## Completion moves the scenario forward, notifies and
## autosaves (U.4).
func advance_immigrant_orders(minutes: int) -> bool:
	if minutes <= 0:
		return false
	var candidate_id := _immigrant_pending_id()
	if candidate_id.is_empty():
		return false
	var entry := _immigrant_entry(candidate_id)
	if str(entry.get("pending_phase", "")) != "working":
		return false
	entry["remaining"] = int(entry.get("remaining", 0)) - minutes
	if int(entry["remaining"]) > 0:
		return false
	_complete_immigrant_action(candidate_id)
	return true


func _complete_immigrant_action(candidate_id: String) -> void:
	var entry := _immigrant_entry(candidate_id)
	var action := str(entry.get("pending_action", ""))
	entry["pending_action"] = ""
	entry["pending_phase"] = ""
	entry["remaining"] = 0
	var name := _immigrant_name(candidate_id)
	if action == "visit" \
			and str(entry.get("state", "")) == "invited":
		entry["state"] = "request"
		_settler.show_bubble(str(_immigrants.candidate_data(
			candidate_id).get("request_text", "")))
		_status_label.text = _immigrants.message("meeting_done",
			"%sと出会った。") % name
		_notify("info", _status_label.text)
		_autosave("immigrant_meeting")
	elif action == "deliver" \
			and str(entry.get("state", "")) == "request":
		if _immigrants.request_items_fulfilled(candidate_id,
				_inventory_dict(), _reserve_settings()):
			for item_id in _immigrants.request_items(candidate_id):
				_inventory_dict()[str(item_id)] = int(_inventory_dict().get(
					str(item_id), 0)) - int(_immigrants
					.request_items(candidate_id)[item_id])
			entry["items_done"] = true
			_status_label.text = _immigrants.message(
				"deliver_done", "%sに材料を渡した。") % name
			_notify("info", _status_label.text)
			_refresh_inventory_ui()
		else:
			_status_label.text = _immigrants.message(
				"deliver_short", "材料が足りなくなっていた。")
			_settler.show_bubble(_status_label.text)
	elif action == "help" \
			and str(entry.get("state", "")) == "request":
		entry["field_work_done"] = true
		for item_id in _immigrants.reward_items(candidate_id):
			_inventory_dict()[str(item_id)] = int(_inventory_dict().get(
				str(item_id), 0)) + int(_immigrants
				.reward_items(candidate_id)[item_id])
		_status_label.text = _immigrants.message("help_done",
			"%sの手伝いが終わった。") % name
		_notify("info", _status_label.text)
		_refresh_inventory_ui()
	if str(entry.get("state", "")) == "request" \
			and _immigrants.request_complete(candidate_id, entry):
		entry["state"] = "stay_wait"
		entry["request_done_day"] = _clock.total_day_index
		_status_label.text = _immigrants.message("request_done",
			"%sのお願いがかなった。") % name
		_notify("info", _status_label.text)
		_autosave("immigrant_request_done")
	_refresh_panel()
	if not _harvest_orders.is_empty():
		_dispatch_harvest()

