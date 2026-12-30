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
	if main_scene.get_node_or_null("HUD") == null:
		push_error("Test failed: main scene did not initialize its HUD")
		quit(1)
		return
	var area = main_scene.get_node("AreaView")
	var open_path: Array[Vector2i] = area.find_path(Vector2i(40, 35), Vector2i(45, 35))
	if open_path.is_empty():
		push_error("Test failed: walkable ground should have a path")
		quit(1)
		return
	if area.is_tile_walkable(Vector2i(10, 40)):
		push_error("Test failed: deep river tile should block movement")
		quit(1)
		return
	var crossing_path: Array[Vector2i] = area.find_path(Vector2i(10, 35), Vector2i(10, 45))
	if crossing_path.is_empty():
		push_error("Test failed: the shallow crossing should connect both river banks")
		quit(1)
		return
	print("M1 navigation tests passed")
	quit(0)
