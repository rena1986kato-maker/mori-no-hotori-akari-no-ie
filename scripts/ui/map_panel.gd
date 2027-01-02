extends RefCounted
## The map panel as one system (appendix G/U, U.5 step 1 and
## step 3, V.4), moved out of main_controller.gd in the
## large-unit controller split (2027-01-02): panel construction,
## display refresh (node diagram, frontier actions, far-gather
## and exploration buttons, queued order rows), field selection
## from the map, and the receiving side of the area orders
## (survey / visit / far gather / exploration queueing and
## cancellation) all live here. Line and button wording still
## comes from map_panel_text.gd (split step 10). The trip
## itself (dispatch, walking, completion) stays in the
## controller, which owns the resident and the clock.
##
## The controller keeps the world state and passes it in through
## setup(): the area and exploration system objects, the status
## label, plus Callables for the stored area state and order
## queue, the selected field, the main view focus, view
## swapping, notifications, the inventory, exploration
## preparation, order dispatch, the instruction list, the mini
## window title, the clock display and stopping the resident.
## Nothing on screen or in the save changes.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const MapPanelTextScript = preload(
	"res://scripts/ui/map_panel_text.gd")

var _ctx: Dictionary = {}
var _areas = null
var _exploration = null
var _status_label: Label
var _panel: PanelContainer
var _map_area: Control
var _map_info_label: Label
var _map_actions_box: VBoxContainer
var _text: String = ""


func setup(context: Dictionary) -> void:
	_ctx = context
	_areas = context["areas"]
	_exploration = context["exploration"]
	_status_label = context["status_label"]


func panel_text() -> String:
	return _text


func _state() -> Dictionary:
	if _ctx.is_empty():
		return {}
	return (_ctx["state"] as Callable).call()


func _orders() -> Array:
	return (_ctx["orders"] as Callable).call()


func _selected_field() -> String:
	return str((_ctx["selected_field"] as Callable).call())


func _main_focus() -> String:
	return str((_ctx["main_focus"] as Callable).call())


func _swap_views() -> void:
	(_ctx["swap_views"] as Callable).call()


func _notify(kind: String, text: String) -> void:
	(_ctx["notify"] as Callable).call(kind, text)


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _exploration_preparation(kind_id: String) -> Dictionary:
	return (_ctx["exploration_preparation"] as Callable).call(
		kind_id)


func _dispatch_area_order() -> void:
	(_ctx["dispatch_area_order"] as Callable).call()


func _dispatch_harvest_order() -> void:
	(_ctx["dispatch_harvest_order"] as Callable).call()


func _has_harvest_orders() -> bool:
	return bool((_ctx["has_harvest_orders"] as Callable).call())


func _refresh_order_list() -> void:
	(_ctx["refresh_order_list"] as Callable).call()


func _update_mini_title() -> void:
	(_ctx["update_mini_title"] as Callable).call()


func _update_clock_display() -> void:
	(_ctx["update_clock"] as Callable).call()


func _stop_settler() -> void:
	(_ctx["stop_settler"] as Callable).call()


func build(canvas: CanvasLayer) -> void:
	_panel = PanelContainer.new()
	_panel.name = "MapPanel"
	_panel.position = Vector2(320, 80)
	_panel.custom_minimum_size = Vector2(640, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	_panel.visible = false
	canvas.add_child(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	_panel.add_child(stack)
	var title := Label.new()
	title.text = _areas.message("map_title", "地図")
	HudStyleScript.style_label(title, 16, Color("f5d9a0"))
	stack.add_child(title)
	var hint := Label.new()
	hint.text = _areas.message("map_hint", "")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyleScript.style_label(hint, 12, Color("b8a888"))
	stack.add_child(hint)
	_map_area = Control.new()
	_map_area.name = "MapArea"
	_map_area.custom_minimum_size = Vector2(600, 330)
	_map_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_map_area)
	_map_info_label = Label.new()
	_map_info_label.name = "MapInfo"
	_map_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyleScript.style_label(_map_info_label, 12)
	stack.add_child(_map_info_label)
	_map_actions_box = VBoxContainer.new()
	_map_actions_box.name = "MapActions"
	_map_actions_box.add_theme_constant_override("separation", 4)
	stack.add_child(_map_actions_box)
	var close_button := Button.new()
	close_button.name = "MapCloseButton"
	close_button.text = _areas.message("close_button", "閉じる")
	HudStyleScript.style_button(close_button)
	close_button.pressed.connect(close_panel)
	stack.add_child(close_button)
	refresh()


func open_panel() -> void:
	refresh()
	if is_instance_valid(_panel):
		_panel.visible = true


func close_panel() -> void:
	if is_instance_valid(_panel):
		_panel.visible = false


func toggle_panel() -> void:
	if is_instance_valid(_panel) and _panel.visible:
		close_panel()
	else:
		open_panel()


func is_visible() -> bool:
	return is_instance_valid(_panel) and _panel.visible


## Map click on a visited area selects it as the field shown in the
## mini window (U.2); clicking base swaps main/mini back, known
## areas only show their information.
func select_field_area(node_id: String) -> bool:
	var state := _state()
	var node: Dictionary = _areas.node_by_id(state, node_id)
	if node.is_empty():
		return false
	var node_state := str(node.get("state", ""))
	if node_id == "base":
		if _main_focus() != "base":
			_swap_views()
		_status_label.text = _areas.message("selected",
			"選んだフィールド：%s") % "拠点"
		return true
	if node_state == "visited":
		state["selected_field"] = node_id
		_status_label.text = _areas.message("selected",
			"選んだフィールド：%s") % _areas.display_name(state, node_id)
		_update_mini_title()
		_update_clock_display()
		refresh()
		return true
	if node_state == "known":
		_status_label.text = _areas.message("known_info",
			"%s（%s）主な素材：%s。行ってみると訪問済みになる。") % [
			_areas.kind_name(str(node.get("kind", ""))),
			str(_areas.kinds.get(str(node.get("kind", "")),
				{}).get("category", "")),
			_areas.kind_materials_text(str(node.get("kind", "")))]
		refresh()
		return false
	_status_label.text = _areas.message("unknown_name", "？")
	refresh()
	return false


func order_survey(from_id: String, to_id: String) -> bool:
	return queue_area_order("survey", from_id, to_id)


func order_visit(from_id: String, to_id: String) -> bool:
	return queue_area_order("visit", from_id, to_id)


## Far gathering (U.2/G.3): queue a trip to a visited area's
## gathering spot, bringing back at most the carry capacity.
## The order list shows the material and area name.
func order_far_gather(node_id: String, item_id: String,
		quantity: int = 0) -> bool:
	var state := _state()
	if not _areas.can_far_gather(state, node_id, item_id):
		return false
	for existing in _orders():
		if str(existing.get("kind", "")) == "gather" \
				and str(existing.get("to", "")) == node_id \
				and str(existing.get("item_id", "")) == item_id:
			return false
	var node: Dictionary = _areas.node_by_id(state, node_id)
	var remaining := int(_areas.spot_for(node, item_id).get(
		"remaining", 0))
	var wanted: int = quantity if quantity > 0 \
		else _areas.carry_capacity()
	var planned := mini(wanted,
		mini(_areas.carry_capacity(), remaining))
	_orders().append({"kind": "gather", "from": "base",
		"to": node_id, "item_id": item_id, "quantity": planned,
		"phase": "waiting", "remaining": 0, "deferred": false})
	_status_label.text = _areas.message("far_gather_ordered",
		"%sへ%sを採りに行く指示を予約した（最大%d個）。") % [
		_areas.display_name(state, node_id),
		_areas.item_name(item_id), planned]
	if _areas.is_danger_kind(str(node.get("kind", ""))):
		_status_label.text += _areas.message(
			"far_gather_danger_light", "松明を持って行く。") \
			if int(_inventory().get("torch", 0)) > 0 \
			else _areas.message("far_gather_danger_no_light",
				"灯りがないため、危険エリアでは採取がゆっくりになる。")
	_notify("info", _status_label.text)
	refresh()
	_refresh_order_list()
	_dispatch_area_order()
	return true


## Queue an exploration trip to a visited danger area (V.4).
## Missing preparation is shown but never blocks the order.
func order_exploration(node_id: String) -> bool:
	var state := _state()
	var node: Dictionary = _areas.node_by_id(state, node_id)
	if node.is_empty() or str(node.get("state", "")) != "visited":
		return false
	var kind_id := str(node.get("kind", ""))
	if not _exploration.is_explorable(kind_id):
		return false
	for existing in _orders():
		if str(existing.get("kind", "")) == "explore" \
				and str(existing.get("to", "")) == node_id:
			return false
	var danger: int = _exploration.danger_for(kind_id)
	_orders().append({"kind": "explore", "from": "base",
		"to": node_id, "danger": danger,
		"phase": "waiting", "remaining": 0, "deferred": false})
	var prep := _exploration_preparation(kind_id)
	_status_label.text = _exploration.message("ordered",
		"%sへの探索指示を予約した（危険度%d）。") % [
		_areas.display_name(state, node_id), danger]
	_status_label.text += _exploration.message("prep_missing",
		"足りない備え：%s。") % _exploration.missing_text(prep) \
		if not (prep.get("missing", []) as Array).is_empty() \
		else _exploration.message("prep_ready", "準備を確認した。")
	_notify("info", _status_label.text)
	refresh()
	_refresh_order_list()
	_dispatch_area_order()
	return true


## Cancel a queued far-gather order by its index in the area
## order queue (the instruction list's 取消 button).
func cancel_area_order(index: int) -> bool:
	var orders := _orders()
	if index < 0 or index >= orders.size():
		return false
	var was_active := index == 0 \
		and str(orders[0].get("phase", "")) in ["walking", "working"]
	var cancelled_kind := str(orders[index].get("kind", ""))
	orders.remove_at(index)
	if was_active:
		_stop_settler()
	_status_label.text = _exploration.message("cancelled",
		"探索の指示を取り消した。") \
		if cancelled_kind == "explore" \
		else _areas.message("order_cancelled",
			"指示を取り消した。")
	refresh()
	_refresh_order_list()
	if _has_harvest_orders():
		_dispatch_harvest_order()
	else:
		_dispatch_area_order()
	return true


func queue_area_order(kind: String, from_id: String,
		to_id: String) -> bool:
	var state := _state()
	if not _areas.can_order(state, kind, from_id, to_id):
		return false
	for existing in _orders():
		if str(existing.get("kind", "")) == kind \
				and str(existing.get("to", "")) == to_id:
			return false
	_orders().append({"kind": kind, "from": from_id,
		"to": to_id, "phase": "waiting", "remaining": 0,
		"deferred": false})
	var target_name: String = _areas.display_name(state, to_id)
	_status_label.text = _areas.message("survey_ordered",
		"道標を調べる指示を予約した。") if kind == "survey" \
		else _areas.message("visit_ordered",
			"%sへ行ってみる指示を予約した。") % target_name
	refresh()
	_dispatch_area_order()
	return true


func refresh() -> void:
	if not is_instance_valid(_map_area):
		return
	var state := _state()
	for child in _map_area.get_children():
		child.queue_free()
	var lines: Array[String] = []
	var size := Vector2(600, 330)
	for edge in state.get("edges", []):
		if not edge is Array or edge.size() != 2:
			continue
		var a: Dictionary = _areas.node_by_id(state, str(edge[0]))
		var b: Dictionary = _areas.node_by_id(state, str(edge[1]))
		if a.is_empty() or b.is_empty():
			continue
		var line := Line2D.new()
		line.width = 2.0
		line.default_color = Color(0.72, 0.60, 0.40, 0.7)
		line.points = PackedVector2Array([
			Vector2(float(a.get("x", 0.5)), float(a.get("y", 0.5))) * size,
			Vector2(float(b.get("x", 0.5)), float(b.get("y", 0.5))) * size])
		_map_area.add_child(line)
	for node in state.get("nodes", []):
		var node_id := str(node.get("id", ""))
		var label := MapPanelTextScript.node_label(
			_areas.display_name(state, node_id),
			node_id == _selected_field())
		lines.append(label)
		var button := Button.new()
		button.name = "MapNode_" + node_id
		button.text = label
		button.custom_minimum_size = Vector2(104, 30)
		button.size = Vector2(104, 30)
		button.position = Vector2(
			float(node.get("x", 0.5)) * size.x - 52.0,
			float(node.get("y", 0.5)) * size.y - 15.0)
		if str(node.get("state", "")) != "undiscovered":
			button.tooltip_text = _areas.kind_materials_text(
				str(node.get("kind", "")))
		HudStyleScript.style_button(button)
		button.pressed.connect(select_field_area.bind(node_id))
		_map_area.add_child(button)
	for child in _map_actions_box.get_children():
		child.queue_free()
	for action in _areas.frontier_actions(state):
		var kind := str(action.get("kind", ""))
		var text := MapPanelTextScript.frontier_action_text(
			_areas.message, kind,
			_areas.display_name(state, str(action.get("from", ""))),
			_areas.display_name(state, str(action.get("to", ""))))
		lines.append(text)
		var action_button := Button.new()
		action_button.name = "MapAction_%s_%s" % [kind,
			str(action.get("to", ""))]
		action_button.text = text
		HudStyleScript.style_button(action_button)
		action_button.pressed.connect(queue_area_order.bind(kind,
			str(action.get("from", "")), str(action.get("to", ""))))
		_map_actions_box.add_child(action_button)
	# Far gathering from the selected visited field (U.2): one
	# button per spot with stock left, danger noted in the text.
	var selected_node: Dictionary = _areas.node_by_id(state, _selected_field())
	if not selected_node.is_empty() \
			and _selected_field() != "base" \
			and str(selected_node.get("state", "")) == "visited":
		for spot in selected_node.get("spots", []):
			if not spot is Dictionary \
					or int(spot.get("remaining", 0)) <= 0:
				continue
			var item_id := str(spot.get("item", ""))
			var gather_text := MapPanelTextScript.far_gather_text(
				_areas.message,
				_areas.display_name(state, _selected_field()),
				_areas.item_name(item_id),
				int(spot.get("remaining", 0)),
				_areas.is_danger_kind(
					str(selected_node.get("kind", ""))))
			lines.append(gather_text)
			var gather_button := Button.new()
			gather_button.name = "MapGather_%s" % item_id
			gather_button.text = gather_text
			HudStyleScript.style_button(gather_button)
			gather_button.pressed.connect(order_far_gather.bind(
				_selected_field(), item_id))
			_map_actions_box.add_child(gather_button)
	if not selected_node.is_empty() \
			and _selected_field() != "base" \
			and str(selected_node.get("state", "")) == "visited" \
			and _exploration.is_explorable(
				str(selected_node.get("kind", ""))):
		var explore_kind := str(selected_node.get("kind", ""))
		var explore_prep := _exploration_preparation(explore_kind)
		var explore_text := MapPanelTextScript.explore_text(
			_exploration.message,
			_areas.display_name(state, _selected_field()),
			_exploration.danger_for(explore_kind),
			explore_prep.get("missing", []),
			_exploration.missing_text(explore_prep))
		lines.append(explore_text)
		var explore_button := Button.new()
		explore_button.name = "MapExplore"
		explore_button.text = explore_text
		HudStyleScript.style_button(explore_button)
		explore_button.pressed.connect(order_exploration.bind(
			_selected_field()))
		_map_actions_box.add_child(explore_button)
	for order in _orders():
		var order_text := MapPanelTextScript.order_row_text(
			_areas.message, _exploration.message, order,
			_areas.display_name(state, str(order.get("to", ""))),
			_areas.item_name(str(order.get("item_id", "")))
				if str(order.get("kind", "")) == "gather" else "")
		lines.append(order_text)
		var order_label := Label.new()
		order_label.text = order_text
		HudStyleScript.style_label(order_label, 12, Color("b8a888"))
		_map_actions_box.add_child(order_label)
	_text = "\n".join(lines)
	if is_instance_valid(_map_info_label):
		_map_info_label.text = _status_label.text \
			if is_instance_valid(_status_label) else ""
