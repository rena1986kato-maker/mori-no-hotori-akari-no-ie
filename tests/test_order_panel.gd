extends SceneTree
## Large-unit controller split (2027-01-02): the instruction
## panel and order list moved as one system from
## main_controller.gd to scripts/ui/order_panel.gd. This drives
## the module with a fake host context (area view, settler,
## inventory, status label) and pins the behaviour that must not
## change: control construction, queue priority (urgent, normal,
## target), duplicate targets raising the existing order,
## cancel / reorder, range selection and range orders, shortage
## orders, dispatch following a path, and collecting finishing
## an order and handing over to Mira / area dispatch.

const OrderPanelScript = preload("res://scripts/ui/order_panel.gd")


class FakeArea:
	extends Node2D
	var tile_size: int = 32
	var resources: Dictionary = {
		"branch_01": {"id": "branch_01", "item_id": "branch",
			"name": "枝", "amount": 5},
		"branch_02": {"id": "branch_02", "item_id": "branch",
			"name": "枝", "amount": 3},
		"tree_01": {"id": "tree_01", "item_id": "wood",
			"name": "木材", "amount": 4},
	}

	func get_resource_by_id(resource_id: String) -> Dictionary:
		return resources.get(resource_id, {})

	func get_available_resource_ids(item_id: String) -> Array[String]:
		var ids: Array[String] = []
		for resource_id in resources:
			var resource: Dictionary = resources[resource_id]
			if str(resource.get("item_id", "")) == item_id \
					and int(resource.get("amount", 0)) > 0:
				ids.append(str(resource_id))
		return ids

	func get_resources_in_rect(_rect: Rect2) -> Array[Dictionary]:
		var found: Array[Dictionary] = []
		for resource_id in ["branch_01", "branch_02", "tree_01"]:
			found.append(resources[resource_id])
		return found

	func get_resource_at(_point: Vector2) -> Dictionary:
		return resources["branch_01"]

	func get_resource_work_tile(_resource_id: String,
			_start: Vector2i) -> Vector2i:
		return Vector2i(2, 2)

	func find_path(_start: Vector2i,
			_target: Vector2i) -> Array[Vector2i]:
		var path: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 2)]
		return path

	func world_to_tile(_point: Vector2) -> Vector2i:
		return Vector2i(0, 0)

	func harvest_one(resource_id: String, _day: int) -> Dictionary:
		var resource: Dictionary = resources.get(resource_id, {})
		if resource.is_empty() or int(resource.get("amount", 0)) <= 0:
			return {}
		resource["amount"] = int(resource["amount"]) - 1
		return {"item_id": resource["item_id"], "amount": 1,
			"name": resource["name"],
			"remaining": resource["amount"]}


class FakeSettler:
	extends Node2D
	var stop_count: int = 0
	var follow_count: int = 0
	var bubbles: Array = []

	func stop_moving() -> void:
		stop_count += 1

	func follow_path(_path: Array, _tile_size: int) -> void:
		follow_count += 1

	func show_bubble(text: String) -> void:
		bubbles.append(text)


class FakeOverlay:
	extends Node2D
	var shown: Array = []
	var hide_count: int = 0

	func show_selection(rect: Rect2, text: String) -> void:
		shown.append([rect, text])

	func hide_selection() -> void:
		hide_count += 1


class FakeSystem:
	extends RefCounted

	func message(_key: String, fallback: String) -> String:
		return fallback

	func display_name(_state: Dictionary, node_id: String) -> String:
		return node_id

	func item_name(item_id: String) -> String:
		return item_id

	func evening_blocks_new_work(_minute: int, _urgent: bool) -> bool:
		return false


var failures: Array[String] = []
var _inventory: Dictionary = {"branch": 1, "wood": 0}
var _orders: Array[Dictionary] = []
var _status_label: Label
var _notifications: Array = []
var _mira_dispatches: int = 0
var _area_dispatches: int = 0
var _area_orders: Array = []
var _cancelled_area: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _get_inventory() -> Dictionary:
	return _inventory


func _notify(kind: String, text: String) -> void:
	_notifications.append([kind, text])


func _clear_weather() -> String:
	return "clear"


func _awake() -> bool:
	return false


func _minute() -> int:
	return 600


func _day() -> int:
	return 3


func _amount(_item_id: String, amount: int) -> int:
	return amount


func _no_refresh() -> void:
	pass


func _empty_state() -> Dictionary:
	return {}


func _get_area_orders() -> Array:
	return _area_orders


func _no_area_order() -> bool:
	return false


func _cancel_area(index: int) -> bool:
	_cancelled_area.append(index)
	return true


func _dispatch_mira() -> void:
	_mira_dispatches += 1


func _dispatch_area() -> void:
	_area_dispatches += 1


func _run() -> void:
	var area = FakeArea.new()
	var settler = FakeSettler.new()
	var overlay = FakeOverlay.new()
	_status_label = Label.new()
	var panel = OrderPanelScript.new()
	panel.setup({
		"area_view": area,
		"settler": settler,
		"status_label": _status_label,
		"orders": _orders,
		"messages": {},
		"max_quantity": 99,
		"range_min_drag": 12.0,
		"range_overlay": overlay,
		"areas": FakeSystem.new(),
		"exploration": FakeSystem.new(),
		"seasons": FakeSystem.new(),
		"autonomy": FakeSystem.new(),
		"inventory": _get_inventory,
		"notify": _notify,
		"today_weather": _clear_weather,
		"sleeping": _awake,
		"minute_of_day": _minute,
		"total_day_index": _day,
		"seasonal_gather_amount": _amount,
		"refresh_inventory": _no_refresh,
		"area_state": _empty_state,
		"area_orders": _get_area_orders,
		"area_order_active": _no_area_order,
		"cancel_area_order": _cancel_area,
		"dispatch_mira": _dispatch_mira,
		"dispatch_area": _dispatch_area,
	})
	var stack := VBoxContainer.new()
	root.add_child(stack)
	panel.build_into(stack)
	_check(stack.find_child("HarvestQuantity", true, false) is SpinBox,
		"quantity control is built")
	_check(stack.find_child("HarvestOrderList", true, false) \
		is VBoxContainer, "order list is built")
	_check(stack.find_child("HarvestOrderNotice", true, false) is Label,
		"notice line is built")

	# Priority: urgent first, then normal, then target.
	var target_id: int = panel.enqueue("branch_01", 4, "target")
	var normal_id: int = panel.enqueue("tree_01", 1)
	var urgent_id: int = panel.enqueue("branch_02", 1, "normal", true)
	var ids: Array = []
	for order in panel.snapshots():
		ids.append(int(order.get("id", -1)))
	_check(ids == [urgent_id, normal_id, target_id],
		"urgent, normal, target order is kept")
	_check(settler.follow_count > 0, "front order dispatches walking")
	_check(_orders.size() == 3, "shared queue is mutated in place")

	# A second target for the same material raises the existing one.
	var dup_id: int = panel.enqueue("branch_02", 6, "target")
	_check(dup_id == target_id and panel.snapshots().size() == 3,
		"duplicate target merges into the existing order")
	_check(panel.enqueue("branch_01", 2, "target") == target_id,
		"a lower target does not lower the existing one")

	# Reorder and cancel from the list side.
	_check(panel.move(normal_id, -1), "order moves earlier")
	_check(int(panel.snapshots()[0].get("id", -1)) == normal_id,
		"moved order is at the front")
	_check(panel.cancel(normal_id), "order cancels")
	_check(panel.snapshots().size() == 2, "cancel removes one order")
	for order in panel.snapshots():
		panel.cancel(int(order.get("id", -1)))
	_check(panel.snapshots().is_empty(), "queue empties")
	_check(_mira_dispatches > 0 and _area_dispatches > 0,
		"empty queue hands over to Mira and area dispatch")

	# Range selection keeps one material; range order queues it.
	var selection: Dictionary = panel.select_range(
		Vector2.ZERO, Vector2(100, 100))
	_check(int(selection.get("count", 0)) == 2
		and int(selection.get("total", 0)) == 8,
		"range keeps the start material only")
	panel.update_range_overlay(Vector2.ZERO, Vector2(100, 100))
	_check(overlay.shown.size() == 1, "range overlay shows the count")
	panel.cancel_range_drag()
	_check(overlay.hide_count > 0, "cancelling hides the overlay")
	var range_id: int = panel.enqueue_range(
		Vector2.ZERO, Vector2(100, 100), 3)
	_check(range_id > 0
		and int(panel.snapshots()[0].get("quantity", 0)) == 3
		and panel.snapshots()[0].get("resource_ids", []).size() == 2,
		"range order caps quantity and keeps both locations")
	panel.cancel(range_id)

	# Shortage order targets inventory plus the deficit.
	var shortage_id: int = panel.order_shortage("wood", 2)
	_check(shortage_id > 0
		and int(panel.snapshots()[0].get("quantity", 0)) == 2
		and str(panel.snapshots()[0].get("kind", "")) == "target",
		"shortage order is a target order")
	panel.cancel(shortage_id)
	_check(panel.order_shortage("wood", 0) == -1,
		"no deficit queues nothing")

	# Collecting finishes a one-item order and adds to inventory.
	var one_id: int = panel.enqueue("tree_01", 1)
	_check(one_id > 0, "one-item order queues")
	panel.harvest_for_current()
	_check(int(_inventory.get("wood", 0)) == 1,
		"collected material reaches the inventory")
	_check(panel.snapshots().is_empty(),
		"finished order leaves the queue")
	_check(panel.next_order_id() > one_id,
		"next order id advances")
	panel.set_next_order_id(50)
	_check(panel.next_order_id() == 50,
		"next order id restores from a save")

	if failures.is_empty():
		print("Order panel (large-unit split) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
