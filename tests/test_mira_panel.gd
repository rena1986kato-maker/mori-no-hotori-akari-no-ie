extends SceneTree
## Large-unit controller split (2027-01-02): Mira's scenario,
## candidate panel, orders and alone-path switch moved as one
## unit from main_controller.gd to scripts/ui/mira_panel.gd.
## This drives the module with a fake host context plus the real
## mira_system logic, and pins the behaviour that must not
## change: appearance at 9:00 with one notification, the visit
## and delivery orders consuming materials only on arrival, the
## one-day stay sharpening the axe, migration into a ready
## vacant house, and the accept-immigrants switch saving its
## setting.

const MiraPanelScript = preload("res://scripts/ui/mira_panel.gd")
const MiraSystemScript = preload(
	"res://scripts/simulation/mira_system.gd")


class FakeArea:
	extends Node2D
	var tile_size: int = 32
	var objects: Array = []

	func tile_center(cell: Vector2i) -> Vector2:
		return Vector2(cell) * tile_size

	func is_tile_walkable(_cell: Vector2i) -> bool:
		return true

	func find_path(_start: Vector2i,
			_target: Vector2i) -> Array[Vector2i]:
		var path: Array[Vector2i] = [Vector2i(38, 75)]
		return path

	func get_object_snapshot() -> Array:
		return objects.duplicate(true)

	func total_resource_amount(_item_id: String) -> int:
		return 6

	func add_resource_amount(_item_id: String,
			_amount: int) -> int:
		return 0


class FakeSettler:
	extends Node2D
	var bubbles: Array = []

	func follow_path(_path: Array, _tile_size: int) -> void:
		pass

	func stop_moving() -> void:
		pass

	func show_bubble(text: String) -> void:
		bubbles.append(text)


class FakeMiraNode:
	extends Node2D
	var working_bubble: String = ""
	var present: bool = false
	var bubbles: Array = []

	func set_present(is_present: bool, _cart_fixed: bool,
			_marker: bool, _at_trail: bool) -> void:
		present = is_present

	func show_bubble(text: String) -> void:
		bubbles.append(text)


class FakeClock:
	extends RefCounted
	var total_day_index: int = 0
	var minute_of_day: int = 360


class FakeAutonomy:
	extends RefCounted

	func evening_blocks_new_work(_minute: int,
			_urgent: bool = false) -> bool:
		return false


class FakeImmigrants:
	extends RefCounted

	func candidate_ids() -> Array:
		return []


class FakeSaves:
	extends RefCounted
	var settings: Dictionary = {}

	func load_settings() -> Dictionary:
		return settings.duplicate(true)

	func save_settings(new_settings: Dictionary) -> void:
		settings = new_settings.duplicate(true)


var failures: Array[String] = []
var _world_extras: Dictionary = {"immigrants": {}}
var _inventory: Dictionary = {"wood": 0, "old_nail": 0,
	"berries": 10}
var _notifications: Array = []
var _autosaves: Array = []
var _immigrant_checks: int = 0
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


func _empty_dict() -> Dictionary:
	return {}


func _entry(_candidate_id: String) -> Dictionary:
	return {}


func _present_kinds() -> Array:
	return ["stove", "campfire"]


func _settler_cell() -> Vector2i:
	return Vector2i(38, 75)


func _cell_beside(_kinds: Array, _start: Vector2i) -> Vector2i:
	return Vector2i(10, 10)


func _indoor(_start: Vector2i) -> Vector2i:
	return Vector2i(5, 5)


func _false() -> bool:
	return false


func _true() -> bool:
	return true


func _order_shortage(_item_id: String, _deficit: int) -> int:
	return 1


func _autosave(trigger: String) -> bool:
	_autosaves.append(trigger)
	return true


func _immigrant_check() -> void:
	_immigrant_checks += 1


func _conversation(_name: String, _cell: Vector2i) -> bool:
	return false


func _run() -> void:
	var area = FakeArea.new()
	root.add_child(area)
	area.objects = [
		{"id": "house1", "kind": "vacant_house",
			"anchor": [20, 20], "footprint": [6, 5]},
		{"id": "bed1", "kind": "bed",
			"anchor": [21, 21], "footprint": [2, 1]},
	]
	var settler = FakeSettler.new()
	root.add_child(settler)
	var mira_node = FakeMiraNode.new()
	root.add_child(mira_node)
	var mini_node = FakeMiraNode.new()
	root.add_child(mini_node)
	_status_label = Label.new()
	var clock = FakeClock.new()
	var mira = MiraSystemScript.new()
	mira.load_config()
	var panel = MiraPanelScript.new()
	panel.setup({
		"area_view": area,
		"settler": settler,
		"status_label": _status_label,
		"mira": mira,
		"mira_node": mira_node,
		"mini_mira_node": mini_node,
		"clock": clock,
		"autonomy": FakeAutonomy.new(),
		"immigrants": FakeImmigrants.new(),
		"saves": FakeSaves.new(),
		"harvest_orders": [],
		"resident_auto_craft": {"gard": true},
		"messages": {},
		"world_extras": _get_world_extras,
		"inventory": _get_inventory,
		"notify": _notify,
		"refresh_inventory": _no_op,
		"reserve": _empty_dict,
		"order_shortage_material": _order_shortage,
		"autosave": _autosave,
		"check_season_events": _no_op,
		"check_immigrant_events": _immigrant_check,
		"try_conversation": _conversation,
		"present_object_kinds": _present_kinds,
		"immigrant_entry": _entry,
		"cell_beside_kinds": _cell_beside,
		"indoor_cell": _indoor,
		"settler_cell": _settler_cell,
		"sleeping": _false,
		"life_action_empty": _true,
		"has_pending_placement": _false,
		"dispatch_orders": _no_op,
		"clear_leisure_and_auto_craft": _no_op,
	})
	var stack := VBoxContainer.new()
	root.add_child(stack)
	panel.build_toggle(stack)
	_check(stack.find_child("AcceptImmigrantsToggle", true,
		false) is CheckBox, "alone-path toggle is built")
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	panel._build_mira_panel(canvas)
	_check(panel.mira_state_id() == "not_appeared",
		"starts before appearance")
	_check(panel.ready_vacant_house_id() == "house1",
		"vacant house with bed is ready")

	# Appearance on the fallback morning (spring day 5, 9:00).
	clock.total_day_index = 4
	clock.minute_of_day = 540
	panel.check_mira_events()
	_check(panel.mira_state_id() == "awaiting_meeting",
		"appears at the trail: " + panel.mira_state_id())
	_check(panel.is_mira_present() and mira_node.present
		and mini_node.present, "shown in both views")
	_check(panel.mira_cell == Vector2i(39, 75),
		"at the beast-trail entrance")
	_check(_notifications.size() == 1,
		"one appearance notification")

	# Visit order: Gard is already beside her, so it completes.
	_check(panel.order_mira_visit(), "visit order accepted")
	_check(panel.mira_state_id() == "request",
		"meeting opens the request")
	_check(panel.is_mira_panel_visible(),
		"candidate panel opens after the meeting")
	_check(panel.mira_panel_text().contains("ミラ"),
		"panel names Mira: " + panel.mira_panel_text())
	_check(_autosaves.has("mira_meeting"),
		"meeting autosaves")

	# Delivery consumes only on arrival.
	_inventory["wood"] = 3
	_inventory["old_nail"] = 3
	_check(panel.order_mira_delivery(),
		"delivery order accepted")
	_check(panel.mira_state_id() == "awaiting_one_day_stay",
		"delivery completes the request")
	_check(int(_inventory["wood"]) == 0
		and int(_inventory["old_nail"]) == 0,
		"materials consumed on arrival")

	# One-day stay next morning sharpens the axe once.
	clock.total_day_index = 5
	clock.minute_of_day = 540
	panel.check_mira_events()
	_check(panel.mira_state_id() == "one_day_stay",
		"stay starts next morning")
	_check(bool(panel.get_mira_state().get(
		"axe_sharpened", false)), "axe sharpened on the stay")

	# Migration judgement the following morning.
	clock.total_day_index = 6
	clock.minute_of_day = 540
	panel.check_mira_events()
	_check(panel.mira_state_id() == "resident",
		"moves into the ready house: "
		+ panel.mira_state_id())
	_check(str(panel.get_mira_state().get(
		"vacant_house_id", "")) == "house1",
		"house id recorded")
	_check(_autosaves.has("mira_resident"),
		"migration autosaves")

	# Alone-path switch saves its setting and re-checks on.
	panel.set_accept_immigrants(false)
	_check(not panel.accept_immigrants, "switch turns off")
	panel.set_accept_immigrants(true)
	_check(panel.accept_immigrants and _immigrant_checks > 0,
		"switching back on re-checks immigrants")

	if failures.is_empty():
		print("Mira panel (large-unit split) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
