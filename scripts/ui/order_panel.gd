extends RefCounted
## The instruction (harvest order) panel and list as one system
## (appendix P, with the far-gather / exploration rows of G.4 /
## U.2 sharing the list), moved out of main_controller.gd in the
## large-unit controller split (2027-01-02): the quantity / target
## / urgent controls and the order list construction, display
## refresh, range-drag selection and confirmation, and the
## receiving and running side of harvest orders (queue, cancel,
## reorder, shortage orders, dispatch, exhaustion and collecting)
## all live here. Line wording still comes from
## order_list_text.gd (split step 11). Input routing, the drag
## state itself and settler-arrival routing stay in the
## controller, which owns the clock, the needs and the other
## systems; this module only calls back into it through the
## Callables passed to setup().
##
## The controller keeps the world state and passes it in through
## setup(): the area view, the settler, the status label, the
## shared order queue (mutated in place, so the controller's
## emptiness checks keep working), the order messages and limits
## from data/orders.json, the range overlay, the area /
## exploration / season / autonomy systems, plus Callables for
## the inventory, notifications, weather, sleeping, the clock,
## seasonal gather amounts, inventory refresh, area state and
## orders, cancelling an area order, whether an area order is
## active, and dispatching Mira and area orders when the harvest
## queue empties. The next order id lives here and is read /
## restored by the save code through next_order_id() /
## set_next_order_id(). Nothing on screen or in the save changes.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const OrderListTextScript = preload(
	"res://scripts/ui/order_list_text.gd")

var _ctx: Dictionary = {}
var _area_view: Node
var _settler: Node
var _status_label: Label
var _orders: Array = []
var _messages: Dictionary = {}
var _max_quantity: int = 99
var _range_min_drag: float = 12.0
var _range_overlay: Node
var _areas = null
var _exploration = null
var _seasons = null
var _autonomy = null
var _next_id: int = 1
var _quantity: SpinBox
var _target_toggle: CheckBox
var _urgent_toggle: CheckBox
var _notice: Label
var _list: VBoxContainer


func setup(context: Dictionary) -> void:
	_ctx = context
	_area_view = context["area_view"]
	_settler = context["settler"]
	_status_label = context["status_label"]
	_orders = context["orders"]
	_messages = context["messages"]
	_max_quantity = int(context["max_quantity"])
	_range_min_drag = float(context["range_min_drag"])
	_range_overlay = context["range_overlay"]
	_areas = context["areas"]
	_exploration = context["exploration"]
	_seasons = context["seasons"]
	_autonomy = context["autonomy"]


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _notify(kind: String, text: String) -> void:
	(_ctx["notify"] as Callable).call(kind, text)


func _today_weather() -> String:
	return str((_ctx["today_weather"] as Callable).call())


func _sleeping() -> bool:
	return bool((_ctx["sleeping"] as Callable).call())


func _minute_of_day() -> int:
	return int((_ctx["minute_of_day"] as Callable).call())


func _total_day_index() -> int:
	return int((_ctx["total_day_index"] as Callable).call())


func _seasonal_gather_amount_call(item_id: String,
		amount: int) -> int:
	return int((_ctx["seasonal_gather_amount"] as Callable).call(
		item_id, amount))


func _refresh_inventory() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _area_state() -> Dictionary:
	return (_ctx["area_state"] as Callable).call()


func _area_orders() -> Array:
	return (_ctx["area_orders"] as Callable).call()


func _area_order_active() -> bool:
	return bool((_ctx["area_order_active"] as Callable).call())


func _dispatch_mira() -> void:
	(_ctx["dispatch_mira"] as Callable).call()


func _dispatch_area() -> void:
	(_ctx["dispatch_area"] as Callable).call()


func next_order_id() -> int:
	return _next_id


func set_next_order_id(value: int) -> void:
	_next_id = value


func clear_notice() -> void:
	if is_instance_valid(_notice):
		_notice.text = ""


## Builds the quantity / kind controls, the notice line and the
## order list into the main panel stack (appendix P.1-P.2).
func build_into(stack: VBoxContainer) -> void:
		var harvest_controls := HBoxContainer.new()
		var quantity_label := Label.new()
		quantity_label.text = "採取数"
		HudStyleScript.style_label(quantity_label)
		harvest_controls.add_child(quantity_label)
		_quantity = SpinBox.new()
		_quantity.name = "HarvestQuantity"
		_quantity.min_value = 1
		_quantity.max_value = _max_quantity
		_quantity.step = 1
		_quantity.value = 1
		_quantity.custom_minimum_size.x = 90
		harvest_controls.add_child(_quantity)
		var quantity_help := Label.new()
		quantity_help.text = "素材をクリックして予約"
		HudStyleScript.style_label(quantity_help, 12, Color("b8a888"))
		harvest_controls.add_child(quantity_help)
		stack.add_child(harvest_controls)
		var order_kind_controls := HBoxContainer.new()
		_target_toggle = CheckBox.new()
		_target_toggle.name = "HarvestTargetToggle"
		_target_toggle.text = "目標数まで"
		_target_toggle.tooltip_text = "採取数を「在庫が何個になるまで」として指示する"
		order_kind_controls.add_child(_target_toggle)
		_urgent_toggle = CheckBox.new()
		_urgent_toggle.name = "HarvestUrgentToggle"
		_urgent_toggle.text = "緊急"
		_urgent_toggle.tooltip_text = "指示リストの先頭へ割り込ませる"
		order_kind_controls.add_child(_urgent_toggle)
		stack.add_child(order_kind_controls)
		_notice = Label.new()
		_notice.name = "HarvestOrderNotice"
		_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		HudStyleScript.style_label(_notice)
		stack.add_child(_notice)
		var order_scroll := ScrollContainer.new()
		order_scroll.custom_minimum_size = Vector2(350, 85)
		stack.add_child(order_scroll)
		_list = VBoxContainer.new()
		_list.name = "HarvestOrderList"
		_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		order_scroll.add_child(_list)


func order_shortage(item_id: String, deficit: int) -> int:
	if deficit <= 0:
		return -1
	var resource_ids: Array[String] = _area_view.get_available_resource_ids(item_id)
	if resource_ids.is_empty():
		_status_label.text = "その素材は今は採れる場所がない。"
		return -1
	var target := int(_inventory().get(item_id, 0)) + deficit
	var order_id := enqueue(resource_ids[0], target, "target")
	if order_id > 0:
		var resource: Dictionary = _area_view.get_resource_by_id(resource_ids[0])
		_status_label.text = str(_messages.get(
			"shortage_ordered", "%sを在庫%d個まで集める指示を予約した。")) % [
			resource.get("name", "素材"), target]
	return order_id


func cancel_range_drag() -> void:
	if is_instance_valid(_range_overlay):
		_range_overlay.hide_selection()


func _range_rect(start: Vector2, end: Vector2) -> Rect2:
	return Rect2(start, end - start).abs()


## Same-material resources inside the drag rectangle (P.2): the kind
## comes from the drag start, or the first resource found in the rect.
func select_range(start: Vector2, end: Vector2) -> Dictionary:
	var in_rect: Array[Dictionary] = _area_view.get_resources_in_rect(_range_rect(start, end))
	if in_rect.is_empty():
		return {"resources": [], "item_id": "", "name": "", "total": 0, "count": 0}
	var start_resource: Dictionary = _area_view.get_resource_at(start)
	var item_id := str(start_resource.get("item_id", "")) \
		if not start_resource.is_empty() else str(in_rect[0].get("item_id", ""))
	var selected: Array[Dictionary] = []
	var total := 0
	for resource in in_rect:
		if str(resource.get("item_id", "")) == item_id:
			selected.append(resource)
			total += int(resource.get("amount", 0))
	return {
		"resources": selected,
		"item_id": item_id,
		"name": str(selected[0].get("name", "素材")) if not selected.is_empty() else "",
		"total": total,
		"count": selected.size(),
	}


func update_range_overlay(start: Vector2, current: Vector2) -> void:
	if start.distance_to(current) < _range_min_drag:
		_range_overlay.hide_selection()
		return
	var selection := select_range(start, current)
	var text := str(_messages.get("range_none", "その範囲に採れる素材がない。"))
	if int(selection.get("count", 0)) > 0:
		text = str(_messages.get("range_dragging", "%s %dか所・合計%d個")) % [
			selection.get("name", "素材"), int(selection["count"]), int(selection["total"])]
	_range_overlay.show_selection(_range_rect(start, current), text)


## Confirms a range drag as one order (P.2). The quantity is capped by
## the total left in the rectangle; a harvest count above 1 caps it
## further, otherwise the whole range is ordered.
func enqueue_range(start: Vector2, end: Vector2,
		requested_quantity: int = -1, kind: String = "normal",
		urgent: bool = false) -> int:
	var selection := select_range(start, end)
	if int(selection.get("count", 0)) == 0:
		_status_label.text = str(_messages.get(
			"range_none", "その範囲に採れる素材がない。"))
		return -1
	var total := int(selection["total"])
	var quantity := total
	if requested_quantity > 1:
		quantity = mini(requested_quantity, total)
	if kind == "target":
		quantity = int(_inventory().get(str(selection["item_id"]), 0)) + quantity
	var resources: Array = selection["resources"]
	var resource_ids: Array[String] = []
	for resource in resources:
		resource_ids.append(str(resource.get("id", "")))
	var order_id := enqueue(resource_ids[0], quantity, kind, urgent)
	if order_id > 0:
		for order in _orders:
			if int(order.get("id", -1)) == order_id:
				order["resource_ids"] = resource_ids
		_status_label.text = str(_messages.get(
			"range_order", "%sを範囲で%dか所、合計%d個集める指示を予約した。")) % [
			selection.get("name", "素材"), int(selection["count"]),
			quantity if kind != "target" else quantity - int(_inventory().get(str(selection["item_id"]), 0))]
		refresh_list()
	elif order_id == 0:
		_status_label.text = str(_messages.get(
			"target_already_met", "%sはもう目標の%d個ある。")) % [
			selection.get("name", "素材"), quantity]
	return order_id


func confirm_range_drag(start: Vector2, end: Vector2) -> void:
	var requested := roundi(_quantity.value) \
		if is_instance_valid(_quantity) else -1
	var kind := "target" if is_instance_valid(_target_toggle) \
		and _target_toggle.button_pressed else "normal"
	var urgent := is_instance_valid(_urgent_toggle) \
		and _urgent_toggle.button_pressed
	enqueue_range(start, end, requested, kind, urgent)


func order_harvest(resource: Dictionary) -> void:
	var quantity := roundi(_quantity.value) if is_instance_valid(_quantity) else 1
	var kind := "target" if is_instance_valid(_target_toggle) and _target_toggle.button_pressed else "normal"
	var urgent := is_instance_valid(_urgent_toggle) and _urgent_toggle.button_pressed
	var order_id := enqueue(str(resource.get("id", "")), quantity, kind, urgent)
	if order_id < 0:
		_status_label.text = "その素材はもう採れない。"
		return
	if order_id == 0:
		_status_label.text = str(_messages.get("target_already_met", "%sはもう目標の%d個ある。")) % [resource.get("name", "素材"), quantity]
		return
	if kind == "target":
		_status_label.text = "%sを在庫%d個まで集める指示を予約した。" % [resource.get("name", "素材"), quantity]
	else:
		_status_label.text = "%sを%d個集める指示を予約した。" % [resource.get("name", "素材"), quantity]


## Priority rank (appendix P.1): urgent first, then normal, then target.
func _rank(order: Dictionary) -> int:
	if bool(order.get("urgent", false)):
		return 0
	return 2 if str(order.get("kind", "normal")) == "target" else 1


func _target_met(order: Dictionary) -> bool:
	return str(order.get("kind", "normal")) == "target" and int(_inventory().get(str(order.get("item_id", "")), 0)) >= int(order.get("quantity", 0))


## Queues a harvest order. kind "normal" collects `quantity` more;
## kind "target" collects until the inventory holds `quantity` (judged
## from the inventory, so other work counts too). Returns the order id,
## 0 when a target is already met, -1 when the material cannot be taken.
func enqueue(resource_id: String, quantity: int, kind: String = "normal", urgent: bool = false) -> int:
	if quantity <= 0:
		return -1
	quantity = mini(quantity, _max_quantity)
	var resource: Dictionary = _area_view.get_resource_by_id(resource_id)
	if resource.is_empty() or int(resource.get("amount", 0)) <= 0:
		return -1
	var item_id := str(resource.get("item_id", ""))
	if kind == "target":
		if int(_inventory().get(item_id, 0)) >= quantity:
			return 0
		# One target per material: raise the existing one instead of
		# queueing a duplicate that would collect twice (P.1).
		for existing in _orders:
			if str(existing.get("kind", "normal")) == "target" and str(existing.get("item_id", "")) == item_id:
				existing["quantity"] = maxi(int(existing.get("quantity", 0)), quantity)
				if urgent:
					existing["urgent"] = true
				refresh_list()
				return int(existing.get("id", 0))
	var order_id := _next_id
	_next_id += 1
	var order := {
		"id": order_id,
		"item_id": item_id,
		"name": str(resource.get("name", "素材")),
		"quantity": quantity,
		"collected": 0,
		"resource_id": resource_id,
		"kind": kind,
		"urgent": urgent,
	}
	var rank := _rank(order)
	var insert_index := _orders.size()
	for index in range(_orders.size()):
		if _rank(_orders[index]) > rank:
			insert_index = index
			break
	_orders.insert(insert_index, order)
	_notice.text = ""
	refresh_list()
	if insert_index == 0:
		if _orders.size() > 1:
			_settler.stop_moving()
		dispatch_current()
	return order_id

func snapshots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for order in _orders:
		result.append(order.duplicate(true))
	return result

func cancel(order_id: int) -> bool:
	for index in range(_orders.size()):
		if int(_orders[index].get("id", -1)) != order_id:
			continue
		var was_active := index == 0
		_orders.remove_at(index)
		refresh_list()
		if was_active:
			_settler.stop_moving()
			dispatch_current()
		return true
	return false

func move(order_id: int, direction: int) -> bool:
	if direction == 0:
		return false
	for index in range(_orders.size()):
		if int(_orders[index].get("id", -1)) != order_id:
			continue
		var target_index := index + (-1 if direction < 0 else 1)
		if target_index < 0 or target_index >= _orders.size():
			return false
		var moved_order: Dictionary = _orders[index]
		_orders[index] = _orders[target_index]
		_orders[target_index] = moved_order
		refresh_list()
		if mini(index, target_index) == 0:
			_settler.stop_moving()
			dispatch_current()
		return true
	return false

func refresh_list() -> void:
	if not is_instance_valid(_list):
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for index in range(_orders.size()):
		var order: Dictionary = _orders[index]
		var row := HBoxContainer.new()
		row.name = "HarvestOrderRow_%d" % int(order.get("id", 0))
		var label := Label.new()
		label.text = OrderListTextScript.harvest_order_text(
			order, index == 0,
			int(_inventory().get(str(order.get("item_id", "")), 0)))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		HudStyleScript.style_label(label, 13)
		row.add_child(label)
		var up_button := Button.new()
		up_button.text = OrderListTextScript.up_button_text()
		up_button.disabled = index == 0
		up_button.pressed.connect(move.bind(int(order["id"]), -1))
		HudStyleScript.style_button(up_button)
		row.add_child(up_button)
		var down_button := Button.new()
		down_button.text = OrderListTextScript.down_button_text()
		down_button.disabled = index >= _orders.size() - 1
		down_button.pressed.connect(move.bind(int(order["id"]), 1))
		HudStyleScript.style_button(down_button)
		row.add_child(down_button)
		var cancel_button := Button.new()
		cancel_button.text = OrderListTextScript.cancel_button_text()
		cancel_button.pressed.connect(cancel.bind(int(order["id"])))
		HudStyleScript.style_button(cancel_button)
		row.add_child(cancel_button)
		_list.add_child(row)
	# Far-gather orders share the instruction list, with the
	# material and area name shown (G.4/U.2).
	var area_orders := _area_orders()
	for index in range(area_orders.size()):
		var area_order: Dictionary = area_orders[index]
		if str(area_order.get("kind", "")) not in ["gather", "explore"]:
			continue
		var gather_row := HBoxContainer.new()
		gather_row.name = "FarGatherOrderRow_%d" % index
		var gather_label := Label.new()
		gather_label.text = OrderListTextScript.area_order_text(
			_areas.message, _exploration.message, area_order,
			_areas.display_name(_area_state(),
				str(area_order.get("to", ""))),
			_areas.item_name(str(area_order.get("item_id", ""))))
		gather_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		HudStyleScript.style_label(gather_label, 13)
		gather_row.add_child(gather_label)
		var gather_cancel := Button.new()
		gather_cancel.text = OrderListTextScript.cancel_button_text()
		gather_cancel.pressed.connect((_ctx["cancel_area_order"] as Callable).bind(index))
		HudStyleScript.style_button(gather_cancel)
		gather_row.add_child(gather_cancel)
		_list.add_child(gather_row)

func _find_resource(order: Dictionary, start: Vector2i) -> String:
	var resource_ids: Array[String] = _area_view.get_available_resource_ids(str(order.get("item_id", "")))
	var range_ids: Array = order.get("resource_ids", [])
	if not range_ids.is_empty():
		var in_range: Array[String] = []
		for resource_id in resource_ids:
			if range_ids.has(resource_id):
				in_range.append(resource_id)
		resource_ids = in_range
	var preferred_id := str(order.get("resource_id", ""))
	if resource_ids.has(preferred_id):
		resource_ids.erase(preferred_id)
		resource_ids.push_front(preferred_id)
	var best_resource_id := ""
	var best_path_length := 2147483647
	for resource_id in resource_ids:
		var target: Vector2i = _area_view.get_resource_work_tile(resource_id, start)
		if target.x < 0:
			continue
		var path: Array[Vector2i] = _area_view.find_path(start, target)
		if not path.is_empty() and path.size() < best_path_length:
			best_resource_id = resource_id
			best_path_length = path.size()
	return best_resource_id

func dispatch_current() -> void:
	if _today_weather() == "storm":
		# Storm (V.1): outdoor work stops, orders carry to tomorrow.
		_notice.text = _seasons.message("storm_stopped",
			"嵐のため屋外の作業を止めて、屋内で過ごす。指示は明日に持ち越す。")
		return
	if _area_order_active():
		return
	while not _orders.is_empty():
		if _sleeping():
			return
		var order: Dictionary = _orders[0]
		# R.3: after 18:00 do not start a new (non-urgent) order;
		# one already under way may finish.
		if int(order.get("collected", 0)) <= 0 and _autonomy.evening_blocks_new_work(
				_minute_of_day(), bool(order.get("urgent", false))):
			refresh_list()
			return
		if _target_met(order):
			_notify("info", str(_messages.get("target_done", "%sが目標の%d個になった。")) % [order.get("name", "素材"), int(order.get("quantity", 0))])
			_orders.pop_front()
			refresh_list()
			continue
		var start: Vector2i = _area_view.world_to_tile(_area_view.to_local(_settler.global_position))
		var resource_id := _find_resource(order, start)
		if resource_id.is_empty():
			_fail_current(order)
			continue
		order["resource_id"] = resource_id
		var target: Vector2i = _area_view.get_resource_work_tile(resource_id, start)
		var path: Array[Vector2i] = _area_view.find_path(start, target)
		if path.is_empty():
			order["resource_id"] = ""
			continue
		_settler.follow_path(path, _area_view.tile_size)
		refresh_list()
		return
	refresh_list()
	_dispatch_mira()
	_dispatch_area()

func _fail_current(order: Dictionary) -> void:
	var material_name := str(order.get("name", "素材"))
	var message := str(_messages.get("exhausted", "%sが尽きた。採れる場所がないため次の指示へ進む。")) % material_name
	_notice.text = message
	_settler.show_bubble(message)
	_notify("shortage", message)
	_status_label.text = message
	_orders.pop_front()
	refresh_list()

func _finish_current() -> void:
	_orders.pop_front()
	refresh_list()
	dispatch_current()

func harvest_for_current() -> void:
	if _orders.is_empty():
		return
	var order: Dictionary = _orders[0]
	var resource_id := str(order.get("resource_id", ""))
	var result: Dictionary = _area_view.harvest_one(resource_id, _total_day_index())
	if result.is_empty():
		order["resource_id"] = ""
		dispatch_current()
		return
	var item_id := str(result.get("item_id", ""))
	var amount := _seasonal_gather_amount_call(item_id,
		int(result.get("amount", 1)))
	var inventory: Dictionary = _inventory()
	inventory[item_id] = int(inventory.get(item_id, 0)) + amount
	order["collected"] = int(order.get("collected", 0)) + amount
	_refresh_inventory()
	if _target_met(order):
		_notify("info", str(_messages.get("target_done", "%sが目標の%d個になった。")) % [order.get("name", "素材"), int(order.get("quantity", 0))])
		_finish_current()
		return
	if str(order.get("kind", "normal")) != "target" and int(order["collected"]) >= int(order["quantity"]):
		_finish_current()
		return
	if int(result.get("remaining", 0)) <= 0:
		order["resource_id"] = ""
	dispatch_current()
	refresh_list()
