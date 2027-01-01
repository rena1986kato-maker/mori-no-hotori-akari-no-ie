extends RefCounted
## Status display text, extracted from main_controller.gd
## as step 13 of the controller split (2027-01-01 review).
## These are the exact labels _update_clock_display,
## _update_needs_display and _update_mini_title used to
## build inline: the weather line with the evening
## forecast, the clock label (date, time, speed, view),
## the needs label with the current-action wording, and
## the mini window title. The caller resolves the message
## lookup, weather names, clock values and focus names,
## so nothing on screen changes.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func weather_text(message: Callable, today_name: String,
		show_forecast: bool, tomorrow_name: String) -> String:
	var text := _line(message, "weather_today", "天気：%s") % today_name
	if show_forecast:
		text += "　" + _line(message,
			"weather_forecast", "明日の天気：%s") % tomorrow_name
	return text


static func clock_text(weather: String, date: String, time: String,
		paused: bool, fast_forward: bool, main_is_base: bool,
		field_name: String) -> String:
	return "%s　%s　%s\n%s　｜　表示: %s" % [
		weather,
		date,
		time,
		"停止中" if paused else ("早送り ×3" if fast_forward else "通常速度"),
		"拠点" if main_is_base else field_name
	]


static func needs_text(fullness: float, energy: float,
		body_temperature: float, sleeping: bool,
		life_action: Dictionary, leisure_action: Dictionary,
		is_moving: bool) -> String:
	var life_text: String = str({"sleep": "寝床へ移動中", "eat": "食事へ移動中", "warm": "暖を取りに移動中"}.get(
		str(life_action.get("kind", "")), ""))
	var action_text: String = "睡眠中" if sleeping else (
		life_text if not life_action.is_empty() and str(life_action.get("phase", "")) == "moving"
		else ("暖まっている" if str(life_action.get("kind", "")) == "warm"
		else (str(leisure_action.get("label", "休憩中")) if not leisure_action.is_empty()
		else ("移動・作業中" if is_moving else "休憩中"))))
	return "満腹 %d　体力 %d　体温 %d\nいま: %s" % [
		roundi(fullness), roundi(energy), roundi(body_temperature), action_text
	]


static func mini_title_text(mini_is_base: bool,
		field_name: String) -> String:
	return "小窓: %s（クリックで入れ替え）" % ("拠点" if mini_is_base else field_name)
