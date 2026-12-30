extends Node2D
## 主人公ガルド。表示はユーザー生成のスプライトシート（4方向×4コマ）を使う。
## 行の並び: 0=下向き, 1=上向き, 2=左向き, 3=右向き。素材が無い場合は手続き描画に落ちる。

const GARD_TEXTURE: Texture2D = preload("res://assets/characters/gard.png")
const GARD_CELL := Vector2(48, 64)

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
var _facing: float = 1.0  # 1=右向き, -1=左向き
var _dir: int = 0  # スプライトの行: 0=下, 1=上, 2=左, 3=右
var _walk_phase: float = 0.0
var _bob_time: float = 0.0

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
	_facing = float(source.get("_facing"))
	_dir = int(source.get("_dir"))
	_walk_phase = float(source.get("_walk_phase"))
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
	_bob_time += delta
	if sleeping or movement_paused or not is_moving:
		return
	var target := Vector2(_path[_path_index]) * _tile_size + Vector2.ONE * (_tile_size * 0.5)
	var step := move_speed * maxf(movement_speed_multiplier, 0.0) * delta
	var to_target := target - position
	if absf(to_target.x) > 1.0:
		_facing = 1.0 if to_target.x > 0.0 else -1.0
	if absf(to_target.x) >= absf(to_target.y):
		_dir = 3 if to_target.x > 0.0 else 2
	else:
		_dir = 0 if to_target.y > 0.0 else 1
	position = position.move_toward(target, step)
	_walk_phase += step * 0.16
	queue_redraw()
	if position.distance_to(target) <= 0.5:
		position = target
		_path_index += 1
		if not is_moving:
			destination_reached.emit()

func _draw() -> void:
	# 影
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(Vector2(0, 15) + Vector2(cos(a) * 10.0, sin(a) * 3.6))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.35))
	if sleeping:
		_draw_sleeping()
	else:
		_draw_standing()
	if _bubble_remaining > 0.0:
		_draw_bubble()

func _limb(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	draw_line(from, to, color, width)
	draw_circle(to, width * 0.5, color)

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func _draw_standing() -> void:
	if GARD_TEXTURE != null:
		_draw_sprite()
		return
	_draw_standing_procedural()

func _draw_sprite() -> void:
	var moving := is_moving and not movement_paused
	var frame := 0
	if moving:
		frame = int(fmod(_walk_phase, TAU) / TAU * 4.0) % 4
	var bob := -absf(sin(_walk_phase)) * 1.2 if moving else 0.0
	var src := Rect2(Vector2(frame, _dir) * GARD_CELL, GARD_CELL)
	# 表示は36×48px（タイル32px基準）、足元は影の位置に合わせる
	var dest := Rect2(Vector2(-18, -32 + bob), Vector2(36, 48))
	draw_texture_rect_region(GARD_TEXTURE, dest, src)

func _draw_standing_procedural() -> void:
	var moving := is_moving and not movement_paused
	var swing := sin(_walk_phase) if moving else 0.0
	var bob := -absf(cos(_walk_phase)) * 1.6 if moving else sin(_bob_time * 1.8) * 0.5
	var f := _facing
	var hip := Vector2(0, 3 + bob)
	# 脚（歩行で前後に振れる）とブーツ
	for side in [-1.0, 1.0]:
		var phase: float = swing * side
		var foot := Vector2(phase * 6.0 * f + side * 2.6, 14.5 - maxf(phase, 0.0) * 2.2)
		var knee := (hip + foot) * 0.5 + Vector2(side * 1.2, 0.5)
		_limb(hip + Vector2(side * 2.6, 0), knee, Color("5a4c3a"), 4.6)
		_limb(knee, foot, Color("4e4132"), 4.2)
		draw_rect(Rect2(foot + Vector2(-2.6 + f * 1.2, -1.6), Vector2(6.4, 3.2)), Color("3a2d20"))
	# 背中の斧（柄と刃）
	var axe_top := Vector2(-f * 8.5, -13 + bob)
	var axe_bottom := Vector2(-f * 3.5, 4 + bob)
	draw_line(axe_bottom, axe_top, Color("7a5834"), 2.8)
	draw_colored_polygon(PackedVector2Array([
		axe_top + Vector2(-f * 1.0, -3.4), axe_top + Vector2(-f * 7.6, -1.6),
		axe_top + Vector2(-f * 7.2, 3.8), axe_top + Vector2(-f * 0.6, 3.0)]), Color("9aa0a4"))
	draw_line(axe_top + Vector2(-f * 7.4, -1.4), axe_top + Vector2(-f * 7.0, 3.6), Color("c9ced2"), 1.6)
	# 胴（チュニック＋ベルト＋襟元）
	var torso := PackedVector2Array([
		Vector2(-6.4, -9 + bob), Vector2(6.4, -9 + bob),
		Vector2(5.2, 4.5 + bob), Vector2(-5.2, 4.5 + bob)])
	draw_colored_polygon(torso, Color("6e6248"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(1.5, -9 + bob), Vector2(6.4, -9 + bob),
		Vector2(5.2, 4.5 + bob), Vector2(1.2, 4.5 + bob)]), Color("5f543e"))
	draw_rect(Rect2(Vector2(-5.6, 0.6 + bob), Vector2(11.2, 3.0)), Color("453322"))
	draw_rect(Rect2(Vector2(-1.8, 0.9 + bob), Vector2(3.6, 2.4)), Color("b39a5e"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-3.2, -9.4 + bob), Vector2(3.2, -9.4 + bob), Vector2(0, -5.4 + bob)]), Color("c7a77d"))
	# 腕（脚と逆位相で振れる）
	for side in [-1.0, 1.0]:
		var phase: float = -swing * side
		var shoulder := Vector2(side * 6.0, -7.5 + bob)
		var hand := Vector2(side * 8.2 + phase * 4.6 * f, 2.6 + bob - maxf(phase, 0.0) * 1.4)
		var elbow := (shoulder + hand) * 0.5 + Vector2(side * 1.4, 0)
		_limb(shoulder, elbow, Color("655a42"), 4.4)
		_limb(elbow, hand, Color("b8936c"), 3.6)
	# 頭・髪・髭・目
	var head := Vector2(f * 0.8, -15.5 + bob)
	draw_circle(head, 6.6, Color("c7a77d"))
	draw_circle(head + Vector2(f * 2.2, 1.8), 4.6, Color("b8936c"))
	# 髭
	draw_colored_polygon(PackedVector2Array([
		head + Vector2(-5.6, 0.6), head + Vector2(5.6, 0.6),
		head + Vector2(3.6, 7.6), head + Vector2(-3.6, 7.6)]), Color("4c3a28"))
	draw_circle(head + Vector2(f * 1.6, 2.2), 3.0, Color("c7a77d"))
	# 髪
	draw_arc(head + Vector2(0, -0.8), 6.4, PI * 0.95, PI * 2.05, 18, Color("3a2d20"), 4.6)
	draw_circle(head + Vector2(-f * 5.4, -2.6), 3.0, Color("3a2d20"))
	# 目と眉
	draw_circle(head + Vector2(f * 3.4, -0.6), 1.05, Color("26221e"))
	draw_line(head + Vector2(f * 1.8, -2.8), head + Vector2(f * 4.8, -2.5), Color("3a2d20"), 1.5)

func _draw_sleeping() -> void:
	# 横になって眠る姿＋浮かぶ z
	var breathe := sin(_bob_time * 1.6) * 0.7
	draw_colored_polygon(PackedVector2Array([
		Vector2(-13, 13), Vector2(-8, 6 + breathe), Vector2(7, 5 + breathe),
		Vector2(14, 10), Vector2(13, 14)]), Color("6e7d5a"))
	draw_line(Vector2(-6, 8 + breathe), Vector2(10, 8 + breathe), Color("7d8c66"), 2.4)
	draw_circle(Vector2(-13, 9), 5.6, Color("c7a77d"))
	draw_arc(Vector2(-13, 8.2), 5.4, PI * 0.9, PI * 2.0, 16, Color("3a2d20"), 3.8)
	draw_line(Vector2(-15.5, 10), Vector2(-12.5, 10), Color("26221e"), 1.4)
	for i in range(3):
		var phase := fmod(_bob_time * 0.4 + float(i) * 0.33, 1.0)
		var p := Vector2(-16 + phase * 7.0, 2 - phase * 15.0)
		draw_string(ThemeDB.fallback_font, p, "z", HORIZONTAL_ALIGNMENT_LEFT, 14,
			11 + int(phase * 7.0), Color(1, 1, 1, 0.9 * (1.0 - phase)))

func _draw_bubble() -> void:
	var bubble_width := clampf(28.0 + _bubble_text.length() * 11.0, 76.0, 200.0)
	var rect := Rect2(Vector2(-bubble_width * 0.5, -52), Vector2(bubble_width, 27))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.97, 0.94, 0.86, 0.96)
	style.border_color = Color("6b5a40")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0, 0, 0, 0.30)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	draw_style_box(style, rect)
	# しっぽ
	draw_colored_polygon(PackedVector2Array([
		Vector2(-4, rect.end.y - 1), Vector2(5, rect.end.y - 1), Vector2(0, rect.end.y + 6)]),
		Color(0.97, 0.94, 0.86, 0.96))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(8, 18), _bubble_text,
		HORIZONTAL_ALIGNMENT_LEFT, bubble_width - 14, 12, Color("34312c"))
