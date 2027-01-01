extends SceneTree
## Controller split step 7: the immigrant card text moved from
## main_controller.gd to scripts/ui/immigrant_panel_text.gd
## unchanged. Expected strings below are the originals from
## before the move; the message lookup here returns each
## fallback, as the immigrant system does when
## data/immigrants.json has no override.

const ImmigrantPanelTextScript = preload(
	"res://scripts/ui/immigrant_panel_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(_key: String, fallback: String) -> String:
	return fallback


func _run() -> void:
	# Full card: request rows, field work, missing facilities.
	var missing: Array[String] = ["空き家", "かまど"]
	var card: Array[String] = ImmigrantPanelTextScript.card_lines(
		_message, "yona",
		{"name": "ヨナ", "job": "行商人見習い", "specialty": "値付け",
			"meeting_place": "獣道の入口",
			"meeting_text": "荷物を抱えて立っている。",
			"request": {"field_work_note": "荷運びを手伝う"}},
		[{"name": "木材", "required": 3},
			{"name": "板材", "required": 2}],
		true, missing)
	var expected: Array[String] = [
		"ヨナ（行商人見習い）得意分野：値付け",
		"出会いの場所：獣道の入口",
		"荷物を抱えて立っている。",
		"お願い：木材×3、板材×2、荷運びを手伝う",
		"移住条件がまだ足りない：空き家、かまど",
	]
	_check(card == expected, "Immigrant card text unchanged")

	# No request and facilities ready: no request line.
	var ready_missing: Array[String] = []
	var ready: Array[String] = ImmigrantPanelTextScript.card_lines(
		_message, "someone", {}, [], false, ready_missing)
	var ready_expected: Array[String] = [
		"someone（）得意分野：", "出会いの場所：", "",
		"移住条件は揃っている。",
	]
	_check(ready == ready_expected,
		"Immigrant card defaults unchanged")

	# Field work without a note uses the default wording.
	var work: Array[String] = ImmigrantPanelTextScript.card_lines(
		_message, "someone", {}, [], true, ready_missing)
	_check(work[3] == "お願い：現地作業（半日）",
		"Immigrant field work default unchanged")

	# Request rows clamp the current count at the required count.
	_check(ImmigrantPanelTextScript.request_row_text(
		{"name": "木材", "current": 2, "required": 3}) == "木材 2/3",
		"Immigrant request row text unchanged")
	_check(ImmigrantPanelTextScript.request_row_text(
		{"name": "木材", "current": 9, "required": 3}) == "木材 3/3",
		"Immigrant request row clamps at required")

	if failures.is_empty():
		print("Immigrant panel text (controller split step 7) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
