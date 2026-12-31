extends SceneTree

const NeedsScript = preload("res://scripts/simulation/need_simulation.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var needs = NeedsScript.new()
	needs.configure({"start": {"fullness": 100.0, "energy": 25.0, "body_temperature": 80.0}, "thresholds": {"sleep": 25.0}, "wake_energy": 90.0})
	_check(needs.choose_action(0, 720, 0, false, false) == "sleep", "low daytime energy should start recovery sleep")
	needs.begin_sleep(true)
	# Appendix R.1: a daytime nap ends once energy is back to 90.
	_check(needs.choose_action(0, 720, 0, false, false) == "", "daytime recovery sleep should not wake before energy reaches 90")
	needs.energy = 90.0
	_check(needs.choose_action(0, 720, 0, false, false) == "wake", "daytime recovery sleep should wake at energy 90")

	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var settler: Node2D = main.get_node("AreaView/Settler")
	var area: Node = main.get_node("AreaView")
	_check(not str(main.find_child("Needs", true, false).text).contains("\\n"), "needs display should contain a real line break")
	_check(not str(main.find_child("Clock", true, false).text).contains("\\n"), "clock display should contain a real line break")

	var mini_area: Node = main.get_node("HUD/MiniPanel/MiniStack/MiniWindow/MiniViewport/FieldAreaView")
	var mirror: Node = mini_area.get_node_or_null("SettlerMirror")
	_check(mirror != null, "base mini window should include a settler mirror")
	if mirror != null:
		_check(mirror.position.is_equal_approx(settler.position), "mini settler should track the player's position")
		_check(bool(mirror.get("sleeping")) == settler.sleeping, "mini settler should reflect sleeping state")

	var start_cell: Vector2i = area.world_to_tile(settler.position)
	var start_position := settler.position
	var test_path: Array[Vector2i] = [start_cell, start_cell + Vector2i.RIGHT, start_cell + Vector2i.RIGHT * 2]
	main._clock.paused = true
	main._process(0.0)
	settler.follow_path(test_path, area.tile_size)
	settler._process(0.25)
	_check(settler.position.is_equal_approx(start_position), "paused state should stop settler movement")
	main._clock.paused = false
	main._process(0.0)
	main._on_speed_pressed()
	main._process(0.0)
	settler.position = start_position
	settler._process(0.05)
	var fast_distance := settler.position.distance_to(start_position)
	settler.position = start_position
	main._on_speed_pressed()
	main._process(0.0)
	settler._process(0.05)
	var normal_distance := settler.position.distance_to(start_position)
	_check(is_equal_approx(fast_distance, normal_distance * 3.0), "fast-forward should triple movement speed (fast %.2f, normal %.2f, multiplier %.2f)" % [fast_distance, normal_distance, settler.movement_speed_multiplier])

	var resource_before: int = area.get_resource_remaining("tree_01")
	main._clock.paused = true
	main._pending_resource_id = "tree_01"
	main._on_settler_arrived()
	_check(area.get_resource_remaining("tree_01") == resource_before, "pause should prevent harvesting")
	main._clock.paused = false

	main._pending_resource_id = "tree_01"
	main._clock.minute_of_day = 720
	main._needs.fullness = 0.0
	main._inventory["berries"] = 1
	main._handle_autonomous_action()
	_check(main._pending_resource_id == "tree_01", "eating should preserve the current harvest order")
	_check(settler.is_moving, "eating should restart movement toward the harvest target")

	main._pending_resource_id = "tree_01"
	main._needs.sleeping = true
	main._needs.energy = 60.0
	settler.set_sleeping(true)
	main._handle_autonomous_action()
	_check(main._pending_resource_id == "tree_01", "waking should preserve the current harvest order")
	_check(settler.is_moving, "waking should restart movement toward the harvest target")

	var crafting = main._crafting
	var recipe: Dictionary = crafting.get_recipe("campfire")
	main._inventory["branch"] = 5
	main._inventory["stone"] = 3
	main._on_recipe_pressed("campfire")
	var anchor := Vector2i(47, 48)
	settler.position = area.tile_center(anchor)
	main._handle_recipe_click(area.to_global(area.tile_center(anchor)))
	_check(main._pending_placement_recipe_id == "campfire", "placement should wait while the settler vacates its footprint")
	_check(area.get_object_snapshot().is_empty(), "placement should happen after the settler reaches the escape tile")
	_check(int(main._inventory["branch"]) == 5 and int(main._inventory["stone"]) == 3, "materials should remain until placement completes")
	var escape_path: Array[Vector2i] = settler.get("_path")
	if not escape_path.is_empty():
		settler.position = area.tile_center(escape_path.back())
		main._on_settler_arrived()
	_check(int(main._inventory["branch"]) == 5 and int(main._inventory["stone"]) == 3, "materials are carried to the blueprint, not spent at placement (appendix Q)")
	_check(main.get_ghost_snapshots().size() == 1, "a blueprint ghost should stand after the settler vacates")
	var player_tile: Vector2i = area.world_to_tile(settler.position)
	var object_over_player := false
	for y in range(anchor.y, anchor.y + int(recipe["footprint"][1])):
		for x in range(anchor.x, anchor.x + int(recipe["footprint"][0])):
			if player_tile == Vector2i(x, y):
				object_over_player = true
	_check(not object_over_player and area.get_object_snapshot().is_empty(), "placement should move the settler out of the footprint before the blueprint stands")

	var readme := FileAccess.get_file_as_string("res://README.md")
	_check(not readme.contains("Set-Location .\\game"), "README should use the actual repository root")

	if not failures.is_empty():
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
		return
	print("Stage 1 regression tests passed")
	quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
