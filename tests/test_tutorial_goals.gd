extends SceneTree
## Validates tutorial goals and help (spec appendix O): six goals in
## data/tutorial.json with costs resolved from the master table,
## completion judged from world state (building ahead counts), goal
## card + notification + bubble on completion, help opens with H
## without stopping time, card visibility persists in settings.

const SaveSystem = preload("res://scripts/save/save_system.gd")
const GoalTracker = preload("res://scripts/ui/goal_tracker.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)


func _run() -> void:
	var tracker = GoalTracker.new()
	_check(tracker.goals.size() == 6, "six early goals")
	_check(str(tracker.goals[0]["id"]) == "campfire", "first goal is campfire")
	_check(int(tracker.costs_for(tracker.goals[0]).get("branch", 0)) == 5,
		"campfire cost resolves from recipes (branch 5)")
	_check(int(tracker.costs_for(tracker.goals[5]).get("plank", 0)) == 20,
		"vacant house cost resolves from master table (plank 20)")
	_check(tracker.help_sections.size() == 4, "help has four sections")

	# Judged from world state; building ahead counts as done.
	var hut := {"id": "hunter_hut", "kind": "hut", "roof_repaired": false}
	_check(tracker.current_index([hut], []) == 0, "starts at campfire goal")
	var ahead: Array = [{"kind": "campfire"}, {"kind": "grass_bed"},
		{"kind": "storage_box"}]
	var repaired := {"id": "hunter_hut", "kind": "hut", "roof_repaired": true}
	_check(tracker.current_index([repaired], ahead) == 4,
		"pre-built storage box is skipped as done")
	var all_objects: Array = ahead + [{"kind": "stove"}]
	var with_house: Array = [repaired, {"id": "vacant_house", "kind": "vacant_house"}]
	_check(tracker.current_index(with_house, all_objects) == 6,
		"all six done when vacant house exists")

	# Scene integration.
	var dir := "user://test_tutorial_%d" % Time.get_ticks_msec()
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = SaveSystem.new(dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	await process_frame
	_check(main.current_goal_index() == 0, "new game shows campfire goal")
	_check("焚き火" in main.goal_card_text(), "goal card names campfire")
	_check("枝 0/5" in main.goal_card_text(), "goal card shows materials")
	var notes_before: int = main._notifications.count()
	var recipe: Dictionary = main._crafting.get_recipe("campfire")
	_check(main.area_view.place_object(recipe, Vector2i(30, 30)),
		"campfire can be placed for the test")
	await process_frame
	_check(main.current_goal_index() == 1, "goal switches to grass bed")
	_check(main._notifications.count() == notes_before + 1,
		"completion adds one notification")

	# Help: H opens/closes, time keeps running, Esc closes.
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_H
	main._unhandled_input(key)
	_check(main.is_help_visible(), "H opens help")
	_check(not main._clock.paused, "help does not stop time")
	key.keycode = KEY_ESCAPE
	main._unhandled_input(key)
	_check(not main.is_help_visible(), "Esc closes help")
	_check(main.find_child("HelpButton", true, false) != null,
		"toolbar has help button")

	# Card visibility persists in global settings.
	main.set_goal_card_visible(false)
	_check(bool(main._saves.load_settings().get("goal_card_visible", true)) == false,
		"goal card visibility persists")

	# Load re-judges from world state (campfire already placed).
	_check(main.save_to_slot("slot1"), "manual save works")
	main.area_view.apply_state_snapshot(
		[{"id": "hunter_hut", "kind": "hut", "anchor": [36, 27],
			"footprint": [6, 5], "is_room": true, "roof_repaired": false}],
		[], [])
	main._refresh_goal_card(false)
	_check(main.current_goal_index() == 0, "goal resets with empty world")
	_check(main.load_from_slot("slot1"), "load works")
	_check(main.current_goal_index() == 1,
		"loaded world shows the matching goal")
	main.queue_free()

	if _failures > 0:
		quit(1)
		return
	print("Tutorial goal tests passed")
	quit(0)
