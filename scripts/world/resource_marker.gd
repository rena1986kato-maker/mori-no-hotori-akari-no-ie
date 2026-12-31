extends Node2D
## 資源マーカー。木はユーザー生成の素材画像、岩・草・枝・粘土・木の実は陰影のある手続き描画。

const TREE_BROADLEAF: Texture2D = preload("res://assets/trees/tree_broadleaf.png")
const TREE_PINE: Texture2D = preload("res://assets/trees/tree_pine.png")
const TREE_DEAD: Texture2D = preload("res://assets/trees/tree_dead.png")

var tile_type: String = ""

var resource_data: Dictionary = {}
var tile_size: int = 32

func configure(data: Dictionary, map_tile_size: int) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resource_data = data
	tile_size = map_tile_size
	queue_redraw()

func update_amount(amount: int) -> void:
	resource_data["amount"] = amount
	queue_redraw()

func _seed() -> int:
	return absi(hash(str(resource_data.get("id", ""))))

func _shadow(center: Vector2, rx: float, ry: float) -> void:
	var points := PackedVector2Array()
	for i in range(20):
		var a := TAU * float(i) / 20.0
		points.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(points, Color(0.07, 0.11, 0.07, 0.32))

func _draw() -> void:
	if int(resource_data.get("amount", 0)) <= 0:
		return
	match str(resource_data.get("kind", "")):
		"tree":
			_draw_tree()
		"branch":
			_draw_branch()
		"stone":
			_draw_stone()
		"grass":
			_draw_grass()
		"clay":
			_draw_clay()
		"berries":
			_draw_berries()
		"old_nail":
			_draw_old_nail()
	_draw_amount_badge()

func _draw_amount_badge() -> void:
	var center := Vector2(14, -15)
	draw_circle(center + Vector2(0, 1), 8.0, Color(0, 0, 0, 0.35))
	draw_circle(center, 8.0, Color(0.16, 0.20, 0.14, 0.88))
	draw_arc(center, 8.0, 0, TAU, 24, Color("c9b98a"), 1.4)
	draw_string(ThemeDB.fallback_font, center + Vector2(-6, 3.5),
		str(resource_data.get("amount", 0)), HORIZONTAL_ALIGNMENT_CENTER, 12, 11, Color("f3ecd8"))

func _draw_tree() -> void:
	var s := _seed()
	# 素材の木：広葉樹と針葉樹を混ぜ、暗い森では枯れ木も混ぜる
	var texture: Texture2D = TREE_PINE if s % 3 == 0 else TREE_BROADLEAF
	if tile_type == "dark_forest" and s % 2 == 0:
		texture = TREE_DEAD
	if texture != null:
		_shadow(Vector2(3, 17), 17, 5.5)
		var height := 92.0 + float(s % 13)  # 92〜104px、個体差
		var width := height * float(texture.get_width()) / float(texture.get_height())
		var dest := Rect2(Vector2(-width * 0.5, 18.0 - height), Vector2(width, height))
		var tint := Color(0.82, 0.88, 0.82) if tile_type == "dark_forest" else Color.WHITE
		draw_texture_rect(texture, dest, false, tint)
		return
	_draw_tree_procedural()

func _draw_tree_procedural() -> void:
	var s := _seed()
	_shadow(Vector2(3, 17), 17, 5.5)
	# 根元と幹（先細り＋樹皮の筋）
	draw_colored_polygon(PackedVector2Array([
		Vector2(-6, 18), Vector2(-3.4, -4), Vector2(3.4, -4), Vector2(6, 18),
		Vector2(2.5, 15), Vector2(-2.5, 15)]), Color("5d4630"))
	draw_line(Vector2(-1.8, 14), Vector2(-1.2, -2), Color("46341f"), 1.6)
	draw_line(Vector2(1.8, 15), Vector2(1.4, -1), Color("71563a"), 1.6)
	# 枝
	draw_line(Vector2(0, -2), Vector2(-11, -12), Color("5d4630"), 3.2)
	draw_line(Vector2(0, -3), Vector2(11, -13), Color("5d4630"), 3.2)
	draw_line(Vector2(0, -4), Vector2(1, -16), Color("5d4630"), 2.6)
	# 樹冠：暗い下層から明るい上層へ重ねる
	var blobs := [
		[Vector2(-12, -8), 11.0], [Vector2(12, -9), 11.0], [Vector2(0, -20), 14.0],
		[Vector2(-7, -16), 11.0], [Vector2(8, -17), 11.0], [Vector2(0, -10), 12.0],
	]
	for b in blobs:
		draw_circle(b[0] + Vector2(1.5, 2.5), b[1], Color("27452f"))
	for b in blobs:
		draw_circle(b[0], b[1], Color("38603e"))
	# 葉のハイライト（左上から光）
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	for i in range(26):
		var a := rng.randf_range(0, TAU)
		var r := rng.randf_range(2.0, 15.0)
		var p := Vector2(0, -15) + Vector2(cos(a) * r, sin(a) * r * 0.8)
		var col: Color = Color("5d8a4e") if p.x + p.y < -14.0 else Color("4a7444")
		draw_circle(p, rng.randf_range(1.6, 3.0), col)
	for i in range(8):
		var p := Vector2(rng.randf_range(-13, 2), rng.randf_range(-28, -14))
		draw_circle(p, 1.8, Color("7fa95c"))
	# 木の実のような赤い点（実りの木）
	if s % 3 == 0:
		for i in range(6):
			var p := Vector2(rng.randf_range(-13, 13), rng.randf_range(-24, -6))
			draw_circle(p, 2.0, Color("b0524a"))
			draw_circle(p + Vector2(-0.6, -0.6), 0.8, Color("e0a094"))

func _draw_branch() -> void:
	_shadow(Vector2(1, 11), 15, 4)
	# 倒木と枝の束
	draw_line(Vector2(-14, 9), Vector2(13, -6), Color("6b4c2e"), 5.5)
	draw_line(Vector2(-14, 8), Vector2(13, -7), Color("8a653c"), 2.4)
	draw_line(Vector2(-2, 2), Vector2(-9, -8), Color("7a5834"), 3.0)
	draw_line(Vector2(5, -2), Vector2(12, 5), Color("7a5834"), 3.0)
	draw_line(Vector2(-8, 6), Vector2(-13, -2), Color("7a5834"), 2.4)
	# 切り口
	draw_circle(Vector2(-14, 9), 3.2, Color("c8a878"))
	draw_arc(Vector2(-14, 9), 2.0, 0, TAU, 16, Color("a5855c"), 1.0)
	draw_circle(Vector2(13, -6), 2.6, Color("c8a878"))
	# 残った葉
	for p in [Vector2(-9, -9), Vector2(12, 6), Vector2(-13, -3)]:
		draw_circle(p, 3.4, Color("4a7444"))
		draw_circle(p + Vector2(-1, -1), 2.0, Color("5d8a4e"))

func _draw_stone() -> void:
	_shadow(Vector2(2, 13), 16, 5)
	# 大岩：面ごとの陰影
	var rock := PackedVector2Array([
		Vector2(-15, 10), Vector2(-12, -6), Vector2(-3, -14),
		Vector2(8, -12), Vector2(15, -3), Vector2(13, 10), Vector2(-2, 13)])
	draw_colored_polygon(rock, Color("83847a"))
	# 明るい上面
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -6), Vector2(-3, -14), Vector2(8, -12), Vector2(4, -4), Vector2(-6, -3)]),
		Color("a9aa9e"))
	# 暗い右面
	draw_colored_polygon(PackedVector2Array([
		Vector2(8, -12), Vector2(15, -3), Vector2(13, 10), Vector2(4, 8), Vector2(4, -4)]),
		Color("6d6e64"))
	# ひびと苔
	draw_line(Vector2(-6, -3), Vector2(-2, 4), Color("55564e"), 1.6)
	draw_line(Vector2(-2, 4), Vector2(3, 8), Color("55564e"), 1.4)
	draw_line(Vector2(-9, -8), Vector2(-3, -12), Color("c4c5b8"), 2.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed()
	for i in range(7):
		draw_circle(Vector2(rng.randf_range(-12, 10), rng.randf_range(2, 11)), rng.randf_range(1.4, 2.6), Color("5f7350"))
	# 手前の小石
	draw_colored_polygon(PackedVector2Array([
		Vector2(8, 14), Vector2(11, 8), Vector2(16, 9), Vector2(16, 14)]), Color("96978c"))

func _draw_grass() -> void:
	_shadow(Vector2(0, 13), 13, 3.6)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed()
	# 束になった長い草
	for i in range(17):
		var bx := rng.randf_range(-11, 11)
		var h := rng.randf_range(15, 25)
		var lean := bx * 0.55 + rng.randf_range(-2, 2)
		var col: Color = [Color("a9bc5e"), Color("c2cd76"), Color("8fa653"), Color("d1d983")][i % 4]
		var mid := Vector2(bx + lean * 0.4, 13 - h * 0.6)
		var tip := Vector2(bx + lean, 13 - h)
		draw_line(Vector2(bx, 13), mid, col.darkened(0.12), 2.6)
		draw_line(mid, tip, col, 1.8)
	# 穂
	for i in range(5):
		var p := Vector2(rng.randf_range(-10, 10), rng.randf_range(-13, -6))
		draw_line(p + Vector2(0, 5), p, Color("d9c27a"), 2.2)
		draw_circle(p, 1.7, Color("e3d08c"))

func _draw_clay() -> void:
	_shadow(Vector2(1, 13), 15, 4.5)
	# 湿った粘土の山（層状）
	draw_colored_polygon(PackedVector2Array([
		Vector2(-15, 12), Vector2(-11, 0), Vector2(-3, -7), Vector2(7, -6),
		Vector2(14, 2), Vector2(15, 12)]), Color("9c6248"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-11, 0), Vector2(-3, -7), Vector2(7, -6), Vector2(9, 0), Vector2(-4, 2)]),
		Color("b57a58"))
	draw_line(Vector2(-12, 6), Vector2(13, 5), Color("7e4e36"), 2.0)
	draw_line(Vector2(-9, 10), Vector2(12, 9), Color("87553c"), 1.6)
	# 湿り気の光沢と水たまり
	draw_line(Vector2(-6, -4), Vector2(2, -5), Color("d9a37e"), 2.2)
	var pool := PackedVector2Array()
	for i in range(16):
		var a := TAU * float(i) / 16.0
		pool.append(Vector2(9, 13) + Vector2(cos(a) * 7.0, sin(a) * 2.6))
	draw_colored_polygon(pool, Color(0.45, 0.62, 0.68, 0.75))
	draw_line(Vector2(5, 12.4), Vector2(11, 12.4), Color(0.9, 0.96, 0.97, 0.8), 1.4)
	# 掘り跡
	draw_arc(Vector2(-5, 3), 4.5, 0.2, PI - 0.2, 12, Color("6e4230"), 1.8)

func _draw_berries() -> void:
	_shadow(Vector2(1, 13), 14, 4.5)
	# 茂み
	var blobs := [Vector2(-9, 2), Vector2(9, 1), Vector2(0, -8), Vector2(-5, -4), Vector2(6, -5), Vector2(0, 5)]
	for p in blobs:
		draw_circle(p + Vector2(1, 2), 8.5, Color("2f4f33"))
	for p in blobs:
		draw_circle(p, 8.5, Color("42683f"))
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed()
	for i in range(18):
		var p := Vector2(rng.randf_range(-13, 13), rng.randf_range(-14, 8))
		draw_circle(p, rng.randf_range(1.4, 2.4), Color("557f47"))
	# 木の実の房
	for i in range(9):
		var p := Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 8))
		draw_circle(p, 2.7, Color("a94f67"))
		draw_circle(p + Vector2(2.6, 2.2), 2.3, Color("bd6075"))
		draw_circle(p + Vector2(-0.8, -0.9), 0.9, Color("e8b7c2"))

## 古い釘（付録S.2）：地面に落ちた数本の釘。道具なしで拾える。
func _draw_old_nail() -> void:
	_shadow(Vector2(0, 10), 12, 3.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed()
	for i in range(4):
		var start := Vector2(rng.randf_range(-10, 2), rng.randf_range(-2, 8))
		var angle := rng.randf_range(-0.7, 0.7)
		var tip := start + Vector2(cos(angle), sin(angle)) * 13.0
		draw_line(start, tip, Color("7d7f7a"), 2.2)
		draw_line(start + Vector2(0, -0.8), tip + Vector2(0, -0.8),
			Color("b9bcb4"), 1.0)
		# 釘の頭
		var head_dir := Vector2(-sin(angle), cos(angle)) * 3.0
		draw_line(start - head_dir, start + head_dir, Color("5d5f5a"), 2.6)
	# きらりと光る点（見つけやすさのため）
	var sparkle := Vector2(7, -4)
	draw_line(sparkle + Vector2(-4, 0), sparkle + Vector2(4, 0),
		Color(1, 1, 1, 0.85), 1.4)
	draw_line(sparkle + Vector2(0, -4), sparkle + Vector2(0, 4),
		Color(1, 1, 1, 0.85), 1.4)
