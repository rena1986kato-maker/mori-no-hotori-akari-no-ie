extends SceneTree
## Appendix Q (Q.6 step 2): "先に作る" priority, demolishing finished
## objects for half materials back (rounded up), moving furniture,
## and the ghost list in work order.

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	root.add_child(main)
	await process_frame
	var area = main.get_node("AreaView")

	# Two blueprints; marking the second "先に作る" puts it first in
	# the list and in the work order (Q.2/Q.6).
	main._inventory["grass"] = 10
	main._inventory["branch"] = 5
	main._inventory["stone"] = 3
	main._on_recipe_pressed("grass_bed")
	main._handle_recipe_click(area.tile_center(Vector2i(44, 44)))
	main._on_recipe_pressed("campfire")
	main._handle_recipe_click(area.tile_center(Vector2i(47, 48)))
	_check(main.get_ghost_snapshots().size() == 2, "two blueprints placed")
	var campfire_ghost_id := ""
	for ghost in main.get_ghost_snapshots():
		if str(ghost.get("recipe_id", "")) == "campfire":
			campfire_ghost_id = str(ghost.get("id", ""))
	_check(main.prioritize_ghost(campfire_ghost_id), "priority mark should apply")
	var rows: Array[String] = main.get_ghost_list_rows()
	_check(rows.size() == 2 and rows[0].contains("★") and rows[0].contains("焚き火"),
		"ghost list shows the priority ghost first: %s" % str(rows))
	main.advance_construction(5)
	for ghost in main.get_ghost_snapshots():
		var delivered_total := 0
		for item_id in ghost.get("delivered", {}):
			delivered_total += int(ghost["delivered"][item_id])
		if str(ghost.get("recipe_id", "")) == "campfire":
			_check(delivered_total == 5, "priority ghost is carried to first")
		else:
			_check(delivered_total == 0, "the other ghost waits its turn")

	# The priority mark survives save/restore (Q.5).
	main.apply_world(main.snapshot_world())
	rows = main.get_ghost_list_rows()
	_check(rows.size() == 2 and rows[0].contains("★"),
		"priority survives save/restore: %s" % str(rows))

	# Finish the campfire; a campfire cannot be moved (E.5).
	main.advance_construction(65)
	_check(area.get_object_snapshot().size() == 1, "campfire finished first")
	var campfire_id := str(area.get_object_snapshot()[0].get("id", ""))
	_check(not main.begin_move_object(campfire_id),
		"a campfire is fixed, not movable")

	# Demolition is two-step and refunds half, rounded up (Q.4/E.5):
	# branch 5 -> 3, stone 3 -> 2.
	var branch_before := int(main._inventory["branch"])
	var stone_before := int(main._inventory["stone"])
	_check(not main.request_demolish_object(campfire_id),
		"first demolish press only asks to confirm")
	_check(area.get_object_snapshot().size() == 1,
		"nothing is demolished before confirmation")
	_check(main.request_demolish_object(campfire_id),
		"second demolish press executes")
	_check(area.get_object_snapshot().is_empty(), "campfire demolished")
	_check(int(main._inventory["branch"]) == branch_before + 3,
		"half of 5 branches rounds up to 3")
	_check(int(main._inventory["stone"]) == stone_before + 2,
		"half of 3 stones rounds up to 2")
	_check(area.is_tile_walkable(Vector2i(47, 48)),
		"demolished tiles are walkable again")

	# The occupied hunter hut is not demolishable (E.5).
	_check(not main.demolish_object("hunter_hut"),
		"the occupied house cannot be demolished")
	_check(area.get_building_snapshot().size() == 1, "the hut still stands")

	# Furniture move (E.5): finish the grass bed, carry it elsewhere
	# (5 game minutes, no materials), then demolish it there.
	main.advance_construction(40)
	_check(main.get_ghost_snapshots().is_empty(), "grass bed finished")
	_check(area.get_object_snapshot().size() == 1, "grass bed exists")
	var bed: Dictionary = area.get_object_snapshot()[0]
	var bed_id := str(bed.get("id", ""))
	var bed_anchor: Array = bed.get("anchor", [0, 0])
	var recipe: Dictionary = main._crafting.get_recipe("grass_bed")
	var destination := Vector2i(-1, -1)
	for y in range(40, 56):
		for x in range(40, 52):
			var candidate := Vector2i(x, y)
			if candidate == Vector2i(int(bed_anchor[0]), int(bed_anchor[1])):
				continue
			if area.placement_reason(recipe, candidate, "", bed_id).is_empty():
				destination = candidate
				break
		if destination.x >= 0:
			break
	_check(destination.x >= 0, "a valid move destination exists")
	var grass_before := int(main._inventory["grass"])
	_check(main.begin_move_object(bed_id), "furniture can start moving")
	main._handle_move_click(area.tile_center(destination))
	bed = area.get_object_snapshot()[0]
	_check(bed.get("anchor", []) == bed_anchor,
		"the bed stays put while it is being carried")
	main.advance_construction(5)
	bed = area.get_object_snapshot()[0]
	_check(bed.get("anchor", []) == [destination.x, destination.y],
		"the bed arrives at the destination")
	_check(int(main._inventory["grass"]) == grass_before,
		"moving costs no materials")
	_check(main.demolish_object(bed_id), "moved furniture can be demolished")
	_check(int(main._inventory["grass"]) == grass_before + 5,
		"half of 10 grass comes back")

	_finish()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _finish() -> void:
	if not failures.is_empty():
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
		return
	print("Appendix Q construction expansion tests passed")
	quit(0)
