extends SceneTree
## Large-unit controller split (2027-01-02): the immigrant
## candidate scenario (slots, rumors, stay, migration,
## presence, visit / deliver / help orders) moved as one unit
## from main_controller.gd to scripts/systems/immigrant_flow.gd.
## This drives the module with a fake host context plus the
## real immigrant logic, and pins the behaviour that must not
## change: a ready house gets its rumor the next morning with
## at most two candidates, the visit / deliver / help orders
## walk and complete in order (items consumed only on the
## hand-over), the one-day stay eats together, and the next
## morning's judgement moves the candidate in.

const ImmigrantFlowScript = preload(
	"res://scripts/systems/immigrant_flow.gd")
const ImmigrantSystemScript = preload(
	"res://scripts/simulation/immigrant_system.gd")


class FakeArea:
	extends Node2D
	var objects: Array = [
		{"kind": "vacant_house", "id": "house1",
			"anchor": [20, 20], "footprint": [6, 5]},
		{"kind": "bed", "id": "bed1",
			"anchor": [21, 21], "footprint": [2, 1]},
	]
	var tile_size: int = 32

	func get_object_snapshot() -> Array:
		return objects.duplicate(true)

	func is_tile_walkable(_cell: Vector2i) -> bool:
		return true

	func tile_center(cell: Vector2i) -> Vector2:
		return Vector2(cell) * tile_size

	func find_path(_from: Vector2i,
			_to: Vector2i) -> Array[Vector2i]:
		return []


class FakeFigure:
	extends Node2D
	var present: bool = false
	var bubbles: Array[String] = []

	func set_present(value: bool, _color: Color,
			_label: String) -> void:
		present = value

	func show_bubble(text: String) -> void:
		bubbles.append(text)

	func follow_path(_path: Array, _tile_size: int) -> void:
		pass


class FakeClock:
	extends RefCounted
	var total_day_index: int = 10
	var minute_of_day: int = 360


class FakeNeeds:
	extends RefCounted
	var sleeping: bool = false


class FakeAreas:
	extends RefCounted

	func travel_minutes(distance: int) -> int:
		return 45 * distance

	func return_by_minute() -> int:
		return 1080


var failures: Array[String] = []
var _world_extras: Dictionary = {"immigrants": {}}
var _inventory: Dictionary = {"berries": 20, "rope": 2}
var _notifications: Array = []
var _autosaves: Array[String] = []
var _conversations: Array[String] = []
var _resident_auto_craft: Dictionary = {"gard": true}
var _harvest_orders: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var immigrants = ImmigrantSystemScript.new()
	_check(immigrants.load_config(), "immigrants.json loads")
	var area := FakeArea.new()
	var settler := FakeFigure.new()
	var clock := FakeClock.new()
	var status := Label.new()
	var figure := FakeFigure.new()
	var flow = ImmigrantFlowScript.new()
	flow.setup({
		"immigrants": immigrants,
		"areas": FakeAreas.new(),
		"clock": clock,
		"needs": FakeNeeds.new(),
		"area_view": area,
		"settler": settler,
		"status_label": status,
		"immigrant_nodes": {"toruba": figure},
		"mini_immigrant_nodes": {},
		"resident_auto_craft": _resident_auto_craft,
		"harvest_orders": _harvest_orders,
		"world_extras": func() -> Dictionary:
			return _world_extras,
		"inventory": func() -> Dictionary:
			return _inventory,
		"notify": func(kind: String, text: String,
				actions: Array = []) -> void:
			_notifications.append(
				{"kind": kind, "text": text,
					"actions": actions}),
		"autosave": func(trigger: String) -> void:
			_autosaves.append(trigger),
		"refresh_inventory": func() -> void:
			pass,
		"refresh_panel": func() -> void:
			pass,
		"accept_immigrants": func() -> bool:
			return true,
		"mira_state_id": func() -> String:
			return "not_appeared",
		"mira_state": func() -> Dictionary:
			return {},
		"stove_present": func() -> bool:
			return true,
		"mira_base_cell": func() -> Vector2i:
			return Vector2i(10, 10),
		"mira_walking": func() -> bool:
			return false,
		"present_object_kinds": func() -> Array:
			return ["stove"],
		"area_state": func() -> Dictionary:
			return {"nodes": [
				{"kind": "base", "state": "visited",
					"distance": 0},
				{"kind": "bright_forest", "state": "known",
					"distance": 1},
			]},
		"area_order_active": func() -> bool:
			return false,
		"try_conversation": func(partner_name: String,
				_cell: Vector2i) -> void:
			_conversations.append(partner_name),
		"check_season_events": func() -> void:
			pass,
		"reserve_settings": func() -> Dictionary:
			return {},
		"life_action_empty": func() -> bool:
			return true,
		"has_pending_placement": func() -> bool:
			return false,
		"clear_idle_actions": func() -> void:
			pass,
		"signpost_cell": func() -> Vector2i:
			return Vector2i(10, 10),
		"settler_cell": func() -> Vector2i:
			return Vector2i(10, 10),
		"dispatch_harvest": func() -> void:
			pass,
	})

	# A ready house gets a slot today, its rumor tomorrow at
	# 6:00, with at most two candidates.
	_check(flow.ready_vacant_house_ids() == ["house1"],
		"the house with a bed is move-in ready")
	flow.check_immigrant_events()
	var slots: Array = flow._immigrant_state()["slots"]
	_check(slots.size() == 1
		and str(slots[0].get("state", "")) == "waiting",
		"the ready house gets a waiting slot")
	_check(flow.immigrant_candidate_state("toruba").is_empty(),
		"no rumor on the day the house became ready")
	clock.total_day_index = 11
	flow.check_immigrant_events()
	_check(str(slots[0].get("state", "")) == "rumor"
		and slots[0].get("presented", []).size() == 2,
		"the rumor presents two candidates next morning")
	_check(flow.immigrant_candidate_state("toruba") == "rumor",
		"Toruba is presented")
	_check(_autosaves.has("immigrant_rumor"),
		"the rumor autosaves")

	# Invite Toruba (the panel's half), then the visit order:
	# too late in the evening it defers, in the morning it runs
	# (round trip 90 + meeting 30).
	var entry: Dictionary = flow._immigrant_entry("toruba")
	entry["state"] = "invited"
	entry["house_id"] = "house1"
	slots[0]["state"] = "active"
	slots[0]["candidate_id"] = "toruba"
	slots[0]["presented"] = []
	entry["pending_action"] = "visit"
	entry["pending_phase"] = "waiting"
	clock.minute_of_day = 1000
	_check(not flow._dispatch_immigrant_action(),
		"a visit that cannot return by 18:00 defers")
	clock.minute_of_day = 360
	_check(flow._dispatch_immigrant_action(),
		"the visit starts in the morning")
	_check(str(entry.get("pending_phase", "")) == "working"
		and int(entry.get("remaining", 0)) == 120,
		"the visit timer is the round trip plus the meeting")
	_check(flow.advance_immigrant_orders(120),
		"the visit completes")
	_check(flow.immigrant_candidate_state("toruba") == "request",
		"the meeting turns into the request")
	_check(_autosaves.has("immigrant_meeting"),
		"the meeting autosaves")

	# Deliver consumes the rope only on the hand-over; the
	# field work is still owed, so the request stays open.
	entry["pending_action"] = "deliver"
	entry["pending_phase"] = "waiting"
	_check(flow._dispatch_immigrant_action(),
		"the delivery starts")
	_check(flow.advance_immigrant_orders(120),
		"the delivery completes")
	_check(int(_inventory["rope"]) == 0
		and bool(entry.get("items_done", false)),
		"the rope is handed over")
	_check(flow.immigrant_candidate_state("toruba") == "request",
		"the request stays open until the field work")

	# Help finishes the request; the stay is due tomorrow.
	entry["pending_action"] = "help"
	entry["pending_phase"] = "waiting"
	_check(flow._dispatch_immigrant_action(),
		"the field work starts")
	_check(flow.advance_immigrant_orders(330),
		"the field work completes")
	_check(flow.immigrant_candidate_state("toruba")
			== "stay_wait",
		"the finished request waits for the stay")
	_check(_autosaves.has("immigrant_request_done"),
		"the finished request autosaves")

	# Stay day: arrives at 9:00, eats together at noon.
	clock.total_day_index = 12
	clock.minute_of_day = 540
	flow.check_immigrant_events()
	_check(flow.immigrant_candidate_state("toruba") == "stay",
		"the one-day stay starts at 9:00")
	_check(flow.is_immigrant_present("toruba")
		and figure.present,
		"the staying candidate is drawn in the base view")
	clock.minute_of_day = 720
	flow.check_immigrant_events()
	_check(int(_inventory["berries"]) == 19,
		"the shared meal eats one berries")

	# Next morning's judgement: house ready, no extra
	# facilities for Toruba, so he moves in.
	clock.total_day_index = 13
	clock.minute_of_day = 540
	flow.check_immigrant_events()
	_check(flow.immigrant_candidate_state("toruba")
			== "resident",
		"the judgement moves the candidate in")
	_check(flow.resident_count() == 2,
		"the resident count includes the new resident")
	_check(bool(_resident_auto_craft.get("toruba", false)),
		"the new resident joins auto-craft")
	_check(_autosaves.has("immigrant_resident"),
		"the move-in autosaves")
	_check(flow.ready_vacant_house_ids().is_empty(),
		"the lived-in house is no longer vacant")
	clock.minute_of_day = 600
	flow.check_immigrant_events()
	_check(_conversations.has(
			flow._immigrant_name("toruba")),
		"residents get conversation chances")

	if failures.is_empty():
		print("test_immigrant_flow: OK")
		quit(0)
	else:
		for failure in failures:
			push_error("test_immigrant_flow: " + failure)
		quit(1)
