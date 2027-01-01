extends RefCounted
## Immigrant panel text, extracted from main_controller.gd as
## step 7 of the controller split (2027-01-01 review). These are
## the exact lines _immigrant_card_lines used to build inline:
## name / job / specialty, meeting place and text, the request
## summary, and the facility line. The caller resolves the
## message lookup, candidate data, request rows, field-work flag
## and missing facilities from the immigrant system and passes
## them in, so nothing on screen changes. Buttons stay in the
## controller.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func card_lines(message: Callable, candidate_id: String,
		data: Dictionary, request_rows: Array,
		has_field_work: bool,
		missing_facilities: Array[String]) -> Array[String]:
	var lines: Array[String] = []
	lines.append("%s（%s）得意分野：%s" % [
		str(data.get("name", candidate_id)),
		str(data.get("job", "")), str(data.get("specialty", ""))])
	lines.append("出会いの場所：%s" % str(data.get("meeting_place", "")))
	lines.append(str(data.get("meeting_text", "")))
	var request_parts: Array[String] = []
	for row in request_rows:
		request_parts.append("%s×%d" % [str(row["name"]),
			int(row["required"])])
	if has_field_work:
		request_parts.append(str(data.get("request", {}).get(
			"field_work_note", "現地作業（半日）")))
	if not request_parts.is_empty():
		lines.append("お願い：" + "、".join(request_parts))
	if missing_facilities.is_empty():
		lines.append(_line(message, "facility_ready",
			"移住条件は揃っている。"))
	else:
		lines.append(_line(message, "facility_missing",
			"移住条件がまだ足りない：%s")
			% "、".join(missing_facilities))
	return lines


static func request_row_text(row: Dictionary) -> String:
	return "%s %d/%d" % [str(row["name"]),
		mini(int(row["current"]), int(row["required"])),
		int(row["required"])]
