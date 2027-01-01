extends Node2D
## 行商人リタ（付録K・T）。来訪日だけ獣道の入口に荷車を置く。
## 表示はユーザー生成素材：リタのスプライトシート（4方向×4コマ、
## ガルド・ミラと同じ並び）と積み荷のある荷車。頭上に「！」と名前を出す。

const RITA_TEXTURE: Texture2D = preload(
	"res://assets/characters/rita.png")
const CART_TEXTURE: Texture2D = preload(
	"res://assets/characters/rita_cart.png")
const RITA_CELL := Vector2(48, 64)

var present: bool = false
var bubble_text: String = ""
var _time: float = 0.0


func set_present(value: bool) -> void:
	present = value
	visible = value
	queue_redraw()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(Vector2(0, 15) + Vector2(cos(a) * 10.0, sin(a) * 3.6))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.35))
	# 下向き（0行目）のコマで静かに立つ。表示は36×48px。
	var bob := sin(_time * 2.0) * 0.8
	var src := Rect2(Vector2.ZERO, RITA_CELL)
	var dest := Rect2(Vector2(-18, -32 + bob), Vector2(36, 48))
	draw_texture_rect_region(RITA_TEXTURE, dest, src)
	var center := Vector2(0, -44) + Vector2(0, sin(_time * 3.0) * 1.6)
	draw_circle(center + Vector2(0, 1), 9.0, Color(0, 0, 0, 0.35))
	draw_circle(center, 9.0, Color("f5d9a0"))
	draw_arc(center, 9.0, 0, TAU, 24, Color("8a6c48"), 1.6)
	draw_string(ThemeDB.fallback_font, center + Vector2(-6, 5), "！",
		HORIZONTAL_ALIGNMENT_CENTER, 12, 14, Color("6b4a1f"))
	draw_string(ThemeDB.fallback_font, Vector2(-30, 30), "リタ",
		HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color("f5d9a0"))


## 積み荷のある荷車（ユーザー生成素材）。リタの右隣に置く。
func _draw_cart() -> void:
	var base := Vector2(52, 14)
	var shadow := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		shadow.append(base + Vector2(0, 2)
			+ Vector2(cos(a) * 34.0, sin(a) * 5.0))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.30))
	var cart_size := Vector2(84, 51)
	draw_texture_rect(CART_TEXTURE,
		Rect2(base + Vector2(-cart_size.x * 0.5, -cart_size.y + 4),
			cart_size), false)
