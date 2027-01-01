extends RefCounted
## Screen tint and asset inventory (spec appendix W.5 step 1):
## the day/night colour keys that used to be hardcoded in the main
## controller, plus seasonal and weather multipliers, as pure logic
## over data/visuals.json. The main controller owns the
## CanvasModulate nodes and applies the combined tint to both the
## main view and the mini window.

const CONFIG_PATH := "res://data/visuals.json"

var config: Dictionary = {}
var daylight_keys: Array = []
var season_tints: Dictionary = {}
var weather_tints: Dictionary = {}
var asset_inventory: Dictionary = {}


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("色調データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("色調データの形式が正しくない")
		return false
	config = data
	daylight_keys = data.get("daylight_keys", [])
	season_tints = data.get("season_tints", {})
	weather_tints = data.get("weather_tints", {})
	asset_inventory = data.get("asset_inventory", {})
	return not daylight_keys.is_empty()


func _rgb(values: Array, fallback: Color) -> Color:
	if values.size() < 3:
		return fallback
	return Color(float(values[0]), float(values[1]), float(values[2]))


## Time of day (minutes) to colour: golden morning, white noon,
## orange evening, blue night, smoothly interpolated. The keys are
## the values the game already used, moved into data unchanged.
func daylight_color(minute: int) -> Color:
	var clamped := clampi(minute, 0, 1440)
	for i in range(daylight_keys.size() - 1):
		var a: Array = daylight_keys[i]
		var b: Array = daylight_keys[i + 1]
		if clamped >= int(a[0]) and clamped <= int(b[0]):
			var span := float(int(b[0]) - int(a[0]))
			var t := 0.0 if span <= 0.0 else float(clamped - int(a[0])) / span
			# なめらかな補間
			t = t * t * (3.0 - 2.0 * t)
			return _rgb(a[1], Color.WHITE).lerp(_rgb(b[1], Color.WHITE), t)
	return Color.WHITE


func season_tint(season_id: String) -> Color:
	return _rgb(season_tints.get(season_id, []), Color.WHITE)


func weather_tint(weather_id: String) -> Color:
	return _rgb(weather_tints.get(weather_id, []), Color.WHITE)


## Combined screen tint: daylight multiplied by the seasonal and
## weather multipliers, clamped so noon never blows out and night
## never goes fully black. Unknown season / weather ids are white
## (no change), so old saves and new ids stay safe.
func tint(minute: int, season_id: String, weather_id: String) -> Color:
	var base := daylight_color(minute)
	var season := season_tint(season_id)
	var weather := weather_tint(weather_id)
	var limits: Array = config.get("tint_clamp", [0.0, 1.15])
	var low := float(limits[0]) if limits.size() > 0 else 0.0
	var high := float(limits[1]) if limits.size() > 1 else 1.15
	return Color(
		clampf(base.r * season.r * weather.r, low, high),
		clampf(base.g * season.g * weather.g, low, high),
		clampf(base.b * season.b * weather.b, low, high))
