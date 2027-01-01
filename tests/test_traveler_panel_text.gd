extends SceneTree
## Controller split step 8: the traveler panel text moved from
## main_controller.gd to scripts/ui/traveler_panel_text.gd
## unchanged. Expected strings below are the originals from
## before the move; the message lookup here returns each
## fallback, as the traveler system does when
## data/travelers.json has no override, except staying_status,
## whose real wording takes the name, night and stay length,
## so the lookup returns that shape to check the argument order.

const TravelerPanelTextScript = preload(
	"res://scripts/ui/traveler_panel_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(key: String, fallback: String) -> String:
	if key == "staying_status":
		return "%sは滞在中（%d泊目／全%d泊）。"
	return fallback


func _labels(content: Dictionary) -> Array[String]:
	var labels: Array[String] = []
	for button in content["buttons"]:
		labels.append(str(button["label"]))
	return labels


func _run() -> void:
	var row := {"name": "フィン", "greeting": "歌を聞いてくれないか。"}

	# Waiting: title, greeting, empty status, three choices.
	var waiting: Dictionary = TravelerPanelTextScript.panel_content(
		_message, row, "waiting", 1, 2, false)
	var waiting_lines: Array[String] = [
		"旅人：フィン", "歌を聞いてくれないか。", ""]
	_check(waiting["lines"] == waiting_lines,
		"Traveler waiting lines unchanged")
	var waiting_labels: Array[String] = [
		"迎える（2泊）", "食事だけ", "見送る", "閉じる"]
	_check(_labels(waiting) == waiting_labels,
		"Traveler waiting buttons unchanged")

	# Staying: status line only, just the close button.
	var staying: Dictionary = TravelerPanelTextScript.panel_content(
		_message, row, "staying", 2, 3, false)
	var staying_lines: Array[String] = [
		"旅人：フィン", "歌を聞いてくれないか。",
		"フィンは滞在中（2泊目／全3泊）。"]
	_check(staying["lines"] == staying_lines,
		"Traveler staying lines unchanged")
	var close_only: Array[String] = ["閉じる"]
	_check(_labels(staying) == close_only,
		"Traveler staying buttons unchanged")

	# Departing: bento button, disabled once already given.
	var departing: Dictionary = TravelerPanelTextScript.panel_content(
		_message, row, "departing", 3, 2, true)
	var departing_lines: Array[String] = [
		"旅人：フィン", "歌を聞いてくれないか。",
		"フィンは出発の朝だ。"]
	_check(departing["lines"] == departing_lines,
		"Traveler departing lines unchanged")
	var departing_labels: Array[String] = ["弁当を持たせる", "閉じる"]
	_check(_labels(departing) == departing_labels,
		"Traveler departing buttons unchanged")
	_check(bool(departing["buttons"][0]["disabled"]),
		"Traveler bento button disabled after giving")
	var fresh: Dictionary = TravelerPanelTextScript.panel_content(
		_message, row, "departing", 3, 2, false)
	_check(not bool(fresh["buttons"][0]["disabled"]),
		"Traveler bento button enabled before giving")

	# Unknown phase: title and greeting only, close button only.
	var other: Dictionary = TravelerPanelTextScript.panel_content(
		_message, {}, "", 1, 1, false)
	var other_lines: Array[String] = ["旅人：", ""]
	_check(other["lines"] == other_lines,
		"Traveler default lines unchanged")
	_check(_labels(other) == close_only,
		"Traveler default buttons unchanged")

	if failures.is_empty():
		print("Traveler panel text (controller split step 8) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
