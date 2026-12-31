extends SceneTree
## Appendix T.7 step 1: Rita's deterministic visits (spring day 3,
## then every 7 days, 9:00-18:00), eve/arrival notices, the basket
## offset (barter without money), reserve exclusion, the 200-copper
## buyback cap per visit, seasonal stock, and save/restore.

const RitaScript = preload("res://scripts/simulation/merchant_rita_system.gd")
const SaveSystem = preload("res://scripts/save/save_system.gd")

var failures: Array[String] = []
var _dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _notification_count(main: Node, text: String) -> int:
	var count := 0
	for entry in main._notifications.visible_entries():
		if str(entry.get("text", "")) == text:
			count += 1
	return count


func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))


func _run() -> void:
	# --- Pure logic (data/merchant_rita.json is canonical, T.7) ---
	var rita = RitaScript.new()
	_check(rita.load_config(), "merchant_rita.json loads")
	_check(rita.cell() == Vector2i(39, 75),
		"beast-trail entrance tile is (39,75)")
	_check(rita.starting_copper() == 30, "starting money is 30 copper")
	_check(rita.buyback_cap() == 200, "buyback cap is 200 per visit")
	_check(not rita.is_visit_day(1) and rita.is_visit_day(2)
		and not rita.is_visit_day(3) and rita.is_visit_day(9)
		and rita.is_visit_day(16),
		"visits on day index 2, 9, 16 (spring day 3, then weekly)")
	_check(rita.next_visit_day(0) == 2 and rita.next_visit_day(3) == 9,
		"next visit day is deterministic")
	_check(not rita.is_present(2, 539) and rita.is_present(2, 540)
		and rita.is_present(2, 1079) and not rita.is_present(2, 1080),
		"present 9:00-18:00 on a visit day")
	var spring_stock: Dictionary = rita.visit_stock(2, 0, false)
	_check(int(spring_stock.get("soil_potato_seed", 0)) == 2
		and int(spring_stock.get("greens_seed", 0)) == 2
		and int(spring_stock.get("salt", 0)) == 5,
		"first visit stocks both seeds and salt")
	_check(not spring_stock.has("pumpkin_seed")
		and not spring_stock.has("cloth")
		and not spring_stock.has("iron_ore")
		and not spring_stock.has("wheat_seed"),
		"later-season lines are not stocked in spring")
	_check(rita.visit_stock(30, 0, false).has("pumpkin_seed"),
		"pumpkin seeds from summer")
	_check(int(rita.visit_stock(58, 0, false).get("salt", 0)) == 10,
		"autumn salt stock doubles")
	_check(rita.visit_stock(58, 0, false).has("iron_ore"),
		"iron ore from autumn")
	_check(not rita.visit_stock(30, 1, false).has("iron_ore")
		and rita.visit_stock(30, 2, false).has("iron_ore"),
		"iron ore in summer after 2 delivered orders")
	_check(rita.visit_stock(86, 0, false).has("cloth")
		and int(rita.visit_stock(86, 0, false).get("wood", 0)) == 20,
		"winter cloth and doubled wood stock")
	_check(not rita.visit_stock(86, 0, false).has("wheat_seed")
		and rita.visit_stock(86, 0, true).has("wheat_seed")
		and rita.visit_stock(114, 0, false).has("wheat_seed"),
		"wheat seeds year 2 spring, or first winter with Yona")
	_check(rita.normalize_state({"orders": [], "trade_count": 3})[
		"trade_count"] == 3,
		"old save shape keeps trade_count")
	# Basket: barter, shortage, cap, reserve.
	var barter: Dictionary = rita.evaluate_basket(
		{"salt": 1}, {"wood": 5}, {"wood": 5}, {}, 0,
		{"salt": 5}, 0)
	_check(bool(barter.get("ok", false))
		and int(barter.get("diff", -1)) == 0
		and int(barter.get("money_after", -1)) == 0,
		"barter works with no money")
	var short: Dictionary = rita.evaluate_basket(
		{"soil_potato_seed": 1}, {}, {}, {}, 3,
		{"soil_potato_seed": 2}, 0)
	_check(not bool(short.get("ok", true))
		and str(short.get("reason", "")) == "shortage"
		and int(short.get("shortage", 0)) == 7,
		"money shortage is reported")
	var capped: Dictionary = rita.evaluate_basket(
		{}, {"plank": 101}, {"plank": 101}, {}, 0, {}, 0)
	_check(not bool(capped.get("ok", true))
		and str(capped.get("reason", "")) == "cart_full",
		"selling over 200 copper in one visit is refused")
	var reserved: Dictionary = rita.sellable_counts(
		{"wood": 5, "branch": 2}, {"wood": 5})
	_check(not reserved.has("wood")
		and int(reserved.get("branch", 0)) == 2,
		"reserved materials are not sell candidates")

	# --- Scene: eve notice, arrival, buying the first seeds ---
	_dir = "user://test_rita_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	_check(main.get_money_copper() == 30, "money starts at 30 copper")
	_check(not main.is_rita_present(), "Rita absent at game start")
	_check(not main._rita_node.visible, "Rita hidden before first visit")
	main._clock.total_day_index = 1
	main._clock.day_of_season = 2
	main._clock.minute_of_day = 1079
	main.check_rita_events()
	_check(_notification_count(main, "明日、リタが来る") == 0,
		"no eve notice before 18:00")
	main._clock.minute_of_day = 1080
	main.check_rita_events()
	_check(_notification_count(main, "明日、リタが来る") == 1,
		"eve notice at 18:00 the day before")
	main.check_rita_events()
	_check(_notification_count(main, "明日、リタが来る") == 1,
		"eve notice only once")
	main._clock.total_day_index = 2
	main._clock.day_of_season = 3
	main._clock.minute_of_day = 539
	main.check_rita_events()
	_check(not main.is_rita_present(), "not present before 9:00")
	main._clock.minute_of_day = 540
	main.check_rita_events()
	_check(main.is_rita_present(), "present at 9:00 on spring day 3")
	_check(main._rita_node.visible and main._mini_rita_node.visible,
		"Rita shown in main view and mini window")
	_check(_notification_count(main,
		"リタが獣道の入口に荷車を置いた。クリックで取引できる。") == 1,
		"arrival notice shown once")
	main.open_rita_panel()
	_check(main.is_rita_panel_visible(), "trade panel opens")
	var panel_text: String = main.rita_panel_text()
	_check(panel_text.contains("土芋の種") and panel_text.contains("青菜の種")
		and panel_text.contains("所持金：銅貨30枚"),
		"panel shows seeds and money: " + panel_text)
	# Buy both first seeds: 30 - 10 - 10 = 10 copper left (T.7).
	main.set_rita_basket_buy("soil_potato_seed", 1)
	main.set_rita_basket_buy("greens_seed", 1)
	var evaluation: Dictionary = main.rita_basket_evaluation()
	_check(bool(evaluation.get("ok", false))
		and int(evaluation.get("money_after", -1)) == 10,
		"basket leaves 10 copper")
	_check(main.confirm_rita_trade(), "seed trade confirmed")
	_check(main.get_money_copper() == 10, "10 copper left after seeds")
	_check(int(main._inventory.get("soil_potato_seed", 0)) == 1
		and int(main._inventory.get("greens_seed", 0)) == 1,
		"seeds entered the inventory")
	_check(main._inventory_label.text.contains("所持金：銅貨10枚")
		and main._inventory_label.text.contains("土芋の種 1"),
		"inventory shows money and held trade goods")
	_check(int(main.get_rita_state()["trade_count"]) == 1,
		"trade count recorded")
	_check(int(main.get_rita_state()["stock_remaining"].get(
		"soil_potato_seed", 0)) == 1,
		"cart stock decreased")
	var auto: Dictionary = main._saves.load_game("auto")
	_check(int(auto.get("world", {}).get("money", {}).get(
		"copper", 0)) == 10,
		"autosave right after the trade")
	# Barter in the scene: no money, sell wood for salt.
	main._set_money_copper(0)
	main._inventory["wood"] = 5
	main.set_reserve("wood", 0)
	main.set_rita_basket_buy("salt", 1)
	main.set_rita_basket_sell("wood", 5)
	_check(main.confirm_rita_trade(), "barter trade confirmed")
	_check(main.get_money_copper() == 0
		and int(main._inventory.get("salt", 0)) == 1
		and int(main._inventory.get("wood", 0)) == 0,
		"salt bought with wood, money untouched")
	# Reserve exclusion in the panel and basket clamp.
	main._inventory["wood"] = 4
	main.set_reserve("wood", 4)
	main.set_rita_basket_sell("wood", 4)
	_check(main.get_rita_basket()["sell"].is_empty(),
		"reserved wood cannot enter the basket")
	main.set_reserve("wood", 0)
	# Buyback cap across the same visit.
	main._inventory["plank"] = 150
	main.set_rita_basket_sell("plank", 150)
	_check(not main.confirm_rita_trade(),
		"over-cap basket cannot be confirmed")
	_check(int(main._inventory.get("plank", 0)) == 150,
		"refused trade changed nothing")
	_check(main.rita_panel_text().contains("荷車がいっぱい"),
		"panel explains the cap")
	main.set_rita_basket_sell("plank", 0)
	# 18:00: panel closes and the basket is discarded (T.1).
	main.set_rita_basket_buy("sugar", 1)
	main._clock.minute_of_day = 1080
	main.check_rita_events()
	_check(not main.is_rita_present(), "Rita leaves at 18:00")
	_check(not main.is_rita_panel_visible(), "panel closes at 18:00")
	_check(main.get_rita_basket()["buy"].is_empty(),
		"basket discarded at 18:00")
	# Next visit restocks and resets the buyback total.
	main._clock.total_day_index = 9
	main._clock.day_of_season = 10
	main._clock.minute_of_day = 540
	main.check_rita_events()
	_check(main.is_rita_present(), "present again 7 days later")
	_check(int(main.get_rita_state()["stock_remaining"].get(
		"soil_potato_seed", 0)) == 2,
		"stock replenished on the next visit")
	_check(int(main.get_rita_state()["buyback_total_copper"]) == 0,
		"buyback total reset on the next visit")
	_check(int(main.get_rita_state()["visit_count"]) == 2,
		"visit count recorded")
	# Save / restore keeps money, goods and merchant state (T.6).
	var snapshot: Dictionary = main.snapshot_world()
	main._set_money_copper(99)
	main._inventory["salt"] = 0
	main.apply_world(snapshot)
	_check(main.get_money_copper() == 0
		and int(main._inventory.get("salt", 0)) == 1
		and int(main.get_rita_state()["visit_count"]) == 2,
		"money, trade goods and Rita state restored from save")

	main.queue_free()
	await process_frame
	_cleanup()
	if failures.is_empty():
		print("Appendix T merchant Rita tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
