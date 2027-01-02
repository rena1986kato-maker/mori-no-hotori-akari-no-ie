extends SceneTree
## Large-unit controller split (2027-01-02): the title
## screen and the save / load flow (new game, slot save /
## load, autosave and its indicator, the save picker, and
## taking / applying the full world snapshot) moved as one
## unit from main_controller.gd to
## scripts/ui/save_load_screen.gd. This pins the behaviour
## that must not change through the real scene.

const SaveSystem = preload("res://scripts/save/save_system.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)


func _run() -> void:
	var dir := "user://test_save_load_module_%d" % Time.get_ticks_msec()
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = SaveSystem.new(dir)
	root.add_child(main)
	await process_frame
	await process_frame

	# Title shows at startup; the controller's compatibility
	# properties are the module's own state.
	_check(main.is_title_visible(), "title screen shows at startup")
	_check(main._title_layer == main._save_ui._title_layer,
		"title layer is the module's layer")
	_check(main._title_screen == main._save_ui._title_screen,
		"title screen is the module's screen")
	_check(not main._game_started, "game not started on title")
	_check(not main.autosave_now("before_start"),
		"autosave does not run before the game starts")

	main.start_new_game()
	await process_frame
	_check(not main.is_title_visible(), "new game hides the title")
	_check(main._game_started and main._save_ui._game_started,
		"game-started flag lives in the module")
	_check(bool(main._saves.load_game("auto").get("ok", false)),
		"new game writes the autosave")

	# Snapshot carries every world section; save / load
	# round-trips through the module.
	var snapshot: Dictionary = main.snapshot_world()
	for key in ["clock", "residents", "buildings", "furniture",
			"construction", "inventory", "work_orders", "areas",
			"weather", "unlocks", "immigrants", "money",
			"merchant_rita", "travelers", "records", "raids",
			"exploration"]:
		_check(snapshot.has(key), "snapshot has " + key)
	main._world_extras["money"] = {"copper": 47}
	_check(main.save_to_slot("slot1"), "manual save succeeds")
	main._world_extras["money"] = {"copper": 0}
	_check(main.load_from_slot("slot1"), "load succeeds")
	_check(int(main._world_extras["money"].get("copper", 0)) == 47,
		"loaded world restores money")
	_check(not main.load_from_slot("slot3"),
		"loading an empty slot fails cleanly")
	_check(main.autosave_now("important_event"),
		"important-event autosave works")

	# The save picker pauses and resumes through the module.
	main._on_save_pressed()
	_check(main.is_title_visible(), "save picker opens")
	main._close_save_picker()
	_check(not main.is_title_visible(), "save picker closes")
	main.queue_free()
	await process_frame

	if _failures > 0:
		quit(1)
		return
	print("Save/load screen module tests passed")
	quit(0)
