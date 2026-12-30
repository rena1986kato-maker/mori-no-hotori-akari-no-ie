extends Node2D

@export var move_speed: float = 110.0
signal destination_reached

var _path: Array[Vector2i] = []
var _path_index: int = 0
var _tile_size: int = 32
var sleeping: bool = false
var movement_paused: bool = false
var movement_speed_multiplier: float = 1.0
var _bubble_text: String = ""
var _bubble_remaining: float = 0.0

var is_moving: bool:
	get:
		return _path_index < _path.size()

func follow_path(path: Array[Vector2i], tile_size: int) -> void:
	if sleeping:
		return
	_path = path.duplicate()
	_tile_size = tile_size
	_path_index = 1 if _path.size() > 1 else _path.size()
	if not is_moving:
		call_deferred("_emit_arrival_if_idle")

func stop_moving() -> void:
	_path.clear()
	_path_index = 0

func set_sleeping(value: bool) -> void:
	sleeping = value
	if sleeping:
		stop_moving()
	queue_redraw()

func sync_visual_state_from(source: Node2D) -> void:
	position = source.position
	sleeping = bool(source.get("sleeping"))
	_bubble_text = str(source.get("_bubble_text"))
	_bubble_remaining = float(source.get("_bubble_remaining"))
	queue_redraw()

func show_bubble(message: String, duration: float = 3.0) -> void:
	_bubble_text = message
	_bubble_remaining = duration
	queue_redraw()

func _emit_arrival_if_idle() -> void:
	if not is_moving:
		destination_reached.emit()

func _process(delta: float) -> void:
	if _bubble_remaining > 0.0:
		_bubble_remaining -= delta
		if _bubble_remaining <= 0.0:
			_bubble_text = ""
			queue_redraw()
	if sleeping or movement_paused or not is_moving:
		return
	var target := Vector2(_path[_path_index]) * _tile_size + Vector2.ONE * (_tile_size * 0.5)
	position = position.move_toward(target, move_speed * maxf(movement_speed_multiplier, 0.0) * delta)
	if position.distance_to(target) <= 0.5:
		position = target
		_path_index += 1
		if not is_moving:
			destination_reached.emit()

func _draw() -> void:
	draw_circle(Vector2(16, 27), 10, Color(0.16, 0.18, 0.16, 0.35))
	draw_rect(Rect2(9, 12, 14, 17), Color("756b55"))
	draw_circle(Vector2(16, 9), 7, Color("c7a77d"))
	draw_rect(Rect2(9, 3, 14, 5), Color("302d2a"))
	if sleeping:
		draw_string(ThemeDB.fallback_font, Vector2(22, 2), "z", HORIZONTAL_ALIGNMENT_LEFT, 12, 12, Color.WHITE)
	if _bubble_remaining > 0.0:
		var bubble_width := clampf(24.0 + _bubble_text.length() * 10.0, 72.0, 190.0)
		draw_rect(Rect2(Vector2(-bubble_width * 0.5, -43), Vector2(bubble_width, 25)), Color(0.95, 0.94, 0.86, 0.95))
		draw_rect(Rect2(Vector2(-bubble_width * 0.5, -43), Vector2(bubble_width, 25)), Color("47443d"), false, 1)
		draw_string(ThemeDB.fallback_font, Vector2(-bubble_width * 0.5 + 6, -26), _bubble_text, HORIZONTAL_ALIGNMENT_LEFT, bubble_width - 10, 12, Color("34312c"))
