extends SceneTree
## Large-unit controller split (2027-01-02): area orders (the
## graph state, queued signpost orders, exploration state and
## preparation, far-gather planning, dispatch with its storm /
## omen / evening deferrals, the working timer and completion)
## moved as one unit from main_controller.gd to
## scripts/systems/area_orders.gd. This drives the module with
## a fake host context plus the real area / exploration /
## season logic, and pins the behaviour that must not change:
## a visit marks the area visited and selects it, a survey
## makes the neighbour known, a late order is deferred with
## the reason shown, far gathering brings the planned amount
## home and drains the spot, exploration consumes the meal and
## torch at departure and logs the trip, and a storm defers
## exploration to tomorrow.

const AreaOrdersScript = preload(
	"res://scripts/systems/area_orders.gd")
const AreaSystemScript = preload(
	"res://scripts/simulation/area_system.gd")
const ExplorationSystemScript = preload(
	"res://scripts/simulation/exploration_system.gd")
const SeasonSystemScript = preload(
	"res://scripts/simulation/season_system.gd")


class FakeAreaView:
	extends Node2D
	var tile_size: int = 32

	func is_tile_walkable(_cell: Vector2i) -> bool:
		return true

	func find_path(_from: Vector2i,
			to: Vector2i) -> Array[Vector2i]:
		return [to]


class FakeSettler:
	extends Node2D
	var bubbles: Array[String] = []
	var paths: Array = []

	func follow_path(path: Array, _tile_size: int) -> void:
		paths.append(path)

	func show_bubble(text: String) -> void:
		bubbles.append(text)


class FakeClock:
	extends RefCounted
	var total_day_index: int = 5
	var minute_of_day: int = 540
	var season_index: int = 0


class FakeNeeds:
	extends RefCounted
	var sleeping: bool = false


var failures: Array[String] = []
var _world_extras: Dictionary = {
	"exploration": {},
	"weather": {"seed": 123, "type": "clear"},
}
var _inventory: Dictionary = {
	"berries": 2, "torch": 2, "wood": 0,
}
var _weather: String = "clear"
var _reserve: Dictionary = {}
var _notifications: Array = []
var _autosaves: Array = []
var _records: Array = []
var _signpost: Vector2i = Vector2i(39, 75)


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var areas = AreaSystemScript.new()
	_check(areas.load_config(), "areas.json loads")
	var exploration = ExplorationSystemScript.new()
	_check(exploration.load_config(), "exploration.json loads")
	var seasons = SeasonSystemScript.new()
	_check(seasons.load_config(), "seasons.json loads")
	_signpost = areas.signpost_tile()
	var clock := FakeClock.new()
	var status := Label.new()
	var flow = AreaOrdersScript.new()
	flow.setup({
		"areas": areas,
		"exploration": exploration,
		"seasons": seasons,
		"clock": clock,
		"needs": FakeNeeds.new(),
		"area_view": FakeAreaView.new(),
		"settler": FakeSettler.new(),
		"status_label": status,
		"inventory": _inventory,
		"harvest_orders": [],
		"world_extras": func() -> Dictionary:
			return _world_extras,
		"today_weather": func() -> String:
			return _weather,
		"is_unlocked": func(_id: String) -> bool:
			return false,
		"raid_enabled": func() -> bool:
			return true,
		"raid_state": func() -> Dictionary:
			return {"next_day": -1},
		"mira_walking": func() -> bool:
			return false,
		"has_pending_placement": func() -> bool:
			return false,
		"life_action_empty": func() -> bool:
			return true,
		"clear_idle_actions": func() -> void:
			pass,
		"settler_cell": func() -> Vector2i:
			return _signpost,
		"reserve_settings": func() -> Dictionary:
			return _reserve,
		"object_kind_count": func(_kind: String) -> int:
			return 0,
		"resident_count": func() -> int:
			return 1,
		"weather_state": func() -> Dictionary:
			return _world_extras["weather"],
		"add_record": func(record_id: String, title: String,
				text: String) -> void:
			_records.append([record_id, title, text]),
		"notify": func(kind: String, text: String,
				_actions: Array) -> int:
			_notifications.append([kind, text])
			return _notifications.size(),
		"autosave": func(trigger: String) -> bool:
			_autosaves.append(trigger)
			return true,
		"refresh_inventory": func() -> void:
			pass,
		"refresh_map_panel": func() -> void:
			pass,
		"refresh_order_list": func() -> void:
			pass,
		"dispatch_harvest": func() -> void:
			pass,
		"update_mini_title": func() -> void:
			pass,
		"update_clock": func() -> void:
			pass,
	})
	flow._graph = areas.generate(12345)
	var selected: String = flow.selected_field()
	_check(not selected.is_empty()
			and flow.field_display_name().contains("明るい林"),
		"the bright forest starts selected")
	_check(flow.orders().is_empty() and not flow.order_active(),
		"no orders at first")
	_check(flow.signpost_cell() == _signpost,
		"standing at the signpost is the signpost cell")

	# Visit: dispatch at the signpost starts work at once, the
	# one-way timer runs, arrival marks visited and selects it.
	flow.orders().append({"kind": "visit", "from": "base",
		"to": selected, "phase": "waiting"})
	_check(flow.dispatch(), "visit dispatch starts")
	_check(flow.order_active() and not flow.order_walking(),
		"the visit is working, not walking")
	_check(not flow.advance(44), "still travelling at 44 minutes")
	_check(flow.advance(1), "arrives at 45 minutes")
	_check(str(flow.node(selected).get("state", "")) == "visited"
			and flow.selected_field() == selected,
		"visit marks visited and selects the field")
	_check(_autosaves.has("area_visited")
			and not _notifications.is_empty(),
		"arrival autosaves and notifies")

	# Survey an undiscovered neighbour: 30 minutes, then known.
	var survey_to := ""
	for action in areas.frontier_actions(flow.state()):
		if str(action.get("kind", "")) == "survey":
			survey_to = str(action.get("to", ""))
			break
	_check(not survey_to.is_empty(),
		"an undiscovered neighbour exists")
	flow.orders().append({"kind": "survey", "from": selected,
		"to": survey_to, "phase": "waiting"})
	_check(flow.dispatch() and flow.advance(30),
		"survey finishes in 30")
	_check(str(flow.node(survey_to).get("state", "")) == "known",
		"survey makes the neighbour known")
	_check(_autosaves.has("area_known"), "survey autosaves")

	# Evening deferral: a late visit stays queued with the
	# reason shown instead of starting.
	clock.minute_of_day = 17 * 60 + 30
	flow.orders().append({"kind": "visit", "from": selected,
		"to": survey_to, "phase": "waiting"})
	_check(not flow.dispatch(), "evening visit does not start")
	_check(bool(flow.orders()[0].get("deferred", false))
			and status.text.contains("明日に持ち越す"),
		"the deferral reason is shown")
	flow.orders().clear()
	clock.minute_of_day = 540

	# Far gather from the visited bright forest: the planned
	# amount comes home and the spot drains by the same count.
	var node: Dictionary = areas.node_by_id(flow.state(), selected)
	var spot_item := ""
	var spot_before := 0
	for spot in node.get("spots", []):
		if int(spot.get("remaining", 0)) > 0:
			spot_item = str(spot.get("item", ""))
			spot_before = int(spot.get("remaining", 0))
			break
	_check(not spot_item.is_empty(), "the bright forest has a spot")
	var held_before := int(_inventory.get(spot_item, 0))
	flow.orders().append({"kind": "gather", "to": selected,
		"item_id": spot_item, "quantity": 3, "phase": "waiting"})
	var planned: int = flow.far_gather_planned(flow.orders()[0])
	_check(planned > 0 and planned <= 3,
		"the planned haul is capped by the order")
	_check(flow.dispatch(), "far gather dispatch starts")
	_check(flow.advance(1000), "far gather returns")
	_check(int(_inventory.get(spot_item, 0))
			== held_before + planned,
		"the planned amount comes home")
	var spot_after: Dictionary = areas.spot_for(
		areas.node_by_id(flow.state(), selected), spot_item)
	_check(int(spot_after.get("remaining", -1))
			== spot_before - planned,
		"the spot drains by the haul")

	# Exploration of a danger area: meal and torch are consumed
	# at departure, the trip is logged on return.
	var danger_id := ""
	for entry in flow.state().get("nodes", []):
		if areas.is_danger_kind(str(entry.get("kind", ""))):
			entry["state"] = "visited"
			danger_id = str(entry.get("id", ""))
			break
	_check(not danger_id.is_empty(), "a danger area exists")
	var prep: Dictionary = flow.exploration_preparation(
		str(flow.node(danger_id).get("kind", "")))
	_check(bool(prep.get("has_food", false))
			and bool(prep.get("has_light", false)),
		"preparation sees the meal and the torch")
	_reserve = {"berries": 2}
	var reserved_prep: Dictionary = flow.exploration_preparation(
		str(flow.node(danger_id).get("kind", "")))
	_check(not bool(reserved_prep.get("has_food", true)),
		"reserved food is not preparation")
	_reserve = {}
	flow.orders().append({"kind": "explore", "to": danger_id,
		"phase": "waiting"})
	_check(flow.dispatch(), "exploration dispatch starts")
	_check(int(_inventory["berries"]) == 1
			and int(_inventory["torch"]) == 1,
		"meal and torch are consumed at departure")
	_check(flow.advance(1000), "exploration returns")
	_check(int(flow.get_exploration_state().get("count", 0)) == 1
			and flow.get_exploration_state().get("log", []).size()
				== 1,
		"the trip is counted and logged")
	_check(_autosaves.has("exploration_return")
			and status.text.contains("探索"),
		"return autosaves and reports")

	# A storm defers exploration to tomorrow with the reason.
	_weather = "storm"
	flow.orders().append({"kind": "explore", "to": danger_id,
		"phase": "waiting"})
	_check(not flow.dispatch(), "storm exploration does not start")
	_check(str(flow.orders()[0].get("deferred_reason", ""))
			== "storm",
		"the storm deferral is recorded")

	if failures.is_empty():
		print("test_area_orders: OK")
		quit(0)
	else:
		for failure in failures:
			push_error("test_area_orders: " + failure)
		quit(1)
