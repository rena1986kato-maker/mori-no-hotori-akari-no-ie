extends RefCounted
## Resident autonomy as one system (appendix R), moved out of
## main_controller.gd in the large-unit controller split
## (2027-01-02): life actions (walk to the bed / food / fire,
## then recover), auto-craft with its global and per-resident
## switches, the reserve (locked material) controls, leisure
## actions and conversation bubbles all live here, including
## the toggles and reserve rows in the left panel and the
## save / load of the current action. The pure thresholds and
## planning stay in autonomy_system.gd; this module is the
## running behaviour between them.
##
## The controller keeps the world state and passes it in
## through setup(): the autonomy / clock / needs / save
## objects, both views' nodes, the shared inventory and
## harvest queue, plus Callables for the save's world extras,
## inventory refresh, Mira's walking state, construction
## claims, the sleep-skip button and label styling. Nothing
## on screen or in the save changes.

var _ctx: Dictionary = {}
var _autonomy = null
var _clock = null
var _needs = null
var _saves = null
var _area_view: Node
var _settler: Node
var _inventory: Dictionary = {}
var _harvest_orders: Array = []
var _life_action: Dictionary = {}
var _auto_craft_job: Dictionary = {}
var _auto_craft_enabled: bool = true
var _auto_craft_toggle: CheckBox
var _leisure_action: Dictionary = {}
var _leisure_rotation: int = 0
var _last_leisure_bubble_msec: int = -1000000
var _resident_auto_craft: Dictionary = {"gard": true}
var _resident_auto_craft_toggle: CheckBox
var _reserve_spinboxes: Dictionary = {}
var _conversation_last_minute: int = -1
var _last_warm_note_day: int = -1


func setup(context: Dictionary) -> void:
	_ctx = context
	_autonomy = context["autonomy"]
	_clock = context["clock"]
	_needs = context["needs"]
	_saves = context["saves"]
	_area_view = context["area_view"]
	_settler = context["settler"]
	_inventory = context["inventory"]
	_harvest_orders = context["harvest_orders"]


func _world_extras_ref() -> Dictionary:
	return (_ctx["world_extras"] as Callable).call()


func _refresh_inventory_call() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _refresh_mira_panel_call() -> void:
	(_ctx["refresh_mira_panel"] as Callable).call()


func _resume_pending_call() -> void:
	(_ctx["resume_pending_instruction"] as Callable).call()


func _mira_walking_call() -> bool:
	return bool((_ctx["mira_walking"] as Callable).call())


func _mira_state_call() -> Dictionary:
	return (_ctx["mira_state"] as Callable).call()


func _construction_claims_call() -> bool:
	return bool((_ctx["construction_claims_resident"]
		as Callable).call())


func _ghost_remaining_call() -> Array:
	return (_ctx["ghost_remaining_materials_list"]
		as Callable).call()


func _has_pending_placement_call() -> bool:
	return bool((_ctx["has_pending_placement"] as Callable).call())


func _pending_resource_empty_call() -> bool:
	return bool((_ctx["pending_resource_empty"] as Callable).call())


func _set_sleep_skip_visible(value: bool) -> void:
	(_ctx["set_sleep_skip_visible"] as Callable).call(value)


func _style_label_call(label: Label, size: int = 14,
		color: Color = Color("ece1c8")) -> void:
	(_ctx["style_label"] as Callable).call(label, size, color)


func life_action_empty() -> bool:
	return _life_action.is_empty()


func life_action() -> Dictionary:
	return _life_action


func leisure_action() -> Dictionary:
	return _leisure_action


func clear_idle_actions() -> void:
	_leisure_action = {}
	_auto_craft_job = {}


func clear_life_action() -> void:
	_life_action = {}


## The auto-craft switches in the left panel (R.2/R.5 step 2).
func build_toggles(stack: VBoxContainer) -> void:
	_auto_craft_toggle = CheckBox.new()
	_auto_craft_toggle.name = "AutoCraftToggle"
	_auto_craft_toggle.text = "手が空いたら自動で作る（松明・工事の板材）"
	_auto_craft_toggle.tooltip_text = "住人が手の空いた時間に、松明を3本まで、板材は工事の不足分だけ作る"
	_auto_craft_toggle.button_pressed = _auto_craft_enabled
	_auto_craft_toggle.toggled.connect(set_auto_craft_enabled)
	stack.add_child(_auto_craft_toggle)
	_resident_auto_craft_toggle = CheckBox.new()
	_resident_auto_craft_toggle.name = "GardAutoCraftToggle"
	_resident_auto_craft_toggle.text = "ガルド：自動作成をする"
	_resident_auto_craft_toggle.tooltip_text = "住人ごとの自動作成ON/OFF（全体がOFFのときは誰も作らない）"
	_resident_auto_craft_toggle.button_pressed = bool(_resident_auto_craft.get("gard", true))
	_resident_auto_craft_toggle.toggled.connect(
		func(enabled: bool) -> void: set_resident_auto_craft_enabled("gard", enabled))
	stack.add_child(_resident_auto_craft_toggle)


## The reserve rows in the left panel (R.2).
func build_reserve_controls(stack: VBoxContainer) -> void:
	var reserve_title := Label.new()
	reserve_title.text = "取り置き（自動作成に使わない材料）"
	_style_label_call(reserve_title, 13, Color("f5d9a0"))
	stack.add_child(reserve_title)
	var reserve_names: Dictionary = _autonomy.config.get("reserve", {}).get("item_names", {})
	for item_id in _autonomy.reserve_items():
		var row := HBoxContainer.new()
		var item_label := Label.new()
		item_label.text = str(reserve_names.get(str(item_id), str(item_id)))
		item_label.custom_minimum_size.x = 60
		_style_label_call(item_label)
		row.add_child(item_label)
		var spin := SpinBox.new()
		spin.name = "Reserve_" + str(item_id)
		spin.min_value = 0
		spin.max_value = int(_autonomy.config.get("reserve", {}).get("max", 99))
		spin.step = 1
		spin.value = int(_world_extras_ref().get("reserve_settings", {}).get(str(item_id), 0))
		spin.custom_minimum_size.x = 90
		spin.value_changed.connect(
			func(value: float) -> void: set_reserve(str(item_id), int(value)))
		row.add_child(spin)
		_reserve_spinboxes[str(item_id)] = spin
		stack.add_child(row)


## R.4: the current action rides along in the resident's save
## entry; old saves read as idle.
func snapshot_into(gard: Dictionary) -> void:
	gard["life_action"] = _life_action.duplicate(true)
	gard["auto_craft_job"] = _auto_craft_job.duplicate(true)
	gard["leisure_action"] = _leisure_action.duplicate(true)
	gard["leisure_rotation"] = _leisure_rotation
	gard["conversation_last_minute"] = _conversation_last_minute


func restore_from(residents: Array) -> void:
	_life_action = {}
	_auto_craft_job = {}
	if not residents.is_empty() and residents[0] is Dictionary:
		var saved_action = residents[0].get("life_action", {})
		if saved_action is Dictionary and not saved_action.is_empty():
			_life_action = saved_action.duplicate(true)
		var saved_job = residents[0].get("auto_craft_job", {})
		if saved_job is Dictionary:
			_auto_craft_job = saved_job.duplicate(true)
		var saved_leisure = residents[0].get("leisure_action", {})
		if saved_leisure is Dictionary and not saved_leisure.is_empty() \
				and _life_action.is_empty():
			_leisure_action = saved_leisure.duplicate(true)
		_leisure_rotation = int(residents[0].get("leisure_rotation", 0))
		_conversation_last_minute = int(residents[0].get("conversation_last_minute", -1))
	# Resume walking to the life-action place after a load (R.4).
	if str(_life_action.get("phase", "")) == "moving" and not _needs.sleeping:
		var target_data: Array = _life_action.get("target", [])
		if target_data.size() == 2:
			var target := Vector2i(int(target_data[0]), int(target_data[1]))
			if target == settler_cell():
				_arrive_life_action()
			else:
				var path: Array[Vector2i] = _area_view.find_path(settler_cell(), target)
				if path.is_empty():
					_life_action["fallback"] = true
					_arrive_life_action()
				else:
					_settler.follow_path(path, _area_view.tile_size)
	_set_sleep_skip_visible(_needs.sleeping
		and not (_clock.minute_of_day >= 360 and _clock.minute_of_day < 1320))
	_last_warm_note_day = -1


## Life actions (appendix R.1): walk to the bed / food / fire first,
## recover only after arriving. Interrupted harvest orders and
## construction keep their progress and resume afterwards.
func handle_autonomous_action() -> void:
	if not _life_action.is_empty():
		_advance_life_action()
		return
	var cell: Vector2i = _area_view.world_to_tile(_area_view.to_local(_settler.global_position))
	var sheltered: bool = _area_view.is_sheltered(cell)
	var near_fire: bool = _area_view.is_near_fire(cell, 4)
	var action: String = _needs.choose_action(_clock.total_day_index, _clock.minute_of_day, int(_inventory["berries"]), sheltered, near_fire)
	match action:
		"sleep", "eat", "warm":
			_begin_life_action(action)
		"wake":
			_needs.wake_up()
			_settler.set_sleeping(false)
			_resume_pending_call()
			_settler.show_bubble(_autonomy.message("wake", "朝だな。"))
			_set_sleep_skip_visible(false)
		"hungry":
			_settler.show_bubble(_autonomy.message("hungry", "食べ物がないな。"))


func settler_cell() -> Vector2i:
	return _area_view.world_to_tile(_area_view.to_local(_settler.global_position))


## Nearest walkable cell beside any object of the given kinds
## (adjacent counts; the footprint itself may be unwalkable).
func cell_beside_kinds(kinds: Array, start: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_distance := 2147483647
	for object_data in _area_view.get_object_snapshot():
		if not kinds.has(str(object_data.get("kind", ""))):
			continue
		var anchor_data: Array = object_data.get("anchor", [0, 0])
		var size_data: Array = object_data.get("footprint", [1, 1])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		for y in range(anchor.y - 1, anchor.y + size.y + 1):
			for x in range(anchor.x - 1, anchor.x + size.x + 1):
				var candidate := Vector2i(x, y)
				if not _area_view.is_tile_walkable(candidate):
					continue
				var distance := candidate.distance_squared_to(start)
				if distance < best_distance and not _area_view.find_path(start, candidate).is_empty():
					best_distance = distance
					best = candidate
	return best


func indoor_cell(start: Vector2i) -> Vector2i:
	for building in _area_view.get_building_snapshot():
		if not bool(building.get("is_room", false)):
			continue
		var anchor_data: Array = building.get("anchor", [0, 0])
		var size_data: Array = building.get("footprint", [0, 0])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		var best := Vector2i(-1, -1)
		var best_distance := 2147483647
		for y in range(anchor.y + 1, anchor.y + size.y - 1):
			for x in range(anchor.x + 1, anchor.x + size.x - 1):
				var candidate := Vector2i(x, y)
				if _area_view.is_tile_walkable(candidate) \
						and candidate.distance_squared_to(start) < best_distance \
						and not _area_view.find_path(start, candidate).is_empty():
					best_distance = candidate.distance_squared_to(start)
					best = candidate
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## Where a life action happens: {cell, place_kind, fallback}.
## Sleep: own bed/grass bed, else beside the fire, else indoors,
## else here. Eat: storage box / stove, else here (stockpile).
## Warm: beside fire/stove within the radius, else indoors, else here.
func _life_action_place(kind: String) -> Dictionary:
	var start := settler_cell()
	match kind:
		"sleep":
			for place_kind in ["bed", "grass_bed"]:
				var cell := cell_beside_kinds([place_kind], start)
				if cell.x >= 0:
					return {"cell": cell, "place_kind": place_kind, "fallback": false}
			var fire_cell := cell_beside_kinds(["campfire", "stove"], start)
			if fire_cell.x >= 0:
				return {"cell": fire_cell, "place_kind": "ground", "fallback": false}
			var indoor := indoor_cell(start)
			if indoor.x >= 0:
				return {"cell": indoor, "place_kind": "ground", "fallback": false}
		"eat":
			var cell := cell_beside_kinds(_autonomy.life.get("food_place_kinds", ["storage_box", "stove"]), start)
			if cell.x >= 0:
				return {"cell": cell, "place_kind": "food", "fallback": false}
			return {"cell": start, "place_kind": "food", "fallback": false}
		"warm":
			var radius := int(_autonomy.life.get("warm_radius_tiles", 4))
			if _area_view.is_near_fire(start, radius) or _area_view.is_indoor(start):
				return {"cell": start, "place_kind": "warm", "fallback": false}
			var fire_cell := cell_beside_kinds(["campfire", "stove"], start)
			if fire_cell.x >= 0:
				return {"cell": fire_cell, "place_kind": "warm", "fallback": false}
			var indoor := indoor_cell(start)
			if indoor.x >= 0:
				return {"cell": indoor, "place_kind": "warm", "fallback": false}
	return {"cell": start, "place_kind": "ground", "fallback": true}


func _begin_life_action(kind: String) -> void:
	var place := _life_action_place(kind)
	var cell: Vector2i = place["cell"]
	_life_action = {
		"kind": kind,
		"phase": "moving",
		"target": [cell.x, cell.y],
		"place_kind": str(place.get("place_kind", "ground")),
		"fallback": bool(place.get("fallback", false)),
	}
	# Interrupting work keeps its progress (orders stay queued,
	# ghost progress is stored on the ghost); auto-craft restarts.
	_auto_craft_job = {}
	_leisure_action = {}
	if _mira_walking_call():
		_mira_state_call()["pending_phase"] = "waiting"
	_settler.stop_moving()
	var bubble_key: String = str({"sleep": "go_sleep", "eat": "go_eat", "warm": "go_warm"}.get(kind, ""))
	if cell == settler_cell():
		_arrive_life_action()
	else:
		_settler.show_bubble(_autonomy.message(bubble_key, ""))
		var path: Array[Vector2i] = _area_view.find_path(settler_cell(), cell)
		if path.is_empty():
			_life_action["fallback"] = true
			_life_action["target"] = [settler_cell().x, settler_cell().y]
			_arrive_life_action()
		else:
			_settler.follow_path(path, _area_view.tile_size)


func _arrive_life_action() -> void:
	_life_action["phase"] = "doing"
	match str(_life_action.get("kind", "")):
		"sleep":
			var quality: float = _autonomy.sleep_quality(str(_life_action.get("place_kind", "ground")))
			if bool(_life_action.get("fallback", false)):
				quality *= float(_autonomy.life.get("unreachable_recovery_factor", 0.5))
			_needs.sleep_quality = quality
			var daytime_recovery: bool = _clock.minute_of_day >= 360 and _clock.minute_of_day < 1320
			_needs.begin_sleep(daytime_recovery)
			_settler.set_sleeping(true)
			_settler.show_bubble(_autonomy.message("sleep_here", "眠くなった。おやすみ。"))
			_set_sleep_skip_visible(not daytime_recovery)
		"eat":
			if int(_inventory["berries"]) > 0:
				_inventory["berries"] = int(_inventory["berries"]) - 1
				_needs.eat(_clock.total_day_index, _clock.minute_of_day)
				_settler.show_bubble(_autonomy.message("eat", "木の実を食べる。"))
				_refresh_inventory_call()
			_finish_life_action()
		"warm":
			_needs.warm_fallback = bool(_life_action.get("fallback", false))
			if _last_warm_note_day != _clock.total_day_index:
				_last_warm_note_day = _clock.total_day_index
				_settler.show_bubble(_autonomy.message("warm", "あたたかい。"))


func _finish_life_action() -> void:
	_life_action = {}
	_needs.warm_fallback = false
	_resume_pending_call()


func _advance_life_action() -> void:
	var kind := str(_life_action.get("kind", ""))
	if str(_life_action.get("phase", "")) == "moving":
		if not _settler.is_moving:
			_arrive_life_action()
		return
	match kind:
		"sleep":
			var action: String = _needs.choose_action(_clock.total_day_index,
				_clock.minute_of_day, int(_inventory["berries"]), false, false)
			if action == "wake":
				_needs.wake_up()
				_settler.set_sleeping(false)
				_set_sleep_skip_visible(false)
				_settler.show_bubble(_autonomy.message("wake", "朝だな。"))
				_finish_life_action()
		"warm":
			if _needs.body_temperature >= float(_autonomy.life.get("warm_target_temperature", 70.0)):
				_finish_life_action()
		_:
			_finish_life_action()


## Auto-craft (R.2): only with free hands. Torches to the stock
## target; planks only for a waiting ghost's deficit. Materials are
## taken on completion, so an interruption loses nothing.
func advance_auto_craft(minutes: int) -> void:
	if minutes <= 0 or not _auto_craft_enabled \
			or not bool(_resident_auto_craft.get("gard", true)):
		return
	if _auto_craft_job.is_empty():
		if _autonomy.evening_blocks_new_work(_clock.minute_of_day):
			return
		# Construction that can proceed claims the resident first;
		# auto-craft fills the wait (e.g. planks for a ghost).
		if _construction_claims_call():
			return
		var remaining_list: Array = \
			_ghost_remaining_call()
		var reserve: Dictionary = _world_extras_ref().get("reserve_settings", {})
		var plan: Dictionary = _autonomy.plan_auto_craft(_inventory, remaining_list,
			reserve, _auto_craft_enabled and bool(_resident_auto_craft.get("gard", true)))
		if plan.is_empty():
			return
		_auto_craft_job = {"item_id": str(plan["item_id"]),
			"costs": plan["costs"], "progress_minutes": 0}
	_auto_craft_job["progress_minutes"] = int(_auto_craft_job.get("progress_minutes", 0)) + minutes
	if int(_auto_craft_job["progress_minutes"]) < _autonomy.craft_minutes():
		return
	var costs: Dictionary = _auto_craft_job.get("costs", {})
	for item_id in costs:
		if int(_inventory.get(item_id, 0)) < int(costs[item_id]):
			_auto_craft_job = {}
			return
	for item_id in costs:
		_inventory[item_id] = int(_inventory[item_id]) - int(costs[item_id])
	var made := str(_auto_craft_job.get("item_id", ""))
	_inventory[made] = int(_inventory.get(made, 0)) + 1
	_auto_craft_job = {}
	_settler.show_bubble(_autonomy.message("auto_craft_" + made, "作った。"))
	_refresh_inventory_call()


func set_auto_craft_enabled(enabled: bool) -> void:
	_auto_craft_enabled = enabled
	if not enabled:
		_auto_craft_job = {}
	var settings: Dictionary = _saves.load_settings()
	settings["auto_craft_enabled"] = enabled
	_saves.save_settings(settings)


func get_life_action_snapshot() -> Dictionary:
	return _life_action.duplicate(true)


## --- R.5 step 2: leisure, reserve UI, per-resident switch, chat ---

func set_resident_auto_craft_enabled(resident_id: String, enabled: bool) -> void:
	_resident_auto_craft[resident_id] = enabled
	if not enabled and resident_id == "gard":
		_auto_craft_job = {}
	var settings: Dictionary = _saves.load_settings()
	settings["auto_craft_enabled_by_resident"] = _resident_auto_craft.duplicate(true)
	_saves.save_settings(settings)
	if resident_id == "gard" and is_instance_valid(_resident_auto_craft_toggle):
		_resident_auto_craft_toggle.set_pressed_no_signal(enabled)


func get_reserve_settings() -> Dictionary:
	return (_world_extras_ref().get("reserve_settings", {}) as Dictionary).duplicate(true)


## Reserve (lock) materials auto-craft must not touch (R.2). Stored
## in the world state, so each save slot keeps its own reserve.
func set_reserve(item_id: String, amount: int) -> void:
	var reserve: Dictionary = _world_extras_ref().get("reserve_settings", {})
	var clamped: int = _autonomy.clamp_reserve(amount)
	if clamped > 0:
		reserve[item_id] = clamped
	else:
		reserve.erase(item_id)
	_world_extras_ref()["reserve_settings"] = reserve
	sync_reserve_ui()
	_refresh_mira_panel_call()


func sync_reserve_ui() -> void:
	var reserve: Dictionary = _world_extras_ref().get("reserve_settings", {})
	for item_id in _reserve_spinboxes:
		var spin: SpinBox = _reserve_spinboxes[item_id]
		if is_instance_valid(spin):
			spin.set_value_no_signal(int(reserve.get(str(item_id), 0)))


func get_leisure_snapshot() -> Dictionary:
	return _leisure_action.duplicate(true)


func present_object_kinds() -> Array:
	var kinds: Array = []
	for object_data in _area_view.get_object_snapshot():
		var kind := str(object_data.get("kind", ""))
		if not kinds.has(kind):
			kinds.append(kind)
	return kinds


## Leisure (R.3, priority 9): only with truly free hands - no life
## action, no orders, no construction/auto-craft claiming the
## resident. Evening leisure is the point of the 18:00 rule.
func _leisure_idle() -> bool:
	return _life_action.is_empty() and not _needs.sleeping \
		and _harvest_orders.is_empty() and _pending_resource_empty_call() \
		and not _has_pending_placement_call() \
		and _auto_craft_job.is_empty()


func advance_or_start_leisure(minutes: int) -> void:
	if minutes <= 0:
		return
	if not _leisure_idle():
		_leisure_action = {}
		return
	if _leisure_action.is_empty():
		# Auto-craft (priority 7) claims free hands before leisure,
		# except in the evening when no new work starts.
		if not _autonomy.evening_blocks_new_work(_clock.minute_of_day) \
				and _auto_craft_enabled \
				and bool(_resident_auto_craft.get("gard", true)):
			var remaining_list: Array = \
				_ghost_remaining_call()
			if not _autonomy.plan_auto_craft(_inventory, remaining_list,
					get_reserve_settings(), true).is_empty():
				return
		_start_leisure()
		return
	_advance_leisure(minutes)


func _start_leisure() -> void:
	var activity: Dictionary = _autonomy.choose_leisure(
		present_object_kinds(), _leisure_rotation, _needs.energy)
	if activity.is_empty():
		return
	var kinds: Array = activity.get("place_kinds", [])
	var cell := settler_cell()
	var place_kind := ""
	if not kinds.is_empty():
		cell = cell_beside_kinds(kinds, cell)
		if cell.x < 0:
			return
		for kind in kinds:
			if present_object_kinds().has(str(kind)):
				place_kind = str(kind)
				break
	else:
		# A walk: a nearby walkable cell, rotating direction.
		var offsets := [Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3),
			Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]
		for i in offsets.size():
			var candidate: Vector2i = settler_cell() + offsets[(_leisure_rotation + i) % offsets.size()]
			if _area_view.is_tile_walkable(candidate) \
					and not _area_view.find_path(settler_cell(), candidate).is_empty():
				cell = candidate
				break
	_leisure_action = {
		"id": str(activity.get("id", "walk")),
		"label": str(activity.get("label", "休憩中")),
		"bubble": str(activity.get("bubble", "")),
		"phase": "moving",
		"target": [cell.x, cell.y],
		"place_kind": place_kind,
		"remaining_minutes": _autonomy.leisure_minutes(activity, _leisure_rotation),
	}
	if cell == settler_cell():
		_arrive_leisure()
	else:
		var path: Array[Vector2i] = _area_view.find_path(settler_cell(), cell)
		if path.is_empty():
			_leisure_action = {}
			_leisure_rotation += 1
		else:
			_settler.follow_path(path, _area_view.tile_size)


func _arrive_leisure() -> void:
	_leisure_action["phase"] = "doing"
	var now_msec := Time.get_ticks_msec()
	if now_msec - _last_leisure_bubble_msec \
			>= int(_autonomy.leisure_bubble_interval_seconds() * 1000.0):
		_last_leisure_bubble_msec = now_msec
		var bubble := str(_leisure_action.get("bubble", ""))
		if not bubble.is_empty():
			_settler.show_bubble(bubble)


func _advance_leisure(minutes: int) -> void:
	if str(_leisure_action.get("phase", "")) == "moving":
		if not _settler.is_moving:
			_arrive_leisure()
		return
	# A nap recovers like sleep, scaled by the bed (R.3).
	if str(_leisure_action.get("id", "")) == "nap":
		var quality: float = _autonomy.sleep_quality(str(_leisure_action.get("place_kind", "grass_bed")))
		_needs.energy = minf(100.0, _needs.energy + 15.0 * quality * float(minutes) / 60.0)
	_leisure_action["remaining_minutes"] = \
		int(_leisure_action.get("remaining_minutes", 0)) - minutes
	if int(_leisure_action["remaining_minutes"]) <= 0:
		_leisure_action = {}
		_leisure_rotation += 1


## Conversation bubble when another resident is near (3.4). The
## second resident arrives in stage 3; this hook is what that
## system calls, with the radius/cooldown from data/autonomy.json.
func try_conversation(partner_name: String, partner_cell: Vector2i) -> bool:
	var distance := float(settler_cell().distance_to(partner_cell))
	var now_absolute: int = int(_clock.total_day_index) * 1440 + int(_clock.minute_of_day)
	if not _autonomy.can_converse(distance, _conversation_last_minute, now_absolute):
		return false
	_conversation_last_minute = now_absolute
	_settler.show_bubble(_autonomy.conversation_line(_leisure_rotation, partner_name))
	return true
