extends Node2D
## 設置物マーカー。猟師小屋・焚き火・かまど・貯蔵箱・寝床・ベッドを
## 質感と陰影のある絵で描く。猟師小屋はユーザー生成の素材画像（屋根修理前後で切替）。
## 焚き火の炎と煙突の煙はアニメーションする。

const HUT_BROKEN: Texture2D = preload("res://assets/buildings/hut_broken.png")
const HUT_REPAIRED: Texture2D = preload("res://assets/buildings/hut_repaired.png")

var object_data: Dictionary = {}
var tile_size: int = 32
var _time: float = 0.0

func configure(data: Dictionary, map_tile_size: int) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	object_data = data
	tile_size = map_tile_size
	_time = float(absi(hash(str(data.get("id", "")))) % 100) / 10.0
	queue_redraw()

func update_data(key: String, value: Variant) -> void:
	object_data[key] = value
	queue_redraw()

func _process(delta: float) -> void:
	var kind := str(object_data.get("kind", ""))
	if kind in ["campfire", "stove", "hut"]:
		_time += delta
		queue_redraw()

func _footprint() -> Vector2:
	var size_data: Array = object_data.get("footprint", [2, 1])
	return Vector2(size_data[0] * tile_size, size_data[1] * tile_size)

func _shadow(rect: Rect2) -> void:
	draw_rect(Rect2(rect.position + Vector2(4, 5), rect.size), Color(0.07, 0.11, 0.07, 0.30))

func _draw() -> void:
	match str(object_data.get("kind", "")):
		"hut":
			_draw_hut()
		"campfire":
			_draw_campfire()
		"stove":
			_draw_stove()
		"storage_box":
			_draw_storage_box()
		"grass_bed":
			_draw_grass_bed()
		"bed":
			_draw_bed()
		"fence":
			_draw_fence(false)
		"gate":
			_draw_fence(true)
		"watchtower":
			_draw_watchtower()
		"ward_lamp":
			_draw_ward_lamp()
		_:
			var fp := _footprint()
			_shadow(Rect2(Vector2(2, 2), fp - Vector2(4, 4)))
			draw_rect(Rect2(Vector2(2, 2), fp - Vector2(4, 4)), Color("8b6a48"))

# ---------- 猟師小屋 ----------

func _draw_hut() -> void:
	var fp := _footprint()
	var repaired := bool(object_data.get("roof_repaired", false))
	var texture: Texture2D = HUT_REPAIRED if repaired else HUT_BROKEN
	if texture != null:
		# 足元の影
		var shadow := PackedVector2Array()
		for i in range(24):
			var a := TAU * float(i) / 24.0
			shadow.append(Vector2(fp.x * 0.5, fp.y + 2) + Vector2(cos(a) * fp.x * 0.54, sin(a) * 13.0))
		draw_colored_polygon(shadow, Color(0.07, 0.11, 0.07, 0.32))
		# フットプリント（6×5タイル）より少し大きく、底辺を揃える
		var width := fp.x + 30.0
		var height := width * float(texture.get_height()) / float(texture.get_width())
		var dest := Rect2(Vector2((fp.x - width) * 0.5, fp.y + 8.0 - height), Vector2(width, height))
		draw_texture_rect(texture, dest, false)
		if repaired:
			# 煙突（右上あたり）から煙
			_draw_chimney_smoke(dest.position + Vector2(width * 0.79, height * 0.10))
		return
	_draw_hut_procedural()

func _draw_hut_procedural() -> void:
	var fp := _footprint()
	var ts := float(tile_size)
	var repaired := bool(object_data.get("roof_repaired", false))
	_shadow(Rect2(Vector2.ZERO, fp))
	# 室内の床（板張り）
	var floor_rect := Rect2(Vector2(ts, ts), fp - Vector2(ts * 2, ts * 2))
	draw_rect(floor_rect, Color("9a7f5c"))
	for i in range(1, 8):
		var y := floor_rect.position.y + floor_rect.size.y * float(i) / 8.0
		draw_line(Vector2(floor_rect.position.x, y), Vector2(floor_rect.end.x, y), Color("82684a"), 1.4)
	for i in range(6):
		var x := floor_rect.position.x + floor_rect.size.x * float(i) / 6.0
		draw_line(Vector2(x, floor_rect.position.y), Vector2(x, floor_rect.end.y), Color(0.45, 0.35, 0.24, 0.35), 1.0)
	# 敷物
	var rug := Rect2(floor_rect.position + Vector2(26, 22), floor_rect.size - Vector2(52, 44))
	draw_rect(rug, Color("7d4a3e"))
	draw_rect(rug.grow(-4), Color("8f5a44"))
	draw_rect(rug.grow(-9), Color("75463a"))
	# 室内の小物：机と椅子、棚（見た目のみ）
	var table := Rect2(floor_rect.position + Vector2(14, 16), Vector2(34, 20))
	draw_rect(Rect2(table.position + Vector2(2, 3), table.size), Color(0, 0, 0, 0.25))
	draw_rect(table, Color("7d5a38"))
	draw_rect(table.grow(-3), Color("8f6c44"))
	draw_circle(table.get_center() + Vector2(-6, 0), 4.5, Color("cbbfa4"))
	draw_circle(table.get_center() + Vector2(8, 2), 3.2, Color("a94f67"))
	draw_rect(Rect2(table.position + Vector2(10, table.size.y + 3), Vector2(13, 9)), Color("6b4c2e"))
	var shelf := Rect2(floor_rect.position + Vector2(floor_rect.size.x - 40, 6), Vector2(34, 10))
	draw_rect(shelf, Color("5d4630"))
	for i in range(4):
		var book_color: Color = [Color("a94f67"), Color("5a7a8c"), Color("c2a15c"), Color("6e7d5a")][i]
		draw_rect(Rect2(shelf.position + Vector2(3 + i * 8, 2), Vector2(5, 6)), book_color)
	# 壁（丸太壁：横木の段と影）
	_draw_log_wall(Rect2(Vector2.ZERO, Vector2(fp.x, ts)), repaired)
	_draw_log_wall(Rect2(Vector2(0, fp.y - ts), Vector2(fp.x, ts)), repaired)
	_draw_log_wall(Rect2(Vector2.ZERO, Vector2(ts, fp.y)), repaired)
	_draw_log_wall(Rect2(Vector2(fp.x - ts, 0), Vector2(ts, fp.y)), repaired)
	# 四隅の柱
	for corner in [Vector2.ZERO, Vector2(fp.x - 10, 0), Vector2(0, fp.y - 10), Vector2(fp.x - 10, fp.y - 10)]:
		draw_rect(Rect2(corner, Vector2(10, 10)), Color("4e3b26"))
		draw_rect(Rect2(corner + Vector2(1, 1), Vector2(3, 3)), Color("6b5236"))
	# 屋根：上辺の庇と棟。修理前は穴と崩れた板、修理後は整った板葺き＋苔
	_draw_roof(fp, ts, repaired)
	# 扉（南面中央）
	var door_x := fp.x * 0.5 - ts * 0.5
	var door := Rect2(Vector2(door_x, fp.y - ts), Vector2(ts, ts))
	draw_rect(door, Color("5f4630"))
	for i in range(4):
		var x := door.position.x + 4.0 + float(i) * 7.0
		draw_line(Vector2(x, door.position.y + 2), Vector2(x, door.end.y - 2), Color("4a3624"), 1.6)
	draw_line(door.position + Vector2(2, 6), door.position + Vector2(ts - 2, 6), Color("3e2d1e"), 3.0)
	draw_line(door.position + Vector2(2, ts - 7), door.position + Vector2(ts - 2, ts - 7), Color("3e2d1e"), 3.0)
	draw_circle(door.position + Vector2(ts - 7, ts * 0.55), 2.6, Color("2e2a26"))
	# 扉前の踏み石
	draw_colored_polygon(PackedVector2Array([
		Vector2(door_x + 3, fp.y + 7), Vector2(door_x + 9, fp.y + 1),
		Vector2(door_x + ts - 8, fp.y + 1), Vector2(door_x + ts - 3, fp.y + 7)]), Color("8d8d84"))
	# 窓（暖かい明かり）
	_draw_window(Vector2(ts * 1.15, fp.y - ts * 0.78))
	_draw_window(Vector2(fp.x - ts * 1.65, fp.y - ts * 0.78))
	# 薪の山と樽
	_draw_woodpile(Vector2(fp.x - ts * 0.85, ts * 0.35))
	_draw_barrel(Vector2(ts * 0.32, fp.y - ts * 0.62))
	if repaired:
		_draw_chimney_smoke(Vector2(fp.x - ts * 1.1, ts * 0.1))

func _draw_log_wall(rect: Rect2, repaired: bool) -> void:
	var base := Color("77664e") if repaired else Color("615b4e")
	draw_rect(rect, base)
	var horizontal := rect.size.x >= rect.size.y
	var rows := 4
	for i in range(rows):
		var t := float(i) / float(rows)
		if horizontal:
			var y := rect.position.y + rect.size.y * t
			draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), base.darkened(0.35), 2.0)
			draw_line(Vector2(rect.position.x, y + 2.0), Vector2(rect.end.x, y + 2.0), base.lightened(0.18), 1.4)
		else:
			var x := rect.position.x + rect.size.x * t
			draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), base.darkened(0.35), 2.0)
			draw_line(Vector2(x + 2.0, rect.position.y), Vector2(x + 2.0, rect.end.y), base.lightened(0.18), 1.4)

func _draw_roof(fp: Vector2, ts: float, repaired: bool) -> void:
	# 北側の屋根面（庇）。室内が見えるよう半透明の板葺きにする
	var roof := Rect2(Vector2(-4, -6), Vector2(fp.x + 8, ts * 0.95))
	var shingle := Color(0.36, 0.28, 0.20, 0.92) if repaired else Color(0.30, 0.27, 0.22, 0.92)
	draw_rect(Rect2(roof.position + Vector2(3, 5), roof.size), Color(0.05, 0.07, 0.05, 0.35))
	draw_rect(roof, shingle)
	# 板の段
	for row in range(3):
		var y := roof.position.y + 4.0 + float(row) * 8.0
		draw_line(Vector2(roof.position.x, y), Vector2(roof.end.x, y), shingle.darkened(0.4), 2.0)
		var offset := 10.0 if row % 2 == 0 else 22.0
		var x := roof.position.x + offset
		while x < roof.end.x - 4.0:
			draw_line(Vector2(x, y), Vector2(x, y + 8.0), shingle.darkened(0.3), 1.4)
			x += 24.0
	# 苔
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in range(14):
		var p := roof.position + Vector2(rng.randf_range(6, roof.size.x - 6), rng.randf_range(3, roof.size.y - 4))
		draw_circle(p, rng.randf_range(2.0, 4.5), Color(0.35, 0.48, 0.28, 0.65))
	if repaired:
		# 棟の板と新しい葺き替えの明るい帯
		draw_rect(Rect2(Vector2(-4, -9), Vector2(fp.x + 8, 6)), Color("6b5236"))
		draw_line(Vector2(-4, -9), Vector2(fp.x + 4, -9), Color("8a6c48"), 2.0)
	else:
		# 穴：暗い破れとずれた板、斜めの梁
		var hole := Rect2(Vector2(fp.x * 0.38, -2), Vector2(46, 20))
		draw_rect(hole, Color("241d16"))
		draw_line(hole.position, hole.end, Color("3a2f22"), 3.0)
		draw_line(Vector2(hole.position.x + 6, hole.end.y), Vector2(hole.end.x - 4, hole.position.y + 3), Color("4a3a28"), 2.4)
		for i in range(3):
			var p := hole.position + Vector2(4 + i * 15, 16)
			draw_line(p, p + Vector2(10, 7), Color("57452e"), 3.4)

func _draw_window(pos: Vector2) -> void:
	# 明かりの滲み
	draw_circle(pos + Vector2(8, 8), 17, Color(1.0, 0.78, 0.42, 0.16))
	draw_rect(Rect2(pos - Vector2(2, 2), Vector2(20, 20)), Color("453322"))
	var flicker := 0.92 + 0.08 * sin(_time * 7.0 + pos.x)
	draw_rect(Rect2(pos, Vector2(16, 16)), Color(1.0 * flicker, 0.80 * flicker, 0.45 * flicker))
	draw_line(pos + Vector2(8, 0), pos + Vector2(8, 16), Color("453322"), 2.0)
	draw_line(pos + Vector2(0, 8), pos + Vector2(16, 8), Color("453322"), 2.0)

func _draw_woodpile(pos: Vector2) -> void:
	for row in range(3):
		for i in range(3 - row):
			var c := pos + Vector2(float(i) * 9.0 + float(row) * 4.5, -float(row) * 7.0)
			draw_circle(c, 4.6, Color("8a653c"))
			draw_circle(c, 3.4, Color("c8a878"))
			draw_arc(c, 1.8, 0, TAU, 12, Color("a5855c"), 1.0)

func _draw_barrel(pos: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-7, -9), pos + Vector2(7, -9), pos + Vector2(9, 2),
		pos + Vector2(7, 11), pos + Vector2(-7, 11), pos + Vector2(-9, 2)]), Color("75552f"))
	draw_line(pos + Vector2(-8, -3), pos + Vector2(8, -3), Color("3c3833"), 2.4)
	draw_line(pos + Vector2(-8, 6), pos + Vector2(8, 6), Color("3c3833"), 2.4)
	draw_line(pos + Vector2(-2, -9), pos + Vector2(-3, 11), Color("5f4526"), 1.4)
	draw_line(pos + Vector2(3, -9), pos + Vector2(4, 11), Color("8a653c"), 1.4)

func _draw_chimney_smoke(pos: Vector2) -> void:
	draw_rect(Rect2(pos + Vector2(-5, -4), Vector2(11, 14)), Color("6d6e64"))
	draw_rect(Rect2(pos + Vector2(-6, -7), Vector2(13, 4)), Color("83847a"))
	for i in range(5):
		var phase := fmod(_time * 0.35 + float(i) * 0.2, 1.0)
		var p := pos + Vector2(sin(phase * 5.0 + float(i)) * 4.0 + phase * 9.0, -10.0 - phase * 34.0)
		var r := 3.5 + phase * 7.0
		draw_circle(p, r, Color(0.92, 0.93, 0.94, 0.34 * (1.0 - phase)))

# ---------- 焚き火・かまど ----------

func _flame(center: Vector2, width: float, height: float, color: Color, sway: float) -> void:
	var tip := center + Vector2(sway, -height)
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-width, 0),
		center + Vector2(-width * 0.55, -height * 0.45),
		tip,
		center + Vector2(width * 0.55, -height * 0.45),
		center + Vector2(width, 0)]), color)

func _draw_campfire() -> void:
	var fp := _footprint()
	var c := fp * 0.5 + Vector2(0, 6)
	# 光のグラデーション
	for i in range(4):
		var r := 52.0 - float(i) * 11.0
		var flicker := 0.9 + 0.1 * sin(_time * 9.0 + float(i))
		draw_circle(c + Vector2(0, -4), r, Color(1.0, 0.66, 0.30, 0.055 * flicker))
	# 焼けた地面
	draw_circle(c + Vector2(0, 4), 19, Color("4a3b2c"))
	draw_circle(c + Vector2(0, 4), 14, Color("382c20"))
	# 石の輪
	for i in range(9):
		var a := TAU * float(i) / 9.0
		var p := c + Vector2(cos(a) * 17.0, sin(a) * 10.0 + 4.0)
		draw_circle(p, 4.6, Color("7e7f74"))
		draw_circle(p + Vector2(-1.2, -1.4), 2.6, Color("9c9d92"))
	# 薪
	draw_line(c + Vector2(-11, 7), c + Vector2(9, -2), Color("5d4630"), 5.0)
	draw_line(c + Vector2(11, 7), c + Vector2(-9, -2), Color("6b4c2e"), 5.0)
	draw_circle(c + Vector2(-11, 7), 2.8, Color("c8a878"))
	draw_circle(c + Vector2(11, 7), 2.8, Color("c8a878"))
	# 炎（3層、揺らぎ）
	var sway := sin(_time * 6.3) * 2.6
	var h := 30.0 + sin(_time * 8.1) * 3.5
	_flame(c + Vector2(0, 3), 11.0, h, Color(0.92, 0.42, 0.16, 0.92), sway)
	_flame(c + Vector2(0, 3), 7.6, h * 0.74, Color(0.98, 0.64, 0.22, 0.95), sway * 0.7)
	_flame(c + Vector2(0, 3), 4.2, h * 0.48, Color(1.0, 0.87, 0.48, 0.98), sway * 0.4)
	# 火の粉
	for i in range(7):
		var phase := fmod(_time * (0.5 + float(i % 3) * 0.17) + float(i) * 0.37, 1.0)
		var p := c + Vector2(sin(phase * 9.0 + float(i) * 2.0) * 6.0, -6.0 - phase * 34.0)
		draw_circle(p, 1.5 * (1.0 - phase) + 0.5, Color(1.0, 0.72, 0.32, 0.9 * (1.0 - phase)))
	# 三脚と鍋
	draw_line(c + Vector2(-14, 9), c + Vector2(0, -30), Color("4a3a28"), 2.4)
	draw_line(c + Vector2(14, 9), c + Vector2(0, -30), Color("4a3a28"), 2.4)
	draw_line(Vector2(c.x, c.y - 30), Vector2(c.x, c.y - 20), Color("2e2a26"), 1.8)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-8, -20), c + Vector2(8, -20), c + Vector2(6, -11), c + Vector2(-6, -11)]),
		Color("3c3833"))
	draw_line(c + Vector2(-8, -20), c + Vector2(8, -20), Color("5a554e"), 2.2)

func _draw_stove() -> void:
	var fp := _footprint()
	var rect := Rect2(Vector2(3, 6), fp - Vector2(6, 10))
	_shadow(rect)
	# 石組みの本体
	draw_rect(rect, Color("77766c"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var row_h := 11.0
	var y := rect.position.y
	var row := 0
	while y < rect.end.y - 4.0:
		var x := rect.position.x + (8.0 if row % 2 == 1 else 0.0)
		while x < rect.end.x - 6.0:
			var w := minf(rng.randf_range(13, 19), rect.end.x - x)
			var stone := Rect2(Vector2(x + 1, y + 1), Vector2(w - 2, row_h - 2))
			draw_rect(stone, Color("83847a").lightened(rng.randf_range(-0.06, 0.08)))
			draw_line(stone.position, stone.position + Vector2(stone.size.x, 0), Color("9c9d92"), 1.4)
			x += w
		y += row_h
		row += 1
	# 天板と鍋
	draw_rect(Rect2(Vector2(1, 2), Vector2(fp.x - 2, 7)), Color("5a554e"))
	var pot := fp * Vector2(0.5, 0.0) + Vector2(0, 1)
	draw_colored_polygon(PackedVector2Array([
		pot + Vector2(-10, 2), pot + Vector2(10, 2), pot + Vector2(8, -8), pot + Vector2(-8, -8)]),
		Color("3c3833"))
	draw_line(pot + Vector2(-10, -8), pot + Vector2(10, -8), Color("6b6660"), 2.6)
	# 湯気
	for i in range(3):
		var phase := fmod(_time * 0.45 + float(i) * 0.33, 1.0)
		var p := pot + Vector2(sin(phase * 6.0 + float(i)) * 3.0, -12.0 - phase * 16.0)
		draw_circle(p, 2.4 + phase * 3.0, Color(0.95, 0.96, 0.97, 0.30 * (1.0 - phase)))
	# 焚き口（炎の明かり）
	var mouth := Rect2(Vector2(fp.x * 0.5 - 11, fp.y - 24), Vector2(22, 17))
	draw_rect(mouth.grow(2), Color("4c4b44"))
	draw_rect(mouth, Color("241a12"))
	var sway := sin(_time * 7.0) * 1.6
	_flame(Vector2(mouth.get_center().x, mouth.end.y - 2), 6.5, 13.0 + sin(_time * 9.0) * 1.8,
		Color(0.95, 0.52, 0.20, 0.95), sway)
	_flame(Vector2(mouth.get_center().x, mouth.end.y - 2), 3.6, 8.5,
		Color(1.0, 0.84, 0.46, 0.98), sway * 0.6)
	draw_circle(mouth.get_center(), 20, Color(1.0, 0.64, 0.30, 0.10))

# ---------- 家具 ----------

func _draw_storage_box() -> void:
	var fp := _footprint()
	var rect := Rect2(Vector2(2, 4), fp - Vector2(4, 6))
	_shadow(rect)
	# 本体の板
	draw_rect(rect, Color("806341"))
	for i in range(1, 4):
		var x := rect.position.x + rect.size.x * float(i) / 4.0
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color("64492c"), 1.8)
	# 蓋（少し明るく、木目）
	var lid := Rect2(rect.position - Vector2(1, 3), Vector2(rect.size.x + 2, 9))
	draw_rect(lid, Color("96754e"))
	draw_line(lid.position + Vector2(3, 3), lid.end - Vector2(3, 6), Color("7d5f3a"), 1.4)
	draw_line(lid.position + Vector2(6, 6), lid.end - Vector2(8, 3), Color("7d5f3a"), 1.2)
	# 金具の帯と留め金
	for fx: float in [0.16, 0.84]:
		var x := rect.position.x + rect.size.x * fx
		draw_rect(Rect2(Vector2(x - 2.5, rect.position.y - 3), Vector2(5, rect.size.y + 3)), Color("45413c"))
		draw_circle(Vector2(x, rect.position.y + 4), 1.4, Color("8a857c"))
	draw_rect(Rect2(Vector2(fp.x * 0.5 - 4, rect.position.y + 3), Vector2(8, 9)), Color("57524b"))
	draw_circle(Vector2(fp.x * 0.5, rect.position.y + 8), 2.0, Color("2e2a26"))

func _draw_grass_bed() -> void:
	var fp := _footprint()
	var rect := Rect2(Vector2(2, 3), fp - Vector2(4, 5))
	_shadow(rect)
	draw_rect(rect, Color("9da36e"))
	# 敷き藁の筋
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	for i in range(42):
		var p := rect.position + Vector2(rng.randf_range(2, rect.size.x - 8), rng.randf_range(2, rect.size.y - 3))
		var col: Color = [Color("b3ba7e"), Color("8b925c"), Color("c6c98c")][i % 3]
		draw_line(p, p + Vector2(rng.randf_range(4, 8), rng.randf_range(-1.5, 1.5)), col, 1.6)
	# 毛布
	var blanket := Rect2(rect.position + Vector2(rect.size.x * 0.34, 3), Vector2(rect.size.x * 0.6, rect.size.y - 6))
	draw_rect(blanket, Color("6e7d5a"))
	draw_rect(blanket.grow(-3), Color("7d8c66"))
	draw_line(blanket.position + Vector2(0, 5), blanket.position + Vector2(blanket.size.x, 5), Color("a8b184"), 2.2)
	# 枕代わりの布束
	draw_rect(Rect2(rect.position + Vector2(4, 5), Vector2(13, rect.size.y - 10)), Color("cbbfa4"))
	draw_line(rect.position + Vector2(6, 8), rect.position + Vector2(15, 8), Color("a99a7e"), 1.6)

func _draw_bed() -> void:
	var fp := _footprint()
	var rect := Rect2(Vector2(2, 3), fp - Vector2(4, 5))
	_shadow(rect)
	# 木枠
	draw_rect(rect, Color("6b4c2e"))
	draw_rect(rect.grow(-3), Color("7d5a38"))
	# ヘッドボード
	draw_rect(Rect2(rect.position, Vector2(8, rect.size.y)), Color("5d4630"))
	draw_line(rect.position + Vector2(4, 2), rect.position + Vector2(4, rect.size.y - 2), Color("71563a"), 1.6)
	# マットレスとシーツ
	var mattress := Rect2(rect.position + Vector2(8, 3), Vector2(rect.size.x - 11, rect.size.y - 6))
	draw_rect(mattress, Color("d8cdb4"))
	# 掛け布団（折り返し付き）
	var quilt := Rect2(mattress.position + Vector2(mattress.size.x * 0.30, 0),
		Vector2(mattress.size.x * 0.70, mattress.size.y))
	draw_rect(quilt, Color("7d5a4e"))
	draw_rect(Rect2(quilt.position, Vector2(6, quilt.size.y)), Color("93705f"))
	for i in range(3):
		var x := quilt.position.x + quilt.size.x * float(i + 1) / 4.0
		draw_line(Vector2(x, quilt.position.y + 2), Vector2(x, quilt.end.y - 2), Color("6b4a3e"), 1.4)
	# 枕
	draw_rect(Rect2(mattress.position + Vector2(2, 3), Vector2(12, mattress.size.y - 6)), Color("efe6d2"))
	draw_rect(Rect2(mattress.position + Vector2(2, 3), Vector2(12, mattress.size.y - 6)), Color("c9bda2"), false, 1.4)


# ---------- 襲撃の備え（付録V.3） ----------

func _draw_fence(is_gate: bool) -> void:
	var fp := _footprint()
	_shadow(Rect2(Vector2(2, fp.y - 8), Vector2(fp.x - 4, 6)))
	var wood := Color("7a5a38")
	var dark := Color("5d4226")
	# Two posts and two rails; a gate is lighter with a crossbar.
	for px in [3.0, fp.x - 8.0]:
		draw_rect(Rect2(px, 4, 5, fp.y - 6), dark)
	for py in [9.0, fp.y - 13.0]:
		draw_rect(Rect2(1, py, fp.x - 2, 4),
			Color("a8845a") if is_gate else wood)
	if is_gate:
		draw_line(Vector2(4, 6), Vector2(fp.x - 4, fp.y - 8),
			dark, 3.0)


func _draw_watchtower() -> void:
	var fp := _footprint()
	_shadow(Rect2(Vector2(4, fp.y - 10), Vector2(fp.x - 8, 8)))
	var wood := Color("7a5a38")
	var dark := Color("5d4226")
	# Four legs, a platform and a small roof.
	for px in [fp.x * 0.18, fp.x * 0.74]:
		draw_rect(Rect2(px, fp.y * 0.38, 6, fp.y * 0.58), dark)
	draw_rect(Rect2(fp.x * 0.08, fp.y * 0.30, fp.x * 0.84, 8), wood)
	draw_rect(Rect2(fp.x * 0.08, fp.y * 0.16, fp.x * 0.84, 5), wood)
	var roof := PackedVector2Array([
		Vector2(fp.x * 0.02, fp.y * 0.16),
		Vector2(fp.x * 0.5, 2),
		Vector2(fp.x * 0.98, fp.y * 0.16)])
	draw_colored_polygon(roof, Color("8a4f35"))


func _draw_ward_lamp() -> void:
	var fp := _footprint()
	_shadow(Rect2(Vector2(6, fp.y - 7), Vector2(fp.x - 12, 5)))
	# A post with a warm lamp; the glow marks the ward.
	draw_circle(Vector2(fp.x * 0.5, fp.y * 0.34), fp.x * 0.42,
		Color(1.0, 0.82, 0.45, 0.22))
	draw_rect(Rect2(fp.x * 0.5 - 2, fp.y * 0.34, 4, fp.y * 0.6),
		Color("4c3a26"))
	draw_rect(Rect2(fp.x * 0.5 - 6, fp.y * 0.16, 12, 13),
		Color("3a3f4a"))
	draw_circle(Vector2(fp.x * 0.5, fp.y * 0.16 + 6.5), 4.5,
		Color("ffd98a"))
