extends SceneTree
## Appendix R.5 step 2: leisure by furniture, reserve UI/settings,
## per-resident auto-craft switch, conversation radius/cooldown.

const AutonomyScript = preload("res://scripts/simulation/autonomy_system.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var autonomy = AutonomyScript.new()
	_check(autonomy.load_config(), "autonomy.json loads")
	# Leisure choices follow the furniture present; walk always works.
	_check(str(autonomy.choose_leisure([], 0).get("id", "")) == "walk",
		"no furniture means a walk")
	_check(str(autonomy.choose_leisure(["campfire"], 0).get("id", "")) == "gather_fire",
		"campfire enables gathering at the fire")
	var nap_ids: Array = []
	for activity in autonomy.available_leisure(["grass_bed"], 50.0):
		nap_ids.append(str(activity.get("id", "")))
	_check(nap_ids.has("nap"), "tired resident may nap")
	nap_ids.clear()
	for activity in autonomy.available_leisure(["grass_bed"], 100.0):
		nap_ids.append(str(activity.get("id", "")))
	_check(not nap_ids.has("nap"), "rested resident does not nap")
	var minutes := autonomy.leisure_minutes({"minutes": [30, 60]}, 1)
	_check(minutes >= 30 and minutes <= 60, "leisure lasts 30-60 minutes")
	# Reserve clamping and conversation rules.
	_check(autonomy.clamp_reserve(500) == 99 and autonomy.clamp_reserve(-3) == 0,
		"reserve is clamped to 0..99")
	_check(autonomy.can_converse(2.0, -1, 600), "nearby resident can converse")
	_check(not autonomy.can_converse(9.0, -1, 600), "far resident cannot converse")
	_check(not autonomy.can_converse(1.0, 600, 660), "conversation cooldown applies")
	_check(autonomy.can_converse(1.0, 600, 720), "conversation allowed after cooldown")
	_check(autonomy.conversation_line(0, "ミラ").contains("ミラ"),
		"conversation line names the partner")

	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	root.add_child(main)
	await process_frame
	var area = main.get_node("AreaView")
	var settler = main.get_node("AreaView/Settler")
	area.place_object(main._crafting.get_recipe("campfire"), Vector2i(47, 48))

	# Reserve setting is stored in the world state and blocks
	# auto-craft from using the locked material.
	main.set_reserve("branch", 5)
	_check(int(main.get_reserve_settings().get("branch", 0)) == 5,
		"reserve setting stored")
	var world: Dictionary = main.snapshot_world()
	_check(int(world.get("reserve_settings", {}).get("branch", 0)) == 5,
		"reserve rides in the save world state")
	main.set_reserve("branch", 0)
	_check(main.get_reserve_settings().is_empty(), "reserve 0 clears the lock")

	# Per-resident switch stops Gard's auto-craft even when global on.
	main._clock.minute_of_day = 600
	main.set_auto_craft_enabled(true)
	main.set_resident_auto_craft_enabled("gard", false)
	main._inventory["torch"] = 0
	main._inventory["branch"] = 1
	main._inventory["grass"] = 2
	main._advance_auto_craft(60)
	_check(int(main._inventory["torch"]) == 0,
		"per-resident OFF stops auto-craft")
	main.set_resident_auto_craft_enabled("gard", true)
	main._advance_auto_craft(30)
	_check(int(main._inventory["torch"]) == 1,
		"per-resident ON resumes auto-craft")

	# Leisure: idle evening resident heads for the campfire, stays
	# for the session, then the action clears and rotation moves on.
	main._clock.minute_of_day = 1140
	main._needs.energy = 100.0
	main._needs.fullness = 100.0
	main._needs.body_temperature = 80.0
	settler.position = area.tile_center(Vector2i(40, 35))
	settler.stop_moving()
	main._advance_or_start_leisure(1)
	_check(str(main.get_leisure_snapshot().get("id", "")) == "gather_fire",
		"idle resident chooses a furniture leisure action")
	var target: Array = main.get_leisure_snapshot().get("target", [0, 0])
	settler.position = area.tile_center(Vector2i(int(target[0]), int(target[1])))
	settler.stop_moving()
	main._advance_or_start_leisure(1)
	_check(str(main.get_leisure_snapshot().get("phase", "")) == "doing",
		"leisure starts after arriving")
	# Leisure survives save/restore.
	world = main.snapshot_world()
	main.apply_world(world)
	_check(str(main.get_leisure_snapshot().get("id", "")) == "gather_fire",
		"leisure restored from save")
	main._advance_or_start_leisure(90)
	_check(main.get_leisure_snapshot().is_empty(),
		"leisure ends after its minutes")

	# Conversation hook: near partner talks once, cooldown blocks.
	main._clock.minute_of_day = 1140
	var cell: Vector2i = main._settler_cell()
	_check(main.try_conversation("ミラ", cell + Vector2i(1, 0)),
		"nearby partner starts a conversation")
	_check(not main.try_conversation("ミラ", cell + Vector2i(1, 0)),
		"second conversation blocked by cooldown")
	_check(not main.try_conversation("ミラ", cell + Vector2i(20, 0)),
		"far partner cannot converse")

	if failures.is_empty():
		print("Appendix R autonomy expansion tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
