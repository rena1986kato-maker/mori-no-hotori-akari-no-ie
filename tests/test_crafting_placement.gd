extends SceneTree

const CraftingSystem = preload("res://scripts/crafting/crafting_system.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var crafting = CraftingSystem.new()
	if not crafting.load_catalog():
		quit(1)
		return
	var campfire: Dictionary = crafting.get_recipe("campfire")
	var camp_costs: Dictionary = campfire.get("costs", {})
	if int(camp_costs.get("branch", 0)) != 5 or int(camp_costs.get("stone", 0)) != 3:
		push_error("Test failed: campfire recipe differs from the master table")
		quit(1)
		return
	var inventory := {"wood": 1, "plank": 0}
	var board: Dictionary = crafting.craft_material("plank", inventory)
	if board.get("item_id", "") != "plank" or int(inventory["plank"]) != 1 or int(inventory["wood"]) != 0:
		push_error("Test failed: one wood should craft one plank")
		quit(1)
		return
	var insufficient := {"branch": 4, "stone": 3}
	if crafting.try_spend("campfire", insufficient):
		push_error("Test failed: insufficient recipe materials must not be consumed")
		quit(1)
		return
	if int(insufficient["branch"]) != 4 or int(insufficient["stone"]) != 3:
		push_error("Test failed: failed craft changed inventory")
		quit(1)
		return
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	if packed_scene == null:
		push_error("Test failed: main scene could not load")
		quit(1)
		return
	var main_scene: Node = packed_scene.instantiate()
	if main_scene.get_script() == null:
		push_error("Test failed: main controller did not compile")
		quit(1)
		return
	root.add_child(main_scene)
	await process_frame
	var area = main_scene.get_node("AreaView")
	var bed: Dictionary = crafting.get_recipe("bed")
	if not area.can_place_object(bed, Vector2i(37, 28)):
		push_error("Test failed: bed should fit inside the hunter hut")
		quit(1)
		return
	if area.can_place_object(bed, Vector2i(44, 49)):
		push_error("Test failed: bed should not be placeable outdoors")
		quit(1)
		return
	var stove: Dictionary = crafting.get_recipe("stove")
	if not area.can_place_object(stove, Vector2i(47, 48)):
		push_error("Test failed: valid open ground should allow stove placement")
		quit(1)
		return
	if not area.place_object(bed, Vector2i(37, 28)):
		push_error("Test failed: valid bed placement failed")
		quit(1)
		return
	if area.is_tile_walkable(Vector2i(37, 28)):
		push_error("Test failed: placed furniture should update pathfinding occupancy")
		quit(1)
		return
	print("M3 crafting and placement tests passed")
	quit(0)
