extends SceneTree
## Appendix V.5 step 1: seasons and unlocks. Calendar from the
## cumulative day count, deterministic weather with an 18:00
## forecast, weather / darkness / seasonal multipliers, seasonal
## events, the unlock table (day, residents, buildings, vacant
## house, new crops), locked-recipe reasons, and save / restore
## including old saves without weather or unlock sections.

const SeasonScript = preload(
	"res://scripts/simulation/season_system.gd")
const SaveSystem = preload("res://scripts/save/save_system.gd")

var failures: Array[String] = []
var _dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))


func _set_day(main: Node, total_day: int, minute: int) -> void:
	var cal: Dictionary = main._seasons.calendar(total_day)
	main._clock.total_day_index = total_day
	main._clock.year = int(cal["year"])
	main._clock.season_index = int(cal["season_index"])
	main._clock.day_of_season = int(cal["day_of_season"])
	main._clock.minute_of_day = minute


func _run() -> void:
	# --- Pure logic: calendar ---
	var seasons = SeasonScript.new()
	_check(seasons.load_config(), "seasons.json loads")
	var cal := seasons.calendar(0)
	_check(str(cal["date_text"]) == "1年目 春 1日目",
		"day 0 is year 1 spring 1")
	cal = seasons.calendar(27)
	_check(str(cal["season_id"]) == "spring"
		and int(cal["day_of_season"]) == 28, "spring has 28 days")
	cal = seasons.calendar(28)
	_check(str(cal["date_text"]) == "1年目 夏 1日目",
		"day 28 is summer 1")
	cal = seasons.calendar(112)
	_check(str(cal["date_text"]) == "2年目 春 1日目",
		"one year is 112 days")

	# --- Pure logic: deterministic weather and rates ---
	var first := seasons.weather_for_day(12345, 40)
	_check(first == seasons.weather_for_day(12345, 40),
		"weather never re-rolls for the same seed and day")
	var counts := {}
	for day in range(11200):
		var weather := seasons.weather_for_day(777, day)
		counts[weather] = int(counts.get(weather, 0)) + 1
		if str(seasons.calendar(day)["season_id"]) == "winter":
			_check(weather != "rain", "winter rain reads as snow")
	var storm_rate := float(counts.get("storm", 0)) / 11200.0
	_check(storm_rate > 0.02 and storm_rate < 0.09,
		"storm rate stays near 5 percent")
	_check(int(counts.get("snow", 0)) > 0, "snow falls in winter")

	# --- Pure logic: multipliers ---
	_check(is_equal_approx(
		seasons.work_multiplier("rain", 0, 720, false), 0.8),
		"rain slows outdoor work by 20 percent")
	_check(is_equal_approx(
		seasons.work_multiplier("snow", 3, 720, false), 0.7),
		"snow slows outdoor work by 30 percent")
	_check(seasons.work_multiplier("storm", 0, 720, false) == 0.0,
		"storm stops outdoor work")
	_check(is_equal_approx(seasons.movement_multiplier("snow"), 0.8),
		"snow slows movement by 20 percent")
	# Spring sunset is 18:30; 19:00 is dark without a light.
	_check(is_equal_approx(
		seasons.work_multiplier("clear", 0, 1140, false), 0.7),
		"darkness slows outdoor work by 30 percent")
	_check(is_equal_approx(
		seasons.work_multiplier("clear", 0, 1140, true), 1.0),
		"near a fire the darkness penalty does not apply")
	_check(is_equal_approx(seasons.gather_multiplier(1, "berries"), 1.5),
		"summer berries increase")
	_check(is_equal_approx(seasons.gather_multiplier(2, "mushroom"), 1.5),
		"autumn mushrooms are plentiful")
	_check(is_equal_approx(seasons.gather_multiplier(3, "wood"), 0.7),
		"winter gathering drops by 30 percent")
	_check(seasons.crop_growth_multiplier(3) == 0.0,
		"crops do not grow in winter")
	_check(seasons.cold_multiplier("clear", 3, true)
		< seasons.cold_multiplier("clear", 3, false),
		"winter clothes halve the cold")

	# --- Pure logic: events and unlock conditions ---
	_check(str(seasons.event_for_day(28 + 14).get("id", ""))
		== "summer_festival", "summer festival is summer 15")
	_check(str(seasons.event_for_day(84 + 13).get("id", ""))
		== "lantern_night", "lantern night is in winter")
	_check(seasons.event_for_day(0).is_empty(), "no event on day 1")
	var context := {"total_day": 55, "residents": 1, "buildings": 1,
		"vacant_house_ready": false, "yona_resident": false}
	_check(not seasons.unlock_due(
		seasons.unlock_entry("preserved_food"), context),
		"preserved food waits for autumn")
	context["total_day"] = 56
	_check(seasons.unlock_due(
		seasons.unlock_entry("preserved_food"), context),
		"preserved food unlocks on autumn 1")
	context["total_day"] = 84
	_check(not seasons.unlock_due(
		seasons.unlock_entry("new_crops"), context),
		"new crops wait for year 2 spring")
	context["yona_resident"] = true
	_check(seasons.unlock_due(
		seasons.unlock_entry("new_crops"), context),
		"Yona brings new crops early in winter")
	context["residents"] = 3
	_check(seasons.unlock_due(
		seasons.unlock_entry("village_festival"), context),
		"three residents unlock the village festival")
	context["buildings"] = 5
	_check(seasons.unlock_due(
		seasons.unlock_entry("shortcut"), context),
		"five buildings unlock the shortcut")

	# --- Scene: locked recipes, unlocks, forecast, events ---
	_dir = "user://test_seasons_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	_check(main.recipe_button_text("drying_rack").contains("秋に解放"),
		"locked recipe label carries its reason")
	main._inventory["grass"] = 10
	main._on_recipe_pressed("rope")
	_check(int(main._inventory["rope"]) == 0
		and int(main._inventory["grass"]) == 10,
		"simple handwork is locked before spring 7")
	_set_day(main, 2, 540)
	main.check_season_events()
	_check(main.is_unlocked("merchant_rita"),
		"merchant unlocks on spring 3")
	_check(not main.is_unlocked("traveler"),
		"traveler still locked on spring 3")
	_set_day(main, 6, 540)
	main.check_season_events()
	_check(main.is_unlocked("traveler")
		and main.is_unlocked("simple_handwork"),
		"traveler and simple handwork unlock on spring 7")
	main._on_recipe_pressed("rope")
	_check(int(main._inventory["rope"]) == 1
		and int(main._inventory["grass"]) == 7,
		"rope crafts from grass x3 after the unlock")
	# Forecast shows from 18:00 in the clock label.
	_set_day(main, 6, 1079)
	main._update_clock_display()
	_check(not main._clock_label.text.contains("明日の天気"),
		"no forecast before 18:00")
	_set_day(main, 6, 1080)
	main._update_clock_display()
	_check(main._clock_label.text.contains("明日の天気"),
		"forecast shows from 18:00")
	_check(main._clock_label.text.contains("1年目 春 7日目"),
		"clock shows the calendar date")
	# Season change + summer unlock on summer 1 morning.
	_set_day(main, 28, 360)
	main.check_season_events()
	_check(main.is_unlocked("summer_crops"),
		"summer crops unlock on summer 1")
	# Seasonal event fires once at 18:00. The world seed is random,
	# so mark any storm notice for that day as already announced;
	# otherwise a storm on the festival day adds a second notice.
	var before: int = main._notifications.count()
	_set_day(main, 28 + 14, 1080)
	main._world_extras["weather"]["storm_announced_day"] = 28 + 14
	main.check_season_events()
	main.check_season_events()
	_check(main._notifications.count() == before + 1,
		"summer festival notifies once")
	# Autumn: preserved food needs the drying rack first.
	_set_day(main, 56, 360)
	main.check_season_events()
	_check(main.is_unlocked("preserved_food"),
		"preserved food unlocks on autumn 1")
	_check(not main.recipe_button_text("drying_rack").contains("解放"),
		"unlocked recipe label drops the reason")
	main._inventory["berries"] = 3
	main._inventory["salt"] = 1
	main._on_recipe_pressed("preserved_food")
	_check(int(main._inventory["preserved_food"]) == 0,
		"preserved food needs a drying rack")
	var area: Node = main.get_node("AreaView")
	_check(area.place_object(main._crafting.get_recipe("drying_rack"),
		Vector2i(44, 34)), "drying rack placed")
	main._on_recipe_pressed("preserved_food")
	_check(int(main._inventory["preserved_food"]) == 1,
		"preserved food crafts with a drying rack")
	# Winter handwork and winter clothes.
	_set_day(main, 84, 360)
	main.check_season_events()
	_check(main.is_unlocked("winter_handwork"),
		"winter handwork unlocks on winter 1")
	main._inventory["cloth"] = 2
	main._inventory["rope"] = 1
	main._on_recipe_pressed("winter_clothes")
	_check(int(main._inventory["winter_clothes"]) == 1,
		"winter clothes craft in winter")
	# Weather is stable across save / load with its seed.
	var weather_before: String = main.today_weather()
	_check(main.save_to_slot("slot1"), "manual save succeeds")
	_check(main.load_from_slot("slot1"), "load succeeds")
	_check(main.today_weather() == weather_before,
		"weather survives save and load")
	_check(main.is_unlocked("winter_handwork")
		and main.is_unlocked("preserved_food"),
		"unlock flags survive save and load")
	# Old save without weather / unlock sections: clear today,
	# day-based unlocks re-judged silently.
	var world: Dictionary = main.snapshot_world()
	world.erase("weather")
	world.erase("unlocks")
	main.apply_world(world)
	_check(main.today_weather() == "clear",
		"old save reads as clear today")
	_check(main.is_unlocked("preserved_food"),
		"old save re-judges day-based unlocks")
	# Storm blocks new outdoor dispatch, orders stay queued.
	main._world_extras["weather"]["day"] = -1
	var storm_seed := -1
	for seed in range(10000):
		if seasons.weather_for_day(seed, 90) == "storm":
			storm_seed = seed
			break
	_check(storm_seed >= 0, "a storm seed exists for the test")
	main._world_extras["weather"]["seed"] = storm_seed
	_set_day(main, 90, 540)
	_check(main.today_weather() == "storm", "storm day is set up")
	var order_id: int = main.enqueue_harvest_order("tree_01", 1)
	_check(order_id > 0 and main.get_harvest_order_snapshots().size() == 1,
		"storm keeps the harvest order queued for tomorrow")
	_check(main._scaled_outdoor_minutes(60) == 0,
		"storm scales outdoor work minutes to zero")

	if failures.is_empty():
		print("Seasons and unlocks (appendix V.5 step 1) tests passed")
		_cleanup()
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		_cleanup()
		quit(1)
