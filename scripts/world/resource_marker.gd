extends Node2D

var resource_data: Dictionary = {}
var tile_size: int = 32

func configure(data: Dictionary, map_tile_size: int) -> void:
	resource_data = data
	tile_size = map_tile_size
	queue_redraw()

func update_amount(amount: int) -> void:
	resource_data["amount"] = amount
	queue_redraw()

func _draw() -> void:
	if int(resource_data.get("amount", 0)) <= 0:
		return
	match str(resource_data.get("kind", "")):
		"tree":
			draw_rect(Rect2(-4, 2, 8, 20), Color("594733"))
			draw_circle(Vector2(0, -5), 15, Color("31583e"))
			draw_circle(Vector2(-9, -1), 9, Color("3e6945"))
			draw_circle(Vector2(9, -1), 9, Color("466f49"))
		"branch":
			draw_line(Vector2(-12, 8), Vector2(12, -7), Color("815d3d"), 4)
			draw_line(Vector2(-1, 2), Vector2(-7, -6), Color("815d3d"), 2)
			draw_line(Vector2(5, -2), Vector2(11, 4), Color("815d3d"), 2)
		"stone":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-14, 8), Vector2(-10, -8), Vector2(1, -13),
				Vector2(14, -5), Vector2(12, 9), Vector2(-2, 13)
			]), Color("a3a39a"))
			draw_line(Vector2(-6, -5), Vector2(1, -9), Color("c7c6bd"), 2)
		"grass":
			draw_line(Vector2(0, 11), Vector2(-8, -7), Color("c2cd76"), 3)
			draw_line(Vector2(0, 11), Vector2(0, -12), Color("d1d983"), 3)
			draw_line(Vector2(0, 11), Vector2(9, -8), Color("aebd68"), 3)
		"clay":
			draw_circle(Vector2(-4, 2), 10, Color("a66d50"))
			draw_circle(Vector2(6, 4), 8, Color("bd8260"))
			draw_circle(Vector2(0, -3), 7, Color("c58b68"))
		"berries":
			draw_line(Vector2(0, 8), Vector2(0, -7), Color("557247"), 3)
			draw_circle(Vector2(-8, -8), 4, Color("8da969"))
			draw_circle(Vector2(8, -9), 4, Color("8da969"))
			draw_circle(Vector2(-6, 1), 5, Color("a94f67"))
			draw_circle(Vector2(4, -2), 5, Color("bd6075"))
			draw_circle(Vector2(8, 7), 4, Color("98475f"))
	draw_circle(Vector2(13, -14), 7, Color(0.13, 0.16, 0.12, 0.75))
	draw_string(ThemeDB.fallback_font, Vector2(10, -11), str(resource_data.get("amount", 0)), HORIZONTAL_ALIGNMENT_CENTER, 12, 10, Color.WHITE)
