extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	if packed_scene == null:
		push_error("Test failed: main scene could not load")
		quit(1)
		return
	var main_scene: Node = packed_scene.instantiate()
	if main_scene.get_script() == null:
		push_error("Test failed: main_controller.gd did not compile")
		quit(1)
		return
	root.add_child(main_scene)
	await process_frame
	var area = main_scene.get_node("AreaView")
	var wood_id := "tree_01"
	var before: int = area.get_resource_remaining(wood_id)
	if before <= 0:
		push_error("Test failed: initial wood should be available")
		quit(1)
		return
	var result: Dictionary = area.harvest_one(wood_id)
	if str(result.get("item_id", "")) != "wood" or int(result.get("amount", 0)) != 1:
		push_error("Test failed: harvesting a tree should yield one wood")
		quit(1)
		return
	if area.get_resource_remaining(wood_id) != before - 1:
		push_error("Test failed: resource amount should decrease by one")
		quit(1)
		return
	if not area.harvest_one("missing_resource").is_empty():
		push_error("Test failed: unknown resource should not yield inventory")
		quit(1)
		return
	if area.get_resource_remaining(wood_id) > 0 and area.is_tile_walkable(Vector2i(10, 12)):
		push_error("Test failed: standing tree should block its tile")
		quit(1)
		return
	print("M2 resource harvesting tests passed")
	quit(0)
