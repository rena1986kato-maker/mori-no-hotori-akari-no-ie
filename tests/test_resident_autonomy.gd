extends SceneTree
## Large-unit controller split (2027-01-02): resident autonomy
## (life actions, auto-craft and its switches, the reserve
## controls, leisure, conversation, save / load of the current
## action) moved as one unit from main_controller.gd to
## scripts/systems/resident_autonomy.gd. This drives the module
## with a fake host context plus the real autonomy logic, and
## pins the behaviour that must not change: eating walks to
## the food place first and consumes one berries on arrival,
## auto-craft makes torches up to the stock target but never
## touches reserved materials, leisure fills truly free hands,
## conversation respects its cooldown, and the current action
## round-trips through the resident's save entry.

const ResidentAutonomyScript = preload(
	"res://scripts/systems/resident_autonomy.gd")
const AutonomySystemScript = preload(
	"res://scripts/simulation/autonomy_system.gd")


class FakeArea:
	extends Node2D
	var objects: Array = [
		{"kind": "storage_box", "id": "box1",
			"anchor": [12, 10], "footprint": [1, 1]},
		{"kind": "campfire", "id": "fire1",
			"anchor": [14, 10], "footprint": [1, 1]},
		{"kind": "grass_bed", "id": "bed1",
			"anchor": [10, 13], "footprint": [2, 1]},
	]
	var tile_size: int = 32

	func get_object_snapshot() -> Array:
		return objects.duplicate(true)

	func get_building_snapshot() -> Array:
		return []

	func is_tile_walkable(_cell: Vector2i) -> bool:
		return true

	func is_sheltered(_cell: Vector2i) -> bool:
		return false

	func is_indoor(_cell: Vector2i) -> bool:
		return false

	func is_near_fire(_cell: Vector2i, _radius: int) -> bool:
		return false

	func world_to_tile(pos: Vector2) -> Vector2i:
		return Vector2i(int(pos.x) / tile_size,
			int(pos.y) / tile_size)

	func find_path(_from: Vector2i,
			to: Vector2i) -> Array[Vector2i]:
		return [to]


class FakeSettler:
	extends Node2D
	var is_moving: bool = false
	var sleeping: bool = false
	var bubbles: Array[String] = []
	var paths: Array = []

	func stop_moving() -> void:
		is_moving = false

	func follow_path(path: Array, _tile_size: int) -> void:
		paths.append(path)
		is_moving = true

	func set_sleeping(value: bool) -> void:
		sleeping = value

	func show_bubble(text: String) -> void:
		bubbles.append(text)


class FakeClock:
	extends RefCounted
	var total_day_index: int = 5
	var minute_of_day: int = 720


class FakeNeeds:
	extends RefCounted
	var energy: float = 50.0
	var body_temperature: float = 80.0
	var sleeping: bool = false
	var sleep_quality: float = 1.0
	var warm_fallback: bool = false
	var next_action: String = ""
	var eat_count: int = 0

	func choose_action(_day: int, _minute: int, _food: int,
			_indoors: bool, _near_fire: bool) -> String:
		return next_action

	func eat(_day: int, _minute: int) -> void:
		eat_count += 1

	func begin_sleep(_daytime: bool = false) -> void:
		sleeping = true

	func wake_up() -> void:
		sleeping = false


class FakeSaves:
	extends RefCounted
	var settings: Dictionary = {}

	func load_settings() -> Dictionary:
		return settings.duplicate(true)

	func save_settings(value: Dictionary) -> void:
		settings = value.duplicate(true)


var failures: Array[String] = []
var _world_extras: Dictionary = {"reserve_settings": {}}
var _inventory: Dictionary = {
	"berries": 3, "branch": 10, "grass": 10, "torch": 0,
	"wood": 5, "plank": 0,
}
var _resumes: int = 0
var _sleep_skip_visible: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var autonomy = AutonomySystemScript.new()
	_check(autonomy.load_config(), "autonomy.json loads")
	var area := FakeArea.new()
	var settler := FakeSettler.new()
	settler.global_position = Vector2(10 * 32, 10 * 32)
	var clock := FakeClock.new()
	var needs := FakeNeeds.new()
	var saves := FakeSaves.new()
	var flow = ResidentAutonomyScript.new()
	flow.setup({
		"autonomy": autonomy,
		"clock": clock,
		"needs": needs,
		"saves": saves,
		"area_view": area,
		"settler": settler,
		"inventory": _inventory,
		"harvest_orders": [],
		"world_extras": func() -> Dictionary:
			return _world_extras,
		"refresh_inventory": func() -> void:
			pass,
		"refresh_mira_panel": func() -> void:
			pass,
		"resume_pending_instruction": func() -> void:
			_resumes += 1,
		"mira_walking": func() -> bool:
			return false,
		"mira_state": func() -> Dictionary:
			return {},
		"construction_claims_resident": func() -> bool:
			return false,
		"ghost_remaining_materials_list": func() -> Array:
			return [],
		"has_pending_placement": func() -> bool:
			return false,
		"pending_resource_empty": func() -> bool:
			return true,
		"set_sleep_skip_visible": func(value: bool) -> void:
			_sleep_skip_visible = value,
		"style_label": func(_label: Label, _size: int,
				_color: Color) -> void:
			pass,
	})
	_check(flow.settler_cell() == Vector2i(10, 10),
		"the settler cell reads from the view")
	_check(flow.present_object_kinds().has("campfire"),
		"present kinds list the campfire")

	# Eating walks beside the storage box first; the berries
	# is consumed only on arrival, then work resumes.
	needs.next_action = "eat"
	flow.handle_autonomous_action()
	_check(str(flow.get_life_action_snapshot().get("kind", ""))
			== "eat"
		and str(flow.get_life_action_snapshot().get("phase", ""))
			== "moving",
		"the eat action starts by walking")
	_check(int(_inventory["berries"]) == 3,
		"nothing is eaten while walking")
	settler.is_moving = false
	needs.next_action = ""
	flow.handle_autonomous_action()
	_check(int(_inventory["berries"]) == 2
		and needs.eat_count == 1,
		"one berries is eaten on arrival")
	_check(flow.life_action_empty() and _resumes == 1,
		"the finished meal resumes pending work")

	# Auto-craft: 30 minutes makes one torch from branch and
	# grass; reserving every branch stops the next one.
	flow.advance_auto_craft(30)
	_check(int(_inventory["torch"]) == 1
		and int(_inventory["branch"]) == 9
		and int(_inventory["grass"]) == 8,
		"auto-craft makes a torch")
	flow.set_reserve("branch", 9)
	_check(int(flow.get_reserve_settings().get("branch", 0)) == 9,
		"the reserve is stored in the world state")
	flow.advance_auto_craft(30)
	_check(int(_inventory["torch"]) == 1,
		"reserved materials are never used")
	flow.set_reserve("branch", 0)
	_check(flow.get_reserve_settings().is_empty(),
		"a zero reserve clears the entry")

	# The switches persist through the settings store.
	flow.set_auto_craft_enabled(false)
	_check(not bool(saves.settings.get("auto_craft_enabled", true)),
		"the global switch is saved")
	flow.set_auto_craft_enabled(true)
	flow.set_resident_auto_craft_enabled("gard", false)
	flow.advance_auto_craft(30)
	_check(int(_inventory["torch"]) == 1,
		"the per-resident switch stops auto-craft")
	flow.set_resident_auto_craft_enabled("gard", true)

	# Leisure fills free hands (auto-craft has no plan while
	# the torch stock is full, so reserve the branch again to
	# keep it that way), walks to the fire and ends on time.
	flow.set_reserve("branch", 9)
	flow.advance_or_start_leisure(1)
	var leisure: Dictionary = flow.get_leisure_snapshot()
	_check(str(leisure.get("id", "")) == "gather_fire",
		"leisure starts at the campfire")
	settler.is_moving = false
	flow.advance_or_start_leisure(1)
	_check(str(flow.get_leisure_snapshot().get("phase", ""))
			== "doing",
		"leisure begins on arrival")
	flow.advance_or_start_leisure(60)
	_check(flow.get_leisure_snapshot().is_empty(),
		"leisure ends after its minutes")
	flow.set_reserve("branch", 0)

	# Conversation: near enough once, then the cooldown holds.
	_check(flow.try_conversation("ミラ", Vector2i(12, 10)),
		"a near resident gets a conversation bubble")
	_check(not flow.try_conversation("ミラ", Vector2i(12, 10)),
		"the cooldown blocks an immediate repeat")
	_check(not flow.try_conversation("ミラ", Vector2i(30, 10)),
		"a far resident gets no bubble")

	# Sleep walks to the grass bed, recovers there, and wakes.
	needs.next_action = "sleep"
	flow.handle_autonomous_action()
	_check(str(flow.get_life_action_snapshot().get(
			"place_kind", "")) == "grass_bed",
		"sleep heads for the grass bed")
	settler.is_moving = false
	flow.handle_autonomous_action()
	_check(needs.sleeping and settler.sleeping,
		"sleep starts on arrival")
	_check(not _sleep_skip_visible,
		"a daytime nap shows no sleep-skip button")
	needs.next_action = "wake"
	flow.handle_autonomous_action()
	_check(not needs.sleeping and flow.life_action_empty(),
		"waking clears the life action")

	# Save / load: the current action and counters round-trip,
	# and a moving action resumes (here, arrives) on load.
	var gard: Dictionary = {"id": "gard"}
	flow.snapshot_into(gard)
	_check(gard.has("life_action") and gard.has("leisure_action")
		and int(gard.get("conversation_last_minute", -1)) >= 0,
		"the save entry carries the autonomy state")
	flow.restore_from([{
		"life_action": {"kind": "warm", "phase": "moving",
			"target": [10, 10], "place_kind": "warm",
			"fallback": false},
		"auto_craft_job": {},
		"leisure_action": {"id": "walk"},
		"leisure_rotation": 3,
		"conversation_last_minute": 123,
	}])
	_check(str(flow.get_life_action_snapshot().get("phase", ""))
			== "doing",
		"a loaded moving action arrives at its target")
	_check(flow.get_leisure_snapshot().is_empty(),
		"leisure does not resume over a life action")

	# The left-panel controls build with their names, and the
	# reserve spinboxes follow set_reserve.
	var stack := VBoxContainer.new()
	flow.build_toggles(stack)
	flow.build_reserve_controls(stack)
	var names: Array[String] = []
	for child in stack.get_children():
		names.append(str(child.name))
	_check(names.has("AutoCraftToggle"),
		"the global toggle is built")
	flow.set_reserve("wood", 4)
	_check(int(flow._reserve_spinboxes["wood"].value) == 4,
		"the reserve spinbox follows the setting")

	if failures.is_empty():
		print("test_resident_autonomy: OK")
		quit(0)
	else:
		for failure in failures:
			push_error("test_resident_autonomy: " + failure)
		quit(1)
