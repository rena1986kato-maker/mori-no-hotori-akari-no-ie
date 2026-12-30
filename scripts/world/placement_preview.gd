extends Node2D

var tile_size: int = 32
var footprint := Vector2i.ONE
var placement_valid: bool = false
var preview_visible: bool = false

func show_preview(anchor: Vector2i, object_footprint: Vector2i, is_valid: bool) -> void:
	position = Vector2(anchor) * tile_size
	footprint = object_footprint
	placement_valid = is_valid
	preview_visible = true
	queue_redraw()

func hide_preview() -> void:
	preview_visible = false
	queue_redraw()

func _draw() -> void:
	if not preview_visible:
		return
	var fill := Color(0.45, 0.85, 0.40, 0.30) if placement_valid else Color(0.92, 0.30, 0.24, 0.32)
	var edge := Color(0.75, 1.0, 0.65, 0.95) if placement_valid else Color(1.0, 0.55, 0.45, 0.95)
	var bounds := Vector2(footprint.x * tile_size, footprint.y * tile_size)
	draw_rect(Rect2(Vector2.ZERO, bounds), fill)
	# タイル単位の格子
	for x in range(1, footprint.x):
		draw_line(Vector2(x * tile_size, 0), Vector2(x * tile_size, bounds.y), Color(1, 1, 1, 0.35), 1.0)
	for y in range(1, footprint.y):
		draw_line(Vector2(0, y * tile_size), Vector2(bounds.x, y * tile_size), Color(1, 1, 1, 0.35), 1.0)
	# 四隅のブラケット
	var arm := 11.0
	for corner in [Vector2.ZERO, Vector2(bounds.x, 0), Vector2(0, bounds.y), bounds]:
		var sx := 1.0 if corner.x == 0.0 else -1.0
		var sy := 1.0 if corner.y == 0.0 else -1.0
		draw_line(corner, corner + Vector2(arm * sx, 0), edge, 3.0)
		draw_line(corner, corner + Vector2(0, arm * sy), edge, 3.0)
