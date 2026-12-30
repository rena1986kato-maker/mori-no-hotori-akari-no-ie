extends Node2D
## 森の縁の陰影、川の流れ・岸の泡、装飾の針葉樹を描く環境レイヤー。
## ゲームプレイには影響しない純粋な見た目の層。装飾の木はユーザー生成の素材画像を使う。

const TREE_BROADLEAF: Texture2D = preload("res://assets/trees/tree_broadleaf.png")
const TREE_PINE: Texture2D = preload("res://assets/trees/tree_pine.png")
const TREE_DEAD: Texture2D = preload("res://assets/trees/tree_dead.png")

var _tile_types: Array[String] = []
var _map_width: int = 0
var _map_height: int = 0
var _tile_size: int = 32
var _time: float = 0.0
var _redraw_accum: float = 0.0

func setup(tile_types: Array[String], map_width: int, map_height: int, tile_size: int) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_tile_types = tile_types
	_map_width = map_width
	_map_height = map_height
	_tile_size = tile_size
	queue_redraw()

func _process(delta: float) -> void:
	_time += delta
	_redraw_accum += delta
	if _redraw_accum >= 0.12:
		_redraw_accum = 0.0
		queue_redraw()

func _type_at(x: int, y: int) -> String:
	if x < 0 or y < 0 or x >= _map_width or y >= _map_height:
		return ""
	return _tile_types[y * _map_width + x]

func _hash(x: int, y: int, salt: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	return absi(h)

func _draw() -> void:
	if _tile_types.is_empty():
		return
	var ts := float(_tile_size)
	for y in range(_map_height):
		for x in range(_map_width):
			var t := _type_at(x, y)
			var origin := Vector2(x, y) * ts
			_soften_edges(x, y, origin, ts, t)
			if (t == "forest" or t == "dark_forest") and _hash(x, y, 41) % 4 == 0:
				var bush := origin + Vector2(8 + _hash(x, y, 42) % 17, 12 + _hash(x, y, 43) % 14)
				var bush_col := Color(0.20, 0.33, 0.21, 0.55) if t == "forest" else Color(0.15, 0.27, 0.18, 0.55)
				for j in range(4):
					var off := Vector2(float((j * 37 + _hash(x, y, 44)) % 9) - 4.0, float((j * 23) % 7) - 3.0)
					draw_circle(bush + off, 3.4 - float(j) * 0.4, bush_col)
			if t == "river" or t == "shallow":
				_draw_water(x, y, origin, ts, t == "shallow")
			elif t == "forest" or t == "dark_forest":
				_draw_forest_edge(x, y, origin, ts, t == "dark_forest")
				# 装飾の木（素材画像。採取対象の木より小さめに置く）
				if _hash(x, y, 7) % 9 == 0:
					_draw_decor_tree(origin + Vector2(ts * 0.5, ts * 0.85), _hash(x, y, 8), t == "dark_forest")
			elif t == "meadow":
				# 草原にまばらな花と草の房
				var h := _hash(x, y, 11)
				if h % 13 == 0:
					var p := origin + Vector2(6 + h % 20, 8 + (h / 7) % 18)
					var petal: Color = [Color("e8d27a"), Color("e5e0ef"), Color("d98ca6")][h % 3]
					for i in range(5):
						var a := TAU * float(i) / 5.0
						draw_circle(p + Vector2(cos(a), sin(a)) * 2.2, 1.7, petal)
					draw_circle(p, 1.5, Color("c98f2e"))
				elif h % 5 == 0:
					var base := origin + Vector2(5 + h % 22, 24)
					for i in range(-2, 3):
						draw_line(base, base + Vector2(i * 2.4, -7 - absi(i)), Color(0.32, 0.45, 0.24, 0.8), 1.4)

func _draw_water(x: int, y: int, origin: Vector2, ts: float, shallow: bool) -> void:
	# 流れの筋：時間で横に流れるハイライト
	for i in range(3):
		var h := _hash(x, y, 20 + i)
		var speed := 14.0 + float(h % 10)
		var offset := fmod(_time * speed + float(h % 32), 40.0) - 4.0
		var yy := origin.y + 6.0 + float((h / 5) % 20)
		var length := 7.0 + float(h % 9)
		var alpha := 0.16 if shallow else 0.28
		draw_line(Vector2(origin.x + offset, yy), Vector2(origin.x + offset + length, yy), Color(0.85, 0.95, 1.0, alpha), 1.6)
	# 岸の泡：陸と接する辺に白い点線
	var foam := Color(0.95, 0.98, 0.97, 0.55)
	if _type_at(x, y - 1) != "river" and _type_at(x, y - 1) != "shallow":
		for i in range(4):
			var fx := origin.x + 3.0 + float(i) * 8.0 + sin(_time * 2.0 + float(x + i)) * 1.5
			draw_circle(Vector2(fx, origin.y + 2.5), 1.8, foam)
	if _type_at(x, y + 1) != "river" and _type_at(x, y + 1) != "shallow":
		for i in range(4):
			var fx := origin.x + 5.0 + float(i) * 8.0 + cos(_time * 1.7 + float(x + i)) * 1.5
			draw_circle(Vector2(fx, origin.y + ts - 2.5), 1.8, foam)
	# 浅瀬の飛び石
	if shallow and _hash(x, y, 31) % 3 == 0:
		var c := origin + Vector2(ts * 0.5, ts * 0.55)
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(-8, 3), c + Vector2(-5, -3), c + Vector2(3, -5),
			c + Vector2(8, 0), c + Vector2(5, 4)]), Color("8d8d84"))
		draw_line(c + Vector2(-4, -2), c + Vector2(3, -4), Color("b5b5aa"), 1.6)

func _draw_forest_edge(x: int, y: int, origin: Vector2, ts: float, dark: bool) -> void:
	# 開けた場所と接する辺に木陰のグラデーションを落とす
	var shade := Color(0.10, 0.16, 0.10, 0.30 if dark else 0.20)
	var dirs := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	for d in dirs:
		var n := _type_at(x + d.x, y + d.y)
		if n == "meadow" or n == "rock" or n == "":
			var center := origin + Vector2(ts * 0.5, ts * 0.5) + Vector2(d) * ts * 0.32
			for i in range(3):
				var r := ts * (0.52 - float(i) * 0.13)
				draw_circle(center, r, Color(shade.r, shade.g, shade.b, shade.a * (0.35 + float(i) * 0.3)))

func _draw_decor_tree(base: Vector2, h: int, dark: bool) -> void:
	var texture: Texture2D
	if dark:
		texture = TREE_DEAD if h % 3 == 0 else TREE_PINE
	else:
		texture = TREE_PINE if h % 3 == 0 else TREE_BROADLEAF
	if texture == null:
		_draw_pine(base, 0.9)
		return
	var height := 62.0 + float(h % 19)  # 62〜80px
	var width := height * float(texture.get_width()) / float(texture.get_height())
	# 影
	var shadow := PackedVector2Array()
	for i in range(16):
		var a := TAU * float(i) / 16.0
		shadow.append(base + Vector2(2, 1) + Vector2(cos(a) * width * 0.30, sin(a) * 4.0))
	draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.32))
	var tint := Color(0.78, 0.85, 0.80) if dark else Color(0.94, 0.97, 0.94)
	draw_texture_rect(texture, Rect2(base + Vector2(-width * 0.5, -height), Vector2(width, height)), false, tint)

func _draw_pine(base: Vector2, scale_factor: float) -> void:
	# 影
	draw_colored_polygon(PackedVector2Array([
		base + Vector2(-9, 2) * scale_factor, base + Vector2(11, 2) * scale_factor,
		base + Vector2(14, 6) * scale_factor, base + Vector2(-6, 6) * scale_factor]),
		Color(0.08, 0.12, 0.08, 0.30))
	# 幹
	draw_rect(Rect2(base + Vector2(-1.6, -7) * scale_factor, Vector2(3.2, 8) * scale_factor), Color("4c3a28"))
	# 3段の樹冠
	var greens := [Color("2c4a34"), Color("34573c"), Color("3e6544")]
	for i in range(3):
		var w := (13.0 - float(i) * 3.4) * scale_factor
		var top_y := base.y - (26.0 + float(i) * 9.0) * scale_factor
		var bot_y := base.y - (6.0 + float(i) * 9.0) * scale_factor
		draw_colored_polygon(PackedVector2Array([
			Vector2(base.x - w, bot_y), Vector2(base.x, top_y), Vector2(base.x + w, bot_y)]), greens[i])
		# 左側のハイライト
		draw_line(Vector2(base.x - w * 0.55, bot_y - 2.0 * scale_factor),
			Vector2(base.x - 1.0, top_y + 4.0 * scale_factor),
			Color(0.55, 0.72, 0.45, 0.5), 1.6)

const EDGE_COLORS := {
	"meadow": Color("6d8a50"), "forest": Color("4c6a44"), "dark_forest": Color("304a34"),
	"rock": Color("76776c"), "river": Color("466f84"), "shallow": Color("7fa5a8"),
}

func _soften_edges(x: int, y: int, origin: Vector2, ts: float, t: String) -> void:
	# 種類の違うタイルと接する辺に、隣の色を滲ませて境界をぼかす
	var dirs := [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	for d in dirs:
		var n := _type_at(x + d.x, y + d.y)
		if n == "" or n == t or not EDGE_COLORS.has(n):
			continue
		var col: Color = EDGE_COLORS[n]
		var center := origin + Vector2(ts * 0.5, ts * 0.5) + Vector2(d) * ts * 0.42
		for i in range(3):
			var along := (float(i) - 1.0) * ts * 0.3
			var p := center + Vector2(along, 0) if d.x == 0 else center + Vector2(0, along)
			draw_circle(p, ts * 0.30, Color(col.r, col.g, col.b, 0.20))
			draw_circle(p, ts * 0.18, Color(col.r, col.g, col.b, 0.22))
