extends RefCounted
## Mira panel text, extracted from main_controller.gd as step 6
## of the controller split (2027-01-01 review). These are the exact
## lines _refresh_mira_panel used to build inline: the five header
## lines, one line per request row, and the house / stove / food
## lines of the migration check. The caller resolves the message
## lookup, candidate data, state label and next operation from the
## Mira system and passes them in, so nothing on screen changes.
## Buttons stay in the controller.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func header_lines(message: Callable, candidate: Dictionary,
		appearance: Dictionary, state_label: String,
		next_operation: String) -> Array[String]:
	var lines: Array[String] = []
	lines.append("%s：%s" % [_line(message, "panel_title", "移民候補"),
		str(candidate.get("name", "ミラ"))])
	lines.append("職業：%s" % str(candidate.get("job", "職人")))
	lines.append("得意分野：%s" % str(candidate.get("specialty", "")))
	lines.append("現在の状態：%s（%s）" % [state_label,
		str(appearance.get("place_name", "獣道の入口"))])
	lines.append("次の操作：%s" % next_operation)
	return lines


static func request_row_text(row: Dictionary) -> String:
	return "%s %d/%d" % [str(row["name"]),
		mini(int(row["current"]), int(row["required"])),
		int(row["required"])]


static func migration_lines(message: Callable, house_ready: bool,
		stove_ready: bool) -> Array[String]:
	var lines: Array[String] = []
	lines.append(_line(message, "house_ready", "空き家：あり")
		if house_ready
		else _line(message, "house_missing", "空き家：まだない"))
	lines.append(_line(message, "stove_ready", "かまど：あり")
		if stove_ready
		else _line(message, "stove_missing", "かまど：まだない"))
	return lines


static func food_warning_line(message: Callable) -> String:
	return _line(message, "food_warning", "食料の注意")
