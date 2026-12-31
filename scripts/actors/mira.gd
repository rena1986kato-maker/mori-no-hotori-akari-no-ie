extends Node2D
## 移民候補ミラ（付録S）。獣道の入口で荷車を直す生活行動を繰り返す。
## 表示はユーザー生成のスプライトシート（4方向×4コマ、ガルドと同じ並び）。
## 目印として頭上に「！」を出し、候補者パネルを開けることを示す。

const MIRA_TEXTURE: Texture2D = preload("res://assets/characters/mira.png")
const MIRA_CELL := Vector2(48, 64)

var present: bool = false
var cart_fixed: bool = false
var show_marker: bool = true
var show_cart: bool = true
var working_bubble: String = ""
var _bubble_text: String = ""
var _bubble_remaining: float = 0.0
var _work_time: float = 0.0
var _bubble_cooldown: float = 20.0


func set_present(value: bool, fixed: bool, marker: bool,
		cart: bool = true) -> void:
	present = value
	cart_fixed = fixed
	show_marker = marker
	show_cart = cart
	visible = value
	queue_redraw()


func show_bubble(message: String, duration: float = 4.0) -> void:
	_bubble_text = message
	_bubble_remaining = duration
	queue_redraw()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visible = present


func _process(delta: float) -> void:
	if not present:
		return
	_work_time += delta
	if _bubble_remaining > 0.0:
		_bubble_remaining -= delta
		if _bubble_remaining <= 0.0:
			_bubble_text = ""
	elif not working_bubble.is_empty() and not cart_fixed:
		# 荷車を直す生活行動の吹き出し（ときどき、短く）。
		_bubble_cooldown -= delta
		if _bubble_cooldown <= 0.0:
			_bubble_cooldown = 45.0
			show_bubble(working_bubble, 3.0)
	queue_redraw()


func _draw() -> void:
	if not present:
		return
	if show_cart:
		_draw_cart()
	# 影
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(Vector2(0, 15) + Vector2(cos(a) * 10.0, sin(a) * 3.6))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.35))
	# 荷車を直す上下動（直った後は静かに立つ）
	var bob := 0.0
	if not cart_fixed:
		bob = -absf(sin(_work_time * 2.6)) * 2.2
	var frame := int(fmod(_work_time * 2.6, TAU) / TAU * 4.0) % 4 \
		if not cart_fixed else 0
	# 下向き（0行目）のコマ。表示は36×48px、足元は影に合わせる。
	var src := Rect2(Vector2(frame, 0) * MIRA_CELL, MIRA_CELL)
	var dest := Rect2(Vector2(-18, -32 + bob), Vector2(36, 48))
	draw_texture_rect_region(MIRA_TEXTURE, dest, src)
	if show_marker and _bubble_remaining <= 0.0:
		_draw_marker()
	if _bubble_remaining > 0.0:
		_draw_bubble()


## 隣に置かれた荷車。車輪は修理前は傾き、渡した後にまっすぐになる。
func _draw_cart() -> void:
	var base := Vector2(30, 12)
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(base + Vector2(0, 4) + Vector2(cos(a) * 20.0, sin(a) * 4.5))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.30))
	# 荷台と積み荷
	draw_rect(Rect2(base + Vector2(-20, -18), Vector2(40, 13)), Color("7a5c38"))
	draw_rect(Rect2(base + Vector2(-20, -18), Vector2(40, 4)), Color("8f6f45"))
	draw_line(base + Vector2(-20, -11), base + Vector2(20, -11), Color("5f462a"), 1.6)
	draw_circle(base + Vector2(-9, -21), 7.0, Color("a98d63"))
	draw_circle(base + Vector2(4, -23), 8.0, Color("bfa273"))
	draw_circle(base + Vector2(14, -20), 6.0, Color("a98d63"))
	# 脚と車輪（左の車輪が壊れている）
	draw_line(base + Vector2(-14, -5), base + Vector2(-14, 3), Color("5f462a"), 3.0)
	draw_line(base + Vector2(14, -5), base + Vector2(14, 3), Color("5f462a"), 3.0)
	_draw_wheel(base + Vector2(14, 4), 8.0, 0.0)
	if cart_fixed:
		_draw_wheel(base + Vector2(-14, 4), 8.0, 0.0)
	else:
		_draw_wheel(base + Vector2(-16, 7), 8.0, 0.7)


func _draw_wheel(center: Vector2, radius: float, tilt: float) -> void:
	var points := PackedVector2Array()
	for i in range(20):
		var a := TAU * float(i) / 20.0
		points.append(center + Vector2(cos(a) * radius,
			sin(a) * radius * (1.0 - tilt * 0.45)).rotated(tilt))
	points.append(points[0])
	draw_polyline(points, Color("4e3a22"), 2.6)
	for i in range(4):
		var a := TAU * float(i) / 4.0 + tilt
		draw_line(center, center + Vector2(cos(a) * radius,
			sin(a) * radius * (1.0 - tilt * 0.45)).rotated(tilt),
			Color("6b5233"), 1.8)
	draw_circle(center, 2.4, Color("8a8f94"))


func _draw_marker() -> void:
	var center := Vector2(0, -44) + Vector2(0, sin(_work_time * 3.0) * 1.6)
	draw_circle(center + Vector2(0, 1), 9.0, Color(0, 0, 0, 0.35))
	draw_circle(center, 9.0, Color("f5d9a0"))
	draw_arc(center, 9.0, 0, TAU, 24, Color("8a6c48"), 1.6)
	draw_string(ThemeDB.fallback_font, center + Vector2(-6, 5), "！",
		HORIZONTAL_ALIGNMENT_CENTER, 12, 14, Color("6b4a1f"))


func _draw_bubble() -> void:
	var bubble_width := clampf(28.0 + _bubble_text.length() * 11.0, 76.0, 220.0)
	var rect := Rect2(Vector2(-bubble_width * 0.5, -58), Vector2(bubble_width, 27))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.97, 0.94, 0.86, 0.96)
	style.border_color = Color("6b5a40")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0, 0, 0, 0.30)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	draw_style_box(style, rect)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-4, rect.end.y - 1), Vector2(5, rect.end.y - 1),
		Vector2(0, rect.end.y + 6)]), Color(0.97, 0.94, 0.86, 0.96))
	draw_string(ThemeDB.fallback_font, rect.position + Vector2(8, 18),
		_bubble_text, HORIZONTAL_ALIGNMENT_LEFT, bubble_width - 14, 12,
		Color("34312c"))
