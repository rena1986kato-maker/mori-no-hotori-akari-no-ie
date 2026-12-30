extends Node2D

var object_data: Dictionary = {}
var tile_size: int = 32

func configure(data: Dictionary, map_tile_size: int) -> void:
	object_data = data
	tile_size = map_tile_size
	queue_redraw()

func update_data(key: String, value: Variant) -> void:
	object_data[key] = value
	queue_redraw()

func _draw() -> void:
	var size_data: Array = object_data.get("footprint", [2, 1])
	var footprint := Vector2(size_data[0] * tile_size, size_data[1] * tile_size)
	var kind := str(object_data.get("kind", ""))
	if kind == "hut":
		var wall_color := Color("77664e") if bool(object_data.get("roof_repaired", false)) else Color("615b4e")
		draw_rect(Rect2(Vector2.ZERO, footprint), Color("6d795b"))
		draw_rect(Rect2(Vector2(tile_size, tile_size), footprint - Vector2(tile_size * 2, tile_size * 2)), Color("a18b69"))
		draw_rect(Rect2(Vector2.ZERO, Vector2(footprint.x, tile_size)), wall_color)
		draw_rect(Rect2(Vector2(0, footprint.y - tile_size), Vector2(footprint.x, tile_size)), wall_color)
		draw_rect(Rect2(Vector2.ZERO, Vector2(tile_size, footprint.y)), wall_color)
		draw_rect(Rect2(Vector2(footprint.x - tile_size, 0), Vector2(tile_size, footprint.y)), wall_color)
		var door_x := float(size_data[0] / 2) * tile_size
		draw_rect(Rect2(Vector2(door_x, footprint.y - tile_size), Vector2(tile_size, tile_size)), Color("a18b69"))
		if not bool(object_data.get("roof_repaired", false)):
			draw_line(Vector2(tile_size, tile_size), Vector2(footprint.x - tile_size, footprint.y - tile_size), Color("443f36"), 3)
	else:
		var fill := Color("8b6a48")
		match kind:
			"campfire":
				fill = Color("8b6a48")
			"grass_bed":
				fill = Color("9da36e")
			"storage_box":
				fill = Color("806341")
			"stove":
				fill = Color("77766c")
			"bed":
				fill = Color("a58b70")
		draw_rect(Rect2(Vector2(2, 2), footprint - Vector2(4, 4)), fill)
		draw_rect(Rect2(Vector2(2, 2), footprint - Vector2(4, 4)), Color(0.12, 0.1, 0.08), false, 2)
		if kind == "campfire":
			draw_circle(footprint * 0.5, tile_size * 0.28, Color("e1a34e"))
			draw_circle(footprint * 0.5, tile_size * 0.14, Color("f1d277"))
		elif kind == "stove":
			draw_circle(footprint * 0.5, tile_size * 0.22, Color("413d37"))
	draw_rect(Rect2(Vector2.ZERO, footprint), Color(0.08, 0.08, 0.06, 0.75), false, 2)
