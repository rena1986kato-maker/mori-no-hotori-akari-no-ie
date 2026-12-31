extends SceneTree
## Appendix P.4 step 2: range-drag orders (P.2) and the shortage
## notice's per-material order button (P.3).

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = preload("res://scripts/save/save_system.gd").new(
		"user://test_range_%d" % Time.get_ticks_msec())
	root.add_child(main)
	await process_frame
	main.start_new_game()
	var area: Node = main.get_node("AreaView")

	# Range selection keeps only the drag-start material (P.2).
	# branch_01 is at tile (12,26); the rect also covers other kinds
	# only if any are inside, so check kind filtering directly.
	var branch_center: Vector2 = area.tile_center(Vector2i(12, 26))
	var selection: Dictionary = main.select_range_resources(
		branch_center, branch_center + Vector2(400, 400))
	_check(int(selection.get("count", 0)) >= 1
		and str(selection.get("item_id", "")) == "branch",
		"range selection should keep the drag-start material")
	for resource in selection.get("resources", []):
		_check(str(resource.get("item_id", "")) == "branch",
			"range selection should exclude other materials")

	# Empty range queues nothing and says so quietly (P.2).
	var empty_id: int = main.enqueue_range_harvest_order(
		Vector2(4, 4), Vector2(40, 40))
	_check(empty_id == -1 and main.get_harvest_order_snapshots().is_empty(),
		"an empty range should not queue an order")

	# Range order is one order capped by the total left (P.2), and it
	# only harvests inside the range.
	var total := int(selection.get("total", 0))
	var range_id: int = main.enqueue_range_harvest_order(
		branch_center, branch_center + Vector2(400, 400), 2)
	var orders: Array[Dictionary] = main.get_harvest_order_snapshots()
	_check(range_id > 0 and orders.size() == 1,
		"a range drag should queue exactly one order")
	if orders.size() == 1:
		_check(int(orders[0].get("quantity", 0)) == mini(2, total),
			"a set harvest count should cap the range quantity")
		_check(not orders[0].get("resource_ids", []).is_empty(),
			"a range order should remember its spots")
	# Save/restore keeps the range spots.
	var world: Dictionary = main.snapshot_world()
	main.apply_world(world)
	orders = main.get_harvest_order_snapshots()
	_check(orders.size() == 1
		and not orders[0].get("resource_ids", []).is_empty(),
		"save/restore should keep range spots")
	for order in orders:
		main.cancel_harvest_order(int(order.get("id", -1)))

	# Shortage notice carries a button per missing material (P.3),
	# and nothing is ordered until it is pressed.
	main._inventory["branch"] = 1
	main._inventory["stone"] = 0
	main._on_recipe_pressed("campfire")
	_check(main.get_harvest_order_snapshots().is_empty(),
		"a shortage should not order automatically")
	await process_frame
	_check(main.find_child("ShortageOrderButton_branch", true, false) is Button,
		"shortage notice should offer a branch order button")
	_check(main.find_child("ShortageOrderButton_stone", true, false) is Button,
		"shortage notice should offer a stone order button")
	# Pressing it queues a target order: deficit + current stock.
	var button: Button = main.find_child("ShortageOrderButton_branch", true, false)
	if button != null:
		button.pressed.emit()
	orders = main.get_harvest_order_snapshots()
	_check(orders.size() == 1
		and str(orders[0].get("kind", "")) == "target"
		and str(orders[0].get("item_id", "")) == "branch"
		and int(orders[0].get("quantity", 0)) == 5,
		"the button should queue a target order for deficit + stock")
	for order in orders:
		main.cancel_harvest_order(int(order.get("id", -1)))

	# Plank shortage offers gathering wood instead (plank = wood x1).
	main._inventory["plank"] = 0
	main._notify_recipe_shortage("storage_box")
	await process_frame
	_check(main.find_child("ShortageOrderButton_wood", true, false) is Button,
		"a plank shortage should offer gathering wood")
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
	print("Appendix P range/shortage tests passed")
	quit(0)
