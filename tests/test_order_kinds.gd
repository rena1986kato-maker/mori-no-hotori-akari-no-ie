extends SceneTree
## Appendix P.4 step 1: target-count and urgent harvest orders,
## priority insertion, and exhausted / no-path notices.

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = preload("res://scripts/save/save_system.gd").new(
		"user://test_order_kinds_%d" % Time.get_ticks_msec())
	root.add_child(main)
	await process_frame
	main.start_new_game()
	var area: Node = main.get_node("AreaView")
	var settler: Node2D = main.get_node("AreaView/Settler")

	_check(main.find_child("HarvestTargetToggle", true, false) is CheckBox,
		"UI should offer a target-count toggle")
	_check(main.find_child("HarvestUrgentToggle", true, false) is CheckBox,
		"UI should offer an urgent toggle")

	# Target order sits below a normal order queued after it (P.1).
	var target_id: int = main.enqueue_harvest_order("branch_01", 4, "target")
	var normal_id: int = main.enqueue_harvest_order("tree_01", 1)
	_check(target_id > 0 and normal_id > 0, "target and normal orders should queue")
	var orders: Array[Dictionary] = main.get_harvest_order_snapshots()
	if orders.size() == 2:
		_check(int(orders[0].get("id", -1)) == normal_id,
			"a normal order should run before a target order")
		_check(str(orders[1].get("kind", "")) == "target",
			"the target order should keep its kind")
	# Duplicate target for the same material raises the existing one.
	var dup_id: int = main.enqueue_harvest_order("branch_02", 6, "target")
	orders = main.get_harvest_order_snapshots()
	_check(dup_id == target_id and orders.size() == 2,
		"a duplicate target should update, not queue twice")
	if orders.size() == 2:
		_check(int(orders[1].get("quantity", 0)) == 6,
			"the raised target should keep the larger count")
	# Urgent jumps to the front.
	var urgent_id: int = main.enqueue_harvest_order("grass_01", 1, "normal", true)
	orders = main.get_harvest_order_snapshots()
	_check(urgent_id > 0 and orders.size() == 3
		and int(orders[0].get("id", -1)) == urgent_id
		and bool(orders[0].get("urgent", false)),
		"an urgent order should jump to the front")
	for order in orders:
		main.cancel_harvest_order(int(order.get("id", -1)))

	# A target already met by the inventory is not queued (P.1).
	main._inventory["branch"] = 6
	_check(main.enqueue_harvest_order("branch_01", 6, "target") == 0,
		"a met target should not queue")
	_check(main.get_harvest_order_snapshots().is_empty(),
		"a met target should leave the queue empty")
	main._inventory["branch"] = 0

	# Target completion is judged from the inventory: collecting to the
	# target finishes it and posts a notification (P.1/P.3).
	settler.position = area.tile_center(Vector2i(12, 26))
	var two_id: int = main.enqueue_harvest_order("branch_01", 2, "target")
	_check(two_id > 0, "a target order should be accepted")
	main._on_settler_arrived()
	main._on_settler_arrived()
	_check(int(main._inventory["branch"]) == 2,
		"the settler should collect up to the target")
	_check(main.get_harvest_order_snapshots().is_empty(),
		"reaching the target should finish the order")
	var texts: Array = main._notifications.visible_entries().map(
		func(e): return str(e.get("text", "")))
	_check(texts.any(func(t): return t.contains("目標の2個")),
		"reaching the target should post a notification")

	# Save/restore keeps kind and urgent (P.1); old saves default to normal.
	var keep_id: int = main.enqueue_harvest_order("tree_01", 3, "target", true)
	var world: Dictionary = main.snapshot_world()
	main.apply_world(world)
	orders = main.get_harvest_order_snapshots()
	_check(orders.size() == 1 and int(orders[0].get("id", -1)) == keep_id
		and str(orders[0].get("kind", "")) == "target"
		and bool(orders[0].get("urgent", false)),
		"save/restore should keep order kind and urgent")
	main.cancel_harvest_order(keep_id)
	_finish()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _finish() -> void:
	if not failures.is_empty():
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
		return
	print("Appendix P order-kind tests passed")
	quit(0)
