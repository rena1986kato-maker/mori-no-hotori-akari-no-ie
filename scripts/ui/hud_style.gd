extends RefCounted
## HUD style helpers, extracted from main_controller.gd as the first
## step of the controller split (2027-01-01 review: UI first).
## Pure functions with no state; every value is unchanged from the
## originals, and main_controller keeps thin delegates with the old
## names so no call site changes.

static func panel_style() -> StyleBoxFlat:
	# 木の看板のような半透明パネル
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.13, 0.09, 0.86)
	style.border_color = Color("8a6c48")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 3)
	return style

static func button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(6)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 2)
	return style

static func style_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", button_style(Color(0.30, 0.24, 0.16, 0.95), Color("8a6c48")))
	button.add_theme_stylebox_override("hover", button_style(Color(0.42, 0.33, 0.20, 0.98), Color("c9a86a")))
	button.add_theme_stylebox_override("pressed", button_style(Color(0.24, 0.19, 0.12, 0.98), Color("c9a86a")))
	button.add_theme_stylebox_override("disabled", button_style(Color(0.20, 0.18, 0.15, 0.7), Color("5a5148")))
	button.add_theme_color_override("font_color", Color("f0e6cf"))
	button.add_theme_color_override("font_hover_color", Color("fff6dd"))
	button.add_theme_color_override("font_disabled_color", Color("9a9184"))
	button.add_theme_font_size_override("font_size", 14)

static func style_label(label: Label, size: int = 14, color: Color = Color("ece1c8")) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 4)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
