extends Node2D
## 行商人リタ（付録K・T）。来訪日だけ獣道の入口に荷車を置く。
## リタ専用のスプライトはまだない（第4段階の素材追加で差し替え）
## ため、荷車と人物は描画で示し、頭上に「！」と名前を出す。

var present: bool = false
var bubble_text: String = ""
var _time: float = 0.0


func set_present(value: bool) -> void:
	present = value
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
	_draw_cart()
	# 影
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(Vector2(0, 15) + Vector2(cos(a) * 10.0, sin(a) * 3.6))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.35))
	# 人物（簡易描画。素材が来たらスプライトに差し替える）
	var bob := sin(_time * 2.0) * 0.8
	draw_rect(Rect2(Vector2(-7, -6 + bob), Vector2(14, 20)),
		Color("7a4a5e"))
	draw_rect(Rect2(Vector2(-7, -6 + bob), Vector2(14, 4)),
		Color("96637a"))
	draw_circle(Vector2(0, -14 + bob), 8.0, Color("e8c39a"))
	draw_arc(Vector2(0, -15 + bob), 8.5, PI, TAU, 16,
		Color("5a3a28"), 5.0)
	draw_line(Vector2(-7, 0 + bob), Vector2(-13, 10 + bob),
		Color("7a4a5e"), 4.0)
	draw_line(Vector2(7, 0 + bob), Vector2(13, 10 + bob),
		Color("7a4a5e"), 4.0)
	# 名前と目印
	var center := Vector2(0, -40) + Vector2(0, sin(_time * 3.0) * 1.6)
	draw_circle(center + Vector2(0, 1), 9.0, Color(0, 0, 0, 0.35))
	draw_circle(center, 9.0, Color("f5d9a0"))
	draw_arc(center, 9.0, 0, TAU, 24, Color("8a6c48"), 1.6)
	draw_string(ThemeDB.fallback_font, center + Vector2(-6, 5), "！",
		HORIZONTAL_ALIGNMENT_CENTER, 12, 14, Color("6b4a1f"))
	draw_string(ThemeDB.fallback_font, Vector2(-30, 30), "リタ",
		HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color("f5d9a0"))


## 積み荷のある荷車（ミラの荷車と同じ描き方でそろえる）。
func _draw_cart() -> void:
	var base := Vector2(34, 12)
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(base + Vector2(0, 4)
			+ Vector2(cos(a) * 20.0, sin(a) * 4.5))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.30))
	draw_rect(Rect2(base + Vector2(-20, -18), Vector2(40, 13)),
		Color("7a5c38"))
	draw_rect(Rect2(base + Vector2(-20, -18), Vector2(40, 4)),
		Color("8f6f45"))
	draw_line(base + Vector2(-20, -11), base + Vector2(20, -11),
		Color("5f462a"), 1.6)
	draw_circle(base + Vector2(-9, -21), 7.0, Color("a98d63"))
	draw_circle(base + Vector2(4, -23), 8.0, Color("bfa273"))
	draw_circle(base + Vector2(14, -20), 6.0, Color("a98d63"))
	draw_line(base + Vector2(-14, -5), base + Vector2(-14, 3),
		Color("5f462a"), 3.0)
	draw_line(base + Vector2(14, -5), base + Vector2(14, 3),
		Color("5f462a"), 3.0)
	_draw_wheel(base + Vector2(-14, 4), 8.0)
	_draw_wheel(base + Vector2(14, 4), 8.0)


func _draw_wheel(center: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for i in range(20):
		var a := TAU * float(i) / 20.0
		points.append(center + Vector2(cos(a) * radius,
			sin(a) * radius))
	points.append(points[0])
	draw_polyline(points, Color("4e3a22"), 2.6)
	for i in range(4):
		var a := TAU * float(i) / 4.0
		draw_line(center, center + Vector2(cos(a) * radius,
			sin(a) * radius), Color("6b5233"), 1.8)
	draw_circle(center, 2.4, Color("8a8f94"))
