extends RefCounted

var fullness: float = 100.0
var energy: float = 100.0
var body_temperature: float = 80.0
var sleeping: bool = false
# Appendix R: recovery depends on where the resident actually is.
var sleep_quality: float = 1.0
var warm_fallback: bool = false
var _config: Dictionary = {}
var _last_eat_absolute_minute: int = -1
var _last_hunger_warning_day: int = -1
var _meal_marks: Dictionary = {}
var _sleep_until_energy_recovery: bool = false

func configure(config: Dictionary) -> void:
	_config = config.duplicate(true)
	var start: Dictionary = _config.get("start", {})
	fullness = float(start.get("fullness", 100.0))
	energy = float(start.get("energy", 100.0))
	body_temperature = float(start.get("body_temperature", 80.0))

func advance(game_minutes: int, absolute_start_minute: int, is_working: bool, indoors: bool, near_fire: bool, cold_multiplier: float = 1.0) -> void:
	var rates: Dictionary = _config.get("rates_per_game_hour", {})
	for offset in range(maxi(game_minutes, 0)):
		var absolute_minute := absolute_start_minute + offset
		var minute_of_day := posmod(absolute_minute, 1440)
		if sleeping:
			energy += float(rates.get("energy_gain_sleeping", 15.0)) * sleep_quality / 60.0
		else:
			fullness -= float(rates.get("fullness_loss_awake", 6.0)) / 60.0
			var energy_rate := float(rates.get("energy_loss_working", 5.0)) if is_working else float(rates.get("energy_loss_living", 2.0))
			energy -= energy_rate / 60.0
		if warm_fallback:
			# R.1: cannot reach fire or indoors; recover here at half.
			body_temperature += float(rates.get("body_temperature_gain_indoors", 10.0)) * 0.5 / 60.0
		elif indoors:
			body_temperature += float(rates.get("body_temperature_gain_indoors", 10.0)) / 60.0
		elif near_fire:
			body_temperature += float(rates.get("body_temperature_gain_near_fire", 20.0)) / 60.0
		elif minute_of_day >= 1110 or minute_of_day < 330:
			body_temperature -= float(rates.get("body_temperature_loss_spring_night", 4.0)) * cold_multiplier / 60.0
		fullness = clampf(fullness, 0.0, 100.0)
		energy = clampf(energy, 0.0, 100.0)
		body_temperature = clampf(body_temperature, 0.0, 100.0)

func choose_action(day_index: int, minute_of_day: int, food_count: int, indoors: bool, near_fire: bool) -> String:
	var thresholds: Dictionary = _config.get("thresholds", {})
	if sleeping:
		# R.1: wake at 6:00, or once energy is back to the wake level
		# (a daytime nap ends there too).
		if energy >= float(_config.get("wake_energy", 90.0)):
			return "wake"
		if not _sleep_until_energy_recovery and minute_of_day >= 360 and minute_of_day < 1320:
			return "wake"
		return ""
	if energy <= float(thresholds.get("sleep", 25.0)) \
			or ((minute_of_day >= 1320 or minute_of_day < 360)
				and energy < float(_config.get("wake_energy", 90.0))):
		return "sleep"
	var slot := _meal_slot(minute_of_day)
	var absolute_minute := day_index * 1440 + minute_of_day
	var slot_key := "%d_%s" % [day_index, slot]
	var is_meal_time := not slot.is_empty() and not bool(_meal_marks.get(slot_key, false))
	var is_hungry := fullness <= float(thresholds.get("eat", 40.0))
	if food_count > 0 and (is_hungry or is_meal_time) and absolute_minute != _last_eat_absolute_minute:
		return "eat"
	if fullness <= float(thresholds.get("hunger_warning", 10.0)) and food_count <= 0 and _last_hunger_warning_day != day_index:
		_last_hunger_warning_day = day_index
		return "hungry"
	# R.1: head for fire/indoors first; recovery starts on arrival,
	# so the wish to warm up does not require already being there.
	if body_temperature <= float(thresholds.get("warm", 35.0)):
		return "warm"
	return ""

func eat(day_index: int, minute_of_day: int) -> void:
	fullness = minf(100.0, fullness + float(_config.get("meal_recovery", 35.0)))
	_last_eat_absolute_minute = day_index * 1440 + minute_of_day
	var slot := _meal_slot(minute_of_day)
	if not slot.is_empty():
		_meal_marks["%d_%s" % [day_index, slot]] = true

func begin_sleep(daytime_recovery: bool = false) -> void:
	sleeping = true
	_sleep_until_energy_recovery = daytime_recovery

func wake_up() -> void:
	sleeping = false
	_sleep_until_energy_recovery = false

## Full state for saves (spec appendix M.4 "residents"), including the
## meal marks so a loaded resident does not eat the same meal twice.
func get_state() -> Dictionary:
	return {
		"fullness": fullness,
		"energy": energy,
		"body_temperature": body_temperature,
		"sleeping": sleeping,
		"last_eat_absolute_minute": _last_eat_absolute_minute,
		"last_hunger_warning_day": _last_hunger_warning_day,
		"meal_marks": _meal_marks.duplicate(true),
		"sleep_until_energy_recovery": _sleep_until_energy_recovery,
		"sleep_quality": sleep_quality,
		"warm_fallback": warm_fallback,
	}

func apply_state(state: Dictionary) -> void:
	fullness = clampf(float(state.get("fullness", fullness)), 0.0, 100.0)
	energy = clampf(float(state.get("energy", energy)), 0.0, 100.0)
	body_temperature = clampf(float(state.get("body_temperature", body_temperature)), 0.0, 100.0)
	sleeping = bool(state.get("sleeping", false))
	_last_eat_absolute_minute = int(state.get("last_eat_absolute_minute", -1))
	_last_hunger_warning_day = int(state.get("last_hunger_warning_day", -1))
	var marks = state.get("meal_marks", {})
	_meal_marks = marks.duplicate(true) if marks is Dictionary else {}
	_sleep_until_energy_recovery = bool(state.get("sleep_until_energy_recovery", false))
	sleep_quality = float(state.get("sleep_quality", 1.0))
	warm_fallback = bool(state.get("warm_fallback", false))

func _meal_slot(minute_of_day: int) -> String:
	for window in _config.get("meal_windows", []):
		if minute_of_day >= int(window.get("start", 0)) and minute_of_day < int(window.get("end", 0)):
			return str(window.get("id", ""))
	return ""
