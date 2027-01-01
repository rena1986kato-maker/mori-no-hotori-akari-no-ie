extends SceneTree
## Controller split step 13: the status display text moved
## from main_controller.gd to scripts/ui/status_text.gd
## unchanged. Expected strings below are the originals from
## before the move; the message lookup here returns each
## fallback.

const StatusTextScript = preload(
	"res://scripts/ui/status_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(key: String, fallback: String) -> String:
	return fallback


func _run() -> void:
	# Weather line, with and without the evening forecast.
	_check(StatusTextScript.weather_text(_message, "晴れ", false, "雨")
		== "天気：晴れ", "status weather unchanged")
	_check(StatusTextScript.weather_text(_message, "晴れ", true, "雨")
		== "天気：晴れ　明日の天気：雨", "status forecast unchanged")

	# Clock label: speed wording and view name.
	_check(StatusTextScript.clock_text(
		"天気：晴れ", "1年目 春 3日", "09:00", false, false, true, "")
		== "天気：晴れ　1年目 春 3日　09:00\n通常速度　｜　表示: 拠点",
		"status clock unchanged")
	_check(StatusTextScript.clock_text(
		"天気：雨", "1年目 春 3日", "18:00", true, true, false, "獣道")
		== "天気：雨　1年目 春 3日　18:00\n停止中　｜　表示: 獣道",
		"status clock paused unchanged")
	_check(StatusTextScript.clock_text(
		"天気：雨", "1年目 春 3日", "18:00", false, true, true, "")
		== "天気：雨　1年目 春 3日　18:00\n早送り ×3　｜　表示: 拠点",
		"status clock fast unchanged")

	# Needs label: rounding and current-action wording.
	_check(StatusTextScript.needs_text(
		80.4, 65.6, 36.6, false, {}, {}, false)
		== "満腹 80　体力 66　体温 37\nいま: 休憩中",
		"status needs idle unchanged")
	_check(StatusTextScript.needs_text(
		80.0, 65.0, 36.0, true, {}, {}, true)
		== "満腹 80　体力 65　体温 36\nいま: 睡眠中",
		"status needs sleeping unchanged")
	_check(StatusTextScript.needs_text(80.0, 65.0, 36.0, false,
		{"kind": "sleep", "phase": "moving"}, {}, true)
		== "満腹 80　体力 65　体温 36\nいま: 寝床へ移動中",
		"status needs to bed unchanged")
	_check(StatusTextScript.needs_text(80.0, 65.0, 36.0, false,
		{"kind": "eat", "phase": "moving"}, {}, true)
		== "満腹 80　体力 65　体温 36\nいま: 食事へ移動中",
		"status needs to food unchanged")
	_check(StatusTextScript.needs_text(80.0, 65.0, 36.0, false,
		{"kind": "warm", "phase": "moving"}, {}, true)
		== "満腹 80　体力 65　体温 36\nいま: 暖を取りに移動中",
		"status needs to warmth unchanged")
	_check(StatusTextScript.needs_text(80.0, 65.0, 36.0, false,
		{"kind": "warm", "phase": "doing"}, {}, false)
		== "満腹 80　体力 65　体温 36\nいま: 暖まっている",
		"status needs warming unchanged")
	_check(StatusTextScript.needs_text(80.0, 65.0, 36.0, false,
		{}, {"label": "散歩中"}, true)
		== "満腹 80　体力 65　体温 36\nいま: 散歩中",
		"status needs leisure unchanged")
	_check(StatusTextScript.needs_text(80.0, 65.0, 36.0, false,
		{}, {}, true)
		== "満腹 80　体力 65　体温 36\nいま: 移動・作業中",
		"status needs moving unchanged")

	# Mini window title.
	_check(StatusTextScript.mini_title_text(true, "")
		== "小窓: 拠点（クリックで入れ替え）",
		"status mini base unchanged")
	_check(StatusTextScript.mini_title_text(false, "獣道")
		== "小窓: 獣道（クリックで入れ替え）",
		"status mini field unchanged")

	if failures.is_empty():
		print("Status text (controller split step 13) "
			+ "tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
