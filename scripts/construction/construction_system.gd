extends RefCounted
## Construction logic (spec appendix Q): blueprint ghosts, reserved
## tiles, material carrying and build progress. Pure logic over plain
## dictionaries so it can be tested headless; the HUD and area view
## only render the ghosts. Numbers and wording live in
## data/construction.json; material costs stay in the recipe master
## table (data/recipes.json) and are copied into each ghost so a save
## keeps the terms it was placed under.

const CONFIG_PATH := "res://data/construction.json"

var carry_capacity: int = 5
var carry_trip_minutes: int = 5
var build_minutes: Dictionary = {}
var category_by_recipe: Dictionary = {}
var work_tile_kinds: Array = []
var messages: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("工事データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("工事データの形式が正しくない")
		return false
	carry_capacity = int(data.get("carry_capacity", carry_capacity))
	carry_trip_minutes = int(data.get("carry_trip_minutes", carry_trip_minutes))
	build_minutes = data.get("build_minutes", {})
	category_by_recipe = data.get("category_by_recipe", {})
	work_tile_kinds = data.get("work_tile_kinds", [])
	messages = data.get("messages", {})
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


## Build minutes for a recipe from its category (Q.3). Unknown recipes
## fall back to the furniture time so nothing builds instantly.
func build_minutes_for(recipe_id: String) -> int:
	var category := str(category_by_recipe.get(recipe_id, "furniture"))
	return int(build_minutes.get(category, 30))


## A new blueprint ghost. `anchor`/`footprint` are tiles; repair ghosts
## carry the target building's footprint but reserve nothing (Q.3).
func make_ghost(recipe: Dictionary, anchor: Vector2i, footprint: Vector2i, sequence: int) -> Dictionary:
	var recipe_id := str(recipe.get("id", ""))
	var kind := str(recipe.get("kind", "placeable"))
	var object_kind := str(recipe.get("object_kind", ""))
	var work_tile: Array = []
	if kind == "placeable" and object_kind in work_tile_kinds:
		# South-centre tile where the builder stands (Q.1).
		work_tile = [anchor.x + floori(float(footprint.x) / 2.0), anchor.y + footprint.y]
	var costs: Dictionary = {}
	for item_id in recipe.get("costs", {}):
		costs[str(item_id)] = int(recipe["costs"][item_id])
	return {
		"id": "ghost_%d" % sequence,
		"sequence": sequence,
		"recipe_id": recipe_id,
		"kind": kind,
		"object_kind": object_kind,
		"target_id": str(recipe.get("target_id", "")),
		"name": str(recipe.get("name", "建物")),
		"anchor": [anchor.x, anchor.y],
		"footprint": [footprint.x, footprint.y],
		"work_tile": work_tile,
		"costs": costs,
		"delivered": {},
		"progress_minutes": 0,
		"build_minutes": build_minutes_for(recipe_id),
		"carry_wait_minutes": 0,
	}


static func footprint_cells(ghost: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var anchor: Array = ghost.get("anchor", [0, 0])
	var size: Array = ghost.get("footprint", [0, 0])
	if anchor.size() != 2 or size.size() != 2:
		return cells
	for y in range(int(anchor[1]), int(anchor[1]) + int(size[1])):
		for x in range(int(anchor[0]), int(anchor[0]) + int(size[0])):
			cells.append(Vector2i(x, y))
	return cells


## Tiles other blueprints may not overlap: footprint plus the work
## tile (Q.1). Repair ghosts reserve nothing.
static func reserved_cells(ghost: Dictionary) -> Array[Vector2i]:
	if str(ghost.get("kind", "")) == "repair":
		return []
	var cells := footprint_cells(ghost)
	var work_tile: Array = ghost.get("work_tile", [])
	if work_tile.size() == 2:
		cells.append(Vector2i(int(work_tile[0]), int(work_tile[1])))
	return cells


## Materials still to carry in, per item (cost minus delivered).
static func remaining_materials(ghost: Dictionary) -> Dictionary:
	var remaining: Dictionary = {}
	var delivered: Dictionary = ghost.get("delivered", {})
	for item_id in ghost.get("costs", {}):
		var left := int(ghost["costs"][item_id]) - int(delivered.get(item_id, 0))
		if left > 0:
			remaining[str(item_id)] = left
	return remaining


static func is_fully_delivered(ghost: Dictionary) -> bool:
	return remaining_materials(ghost).is_empty()


## One carrying trip (Q.2): move up to carry_capacity items from the
## inventory into the ghost's delivered pile. Returns what moved.
## Delivered materials are out of the inventory, so they cannot be
## spent twice.
func carry_once(ghost: Dictionary, inventory: Dictionary) -> Dictionary:
	var moved: Dictionary = {}
	var space := carry_capacity
	var delivered: Dictionary = ghost.get("delivered", {})
	for item_id in remaining_materials(ghost):
		if space <= 0:
			break
		var take := mini(space, mini(int(remaining_materials(ghost)[item_id]),
			int(inventory.get(item_id, 0))))
		if take <= 0:
			continue
		inventory[item_id] = int(inventory.get(item_id, 0)) - take
		delivered[item_id] = int(delivered.get(item_id, 0)) + take
		moved[item_id] = take
		space -= take
	ghost["delivered"] = delivered
	return moved


## Advance one ghost by game minutes. Carrying takes one trip per
## carry_trip_minutes while the inventory holds something needed;
## with nothing to carry the ghost simply waits (Q.1/Q.2) and the
## caller may work on the next ghost. Once fully delivered, minutes
## go into build progress (Q.3). Returns "waiting_materials",
## "carrying", "building" or "complete".
func advance(ghost: Dictionary, minutes: int, inventory: Dictionary) -> String:
	var left := maxi(minutes, 0)
	while left > 0:
		if is_fully_delivered(ghost):
			ghost["progress_minutes"] = int(ghost.get("progress_minutes", 0)) + left
			left = 0
			break
		var remaining := remaining_materials(ghost)
		var can_carry := false
		for item_id in remaining:
			if int(inventory.get(item_id, 0)) > 0:
				can_carry = true
				break
		if not can_carry:
			return "waiting_materials"
		var wait := int(ghost.get("carry_wait_minutes", 0)) + left
		if wait < carry_trip_minutes:
			ghost["carry_wait_minutes"] = wait
			return "carrying"
		left = wait - carry_trip_minutes
		ghost["carry_wait_minutes"] = 0
		carry_once(ghost, inventory)
	if is_fully_delivered(ghost) \
			and int(ghost.get("progress_minutes", 0)) >= int(ghost.get("build_minutes", 30)):
		return "complete"
	return "building" if is_fully_delivered(ghost) else "carrying"


## Cancelling refunds everything already carried, in full (Q.4).
func cancel_refund(ghost: Dictionary, inventory: Dictionary) -> Dictionary:
	var refunded: Dictionary = {}
	for item_id in ghost.get("delivered", {}):
		var amount := int(ghost["delivered"][item_id])
		if amount <= 0:
			continue
		inventory[item_id] = int(inventory.get(item_id, 0)) + amount
		refunded[str(item_id)] = amount
	ghost["delivered"] = {}
	return refunded


## Save form (Q.5): plain JSON-safe values, placed order kept.
static func serialize_ghosts(ghosts: Array) -> Array:
	var result: Array = []
	for ghost in ghosts:
		result.append(ghost.duplicate(true))
	return result


## Restore ghosts from a save; older saves without the key read as
## none (Q.5). JSON numbers come back as floats, so tile pairs and
## counts are normalised back to ints.
static func deserialize_ghosts(entries: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not entries is Array:
		return result
	for entry in entries:
		if not entry is Dictionary:
			continue
		var ghost: Dictionary = entry.duplicate(true)
		for key in ["anchor", "footprint", "work_tile"]:
			var pair: Array = ghost.get(key, [])
			ghost[key] = [int(pair[0]), int(pair[1])] if pair.size() == 2 else []
		for key in ["costs", "delivered"]:
			var amounts: Dictionary = {}
			for item_id in ghost.get(key, {}):
				amounts[str(item_id)] = int(ghost[key][item_id])
			ghost[key] = amounts
		for key in ["sequence", "progress_minutes", "build_minutes", "carry_wait_minutes"]:
			ghost[key] = int(ghost.get(key, 0))
		result.append(ghost)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("sequence", 0)) < int(b.get("sequence", 0)))
	return result
