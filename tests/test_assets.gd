extends SceneTree
## ユーザー生成素材（assets/）の読み込み確認。
## リタのシートと荷車は付録T.7の2で表示に接続済み。

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)

func _load_texture(path: String) -> Texture2D:
	var texture: Texture2D = load(path)
	_check(texture != null, "texture loads: " + path)
	return texture

func _run() -> void:
	# キャラクター: 4方向×4コマ、セル48×64のシート
	for path in ["res://assets/characters/gard.png", "res://assets/characters/mira.png", "res://assets/characters/rita.png"]:
		var sheet := _load_texture(path)
		if sheet != null:
			_check(sheet.get_width() == 192 and sheet.get_height() == 256,
				"character sheet is 192x256: " + path)
			var image := sheet.get_image()
			_check(image.get_pixel(0, 0).a < 0.05, "sheet corner is transparent: " + path)

	# リタの荷車
	var cart := _load_texture("res://assets/characters/rita_cart.png")
	if cart != null:
		_check(cart.get_width() > 32 and cart.get_height() > 32,
			"rita cart has usable size")
		_check(cart.get_image().get_pixel(0, 0).a < 0.05,
			"rita cart corner is transparent")

	# 木3種と小屋2種
	for path in [
		"res://assets/trees/tree_broadleaf.png",
		"res://assets/trees/tree_pine.png",
		"res://assets/trees/tree_dead.png",
		"res://assets/buildings/hut_broken.png",
		"res://assets/buildings/hut_repaired.png",
	]:
		var texture := _load_texture(path)
		if texture != null:
			_check(texture.get_width() > 32 and texture.get_height() > 32,
				"texture has usable size: " + path)
			var image := texture.get_image()
			_check(image.get_pixel(0, 0).a < 0.05, "corner is transparent: " + path)

	if _failures == 0:
		print("Asset tests passed")
	quit(1 if _failures > 0 else 0)
