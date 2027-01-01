extends Node2D
## 旅人（付録L・T.4）。専用スプライトは第4段階の素材追加で差し替える
## ため、組の色で人物を描画し、名前と「！」の目印、滞在中の吹き出しを出す。
## 巡礼の姉弟は2人で1組として並べて描く。

var present: bool = false
var group_name: String = ""
var member_count: int = 1
var body_color: Color = Color("5e7a4a")
var bubble_text: String = ""
var show_marker: bool = true
var _time: float = 0.0


func set_present(value: bool, display_name: String = "",
		members: int = 1, color: Color = Color("5e7a4a"),
		bubble: String = "", marker: bool = true) -> void:
	present = value
	group_name = display_name
	member_count = maxi(members, 1)
	body_color = color
	bubble_text = bubble
	show_marker = marker
	visible = value
	queue_redraw()


func _ready() -> void:
	visible = present


func _process(delta: float) -> void:
	if not present:
		return
	_time += delta
	queue_redraw()


func _draw() -> void:
	if not present:
		return
	var offsets := [Vector2.ZERO] if member_count == 1 \
		else [Vector2(-13, 0), Vector2(13, 2)]
	for i in range(offsets.size()):
		_draw_person(offsets[i], 1.0 if i == 0 else 0.82)
	if show_marker:
		var center := Vector2(0, -44) \
			+ Vector2(0, sin(_time * 3.0) * 1.6)
		draw_circle(center + Vector2(0, 1), 9.0, Color(0, 0, 0, 0.35))
		draw_circle(center, 9.0, Color("f5d9a0"))
		draw_arc(center, 9.0, 0, TAU, 24, Color("8a6c48"), 1.6)
		draw_string(ThemeDB.fallback_font, center + Vector2(-6, 5),
			"！", HORIZONTAL_ALIGNMENT_CENTER, 12, 14,
			Color("6b4a1f"))
	if not bubble_text.is_empty():
		_draw_bubble()
	draw_string(ThemeDB.fallback_font, Vector2(-40, 32), group_name,
		HORIZONTAL_ALIGNMENT_CENTER, 80, 12, Color("f5d9a0"))


func _draw_person(offset: Vector2, scale_factor: float) -> void:
	var bob := sin(_time * 2.0 + offset.x) * 0.8
	var base := offset + Vector2(0, bob)
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(offset + Vector2(0, 15)
			+ Vector2(cos(a) * 10.0, sin(a) * 3.6) * scale_factor)
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.35))
	var w := 14.0 * scale_factor
	var h := 20.0 * scale_factor
	draw_rect(Rect2(base + Vector2(-w * 0.5, -6), Vector2(w, h)),
		body_color)
	draw_rect(Rect2(base + Vector2(-w * 0.5, -6), Vector2(w, 4)),
		body_color.lightened(0.18))
	draw_circle(base + Vector2(0, -14), 8.0 * scale_factor,
		Color("e8c39a"))
	draw_arc(base + Vector2(0, -15), 8.5 * scale_factor, PI, TAU,
		16, Color("5a3a28"), 5.0)
	draw_line(base + Vector2(-w * 0.5, 0),
		base + Vector2(-w * 0.5 - 6, 10), body_color, 4.0)
	draw_line(base + Vector2(w * 0.5, 0),
		base + Vector2(w * 0.5 + 6, 10), body_color, 4.0)


func _draw_bubble() -> void:
	var bubble_width := clampf(
		28.0 + bubble_text.length() * 11.0, 76.0, 220.0)
	var rect := Rect2(Vector2(-bubble_width * 0.5, -62),
		Vector2(bubble_width, 27))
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
		bubble_text, HORIZONTAL_ALIGNMENT_LEFT, bubble_width - 14,
		12, Color("34312c"))
