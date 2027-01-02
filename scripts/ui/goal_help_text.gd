extends RefCounted
## Goal card and help panel text, extracted from
## main_controller.gd as step 14 of the controller split
## (2027-01-01 review). These are the exact strings
## _refresh_goal_card and _build_help_panel used to build
## inline: the goal label with its material counts, the
## all-done label, and the help heading, section titles,
## lines and goal-card toggle. The caller resolves goal
## names, item names and counts, so nothing on screen
## changes.


static func goal_text(goal_name: String, rows: Array) -> String:
	var parts: PackedStringArray = []
	for row in rows:
		parts.append("%s %d/%d" % [str(row.get("name", "")),
			int(row.get("have", 0)), int(row.get("need", 0))])
	return "目標：%s\n%s" % [goal_name, "　".join(parts)]


static func goal_done_text(all_done_text: String) -> String:
	return "目標：%s" % all_done_text


static func help_heading() -> String:
	return "暮らしの手引き（H／Escで閉じる。時間は止まりません）"


static func help_section_title(title: String) -> String:
	return "■ " + title


static func help_line(line: String) -> String:
	return "　" + line


static func goal_toggle_text() -> String:
	return "目標札を表示する"
