extends Node2D
## Range-drag selection rectangle (spec appendix P.2): shows the
## rectangle plus how many spots / how many items it would order.

var selection_rect: Rect2 = Rect2()
var label_text: String = ""
var active: bool = false


func show_selection(rect: Rect2, text: String) -> void:
	selection_rect = rect
	label_text = text
	active = true
	visible = true
	queue_redraw()


func hide_selection() -> void:
	active = false
	visible = false
	queue_redraw()


func _draw() -> void:
	if not active:
		return
	draw_rect(selection_rect, Color(0.55, 0.85, 0.45, 0.18), true)
	draw_rect(selection_rect, Color(0.75, 0.95, 0.55, 0.9), false, 2.0)
	if label_text.is_empty():
		return
	var font := ThemeDB.fallback_font
	var text_size := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	var origin := selection_rect.position + Vector2(4, -8)
	if origin.y < 20.0:
		origin.y = selection_rect.position.y + 20.0
	draw_rect(Rect2(origin - Vector2(4, 16), text_size + Vector2(8, 22)),
		Color(0.12, 0.09, 0.06, 0.82), true)
	draw_string(font, origin, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
		Color("f5d9a0"))
