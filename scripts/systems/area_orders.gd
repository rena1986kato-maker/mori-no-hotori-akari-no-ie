extends RefCounted
## Area orders as one system (appendix G/U and V.4), moved out
## of main_controller.gd in the large-unit controller split
## (2027-01-02): the area graph state and its queued signpost
## orders, exploration state and preparation, far-gather
## planning, dispatching the head order (storm / omen / evening
## deferrals), walking to the signpost, the working timer and
## completion (survey, visit, far gather, exploration return
## with its record and new gathering spot) all live here. The
## map panel that receives the orders stays in
## scripts/ui/map_panel.gd; the pure graph and exploration
## logic stay in area_system.gd / exploration_system.gd.
##
## The controller keeps the world state and passes it in
## through setup(): the area / exploration / season / clock /
## needs objects, both views' nodes, the shared inventory and
## harvest queue and the status label, plus Callables for the
## save's world extras, weather and unlocks, raid state, Mira
## walking, construction placement, resident autonomy, reserve
## settings, object counts, resident count, records,
## notifications, autosave and the panel refreshes. The graph
## itself lives here; the controller's _area_graph is a
## compatibility property onto it, so new-game generation and
## save loading keep working. Nothing on screen or in the save
## changes.

var _ctx: Dictionary = {}
var _areas = null
var _exploration = null
var _seasons = null
var _clock = null
var _needs = null
var _area_view: Node
var _settler: Node
var _status_label: Label
var _inventory: Dictionary = {}
var _harvest_orders: Array = []
var _graph: Dictionary = {}


func setup(context: Dictionary) -> void:
	_ctx = context
	_areas = context["areas"]
	_exploration = context["exploration"]
	_seasons = context["seasons"]
	_clock = context["clock"]
	_needs = context["needs"]
	_area_view = context["area_view"]
	_settler = context["settler"]
	_status_label = context["status_label"]
	_inventory = context["inventory"]
	_harvest_orders = context["harvest_orders"]


func _world_extras_ref() -> Dictionary:
	return (_ctx["world_extras"] as Callable).call()


func _today_weather_call() -> String:
	return str((_ctx["today_weather"] as Callable).call())


func _is_unlocked_call(unlock_id: String) -> bool:
	return bool((_ctx["is_unlocked"] as Callable).call(unlock_id))


func _raid_enabled_call() -> bool:
	return bool((_ctx["raid_enabled"] as Callable).call())


func _raid_state_call() -> Dictionary:
	return (_ctx["raid_state"] as Callable).call()


func _mira_walking_call() -> bool:
	return bool((_ctx["mira_walking"] as Callable).call())


func _has_pending_placement_call() -> bool:
	return bool((_ctx["has_pending_placement"] as Callable).call())


func _life_action_empty_call() -> bool:
	return bool((_ctx["life_action_empty"] as Callable).call())


func _clear_idle_actions_call() -> void:
	(_ctx["clear_idle_actions"] as Callable).call()


func _settler_cell_call() -> Vector2i:
	return (_ctx["settler_cell"] as Callable).call()


func _reserve_settings_call() -> Dictionary:
	return (_ctx["reserve_settings"] as Callable).call()


func _object_kind_count_call(kind: String) -> int:
	return int((_ctx["object_kind_count"] as Callable).call(kind))


func _resident_count_call() -> int:
	return int((_ctx["resident_count"] as Callable).call())


func _weather_state_call() -> Dictionary:
	return (_ctx["weather_state"] as Callable).call()


func _add_record_call(record_id: String, title: String,
		text: String) -> void:
	(_ctx["add_record"] as Callable).call(record_id, title, text)


func _notify_call(kind: String, text: String,
		actions: Array = []) -> int:
	return int((_ctx["notify"] as Callable).call(kind, text,
		actions))


func _autosave_call(trigger: String) -> bool:
	return bool((_ctx["autosave"] as Callable).call(trigger))


func _refresh_inventory_call() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _refresh_map_panel_call() -> void:
	(_ctx["refresh_map_panel"] as Callable).call()


func _refresh_order_list_call() -> void:
	(_ctx["refresh_order_list"] as Callable).call()


func _dispatch_harvest_call() -> void:
	(_ctx["dispatch_harvest"] as Callable).call()


func _update_mini_title_call() -> void:
	(_ctx["update_mini_title"] as Callable).call()


func _update_clock_call() -> void:
	(_ctx["update_clock"] as Callable).call()


func state() -> Dictionary:
	if _areas.config.is_empty():
		_areas.load_config()
	if _graph.is_empty():
		_graph = _areas.normalize_state({})
	return _graph


func get_state() -> Dictionary:
	return state().duplicate(true)


func node(node_id: String) -> Dictionary:
	return _areas.node_by_id(state(), node_id).duplicate(true)


func selected_field() -> String:
	return str(state().get("selected_field", ""))


func field_display_name() -> String:
	var selected := selected_field()
	if selected.is_empty():
		return "獣道"
	return _areas.display_name(state(), selected)


func orders() -> Array:
	var state := state()
	if not state.get("orders") is Array:
		state["orders"] = []
	return state["orders"]


func order_active() -> bool:
	var orders := orders()
	return not orders.is_empty() \
		and str(orders[0].get("phase", "")) in ["walking", "working"]


func order_walking() -> bool:
	var orders := orders()
	return not orders.is_empty() \
		and str(orders[0].get("phase", "")) == "walking"


## Exploration state, normalized in place. Old saves without the
## section read as no trips yet (V.5).
func exploration_state() -> Dictionary:
	var state = _world_extras_ref().get("exploration", {})
	if not state is Dictionary:
		state = {}
		_world_extras_ref()["exploration"] = state
	if not state.has("count"):
		state["count"] = 0
	if not state.get("log") is Array:
		state["log"] = []
	if not state.get("explored_nodes") is Array:
		state["explored_nodes"] = []
	return state


func get_exploration_state() -> Dictionary:
	return exploration_state().duplicate(true)


## Preparation at hand right now, reserve excluded (V.4).
func exploration_preparation(kind_id: String) -> Dictionary:
	var reserve := _reserve_settings_call()
	var available: Dictionary = {}
	for item_id in _inventory:
		available[item_id] = maxi(int(_inventory[item_id])
			- int(reserve.get(item_id, 0)), 0)
	return _exploration.preparation(kind_id, available,
		_object_kind_count_call("ward_lamp"))


## Items this far-gather trip will actually bring back: the
## ordered quantity, capped by carry capacity and spot stock.
func far_gather_planned(order: Dictionary) -> int:
	var node: Dictionary = _areas.node_by_id(state(),
		str(order.get("to", "")))
	var spot: Dictionary = _areas.spot_for(node, str(order.get("item_id", "")))
	var wanted := int(round(float(int(order.get("quantity",
		_areas.carry_capacity()))) * _seasons.gather_multiplier(
		_clock.season_index, str(order.get("item_id", "")))))
	return mini(maxi(wanted, 0),
		mini(_areas.carry_capacity(),
			int(spot.get("remaining", 0))))


func far_gather_has_light(order: Dictionary) -> bool:
	var node: Dictionary = _areas.node_by_id(state(),
		str(order.get("to", "")))
	if not _areas.is_danger_kind(str(node.get("kind", ""))):
		return true
	return int(_inventory.get("torch", 0)) > 0


## Start the head area order when the resident is free, behind
## harvest orders and Mira. An order that cannot return by 18:00
## stays queued for tomorrow with the reason shown (U.2/G.3).
func dispatch() -> bool:
	var orders := orders()
	if _today_weather_call() == "storm":
		if not orders.is_empty() \
				and str(orders[0].get("kind", "")) == "explore" \
				and str(orders[0].get("phase", "")) == "waiting" \
				and not bool(orders[0].get("deferred", false)):
			orders[0]["deferred"] = true
			orders[0]["deferred_reason"] = "storm"
			_status_label.text = _exploration.message(
				"deferred_storm", "嵐のため、探索は明日に持ち越す。")
			_refresh_map_panel_call()
		return false
	if orders.is_empty():
		return false
	var order: Dictionary = orders[0]
	if str(order.get("phase", "")) != "waiting":
		return true
	if _needs.sleeping or not _life_action_empty_call() \
			or not _harvest_orders.is_empty() or _mira_walking_call() \
			or _has_pending_placement_call():
		return false
	var target: Dictionary = _areas.node_by_id(state(),
		str(order.get("to", "")))
	var distance := int(target.get("distance", 1))
	# Exploration does not depart on a raid-omen day (V.4).
	if str(order.get("kind", "")) == "explore" and _raid_enabled_call() \
			and int(_raid_state_call().get("next_day", -1)) \
				== _clock.total_day_index + 1:
		if not bool(order.get("deferred", false)):
			order["deferred"] = true
			order["deferred_reason"] = "omen"
			_status_label.text = _exploration.message(
				"deferred_omen",
				"襲撃の予兆があるため、探索は明日に持ち越す。")
			_refresh_map_panel_call()
			_refresh_order_list_call()
		return false
	var gather_minutes := 0
	if str(order.get("kind", "")) == "explore":
		gather_minutes = _exploration.onsite_minutes()
	if str(order.get("kind", "")) == "gather":
		if far_gather_planned(order) <= 0:
			orders.pop_front()
			_status_label.text = _areas.message("far_gather_empty",
				"%sの%sはもう残っていない。") % [
				_areas.display_name(state(),
					str(order.get("to", ""))),
				_areas.item_name(str(order.get("item_id", "")))]
			_notify_call("info", _status_label.text)
			_refresh_map_panel_call()
			_refresh_order_list_call()
			return dispatch()
		gather_minutes = _areas.gather_minutes(
			str(target.get("kind", "")),
			far_gather_planned(order),
			far_gather_has_light(order))
	if not _areas.can_finish_by(_clock.minute_of_day,
			str(order.get("kind", "")), distance, gather_minutes,
			_today_weather_call() == "snow", _is_unlocked_call("shortcut")):
		if not bool(order.get("deferred", false)):
			order["deferred"] = true
			order["deferred_reason"] = "evening"
			_status_label.text = _areas.message("deferred_evening",
				"18:00までに戻れないため、明日に持ち越す。")
			_refresh_map_panel_call()
		return false
	order["deferred"] = false
	_clear_idle_actions_call()
	order["phase"] = "walking"
	var cell := signpost_cell()
	if cell.x < 0 or cell == _settler_cell_call():
		begin_work()
		return true
	var path: Array[Vector2i] = _area_view.find_path(
		_settler_cell_call(), cell)
	if path.is_empty():
		begin_work()
		return true
	_settler.follow_path(path, _area_view.tile_size)
	_refresh_map_panel_call()
	return true


func signpost_cell() -> Vector2i:
	var signpost: Vector2i = _areas.signpost_tile()
	var start := _settler_cell_call()
	var best := Vector2i(-1, -1)
	var best_length := 2147483647
	for offset in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1),
			Vector2i(-1, 1), Vector2i(1, 1), Vector2i.ZERO]:
		var candidate: Vector2i = signpost + offset
		if not _area_view.is_tile_walkable(candidate):
			continue
		if candidate == start:
			return start
		var path: Array[Vector2i] = _area_view.find_path(
			start, candidate)
		if not path.is_empty() and path.size() < best_length:
			best_length = path.size()
			best = candidate
	return best


func begin_work() -> void:
	var orders := orders()
	if orders.is_empty():
		return
	var order: Dictionary = orders[0]
	var target: Dictionary = _areas.node_by_id(state(),
		str(order.get("to", "")))
	order["phase"] = "working"
	var kind := str(order.get("kind", ""))
	if kind == "survey":
		order["remaining"] = _areas.survey_minutes()
	elif kind == "gather":
		# Round trip plus gathering; a torch is consumed as the
		# light for a danger area (appendix F: 1回分).
		var planned := far_gather_planned(order)
		order["planned"] = planned
		var has_light := far_gather_has_light(order)
		if _areas.is_danger_kind(str(target.get("kind", ""))) \
				and has_light:
			_inventory["torch"] = int(_inventory.get("torch", 0)) - 1
			_refresh_inventory_call()
		order["remaining"] = _areas.order_minutes("gather",
			int(target.get("distance", 1)),
			_areas.gather_minutes(str(target.get("kind", "")),
				planned, has_light),
			_today_weather_call() == "snow", _is_unlocked_call("shortcut"))
	elif kind == "explore":
		# Preparation is settled at departure: one meal and a
		# torch are consumed, rope and herbs come back (V.4).
		var prep := exploration_preparation(
			str(target.get("kind", "")))
		order["prep"] = prep
		order["residents"] = _resident_count_call()
		if bool(prep.get("has_food", false)):
			var food_item := str(prep.get("food_item", ""))
			_inventory[food_item] = int(
				_inventory.get(food_item, 0)) - 1
		if bool(prep.get("consume_torch", false)):
			_inventory["torch"] = int(
				_inventory.get("torch", 0)) - 1
		_refresh_inventory_call()
		order["remaining"] = _areas.order_minutes("explore",
			int(target.get("distance", 1)),
			_exploration.onsite_minutes(),
			_today_weather_call() == "snow", _is_unlocked_call("shortcut"))
	else:
		order["remaining"] = _areas.travel_minutes(
			int(target.get("distance", 1)),
			_today_weather_call() == "snow", _is_unlocked_call("shortcut"))
	_refresh_map_panel_call()
	_refresh_order_list_call()


## Advance the working area-order timer by game minutes.
## Completion moves the state forward (or brings the far-gather
## haul home), notifies, autosaves where U.4 lists it, and lets
## the next queued instruction start.
func advance(minutes: int) -> bool:
	var orders := orders()
	if orders.is_empty() or minutes <= 0:
		return false
	var order: Dictionary = orders[0]
	if str(order.get("phase", "")) != "working":
		return false
	order["remaining"] = int(order.get("remaining", 0)) - minutes
	if int(order["remaining"]) > 0:
		return false
	orders.pop_front()
	var state := state()
	var to_id := str(order.get("to", ""))
	var node: Dictionary = _areas.node_by_id(state, to_id)
	if str(order.get("kind", "")) == "survey":
		_areas.advance_state(state, to_id, "known")
		_status_label.text = _areas.message("survey_done",
			"道の先は%sだった。主な素材：%s") % [
			_areas.kind_name(str(node.get("kind", ""))),
			_areas.kind_materials_text(str(node.get("kind", "")))]
		_autosave_call("area_known")
	elif str(order.get("kind", "")) == "gather":
		var item_id := str(order.get("item_id", ""))
		var spot: Dictionary = _areas.spot_for(node, item_id)
		var brought := mini(int(order.get("planned",
			order.get("quantity", 0))),
			int(spot.get("remaining", 0)))
		if not spot.is_empty():
			spot["remaining"] = int(spot.get("remaining", 0)) \
				- brought
		if brought > 0:
			_inventory[item_id] = int(_inventory.get(item_id, 0)) \
				+ brought
			_refresh_inventory_call()
		_status_label.text = _areas.message("far_gather_done",
			"%sから%s×%dを持ち帰った。") % [
			_areas.display_name(state, to_id),
			_areas.item_name(item_id), brought]
	elif str(order.get("kind", "")) == "explore":
		complete_exploration(order, node, to_id)
	else:
		_areas.advance_state(state, to_id, "visited")
		state["selected_field"] = to_id
		_status_label.text = _areas.message("visit_done",
			"%sに着いた。小窓に表示する。") % _areas.display_name(
			state, to_id)
		_autosave_call("area_visited")
	_notify_call("info", _status_label.text)
	_settler.show_bubble(_status_label.text)
	_update_mini_title_call()
	_update_clock_call()
	_refresh_map_panel_call()
	_refresh_order_list_call()
	if not _harvest_orders.is_empty():
		_dispatch_harvest_call()
	else:
		dispatch()
	return true


## Exploration return (V.4): discoveries into the inventory, a
## record and a new gathering spot the first time a place is
## explored deep, the trip in the saved log, and a report.
func complete_exploration(order: Dictionary, node: Dictionary,
		to_id: String) -> void:
	var kind_id := str(node.get("kind", ""))
	var prep: Dictionary = order.get("prep", {})
	if prep.is_empty():
		prep = exploration_preparation(kind_id)
	var state := exploration_state()
	var result: Dictionary = _exploration.discoveries(kind_id, prep,
		int(order.get("residents", _resident_count_call())),
		int(_weather_state_call().get("seed", 0)),
		int(state.get("count", 0)), to_id)
	var items: Dictionary = result.get("items", {})
	var parts: Array[String] = []
	for item_id in items:
		_inventory[item_id] = int(_inventory.get(item_id, 0)) \
			+ int(items[item_id])
		parts.append("%s×%d" % [
			_exploration.item_name(str(item_id)),
			int(items[item_id])])
	_refresh_inventory_call()
	var deep := bool(result.get("deep", false))
	var first_deep := deep \
		and not (state["explored_nodes"] as Array).has(to_id)
	if first_deep:
		(state["explored_nodes"] as Array).append(to_id)
		var kind_data: Dictionary = _exploration.kinds.get(
			kind_id, {})
		_add_record_call("exploration_" + to_id,
			str(kind_data.get("record_title", "探索の記録")),
			str(kind_data.get("record_text", "")))
		# A new gathering spot where the deep table points.
		var deep_table: Array = kind_data.get("deep", [])
		if not deep_table.is_empty():
			var spot_item := str(deep_table[0])
			if _areas.spot_for(node, spot_item).is_empty():
				(node.get("spots", []) as Array).append({
					"item": spot_item,
					"remaining": int(_exploration.rules.get(
						"new_spot_amount", 10)),
					"max": int(_exploration.rules.get(
						"new_spot_amount", 10))})
	state["count"] = int(state.get("count", 0)) + 1
	(state["log"] as Array).append({
		"day": _clock.total_day_index, "node_id": to_id,
		"kind": kind_id, "danger": _exploration.danger_for(kind_id),
		"deep": deep, "items": items.duplicate(true)})
	var area_name: String = _areas.display_name(state(), to_id)
	_status_label.text = _exploration.message("report",
		"%sの探索から帰った。%sを持ち帰った。") % [
		area_name, "・".join(parts)] if not parts.is_empty() \
		else _exploration.message("report_empty",
			"%sの探索から帰った。") % area_name
	_status_label.text += _exploration.message("deep",
		"奥まで進んだ。") if deep else _exploration.message(
			"entrance_only", "入口付近だけを見て帰った。")
	if first_deep:
		_status_label.text += _exploration.message("new_spot",
			"新しい採取地点も見つけた。")
		_status_label.text += _exploration.message(
			"record_added", "記録をギャラリーに加えた。")
	_autosave_call("exploration_return")
