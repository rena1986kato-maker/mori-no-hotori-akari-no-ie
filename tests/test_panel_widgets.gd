extends SceneTree
## Controller split step 3: the five panels' label builders and the
## three button builders moved from main_controller.gd to
## scripts/ui/panel_widgets.gd unchanged. Values below are the
## originals from before the move (default size 13 here; the mira
## delegate keeps its own default of 14).

const PanelWidgetsScript = preload("res://scripts/ui/panel_widgets.gd")

var failures: Array[String] = []
var press_count: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _on_pressed() -> void:
	press_count += 1


func _run() -> void:
	var box := VBoxContainer.new()

	var label: Label = PanelWidgetsScript.add_label(box, "こんにちは")
	_check(label.text == "こんにちは", "label text unchanged")
	_check(label.autowrap_mode == TextServer.AUTOWRAP_WORD_SMART,
		"label autowrap unchanged")
	_check(label.get_theme_font_size("font_size") == 13,
		"label default size 13 unchanged")
	_check(label.get_theme_color("font_color") == Color("ece1c8"),
		"label default color unchanged")
	_check(label.get_parent() == box, "label added to the panel box")

	var big: Label = PanelWidgetsScript.add_label(box, "見出し", 14,
		Color("f5d9a0"))
	_check(big.get_theme_font_size("font_size") == 14,
		"label explicit size kept")
	_check(big.get_theme_color("font_color") == Color("f5d9a0"),
		"label explicit color kept")

	var button: Button = PanelWidgetsScript.add_button(box, "迎える",
		Callable(self, "_on_pressed"))
	_check(button.text == "迎える", "button text unchanged")
	_check(not button.disabled, "button enabled by default as before")
	_check(button.get_parent() == box, "button added to the panel box")
	button.pressed.emit()
	_check(press_count == 1, "button press reaches the action")

	var disabled: Button = PanelWidgetsScript.add_button(box, "まだ",
		Callable(self, "_on_pressed"), true)
	_check(disabled.disabled, "button disabled flag kept")

	_check(box.get_child_count() == 4, "all widgets in the box in order")

	if failures.is_empty():
		print("Panel widgets (controller split step 3) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
