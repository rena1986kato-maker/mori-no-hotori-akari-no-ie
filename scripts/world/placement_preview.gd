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
	var color := Color(0.25, 0.85, 0.35, 0.42) if placement_valid else Color(0.9, 0.25, 0.22, 0.42)
	var bounds := Vector2(footprint.x * tile_size, footprint.y * tile_size)
	draw_rect(Rect2(Vector2.ZERO, bounds), color)
	draw_rect(Rect2(Vector2.ZERO, bounds), color.darkened(0.35), false, 2)
