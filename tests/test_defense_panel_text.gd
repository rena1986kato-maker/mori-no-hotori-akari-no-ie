extends SceneTree
## Controller split step 5: the defence panel text moved from
## main_controller.gd to scripts/ui/defense_panel_text.gd unchanged.
## Expected strings below are the originals from before the move;
## the message lookup here returns each fallback, as the raid
## system does when data/raids.json has no override.

const DefensePanelTextScript = preload(
	"res://scripts/ui/defense_panel_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(_key: String, fallback: String) -> String:
	return fallback


func _context() -> Dictionary:
	return {
		"fence_count": 0, "fence_enclosed": false,
		"campfire_present": false, "ward_lamp_count": 0,
		"watchtower_present": false, "residents": 1,
		"dog_present": false, "solo_path": false,
	}


func _run() -> void:
	# Raids OFF and nothing built: every "none" line, no extras.
	var plain: Array[String] = DefensePanelTextScript.panel_lines(
		_message, false, {}, _context(),
		{"campfire": 0.0, "ward_lamp": 0.0, "people": 1.0,
			"total": 1.0})
	var plain_expected: Array[String] = [
		"備え（防衛値）", "襲撃はOFFになっている。", "柵がない。",
		"焚き火がない。", "魔除けの灯りがない。", "見張り台。",
		"住人1人：+1.0", "防衛値の合計：1.0",
	]
	_check(plain == plain_expected,
		"plain defence panel text unchanged")

	# Omen night with everything present, dog, solo path and
	# broken fences: the conditional lines all appear in order.
	var context := _context()
	context.merge({
		"fence_count": 12, "fence_enclosed": true,
		"campfire_present": true, "ward_lamp_count": 2,
		"watchtower_present": true, "residents": 3,
		"dog_present": true, "solo_path": true,
	}, true)
	var state := {
		"omen_for_day": 40, "next_day": 40, "threat": 2,
		"broken_fences": ["f1", "f2"],
	}
	var full: Array[String] = DefensePanelTextScript.panel_lines(
		_message, true, state, context,
		{"campfire": 1.0, "ward_lamp": 2.0, "people": 3.0,
			"total": 9.5})
	var full_expected: Array[String] = [
		"備え（防衛値）", "今夜、脅威度2の襲撃が来そうだ。",
		"柵がある。", "焚き火。", "魔除けの灯り2基：+2.0",
		"見張り台。", "住人3人：+3.0", "犬：+1.0",
		"一人の道：設備の防衛値×1.5", "壊れた柵が2か所ある。",
		"防衛値の合計：9.5",
	]
	_check(full == full_expected,
		"full defence panel text unchanged")

	# No omen yet: the "still far off" line instead.
	var waiting: Array[String] = DefensePanelTextScript.panel_lines(
		_message, true, {"next_day": 50}, _context(),
		{"campfire": 0.0, "ward_lamp": 0.0, "people": 1.0,
			"total": 1.0})
	_check(waiting[1] == "次の襲撃はまだ先のようだ。",
		"waiting defence panel line unchanged")

	if failures.is_empty():
		print("Defence panel text (controller split step 5) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
