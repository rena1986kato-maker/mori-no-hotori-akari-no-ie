extends RefCounted

var minute_of_day: int = 360
var total_day_index: int = 0
var year: int = 1
var season_index: int = 0
var day_of_season: int = 1
var paused: bool = false
var speed_multiplier: float = 1.0
var _fractional_minute: float = 0.0
var _minutes_per_real_second: float = 2.0
var _days_per_season: int = 28

func configure(config: Dictionary) -> void:
	minute_of_day = int(config.get("start_minute", 360))
	_minutes_per_real_second = float(config.get("game_minutes_per_real_second", 2.0))
	_days_per_season = int(config.get("days_per_season", 28))

func advance(real_delta_seconds: float) -> int:
	if paused or real_delta_seconds <= 0.0:
		return 0
	_fractional_minute += real_delta_seconds * _minutes_per_real_second * speed_multiplier
	var count := floori(_fractional_minute)
	_fractional_minute -= count
	advance_game_minutes(count)
	return count

func advance_game_minutes(count: int) -> void:
	for _minute in range(maxi(count, 0)):
		_advance_one_minute()

func _advance_one_minute() -> void:
	minute_of_day += 1
	if minute_of_day < 1440:
		return
	minute_of_day = 0
	total_day_index += 1
	day_of_season += 1
	if day_of_season > _days_per_season:
		day_of_season = 1
		season_index += 1
		if season_index >= 4:
			season_index = 0
			year += 1

func skip_to_morning() -> int:
	var count := 360 - minute_of_day
	if count <= 0:
		count += 1440
	advance_game_minutes(count)
	_fractional_minute = 0.0
	return count

func set_fast_forward(enabled: bool, multiplier: float) -> void:
	speed_multiplier = multiplier if enabled else 1.0

func date_text() -> String:
	var seasons := ["春", "夏", "秋", "冬"]
	return "%d年目 %s %d日目" % [year, seasons[season_index], day_of_season]

func time_text() -> String:
	return "%02d:%02d" % [floori(float(minute_of_day) / 60.0), minute_of_day % 60]

func is_night_at(minute: int) -> bool:
	return minute >= 1110 or minute < 330
