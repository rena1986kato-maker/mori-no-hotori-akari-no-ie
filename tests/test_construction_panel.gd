extends SceneTree
## Large-unit controller split (2027-01-02): the construction
## system moved as one unit from main_controller.gd to
## scripts/ui/construction_panel.gd. This drives the module with
## a fake host context (area view, settler, inventory, status
## label) plus the real construction logic, and pins the
## behaviour that must not change: recipe buttons and the ghost
## list are built, selecting a recipe and clicking places a
## blueprint, carrying and building finish it, "先に作る"
## priority and cancel refunds work, furniture move and the
## two-step demolish work, and the save section round-trips.

const ConstructionPanelScript = preload(
	"res://scripts/ui/construction_panel.gd")
const ConstructionSystemScript = preload(
	"res://scripts/construction/construction_system.gd")


class FakeArea:
	extends Node2D
	var tile_size: int = 32
	var objects: Array = []
	var placed: Array = []
	var moved: Array = []
	var ghosts_seen: int = -1

	func world_to_tile(point: Vector2) -> Vector2i:
		return Vector2i(floori(point.x / tile_size),
			floori(point.y / tile_size))

	func is_tile_walkable(_cell: Vector2i) -> bool:
		return true

	func find_path(_start: Vector2i,
			_target: Vector2i) -> Array[Vector2i]:
		var path: Array[Vector2i] = [Vector2i(1, 1)]
		return path

	func placement_reason(_recipe: Dictionary, _anchor: Vector2i,
			_ignore_id: String = "",
			_move_id: String = "") -> String:
		return ""

	func get_building_at(_point: Vector2) -> Dictionary:
		return {}

	func get_available_resource_ids(_item_id: String) -> Array:
		return []

	func get_object_snapshot() -> Array:
		return objects.duplicate(true)

	func remove_object(object_id: String) -> Dictionary:
		for index in range(objects.size()):
			if str(objects[index].get("id", "")) == object_id:
				var removed: Dictionary = objects[index]
				objects.remove_at(index)
				return removed
		return {}

	func move_object(object_id: String, anchor: Vector2i) -> bool:
		moved.append([object_id, anchor])
		return true

	func place_object(recipe: Dictionary, anchor: Vector2i,
			object_id: String) -> bool:
		placed.append([str(recipe.get("id", "")), anchor,
			object_id])
		objects.append({"id": object_id,
			"kind": str(recipe.get("object_kind", "")),
			"recipe_id": str(recipe.get("id", "")),
			"name": str(recipe.get("name", ""))})
		return true

	func repair_roof(_target_id: String) -> bool:
		return true

	func set_ghosts(ghosts: Array) -> void:
		ghosts_seen = ghosts.size()

	func refresh_ghosts() -> void:
		pass

	func hide_placement_preview() -> void:
		pass

	func show_placement_preview(_anchor: Vector2i,
			_recipe: Dictionary) -> void:
		pass

	func sync_state_from(_other: Node) -> void:
		pass


class FakeSettler:
	extends Node2D
	var is_moving: bool = false
	var follow_count: int = 0
	var bubbles: Array = []

	func follow_path(_path: Array, _tile_size: int) -> void:
		follow_count += 1

	func show_bubble(text: String) -> void:
		bubbles.append(text)


class FakeCrafting:
	extends RefCounted
	var recipes: Dictionary = {
		"grass_bed": {"id": "grass_bed", "name": "草の寝床",
			"kind": "placeable", "object_kind": "grass_bed",
			"footprint": [1, 1], "costs": {"grass": 5}},
		"campfire": {"id": "campfire", "name": "焚き火",
			"kind": "placeable", "object_kind": "campfire",
			"footprint": [1, 1],
			"costs": {"branch": 2, "stone": 1}},
		"plank": {"id": "plank", "name": "板材",
			"kind": "material", "costs": {"wood": 1}},
	}

	func get_recipe(recipe_id: String) -> Dictionary:
		return recipes.get(recipe_id, {})

	func get_all_recipes() -> Array:
		return recipes.values()

	func can_afford(recipe_id: String,
			inventory: Dictionary) -> bool:
		return missing_materials(recipe_id, inventory).is_empty()

	func missing_materials(recipe_id: String,
			inventory: Dictionary) -> Dictionary:
		var missing: Dictionary = {}
		for item_id in get_recipe(recipe_id).get("costs", {}):
			var deficit := int(get_recipe(recipe_id)["costs"][
				item_id]) - int(inventory.get(item_id, 0))
			if deficit > 0:
				missing[item_id] = deficit
		return missing

	func craft_material(recipe_id: String,
			inventory: Dictionary) -> Dictionary:
		if not can_afford(recipe_id, inventory):
			return {}
		for item_id in get_recipe(recipe_id).get("costs", {}):
			inventory[item_id] = int(inventory.get(item_id, 0)) \
				- int(get_recipe(recipe_id)["costs"][item_id])
		inventory[recipe_id] = int(inventory.get(recipe_id, 0)) + 1
		return {"id": recipe_id}


class FakeSystem:
	extends RefCounted

	func message(_key: String, fallback: String) -> String:
		return fallback

	func locked_reason(_unlock_id: String) -> String:
		return "まだ解放されていない"

	func evening_blocks_new_work(_minute: int,
			_urgent: bool = false) -> bool:
		return false


var failures: Array[String] = []
var _inventory: Dictionary = {"grass": 10, "branch": 5,
	"stone": 3, "wood": 2}
var _status_label: Label
var _notifications: Array = []
var _goal_refreshes: int = 0
var _season_checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _get_inventory() -> Dictionary:
	return _inventory


func _notify(kind: String, text: String,
		actions: Array = []) -> void:
	_notifications.append([kind, text, actions])


func _no_refresh() -> void:
	pass


func _yes(_id: String = "") -> bool:
	return true


func _minute() -> int:
	return 600


func _awake() -> bool:
	return false


func _goal_refresh() -> void:
	_goal_refreshes += 1


func _season_check() -> void:
	_season_checks += 1


func _run() -> void:
	var area = FakeArea.new()
	root.add_child(area)
	var settler = FakeSettler.new()
	root.add_child(settler)
	_status_label = Label.new()
	var construction = ConstructionSystemScript.new()
	construction.load_config()
	var panel = ConstructionPanelScript.new()
	panel.setup({
		"area_view": area,
		"settler": settler,
		"status_label": _status_label,
		"mini_area": area,
		"crafting": FakeCrafting.new(),
		"construction": construction,
		"seasons": FakeSystem.new(),
		"raids": FakeSystem.new(),
		"autonomy": FakeSystem.new(),
		"inventory": _get_inventory,
		"notify": _notify,
		"refresh_inventory": _no_refresh,
		"is_unlocked": _yes,
		"facility_present": _yes,
		"ward_lamp_known": _yes,
		"minute_of_day": _minute,
		"sleeping": _awake,
		"refresh_goal_card": _goal_refresh,
		"check_season_events": _season_check,
		"note_stove_completed": _no_refresh,
	})
	var stack := VBoxContainer.new()
	root.add_child(stack)
	panel.build_into(stack)
	_check(stack.find_child("GhostList", true, false)
		is VBoxContainer, "ghost list is built")
	_check(panel.recipe_button_text("grass_bed").contains("草の寝床"),
		"recipe button carries the recipe name")

	# Material recipes craft at once; placeable ones select.
	panel.on_recipe_pressed("plank")
	_check(int(_inventory.get("plank", 0)) == 1
		and int(_inventory.get("wood", 0)) == 1,
		"material recipe crafts immediately")
	panel.on_recipe_pressed("grass_bed")
	_check(panel.selected_recipe_id() == "grass_bed",
		"placeable recipe is selected")
	panel.handle_recipe_click(Vector2(44 * 32, 44 * 32))
	_check(panel.snapshots().size() == 1 and panel.has_ghosts(),
		"click places one blueprint")
	_check(panel.selected_recipe_id().is_empty(),
		"selection clears after placing")
	_check(panel.list_rows().size() == 1
		and panel.list_rows()[0].contains("草の寝床"),
		"ghost list shows the blueprint: %s"
		% str(panel.list_rows()))
	_check(panel.construction_claims_resident(),
		"carryable construction claims the resident")
	_check(panel.ghost_remaining_materials_list().size() == 1,
		"remaining materials are listed for auto-craft")

	# A second blueprint, marked "先に作る", leads the list.
	panel.on_recipe_pressed("campfire")
	panel.handle_recipe_click(Vector2(47 * 32, 48 * 32))
	_check(panel.snapshots().size() == 2, "second blueprint placed")
	var campfire_id := ""
	for ghost in panel.snapshots():
		if str(ghost.get("recipe_id", "")) == "campfire":
			campfire_id = str(ghost.get("id", ""))
	_check(panel.prioritize_ghost(campfire_id),
		"priority mark applies")
	_check(panel.list_rows()[0].contains("★"),
		"priority ghost leads the list")

	# Save section round-trips through snapshot / restore.
	var saved: Dictionary = panel.snapshot()
	panel.restore(saved)
	_check(panel.snapshots().size() == 2
		and panel.list_rows()[0].contains("★"),
		"priority survives save/restore")

	# Cancelling refunds carried materials in full.
	panel.advance(5)
	var branch_after_carry := int(_inventory.get("branch", 0))
	_check(panel.cancel_ghost(campfire_id), "cancel succeeds")
	_check(int(_inventory.get("branch", 0)) > branch_after_carry,
		"carried materials return on cancel")
	_check(panel.snapshots().size() == 1, "one blueprint remains")

	# Carrying then building finishes the grass bed.
	panel.advance(5)
	panel.advance(60)
	_check(panel.snapshots().is_empty(), "ghost finishes")
	_check(area.placed.size() == 1
		and str(area.placed[0][0]) == "grass_bed",
		"finished object is placed")
	_check(_goal_refreshes > 0 and _season_checks > 0,
		"completion re-judges goals and unlocks")

	# Furniture move: select, pick a destination, carry minutes.
	var bed_id := str(area.objects[0].get("id", ""))
	panel.select_object(area.objects[0], true)
	_check(panel.selected_object_id() == bed_id,
		"object selection is kept")
	_check(panel.begin_move_object(bed_id), "grass bed is movable")
	_check(panel.is_moving_object(), "move mode is on")
	panel.handle_move_click(Vector2(50 * 32, 50 * 32))
	_check(not panel.is_moving_object(), "move mode ends")
	panel.advance(5)
	_check(area.moved.size() == 1
		and area.moved[0][1] == Vector2i(50, 50),
		"furniture arrives after the carry minutes")

	# Two-step demolish refunds half, rounded up.
	var grass_before := int(_inventory.get("grass", 0))
	_check(not panel.request_demolish_object(bed_id),
		"first demolish press only confirms")
	_check(panel.request_demolish_object(bed_id),
		"second demolish press executes")
	_check(int(_inventory.get("grass", 0)) == grass_before + 3,
		"half of 5 grass, rounded up, returns")
	_check(area.objects.is_empty(), "object is removed")

	if failures.is_empty():
		print("Construction panel (large-unit split) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
