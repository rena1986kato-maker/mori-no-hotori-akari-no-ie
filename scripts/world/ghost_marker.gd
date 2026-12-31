extends Node2D
## Blueprint ghost marker (spec appendix Q.1/Q.3): a translucent
## outline over the footprint, the reserved work tile shown thinly,
## and a progress bar once materials are in. It is only a drawing;
## the ghost dictionary lives in the construction system.

var ghost_data: Dictionary = {}
var tile_size: int = 32


func configure(data: Dictionary, map_tile_size: int) -> void:
	ghost_data = data
	tile_size = map_tile_size
	queue_redraw()


func refresh() -> void:
	queue_redraw()


func _draw() -> void:
	var size_data: Array = ghost_data.get("footprint", [1, 1])
	var bounds := Vector2(int(size_data[0]) * tile_size, int(size_data[1]) * tile_size)
	var delivered_ratio := _delivered_ratio()
	var progress_ratio := 0.0
	var build_minutes := int(ghost_data.get("build_minutes", 30))
	if build_minutes > 0:
		progress_ratio = clampf(
			float(ghost_data.get("progress_minutes", 0)) / float(build_minutes), 0.0, 1.0)
	# Materialising as it is built (Q.3): faint while waiting for
	# materials, more solid as progress grows.
	var alpha := 0.14 + 0.20 * delivered_ratio + 0.30 * progress_ratio
	draw_rect(Rect2(Vector2(2, 2), bounds - Vector2(4, 4)),
		Color(0.62, 0.78, 0.95, alpha))
	var edge := Color(0.85, 0.93, 1.0, 0.9)
	draw_rect(Rect2(Vector2(2, 2), bounds - Vector2(4, 4)), edge, false, 2.0)
	# Diagonal blueprint lines.
	draw_line(Vector2(4, bounds.y - 4), Vector2(bounds.x - 4, 4),
		Color(0.85, 0.93, 1.0, 0.35), 1.0)
	# Reserved work tile, south of the footprint (Q.1).
	var work_tile: Array = ghost_data.get("work_tile", [])
	var anchor: Array = ghost_data.get("anchor", [0, 0])
	if work_tile.size() == 2 and anchor.size() == 2:
		var offset := Vector2(
			(int(work_tile[0]) - int(anchor[0])) * tile_size,
			(int(work_tile[1]) - int(anchor[1])) * tile_size)
		draw_rect(Rect2(offset + Vector2(3, 3), Vector2(tile_size - 6, tile_size - 6)),
			Color(0.85, 0.93, 1.0, 0.45), false, 1.5)
	# Progress bar: delivered materials first, then build progress.
	var bar := Rect2(Vector2(2, bounds.y + 3), Vector2(bounds.x - 4, 5))
	draw_rect(bar, Color(0.10, 0.12, 0.14, 0.65))
	var ratio := progress_ratio if delivered_ratio >= 1.0 else delivered_ratio
	if ratio > 0.0:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)),
			Color(0.55, 0.85, 0.55, 0.95))


func _delivered_ratio() -> float:
	var total := 0
	var delivered_total := 0
	var delivered: Dictionary = ghost_data.get("delivered", {})
	for item_id in ghost_data.get("costs", {}):
		total += int(ghost_data["costs"][item_id])
		delivered_total += int(delivered.get(item_id, 0))
	if total <= 0:
		return 1.0
	return clampf(float(delivered_total) / float(total), 0.0, 1.0)
