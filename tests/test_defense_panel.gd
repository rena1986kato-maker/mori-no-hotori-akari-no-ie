extends SceneTree
## Large-unit controller split (2027-01-02): raids and defence
## (scheduling, the omen, resolution, fence repair, the ON/OFF
## switch and the defence panel) moved as one unit from
## main_controller.gd to scripts/ui/defense_panel.gd. This
## drives the module with a fake host context plus the real
## raid / season logic, and pins the behaviour that must not
## change: nothing scheduled in spring of year 1, the first
## raid in summer at threat 1 with its omen the evening
## before, a skirmish taking food when no fence stands, the
## 6:00 report, automatic fence repair the next morning even
## while raids are OFF, and the panel / toggle wiring.

const DefensePanelScript = preload(
	"res://scripts/ui/defense_panel.gd")
const SeasonSystemScript = preload(
	"res://scripts/simulation/season_system.gd")


class FakeArea:
	extends Node2D
	var objects: Array = []
	var placed: Array = []

	func get_object_snapshot() -> Array:
		return objects.duplicate(true)

	func get_building_snapshot() -> Array:
		return []

	func fence_encloses(_barrier: Dictionary,
			_target: Vector2i) -> bool:
		return false

	func remove_object(object_id: String) -> Dictionary:
		for object_data in objects:
			if str(object_data.get("id", "")) == object_id:
				objects.erase(object_data)
				return object_data
		return {}

	func place_object(recipe: Dictionary,
			anchor: Vector2i) -> bool:
		placed.append([str(recipe.get("id", "")), anchor])
		return true

	func sync_state_from(_other: Node) -> void:
		pass


class FakeSettler:
	extends Node2D
	var bubbles: Array[String] = []

	func show_bubble(text: String) -> void:
		bubbles.append(text)


class FakeClock:
	extends RefCounted
	var total_day_index: int = 20
	var minute_of_day: int = 600


class FakeRita:
	extends RefCounted

	func is_visit_day(_day: int) -> bool:
		return false


class FakeNeeds:
	extends RefCounted
	var energy: float = 80.0


class FakeCrafting:
	extends RefCounted

	func get_recipe(recipe_id: String) -> Dictionary:
		return {"id": recipe_id}


class FakeSaves:
	extends RefCounted
	var settings: Dictionary = {}

	func load_settings() -> Dictionary:
		return settings.duplicate(true)

	func save_settings(next: Dictionary) -> void:
		settings = next.duplicate(true)


var failures: Array[String] = []
var _world_extras: Dictionary = {
	"raids": {}, "reserve_settings": {}}
var _inventory: Dictionary = {"wood": 5, "berries": 8,
	"branch": 10, "rope": 3}
var _traveler_state: Dictionary = {"learned": {}}
var _notifications: Array = []
var _autosaves: Array[String] = []
var _recipes_pressed: Array[String] = []
var _saves := FakeSaves.new()


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var seasons = SeasonSystemScript.new()
	_check(seasons.load_config(), "seasons.json loads")
	var area := FakeArea.new()
	var settler := FakeSettler.new()
	var clock := FakeClock.new()
	var panel = DefensePanelScript.new()
	_check(panel._raids.load_config(), "raids.json loads")
	panel.setup({
		"area_view": area,
		"settler": settler,
		"mini_area": area,
		"clock": clock,
		"seasons": seasons,
		"rita": FakeRita.new(),
		"needs": FakeNeeds.new(),
		"crafting": FakeCrafting.new(),
		"world_extras": func() -> Dictionary:
			return _world_extras,
		"inventory": func() -> Dictionary:
			return _inventory,
		"notify": func(kind: String, text: String,
				actions: Array = []) -> void:
			_notifications.append(
				{"kind": kind, "text": text,
				"actions": actions}),
		"refresh_inventory": func() -> void:
			pass,
		"autosave": func(trigger: String) -> void:
			_autosaves.append(trigger),
		"traveler_state": func() -> Dictionary:
			return _traveler_state,
		"is_unlocked": func(_id: String) -> bool:
			return false,
		"resident_count": func() -> int:
			return 1,
		"accept_immigrants": func() -> bool:
			return true,
		"weather_state": func() -> Dictionary:
			return {"seed": 42},
		"saves": func():
			return _saves,
		"refresh_construction_list": func() -> void:
			pass,
		"on_recipe_pressed": func(recipe_id: String) -> void:
			_recipes_pressed.append(recipe_id),
	})

	# Ward lamp knowledge comes from the travelers' teachings.
	_check(not panel._ward_lamp_known(),
		"ward lamp unknown before any teaching")
	(_traveler_state["learned"] as Dictionary)["ward_lamp"] = true
	_check(panel._ward_lamp_known(),
		"ward lamp known after the teaching")

	# Spring of year 1: nothing is scheduled.
	clock.total_day_index = 20
	clock.minute_of_day = 600
	panel.check_raid_events()
	_check(int(panel.get_raid_state()["next_day"]) == -1,
		"no raid is scheduled in spring of year 1")

	# Summer: the first raid is scheduled, threat fixed at the
	# omen the evening before.
	clock.total_day_index = 30
	panel.check_raid_events()
	var next_day := int(panel.get_raid_state()["next_day"])
	_check(next_day >= 34,
		"first raid lands in summer with preparation days")
	clock.total_day_index = next_day - 1
	clock.minute_of_day = 18 * 60
	var before := _notifications.size()
	panel.check_raid_events()
	_check(_notifications.size() == before + 1,
		"the omen arrives the evening before")
	_check(str(_notifications[-1]["kind"]) == "important",
		"the omen is an important notification")
	_check(int(panel.get_raid_state()["threat"]) == 1,
		"first raid threat is fixed at 1 at the omen")
	_check(not settler.bubbles.is_empty(),
		"the omen shows a bubble")

	# The raid itself: defence 1 (Gard alone) against threat 1
	# is a skirmish, and with no fence it takes food.
	clock.total_day_index = next_day
	clock.minute_of_day = 240
	panel.check_raid_events()
	var state: Dictionary = panel.get_raid_state()
	_check(int(state["raid_count"]) == 1, "the raid resolved")
	_check(str((state["last_result"] as Dictionary)["outcome"])
		== "skirmish", "even defence skirmishes")
	_check(int(_inventory["berries"]) < 8,
		"a skirmish without a fence takes food")
	_check(_autosaves.has("raid_end"),
		"the raid autosaves right after")
	_check(int(state["next_day"]) > next_day,
		"the next raid is scheduled after this one")

	# The morning report at 6:00, once.
	clock.minute_of_day = 360
	before = _notifications.size()
	panel.check_raid_events()
	_check(_notifications.size() == before + 1,
		"the report arrives at 6:00")
	panel.check_raid_events()
	_check(_notifications.size() == before + 1,
		"the report arrives only once")

	# Toggle and panel wiring.
	var stack := VBoxContainer.new()
	root.add_child(stack)
	panel.build_toggle(stack)
	var toggle := stack.get_node_or_null("RaidToggle") as CheckBox
	_check(toggle != null and toggle.button_pressed,
		"the raid toggle starts ON")
	_check(stack.get_node_or_null("DefensePanelButton") != null,
		"the defence panel button stands in the stack")
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	panel._build_defense_panel(canvas)
	panel.open_defense_panel()
	_check(panel.is_defense_panel_visible(),
		"the defence panel opens")
	_check(not panel.defense_panel_text().is_empty(),
		"the defence panel shows its lines")
	var fence_button := canvas.find_child(
		"DefenseMakeFenceButton", true, false) as Button
	_check(fence_button != null,
		"the panel offers making a fence")
	if fence_button != null:
		fence_button.pressed.emit()
	_check(_recipes_pressed == ["fence"],
		"the fence button asks for the fence recipe")
	_check(not panel.is_defense_panel_visible(),
		"the fence button closes the panel")

	# OFF is a global setting; fence repair still runs.
	panel.set_raid_enabled(false)
	_check(not panel.is_raid_enabled(), "raids turn OFF")
	_check(not bool(_saves.settings.get("raid_enabled", true)),
		"the OFF switch is saved as a global setting")
	_check(toggle != null and not toggle.button_pressed,
		"the toggle follows the OFF switch")
	var broken: Array = panel._raid_state()["broken_fences"]
	broken.append({"anchor": [10, 10],
		"broken_day": clock.total_day_index,
		"repair_finish_abs_minute": -1, "repair_paid": false})
	clock.total_day_index += 1
	clock.minute_of_day = 600
	panel.check_raid_events()
	_check(int(_inventory["branch"]) == 6
		and int(_inventory["rope"]) == 2,
		"repair pays branch x4 and rope x1 the next morning")
	clock.total_day_index += 1
	panel.check_raid_events()
	_check(broken.is_empty(), "the broken fence is repaired")
	_check(area.placed.size() == 1
		and str(area.placed[0][0]) == "fence"
		and (area.placed[0][1] as Vector2i) == Vector2i(10, 10),
		"the fence stands again where it broke")

	if failures.is_empty():
		print("test_defense_panel: OK")
		quit(0)
	else:
		for failure in failures:
			push_error("test_defense_panel: " + failure)
		quit(1)
