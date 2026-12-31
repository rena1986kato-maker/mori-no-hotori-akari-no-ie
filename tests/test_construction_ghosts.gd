extends SceneTree
## Appendix Q (Q.6 step 1): blueprint ghosts that wait for materials,
## reserved tiles with one-line reasons, carrying up to 5 at a time,
## build progress, full refund on cancel, and save/restore.

const ConstructionSystem = preload("res://scripts/construction/construction_system.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Canonical numbers from data/construction.json (Q.2/Q.3).
	var construction = ConstructionSystem.new()
	_check(construction.load_config(), "construction data should load")
	_check(construction.carry_capacity == 5, "one trip carries at most 5")
	_check(construction.build_minutes_for("campfire") == 60,
		"campfire is a small building: 60 game minutes")
	_check(construction.build_minutes_for("grass_bed") == 30,
		"grass bed is furniture: 30 game minutes")
	_check(construction.build_minutes_for("storage_box") == 30,
		"storage box is furniture: 30 game minutes")

	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed_scene.instantiate()
	root.add_child(main)
	await process_frame
	var area = main.get_node("AreaView")
	var crafting = main._crafting
	var campfire: Dictionary = crafting.get_recipe("campfire")

	# A blueprint stands even when materials are short (Q.1), and the
	# object does not function before completion (Q.3).
	main._inventory["branch"] = 2
	main._inventory["stone"] = 0
	main._on_recipe_pressed("campfire")
	main._handle_recipe_click(area.tile_center(Vector2i(47, 48)))
	_check(main.get_ghost_snapshots().size() == 1,
		"a blueprint should stand despite the shortage")
	_check(area.get_object_snapshot().is_empty(),
		"no object exists before construction completes")
	_check(not area.is_near_fire(Vector2i(47, 51), 4),
		"an unfinished campfire gives no warmth")
	_check(not area.is_tile_walkable(Vector2i(47, 48)),
		"ghost footprint is not walkable")
	_check(area.is_tile_walkable(Vector2i(48, 50)),
		"the reserved work tile stays walkable")

	# Reserved tiles reject overlaps with a one-line reason (Q.1).
	var reason: String = area.placement_reason(campfire, Vector2i(48, 49))
	_check(reason.contains("予約"), "overlapping a ghost should say why: " + reason)
	_check(not area.can_place_object(campfire, Vector2i(48, 50)),
		"the work tile is reserved too")

	# Carrying: one trip moves at most 5, out of the inventory (Q.2).
	main._inventory["branch"] = 5
	main._inventory["stone"] = 3
	main.advance_construction(5)
	var ghost: Dictionary = main.get_ghost_snapshots()[0]
	var delivered_total := 0
	for item_id in ghost.get("delivered", {}):
		delivered_total += int(ghost["delivered"][item_id])
	_check(delivered_total == 5, "first trip should carry exactly 5")
	_check(int(main._inventory["branch"]) + int(main._inventory["stone"]) == 3,
		"carried materials leave the inventory")

	# Save/restore keeps the ghost, delivered pile and progress (Q.5).
	main.advance_construction(5)
	var world: Dictionary = main.snapshot_world()
	main.apply_world(world)
	_check(main.get_ghost_snapshots().size() == 1,
		"the ghost survives save/restore")
	ghost = main.get_ghost_snapshots()[0]
	delivered_total = 0
	for item_id in ghost.get("delivered", {}):
		delivered_total += int(ghost["delivered"][item_id])
	_check(delivered_total == 8, "all materials are delivered after two trips")

	# Building takes its minutes; only then does it function (Q.3).
	main.advance_construction(59)
	_check(area.get_object_snapshot().is_empty(),
		"still building one minute before completion")
	main.advance_construction(1)
	_check(main.get_ghost_snapshots().is_empty(), "the ghost is done")
	_check(area.get_object_snapshot().size() == 1, "the campfire now exists")
	_check(area.is_near_fire(Vector2i(47, 51), 4),
		"the finished campfire gives warmth")

	# Cancel refunds everything carried, in full (Q.4).
	main._inventory["grass"] = 10
	main._on_recipe_pressed("grass_bed")
	main._handle_recipe_click(area.tile_center(Vector2i(44, 44)))
	_check(main.get_ghost_snapshots().size() == 1, "grass bed blueprint placed")
	main.advance_construction(10)
	_check(int(main._inventory["grass"]) == 0, "grass carried in two trips")
	var ghost_id := str(main.get_ghost_snapshots()[0].get("id", ""))
	_check(main.cancel_ghost(ghost_id), "cancel should succeed")
	_check(int(main._inventory["grass"]) == 10,
		"cancelling refunds all carried materials")
	_check(area.is_tile_walkable(Vector2i(44, 44)),
		"reserved tiles are freed on cancel")

	# Roof repair follows the same flow (Q.3): blueprint, carry, build.
	main._inventory["grass"] = 15
	main._inventory["branch"] = 5
	main._on_recipe_pressed("roof_repair")
	var hut_anchor := Vector2i(36, 26)
	main._handle_recipe_click(area.tile_center(hut_anchor + Vector2i(2, 2)))
	_check(main.get_ghost_snapshots().size() == 1, "repair blueprint placed")
	var building: Dictionary = area.get_building_at(area.tile_center(hut_anchor + Vector2i(2, 2)))
	_check(not bool(building.get("roof_repaired", false)),
		"roof is not repaired before construction completes")
	main.advance_construction(20)
	building = area.get_building_at(area.tile_center(hut_anchor + Vector2i(2, 2)))
	_check(not bool(building.get("roof_repaired", false)),
		"roof is still under repair while building")
	main.advance_construction(60)
	building = area.get_building_at(area.tile_center(hut_anchor + Vector2i(2, 2)))
	_check(bool(building.get("roof_repaired", false)),
		"roof is repaired once construction completes")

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
	print("Appendix Q construction ghost tests passed")
	quit(0)
