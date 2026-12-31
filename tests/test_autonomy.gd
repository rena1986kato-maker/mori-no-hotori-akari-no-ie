extends SceneTree
## Appendix R (R.5 step 1): walk to bed / food / fire before
## recovering, auto-craft torches and ghost-deficit planks only,
## no new work after 18:00, life action survives save/restore.

const AutonomyScript = preload("res://scripts/simulation/autonomy_system.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	# Pure logic: evening rule, deficit, reserve, sleep quality.
	var autonomy = AutonomyScript.new()
	_check(autonomy.load_config(), "autonomy.json loads")
	_check(autonomy.evening_blocks_new_work(1080), "18:00 blocks new work")
	_check(not autonomy.evening_blocks_new_work(1079), "17:59 allows new work")
	_check(not autonomy.evening_blocks_new_work(1200, true), "urgent order may start in the evening")
	_check(autonomy.plank_deficit([{"plank": 6}], {"plank": 2}) == 4, "plank deficit is ghost need minus stock")
	_check(autonomy.plan_auto_craft({"torch": 0, "branch": 1, "grass": 2}, [], {"branch": 1}).is_empty(),
		"reserved materials are never used for auto-craft")
	_check(str(autonomy.plan_auto_craft({"torch": 3, "wood": 2, "plank": 0}, [{"plank": 1}]).get("item_id", "")) == "plank",
		"planks are made only for a ghost deficit")
	_check(autonomy.plan_auto_craft({"torch": 3, "wood": 2, "plank": 5}, [{"plank": 5}]).is_empty(),
		"no plank stockpiling beyond the deficit")
	_check(is_equal_approx(autonomy.sleep_quality("bed"), 1.3), "bed sleep quality x1.3")

	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	root.add_child(main)
	await process_frame
	var area = main.get_node("AreaView")
	var settler = main.get_node("AreaView/Settler")
	area.place_object(main._crafting.get_recipe("grass_bed"), Vector2i(44, 44))
	area.place_object(main._crafting.get_recipe("campfire"), Vector2i(47, 48))
	area.place_object(main._crafting.get_recipe("storage_box"), Vector2i(50, 44))

	# Sleep: walk to the grass bed first, recover after arriving.
	main._clock.minute_of_day = 1320
	main._needs.energy = 50.0
	main._needs.fullness = 100.0
	main._handle_autonomous_action()
	_check(str(main.get_life_action_snapshot().get("kind", "")) == "sleep", "night starts a sleep life action")
	_check(not main._needs.sleeping, "not asleep before reaching the bed")
	var target: Array = main.get_life_action_snapshot().get("target", [0, 0])
	settler.position = area.tile_center(Vector2i(int(target[0]), int(target[1])))
	settler.stop_moving()
	main._handle_autonomous_action()
	_check(main._needs.sleeping, "asleep after arriving at the bed")
	_check(is_equal_approx(main._needs.sleep_quality, 1.0), "grass bed quality applies")
	# Life action survives save/restore (R.4).
	var world: Dictionary = main.snapshot_world()
	main.apply_world(world)
	_check(str(main.get_life_action_snapshot().get("kind", "")) == "sleep", "life action restored from save")
	main._needs.energy = 95.0
	main._handle_autonomous_action()
	_check(not main._needs.sleeping and main.get_life_action_snapshot().is_empty(),
		"wakes once energy is back, life action cleared")

	# Eat: walk to the storage box; berries are eaten on arrival.
	main._clock.minute_of_day = 600
	main._needs.fullness = 30.0
	main._needs.energy = 100.0
	main._needs.body_temperature = 80.0
	main._inventory["berries"] = 2
	settler.position = area.tile_center(Vector2i(40, 35))
	main._handle_autonomous_action()
	_check(str(main.get_life_action_snapshot().get("kind", "")) == "eat", "hunger starts an eat life action")
	_check(int(main._inventory["berries"]) == 2, "food not eaten before arriving")
	target = main.get_life_action_snapshot().get("target", [0, 0])
	settler.position = area.tile_center(Vector2i(int(target[0]), int(target[1])))
	settler.stop_moving()
	main._handle_autonomous_action()
	_check(int(main._inventory["berries"]) == 1 and main._needs.fullness > 60.0,
		"meal eaten on arrival (+35)")
	_check(main.get_life_action_snapshot().is_empty(), "eat life action finished")

	# Warm: head for the campfire, stay until warm enough.
	main._needs.fullness = 100.0
	main._needs.body_temperature = 30.0
	settler.position = area.tile_center(Vector2i(40, 35))
	main._handle_autonomous_action()
	_check(str(main.get_life_action_snapshot().get("kind", "")) == "warm", "cold starts a warm life action")
	target = main.get_life_action_snapshot().get("target", [0, 0])
	settler.position = area.tile_center(Vector2i(int(target[0]), int(target[1])))
	settler.stop_moving()
	main._handle_autonomous_action()
	_check(str(main.get_life_action_snapshot().get("phase", "")) == "doing", "warming after arriving at the fire")
	main._needs.body_temperature = 75.0
	main._handle_autonomous_action()
	_check(main.get_life_action_snapshot().is_empty(), "back to work once warm enough")

	# Auto-craft: torch to stock target, materials taken on completion.
	main._clock.minute_of_day = 600
	main._inventory["torch"] = 0
	main._inventory["branch"] = 1
	main._inventory["grass"] = 2
	main._advance_auto_craft(29)
	_check(int(main._inventory["torch"]) == 0, "torch not finished before 30 minutes")
	main._advance_auto_craft(1)
	_check(int(main._inventory["torch"]) == 1 and int(main._inventory["branch"]) == 0,
		"torch made, materials deducted on completion")

	# Evening: a new normal order waits; an urgent one starts.
	main._clock.minute_of_day = 1080
	var order_id: int = main.enqueue_harvest_order("tree_01", 1)
	_check(order_id > 0 and not settler.is_moving, "new normal order does not start after 18:00")
	main.cancel_harvest_order(order_id)
	var urgent_id: int = main.enqueue_harvest_order("tree_01", 1, "normal", true)
	_check(urgent_id > 0 and settler.is_moving, "urgent order starts in the evening")
	main.cancel_harvest_order(urgent_id)

	if failures.is_empty():
		print("Appendix R autonomy tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
