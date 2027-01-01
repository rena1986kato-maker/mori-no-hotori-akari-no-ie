extends SceneTree
## Appendix T.7 step 2: Rita's small orders (rotation, 1.5x pay,
## outside the buyback cap, decline without penalty) and travelers
## (Finn on spring day 7, welcome / meal only / see off, dinner,
## final-evening thanks, bento, letters via Rita, save/restore).

const RitaScript = preload("res://scripts/simulation/merchant_rita_system.gd")
const TravelerScript = preload("res://scripts/simulation/traveler_system.gd")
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


func _set_clock(main: Node, day: int, minute: int) -> void:
	main._clock.total_day_index = day
	main._clock.day_of_season = day % 28 + 1
	main._clock.minute_of_day = minute


func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(
			ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))


func _run() -> void:
	# --- Pure logic: orders (data/merchant_rita.json, T.3) ---
	var rita = RitaScript.new()
	_check(rita.load_config(), "merchant_rita.json loads")
	_check(rita.order_rows.size() == 4, "four rotating orders")
	_check(str(rita.order_for_presentation(0).get("item_id", ""))
		== "plank"
		and str(rita.order_for_presentation(4).get("item_id", ""))
		== "plank", "orders rotate deterministically")
	_check(rita.order_reward("plank", 5) == 15,
		"plank x5 pays ceil(2*5*1.5)=15")
	_check(rita.order_reward("wood", 20) == 30,
		"wood x20 pays ceil(1*20*1.5)=30")
	var made: Dictionary = rita.make_order(0, 2)
	_check(int(made.get("deadline_day", 0)) == 9
		and int(made.get("reward_copper", 0)) == 15,
		"order due by the next visit")

	# --- Pure logic: travelers (data/travelers.json, T.4) ---
	var travelers = TravelerScript.new()
	_check(travelers.load_config(), "travelers.json loads")
	_check(travelers.groups.size() == 6, "six traveler groups")
	_check(travelers.stay_nights("finn") == 1
		and travelers.stay_nights("gawain") == 2
		and travelers.stay_nights("tom_anna") == 3
		and travelers.stay_nights("sana") == 1,
		"stay nights per group")
	for arrival in range(0, 200, 7):
		var interval: int = travelers.interval_days(arrival, 3)
		var winter: bool = travelers.season_index_of(arrival) == 3
		_check(interval >= (7 if winter else 5)
			and interval <= (11 if winter else 9),
			"interval in range at day %d" % arrival)
		var next_day: int = travelers.next_arrival_day(arrival, 3)
		_check(not travelers.is_rita_visit_day(next_day),
			"arrival shifted off Rita days")
	_check(travelers.choose_group(12, [], {}, 1) != "elma",
		"elma not before spring day 14")
	_check(travelers.choose_group(34, [], {}, 5) == "elma",
		"elma guaranteed by summer day 7")
	_check(travelers.choose_group(112, [], {"elma": 1}, 9) == "sana",
		"sana guaranteed in year-2 spring")
	var picked: String = travelers.choose_group(
		20, ["finn", "gawain", "tom_anna", "elma", "jin"], {}, 2)
	_check(picked == "sana", "rotation prefers not-yet-welcomed")
	_check(int(travelers.normalize_state({})["next_visit_day"]) == 6
		and str(travelers.normalize_state({})["next_group_id"])
		== "finn", "old save reads as Finn on spring day 7")

	# --- Scene: order presented, delivered, declined ---
	_dir = "user://test_orders_travelers_%d" % Time.get_ticks_msec()
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	main._saves = SaveSystem.new(_dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	_set_clock(main, 2, 540)
	main.check_rita_events()
	var order: Dictionary = main.get_rita_order()
	_check(str(order.get("item_id", "")) == "plank"
		and int(order.get("count", 0)) == 5,
		"first order is plank x5: " + str(order))
	main.open_rita_panel()
	_check(main.rita_panel_text().contains("小さな注文")
		and main.rita_panel_text().contains("板材"),
		"panel shows the order")
	_check(not main.deliver_rita_order(),
		"cannot deliver without the goods")
	main._inventory["plank"] = 5
	var money_before: int = main.get_money_copper()
	_check(main.deliver_rita_order(), "order delivered")
	_check(main.get_money_copper() == money_before + 15
		and int(main._inventory["plank"]) == 0,
		"paid 15 copper, goods taken")
	_check(int(main.get_rita_state()["orders_delivered"]) == 1
		and int(main.get_rita_state()["buyback_total_copper"]) == 0,
		"delivery outside the buyback cap")
	_check(main.get_rita_order().is_empty(),
		"no second order in the same visit")
	# Next visit presents the next order; declining is free.
	_set_clock(main, 9, 540)
	main.check_rita_events()
	order = main.get_rita_order()
	_check(str(order.get("item_id", "")) == "stone_material",
		"second order rotates to stone material")
	_check(main.decline_rita_order()
		and main.get_rita_order().is_empty(),
		"order declined without penalty")
	# An undelivered order stays deliverable at the next visit.
	_set_clock(main, 16, 540)
	main.check_rita_events()
	order = main.get_rita_order()
	_check(str(order.get("item_id", "")) == "wood"
		and int(order.get("deadline_day", 0)) == 23,
		"third order is wood, due next visit")
	_set_clock(main, 23, 540)
	main.check_rita_events()
	_check(str(main.get_rita_order().get("item_id", "")) == "wood",
		"order still open at the deadline visit")
	main._inventory["wood"] = 20
	main.set_reserve("wood", 0)
	_check(main.deliver_rita_order()
		and int(main.get_rita_state()["orders_delivered"]) == 2,
		"second delivery recorded (iron ore unlock)")

	# --- Scene: Finn arrives spring day 7, welcomed ---
	_set_clock(main, 6, 599)
	main.check_traveler_events()
	_check(not main.is_traveler_present(), "no traveler before 10:00")
	_set_clock(main, 6, 600)
	main.check_traveler_events()
	_check(main.is_traveler_present()
		and main.traveler_group_id() == "finn",
		"Finn waits at the entrance on spring day 7")
	_check(main._traveler_node.visible
		and main._mini_traveler_node.visible,
		"traveler shown in both views")
	_check(_notification_count(main,
		"フィンが獣道の入口で待っている。クリックで迎え方を選べる。")
		== 1, "arrival notice once")
	var tstate: Dictionary = main.get_traveler_state()
	_check(int(tstate["next_visit_day"]) > 6
		and int(tstate["next_visit_day"]) <= 6 + 10
		and str(tstate["next_group_id"]) != "finn",
		"next visit scheduled and stored, nobody twice in a row")
	main.open_traveler_panel()
	_check(main.is_traveler_panel_visible()
		and main.traveler_panel_text().contains("フィン")
		and main.traveler_panel_text().contains("迎える"),
		"traveler panel offers the choices")
	main._inventory["berries"] = 3
	_check(main.choose_traveler("welcome"), "Finn welcomed")
	_check(str(main.get_traveler_state()["current"]["phase"])
		== "staying", "Finn is staying")
	# Dinner and thanks on the final (only) evening.
	_set_clock(main, 6, 1020)
	main.check_traveler_events()
	_check(int(main._inventory["berries"]) == 2,
		"one dinner serving used")
	_check(_notification_count(main, "フィンと夕食を囲んだ。") == 1,
		"dinner notice")
	var gallery: Array = main.get_records()["gallery"]
	var song_recorded := false
	for entry in gallery:
		if str(entry.get("id", "")) == "finn_song":
			song_recorded = true
	_check(song_recorded, "Finn's song recorded as thanks")
	# Departure morning: bento, then leave at 9:00.
	_set_clock(main, 7, 400)
	main.check_traveler_events()
	_check(main.is_traveler_present()
		and str(main.get_traveler_state()["current"]["phase"])
		== "departing", "departure morning")
	_check(main.give_traveler_bento()
		and int(main._inventory["berries"]) == 1,
		"bento given from stock")
	_set_clock(main, 7, 540)
	main.check_traveler_events()
	_check(not main.is_traveler_present()
		and main.get_traveler_state()["current"].is_empty(),
		"Finn departed at 9:00")
	_check((main.get_traveler_state()["pending_letters"] as Array)
		.size() == 1, "letter pending with Rita")
	# Letter arrives on Rita's next visit day (day 9), gift添え.
	_set_clock(main, 9, 540)
	main.check_rita_events()
	main.check_traveler_events()
	_check(_notification_count(main,
		"リタがフィンからの手紙を届けてくれた。") == 1,
		"letter delivered by Rita")
	_check(int(main._inventory.get("medicinal_herb", 0)) == 1,
		"bento gift添え (medicinal herb)")
	_check(main.get_traveler_state()["pending_letters"].is_empty(),
		"no letters left pending")
	# Reply entrusted to Rita while she is present.
	_check(main.entrust_letter_reply(), "reply entrusted for free")
	_check(str(main.get_traveler_state()["reply_pending_group_id"])
		== "", "reply no longer pending")

	# --- Meal only and see-off carry no penalty ---
	var next_day: int = int(main.get_traveler_state()["next_visit_day"])
	_set_clock(main, next_day, 600)
	main.check_traveler_events()
	_check(main.is_traveler_present(), "next traveler arrived")
	var meal_group: String = main.traveler_group_id()
	main._inventory["berries"] = 2
	_check(main.choose_traveler("meal"), "meal only chosen")
	_set_clock(main, next_day, 1020)
	main.check_traveler_events()
	_check(int(main._inventory["berries"]) == 1,
		"meal-only dinner used one serving")
	_set_clock(main, next_day, 1080)
	main.check_traveler_events()
	_check(not main.is_traveler_present()
		and main.get_traveler_state()["current"].is_empty(),
		"meal-only traveler left at 18:00")
	_check(not (main.get_traveler_state()["cycle_done"] as Array)
		.has(meal_group), "meal only keeps the group in rotation")
	next_day = int(main.get_traveler_state()["next_visit_day"])
	_set_clock(main, next_day, 600)
	main.check_traveler_events()
	_check(main.is_traveler_present(), "another traveler arrived")
	_set_clock(main, next_day, 1080)
	main.check_traveler_events()
	_check(not main.is_traveler_present()
		and main.get_traveler_state()["current"].is_empty(),
		"no choice by 18:00 counts as seeing off")

	# --- Save / restore keeps traveler and order state (T.6) ---
	var snapshot: Dictionary = main.snapshot_world()
	var saved_next: int = int(
		main.get_traveler_state()["next_visit_day"])
	main.apply_world(snapshot)
	_check(int(main.get_traveler_state()["next_visit_day"])
		== saved_next
		and int(main.get_rita_state()["orders_delivered"]) == 2
		and int(main.get_traveler_state()["letters_received"]) == 1,
		"traveler, order and letter state restored")

	main.queue_free()
	await process_frame
	_cleanup()
	if failures.is_empty():
		print("Appendix T orders and travelers tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
