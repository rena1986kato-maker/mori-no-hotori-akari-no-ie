extends RefCounted
## Panel label/button builders, extracted from main_controller.gd as
## step 3 of the controller split (2027-01-01 review). The mira,
## immigrant, rita, traveler and defense panels each had their own
## copy of the same label builder (and three of them a button
## builder), differing only in the parent box and the default font
## size. main_controller keeps thin delegates with the old names and
## defaults, so no call site changes and nothing on screen changes.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")


static func add_label(parent: Control, text: String, size: int = 13,
		color: Color = Color("ece1c8")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyleScript.style_label(label, size, color)
	parent.add_child(label)
	return label


static func add_button(parent: Control, text: String, action: Callable,
		disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	HudStyleScript.style_button(button)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
