extends RefCounted
## Construction list text, extracted from main_controller.gd
## as step 12 of the controller split (2027-01-01 review).
## These are the exact labels _ghost_state_text and
## _refresh_ghost_list used to build inline: the ghost state
## row (priority mark, building name, delivered / waiting /
## carrying state with build percent), the empty-list line,
## the selected finished object's row, and the row button
## labels. The caller resolves the message lookup, delivery
## and missing-material checks and keeps building the rows
## and buttons, so nothing on screen changes.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func ghost_state_text(ghost: Dictionary,
		fully_delivered: bool, has_missing: bool) -> String:
	var prefix := "★" if bool(ghost.get("priority", false)) else "　"
	var state := ""
	if fully_delivered:
		var percent := int(100.0 * float(int(ghost.get("progress_minutes", 0)))
			/ float(maxi(int(ghost.get("build_minutes", 30)), 1)))
		state = "工事中 %d%%" % mini(percent, 100)
	elif has_missing:
		state = "材料待ち"
	else:
		state = "運搬中"
	return "%s%s（%s）" % [prefix, ghost.get("name", "建物"), state]


static func empty_text(message: Callable) -> String:
	return _line(message, "ghost_list_empty", "工事中の設計図はない。")


static func selected_object_text(object_data: Dictionary) -> String:
	return str(object_data.get("name", "家具"))


static func priority_button_text() -> String:
	return "先に作る"


static func cancel_button_text() -> String:
	return "取消"


static func move_button_text() -> String:
	return "移動"


static func demolish_button_text(confirming: bool) -> String:
	return "撤去する" if confirming else "撤去"
