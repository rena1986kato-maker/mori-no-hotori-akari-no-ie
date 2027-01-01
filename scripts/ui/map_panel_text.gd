extends RefCounted
## Map panel text, extracted from main_controller.gd as step 10
## of the controller split (2027-01-01 review). These are the
## exact labels _refresh_map_panel used to build inline: node
## labels with the selected-field mark, signpost frontier
## actions, far-gather buttons, the exploration button and
## queued area-order rows with their deferred note. The caller
## resolves the message lookups, display names, item names,
## danger and preparation from the area and exploration
## systems and passes them in, and keeps building the buttons
## and labels, so nothing on screen changes.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func node_label(display_name: String,
		selected: bool) -> String:
	if selected:
		return "★" + display_name
	return display_name


static func frontier_action_text(message: Callable,
		kind: String, from_name: String,
		to_name: String) -> String:
	return "道標：%s → %s：%s" % [from_name, to_name,
		_line(message, "survey_button", "道を調べる")
			if kind == "survey"
			else _line(message, "visit_button", "行ってみる")]


static func far_gather_text(message: Callable,
		field_name: String, item_name: String,
		remaining: int, danger: bool) -> String:
	var text := _line(message, "far_gather_button",
		"%sで%sを採る（残り%d）") % [field_name, item_name,
		remaining]
	if danger:
		text += "（危険：灯りがないとゆっくり）"
	return text


static func explore_text(message: Callable,
		field_name: String, danger: int, missing: Array,
		missing_text: String) -> String:
	var text := _line(message, "button",
		"%sを探索する（危険度%d）") % [field_name, danger]
	if not missing.is_empty():
		text += "（足りない備え：%s）" % missing_text
	return text


static func order_row_text(area_message: Callable,
		exploration_message: Callable, order: Dictionary,
		to_name: String, item_name: String) -> String:
	var kind := str(order.get("kind", ""))
	var label_text := _line(area_message, "survey_button",
		"道を調べる") if kind == "survey" \
		else _line(area_message, "visit_button", "行ってみる")
	if kind == "explore":
		label_text = _line(exploration_message, "order_row",
			"探索：%s（危険度%d）") % [to_name,
			int(order.get("danger", 0))]
	elif kind == "gather":
		label_text = _line(area_message,
			"far_gather_order_row",
			"遠出採取：%s・%s×%d") % [to_name, item_name,
			int(order.get("quantity", 0))]
	var deferred_text := ""
	if bool(order.get("deferred", false)):
		deferred_text = _line(exploration_message,
			"deferred_" + str(order.get(
				"deferred_reason", "evening")),
			_line(area_message, "deferred_evening",
				"18:00までに戻れないため、明日に持ち越す。"))
	return "指示中：%s%s" % [label_text, deferred_text]
