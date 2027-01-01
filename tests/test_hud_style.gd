extends SceneTree
## Controller split step 1 (UI): HUD style helpers moved from
## main_controller.gd to scripts/ui/hud_style.gd unchanged.
## Values below are the originals from before the move.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	var panel: StyleBoxFlat = HudStyleScript.panel_style()
	_check(panel.bg_color == Color(0.16, 0.13, 0.09, 0.86), "panel bg unchanged")
	_check(panel.border_color == Color("8a6c48"), "panel border unchanged")
	_check(panel.border_width_left == 2, "panel border width unchanged")
	_check(panel.corner_radius_top_left == 10, "panel corner radius unchanged")
	_check(panel.shadow_size == 6, "panel shadow unchanged")

	var button := Button.new()
	HudStyleScript.style_button(button)
	var normal: StyleBoxFlat = button.get_theme_stylebox("normal")
	_check(normal.bg_color == Color(0.30, 0.24, 0.16, 0.95), "button normal bg unchanged")
	_check(button.get_theme_color("font_color") == Color("f0e6cf"), "button font colour unchanged")
	_check(button.get_theme_font_size("font_size") == 14, "button font size unchanged")
	button.free()

	var label := Label.new()
	HudStyleScript.style_label(label)
	_check(label.get_theme_font_size("font_size") == 14, "label default size unchanged")
	_check(label.get_theme_color("font_color") == Color("ece1c8"), "label default colour unchanged")
	label.free()

	if failures.is_empty():
		print("HUD style (controller split step 1) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
