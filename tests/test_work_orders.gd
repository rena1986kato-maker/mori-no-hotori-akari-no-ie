extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	# The game now starts on the title screen (appendix M.1); begin a new
	# game with an isolated save directory before giving work orders.
	main._saves = preload("res://scripts/save/save_system.gd").new(
		"user://test_work_orders_%d" % Time.get_ticks_msec())
	root.add_child(main)
	await process_frame
	main.start_new_game()

	for method_name in ["enqueue_harvest_order", "get_harvest_order_snapshots", "cancel_harvest_order", "move_harvest_order"]:
		_check(main.has_method(method_name), "main controller should expose " + method_name)
	if not failures.is_empty():
		_finish()
		return

	var branch_order_id: int = main.enqueue_harvest_order("branch_01", 5)
	var tree_order_id: int = main.enqueue_harvest_order("tree_01", 2)
	var orders: Array[Dictionary] = main.get_harvest_order_snapshots()
	_check(orders.size() == 2, "two harvest instructions should be reserved")
	if orders.size() == 2:
		_check(int(orders[0].get("id", -1)) == branch_order_id, "the first instruction should stay at the front")
		_check(str(orders[0].get("item_id", "")) == "branch", "the instruction should store the material type")
		_check(int(orders[0].get("quantity", 0)) == 5, "the instruction should store the requested quantity")
		_check(int(orders[1].get("id", -1)) == tree_order_id, "the second instruction should remain queued")

	_check(main.move_harvest_order(tree_order_id, -1), "queued instructions should move earlier")
	orders = main.get_harvest_order_snapshots()
	if orders.size() == 2:
		_check(int(orders[0].get("id", -1)) == tree_order_id, "reordering should update the instruction list")
	_check(main.cancel_harvest_order(branch_order_id), "an instruction should be cancellable from the list")
	orders = main.get_harvest_order_snapshots()
	_check(orders.size() == 1 and int(orders[0].get("id", -1)) == tree_order_id, "cancelling should remove only the selected instruction")
	_check(main.find_child("HarvestQuantity", true, false) is SpinBox, "the UI should provide a material quantity control")
	_check(main.find_child("HarvestOrderList", true, false) is VBoxContainer, "the UI should show queued instructions")
	_check(main.cancel_harvest_order(tree_order_id), "the remaining test instruction should be cancellable")

	var area: Node = main.get_node("AreaView")
	var settler: Node2D = main.get_node("AreaView/Settler")
	var quantity_control: SpinBox = main.find_child("HarvestQuantity", true, false)
	quantity_control.value = 3
	main._order_harvest(area.get_resource_by_id("branch_01"))
	orders = main.get_harvest_order_snapshots()
	_check(orders.size() == 1 and int(orders[0].get("quantity", 0)) == 3, "clicking a material should queue the quantity selected in the UI")
	if not orders.is_empty():
		main.cancel_harvest_order(int(orders[0].get("id", -1)))
	quantity_control.value = 1
	settler.position = area.tile_center(Vector2i(12, 26))
	var two_branch_order: int = main.enqueue_harvest_order("branch_01", 2)
	_check(two_branch_order > 0, "a quantity two instruction should be accepted")
	main._on_settler_arrived()
	main._on_settler_arrived()
	_check(int(main._inventory["branch"]) == 2, "the settler should collect the requested number of branches")
	_check(main.get_harvest_order_snapshots().is_empty(), "completed instructions should leave the queue")

	settler.position = area.tile_center(Vector2i(12, 26))
	var fallback_order: int = main.enqueue_harvest_order("branch_01", 7)
	_check(fallback_order > 0, "a request larger than one location's stock should be accepted")
	for _index in range(4):
		main._on_settler_arrived()
	orders = main.get_harvest_order_snapshots()
	_check(orders.size() == 1 and str(orders[0].get("resource_id", "")) == "branch_02", "the settler should switch to another location of the same material")
	if orders.size() == 1:
		_check(int(orders[0].get("collected", 0)) == 4, "the collected count should carry across resource locations")
	settler.position = area.tile_center(Vector2i(35, 19))
	for _index in range(3):
		main._on_settler_arrived()
	_check(int(main._inventory["branch"]) == 9, "collection should continue at the alternate branch pile")
	_check(main.get_harvest_order_snapshots().is_empty(), "the multi-location instruction should complete at its requested total")

	var next_order_id: int = main.enqueue_harvest_order("tree_01", 1)
	var unavailable_order_id: int = main.enqueue_harvest_order("branch_02", 1)
	_check(next_order_id > 0 and unavailable_order_id > 0, "the next instruction and a later material instruction should queue")
	while area.get_resource_remaining("branch_02") > 0:
		area.harvest_one("branch_02")
	var tree_work_tile: Vector2i = area.get_resource_work_tile("tree_01", area.world_to_tile(settler.position))
	settler.position = area.tile_center(tree_work_tile)
	main._on_settler_arrived()
	_check(main.get_harvest_order_snapshots().is_empty(), "an unavailable material should be removed and the next instruction should run first")
	_check(int(main._inventory["wood"]) == 1, "the following queued instruction should execute after the material failure")
	var notice := str(main.find_child("HarvestOrderNotice", true, false).text)
	_check(notice.contains("枝") and notice.contains("場所がない"), "the order list should report when no same-material source remains")
	_check(str(settler.get("_bubble_text")).contains("枝"), "the settler should show a bubble when no same-material source remains")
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
	print("M2 harvest work-order tests passed")
	quit(0)
