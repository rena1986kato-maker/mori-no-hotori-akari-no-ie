extends SceneTree
## Controller split step 6: the Mira panel text moved from
## main_controller.gd to scripts/ui/mira_panel_text.gd unchanged.
## Expected strings below are the originals from before the move;
## the message lookup here returns each fallback, as the Mira
## system does when data/mira.json has no override.

const MiraPanelTextScript = preload(
	"res://scripts/ui/mira_panel_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(_key: String, fallback: String) -> String:
	return fallback


func _run() -> void:
	# Header with full candidate data.
	var header: Array[String] = MiraPanelTextScript.header_lines(
		_message,
		{"name": "ミラ", "job": "職人", "specialty": "木工"},
		{"place_name": "獣道の入口"}, "お願いを受けている",
		"材料を渡す")
	var header_expected: Array[String] = [
		"移民候補：ミラ", "職業：職人", "得意分野：木工",
		"現在の状態：お願いを受けている（獣道の入口）",
		"次の操作：材料を渡す",
	]
	_check(header == header_expected,
		"Mira panel header text unchanged")

	# Header defaults when candidate data is missing.
	var bare: Array[String] = MiraPanelTextScript.header_lines(
		_message, {}, {}, "まだ現れていない", "待つ")
	_check(bare[0] == "移民候補：ミラ"
		and bare[1] == "職業：職人"
		and bare[2] == "得意分野："
		and bare[3] == "現在の状態：まだ現れていない（獣道の入口）",
		"Mira panel header defaults unchanged")

	# Request rows clamp the current count at the required count.
	_check(MiraPanelTextScript.request_row_text(
		{"name": "木材", "current": 2, "required": 3}) == "木材 2/3",
		"Mira request row text unchanged")
	_check(MiraPanelTextScript.request_row_text(
		{"name": "古い釘", "current": 9, "required": 3})
		== "古い釘 3/3",
		"Mira request row clamps at required")

	# Migration lines for both ready and missing cases.
	var ready: Array[String] = MiraPanelTextScript.migration_lines(
		_message, true, true)
	var ready_expected: Array[String] = ["空き家：あり", "かまど：あり"]
	_check(ready == ready_expected,
		"Mira migration ready lines unchanged")
	var missing: Array[String] = \
		MiraPanelTextScript.migration_lines(_message, false, false)
	var missing_expected: Array[String] = \
		["空き家：まだない", "かまど：まだない"]
	_check(missing == missing_expected,
		"Mira migration missing lines unchanged")
	_check(MiraPanelTextScript.food_warning_line(_message)
		== "食料の注意",
		"Mira food warning line unchanged")

	if failures.is_empty():
		print("Mira panel text (controller split step 6) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
