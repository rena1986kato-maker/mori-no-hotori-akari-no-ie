extends SceneTree
## Large-unit controller split (2027-01-02): travelers (visits,
## stays, thanks, bento, letters and the records section) moved
## as one unit from main_controller.gd to
## scripts/ui/traveler_panel.gd. This drives the module with a
## fake host context plus the real traveler_system logic, and
## pins the behaviour that must not change: Finn waiting at
## 10:00 on spring day 7 with the next visit already scheduled,
## welcome / dinner / final-evening thanks, the departure bento,
## the letter riding Rita's cart with its gift, and the free
## reply.

const TravelerPanelScript = preload(
	"res://scripts/ui/traveler_panel.gd")
const TravelerSystemScript = preload(
	"res://scripts/simulation/traveler_system.gd")


class FakeArea:
	extends Node2D

	func tile_center(cell: Vector2i) -> Vector2:
		return Vector2(cell) * 32


class FakeTravelerNode:
	extends Node2D
	var present: bool = false

	func set_present(is_present: bool, _name: String,
			_members: int, _color: Color, _bubble: String,
			_marker: bool) -> void:
		present = is_present
		visible = is_present


class FakeClock:
	extends RefCounted
	var total_day_index: int = 0
	var minute_of_day: int = 360


var failures: Array[String] = []
var _world_extras: Dictionary = {"travelers": {}, "records": {}}
var _inventory: Dictionary = {"berries": 3,
	"medicinal_herb": 0, "flower_seed": 0}
var _notifications: Array = []
var _autosaves: Array = []
var _rita_present: bool = false
var _rita_refreshes: int = 0
var _status_label: Label


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _get_world_extras() -> Dictionary:
	return _world_extras


func _get_inventory() -> Dictionary:
	return _inventory


func _notify(kind: String, text: String,
		actions: Array = []) -> void:
	_notifications.append([kind, text, actions])


func _no_op() -> void:
	pass


func _autosave(trigger: String) -> bool:
	_autosaves.append(trigger)
	return true


func _settler_cell() -> Vector2i:
	return Vector2i(38, 75)


func _cell_beside(_kinds: Array, _start: Vector2i) -> Vector2i:
	return Vector2i(37, 75)


func _false() -> bool:
	return false


func _rita_is_present() -> bool:
	return _rita_present


func _trail_cell() -> Vector2i:
	return Vector2i(39, 75)


func _refresh_rita() -> void:
	_rita_refreshes += 1


func _notice_count(text: String) -> int:
	var count := 0
	for entry in _notifications:
		if str(entry[1]) == text:
			count += 1
	return count


func _run() -> void:
	var area = FakeArea.new()
	root.add_child(area)
	var node = FakeTravelerNode.new()
	root.add_child(node)
	var mini_node = FakeTravelerNode.new()
	root.add_child(mini_node)
	_status_label = Label.new()
	var clock = FakeClock.new()
	var travelers = TravelerSystemScript.new()
	travelers.load_config()
	var panel = TravelerPanelScript.new()
	panel.setup({
		"area_view": area,
		"status_label": _status_label,
		"travelers": travelers,
		"traveler_node": node,
		"mini_traveler_node": mini_node,
		"clock": clock,
		"world_extras": _get_world_extras,
		"inventory": _get_inventory,
		"notify": _notify,
		"refresh_inventory": _no_op,
		"autosave": _autosave,
		"cell_beside_kinds": _cell_beside,
		"settler_cell": _settler_cell,
		"mira_present": _false,
		"mira_cell": _trail_cell,
		"rita_present": _rita_is_present,
		"rita_cell": _trail_cell,
		"refresh_rita_panel": _refresh_rita,
	})
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	panel._build_traveler_panel(canvas)
	_check(canvas.find_child("TravelerPanel", true, false)
		is PanelContainer, "traveler panel is built")

	# Finn arrives at 10:00 on spring day 7 (day index 6).
	clock.total_day_index = 6
	clock.minute_of_day = 599
	panel.check_traveler_events()
	_check(not panel.is_traveler_present(),
		"no traveler before 10:00")
	clock.minute_of_day = 600
	panel.check_traveler_events()
	_check(panel.is_traveler_present()
		and panel.traveler_group_id() == "finn",
		"Finn waits at the entrance")
	_check(node.present and mini_node.present,
		"shown in both views")
	_check(panel.traveler_cell() == Vector2i(39, 75),
		"at the beast-trail entrance")
	_check(_notice_count(
		"フィンが獣道の入口で待っている。クリックで迎え方を選べる。")
		== 1, "arrival notice once")
	var state: Dictionary = panel.get_traveler_state()
	_check(int(state["next_visit_day"]) > 6
		and str(state["next_group_id"]) != "finn",
		"next visit scheduled, nobody twice in a row")
	_check(_autosaves.has("traveler_arrival"),
		"arrival autosaves")

	panel.open_traveler_panel()
	_check(panel.is_traveler_panel_visible()
		and panel.traveler_panel_text().contains("フィン")
		and panel.traveler_panel_text().contains("迎える"),
		"panel offers the choices: "
		+ panel.traveler_panel_text())

	# Welcome, dinner and thanks on the final (only) evening.
	_check(panel.choose_traveler("welcome"), "Finn welcomed")
	_check(str(panel.get_traveler_state()["current"]["phase"])
		== "staying", "Finn is staying")
	clock.minute_of_day = 1020
	panel.check_traveler_events()
	_check(int(_inventory["berries"]) == 2,
		"one dinner serving used")
	_check(_notice_count("フィンと夕食を囲んだ。") == 1,
		"dinner notice")
	var song_recorded := false
	for entry in panel.get_records()["gallery"]:
		if str(entry.get("id", "")) == "finn_song":
			song_recorded = true
	_check(song_recorded, "Finn's song recorded as thanks")
	_check(_autosaves.has("traveler_thanks"),
		"thanks autosaves")

	# Departure morning: bento, then leave at 9:00.
	clock.total_day_index = 7
	clock.minute_of_day = 400
	panel.check_traveler_events()
	_check(panel.is_traveler_present()
		and str(panel.get_traveler_state()["current"]["phase"])
		== "departing", "departure morning")
	_check(panel.give_traveler_bento()
		and int(_inventory["berries"]) == 1,
		"bento given from stock")
	clock.minute_of_day = 540
	panel.check_traveler_events()
	_check(not panel.is_traveler_present()
		and panel.get_traveler_state()["current"].is_empty(),
		"Finn departed at 9:00")
	_check((panel.get_traveler_state()["pending_letters"]
		as Array).size() == 1, "letter pending with Rita")

	# The letter arrives with Rita, gift attached; reply is free.
	_rita_present = true
	clock.total_day_index = 9
	clock.minute_of_day = 540
	panel.check_traveler_events()
	_check(_notice_count(
		"リタがフィンからの手紙を届けてくれた。") == 1,
		"letter delivered by Rita")
	_check(int(_inventory["medicinal_herb"]) == 1,
		"bento gift attached (medicinal herb)")
	_check(panel.reply_pending(), "reply is pending")
	_check(panel.entrust_letter_reply(),
		"reply entrusted for free")
	_check(not panel.reply_pending()
		and _rita_refreshes > 0,
		"reply cleared and Rita's panel refreshed")

	if failures.is_empty():
		print("Traveler panel (large-unit split) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
