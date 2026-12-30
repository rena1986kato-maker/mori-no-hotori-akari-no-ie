extends SceneTree

const ClockScript = preload("res://scripts/simulation/world_clock.gd")
const NeedsScript = preload("res://scripts/simulation/need_simulation.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var clock = ClockScript.new()
	clock.configure({"start_minute": 360, "game_minutes_per_real_second": 2.0, "days_per_season": 28})
	if clock.advance(360.0) != 720 or clock.time_text() != "18:00":
		_fail("clock should advance twelve hours in six real minutes")
		return
	clock.paused = true
	if clock.advance(30.0) != 0 or clock.time_text() != "18:00":
		_fail("paused clock should not advance")
		return
	clock.paused = false
	clock.advance_game_minutes(720)
	if clock.total_day_index != 1 or clock.time_text() != "06:00":
		_fail("midnight should advance the day and wrap to morning")
		return

	clock.set_fast_forward(true, 3.0)
	if clock.advance(1.0) != 6 or clock.time_text() != "06:06":
		_fail("fast-forward should multiply clock speed")
		return
	if clock.skip_to_morning() != 1434 or clock.time_text() != "06:00":
		_fail("sleep skip should advance to the next morning")
		return

	var needs = NeedsScript.new()
	needs.configure({"start": {"fullness": 30.0, "energy": 50.0, "body_temperature": 80.0}, "meal_recovery": 35.0, "meal_windows": [{"id": "breakfast", "start": 360, "end": 540}], "thresholds": {"eat": 40.0, "sleep": 25.0}})
	if needs.choose_action(0, 360, 1, false, false) != "eat":
		_fail("hungry settler should eat available berries")
		return
	needs.eat(0, 360)
	if needs.fullness != 65.0:
		_fail("meal should restore configured fullness")
		return
	needs.begin_sleep()
	if needs.choose_action(0, 1320, 0, true, false) != "":
		_fail("sleeping settler should remain asleep before morning")
		return
	if needs.choose_action(0, 360, 0, true, false) != "wake":
		_fail("sleeping settler should wake at morning")
		return

	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame
	if main.get_main_view_role() != "base" or main.get_mini_view_role() != "field":
		_fail("M4 should start with the base in the main view and trail in the mini window")
		return
	if main.get_node_or_null("HUD/MiniPanel/MiniStack/MiniWindow") == null:
		_fail("mini viewport window should exist in the HUD")
		return
	main.swap_views()
	if main.get_main_view_role() != "field" or main.get_mini_view_role() != "base":
		_fail("clicking the mini window should swap view roles")
		return
	var area = main.get_node("AreaView")
	var mini_area = main.get_node("HUD/MiniPanel/MiniStack/MiniWindow/MiniViewport/FieldAreaView")
	for _i in range(5):
		area.harvest_one("tree_01", 0)
	if area.get_resource_remaining("tree_01") != 0 or mini_area.get_resource_remaining("tree_01") != 0:
		_fail("harvest changes should synchronize to the mini window")
		return
	area.advance_day(6)
	if area.get_resource_remaining("tree_01") != 0:
		_fail("tree should not respawn before its configured seven days")
		return
	area.advance_day(7)
	if area.get_resource_remaining("tree_01") != 5 or mini_area.get_resource_remaining("tree_01") != 5:
		_fail("tree should respawn on day seven and synchronize to the mini window")
		return
	print("M4 clock, needs, and view tests passed")
	quit(0)

func _fail(message: String) -> void:
	push_error("Test failed: " + message)
	quit(1)




