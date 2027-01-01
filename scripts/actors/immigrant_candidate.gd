extends Node2D
## 移民候補（ミラ以外、付録U.3）。専用スプライトがない間は描画表示とし、
## 候補者ごとの色（data/immigrants.json の color）で見分ける。
## 一日滞在中と住人になった後に拠点で表示される（素材追加は第4段階）。

var present: bool = false
var body_color: Color = Color("8a6c48")
var display_name: String = ""
var _bubble_text: String = ""
var _bubble_remaining: float = 0.0
var _time: float = 0.0


func set_present(value: bool, color: Color, person_name: String) -> void:
	present = value
	body_color = color
	display_name = person_name
	visible = value
	queue_redraw()


func show_bubble(message: String, duration: float = 4.0) -> void:
	if message.is_empty():
		return
	_bubble_text = message
	_bubble_remaining = duration
	queue_redraw()


func _ready() -> void:
	visible = present


func _process(delta: float) -> void:
	if not present:
		return
	_time += delta
	if _bubble_remaining > 0.0:
		_bubble_remaining -= delta
		if _bubble_remaining <= 0.0:
			_bubble_text = ""
	queue_redraw()


func _draw() -> void:
	if not present:
		return
	# 影
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(Vector2(0, 15) + Vector2(cos(a) * 10.0, sin(a) * 3.6))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.35))
	var bob := sin(_time * 1.6) * 0.8
	# 体（候補者ごとの色の外套）と頭
	draw_colored_polygon(PackedVector2Array([
		Vector2(-9, 14 + bob), Vector2(-6, -12 + bob),
		Vector2(6, -12 + bob), Vector2(9, 14 + bob)]), body_color)
	draw_line(Vector2(-6, -2 + bob), Vector2(6, -2 + bob),
		body_color.darkened(0.25), 2.0)
	draw_circle(Vector2(0, -19 + bob), 7.0, Color("e8c39a"))
	draw_arc(Vector2(0, -20 + bob), 7.0, PI, TAU, 16,
		body_color.darkened(0.35), 3.0)
	if _bubble_remaining > 0.0:
		_draw_bubble()


func _draw_bubble() -> void:
	var bubble_width := clampf(
		28.0 + _bubble_text.length() * 11.0, 76.0, 220.0)
	var rect := Rect2(
		Vector2(-bubble_width * 0.5, -58), Vector2(bubble_width, 27))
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
