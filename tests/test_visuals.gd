extends SceneTree
## Appendix W.5 step 1: screen design finishing, minimal slice.
## Daylight keys moved from hardcoded values into data/visuals.json
## unchanged, seasonal and weather multipliers combined on top,
## unknown ids falling back to white, and the main scene applying
## the combined tint to both the main view and the mini window.

const VisualScript = preload("res://scripts/world/visual_system.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.001 and absf(a.g - b.g) < 0.001 \
		and absf(a.b - b.b) < 0.001


func _run() -> void:
	# --- Pure logic: daylight keys keep the old hardcoded values ---
	var visuals = VisualScript.new()
	_check(visuals.load_config(), "visuals.json loads")
	_check(_close(visuals.daylight_color(0), Color(0.34, 0.42, 0.58)),
		"midnight keeps the old night blue")
	_check(_close(visuals.daylight_color(720), Color(1.03, 1.02, 0.98)),
		"noon keeps the old near-white")
	_check(_close(visuals.daylight_color(1080), Color(1.05, 0.72, 0.50)),
		"evening keeps the old orange")
	_check(_close(visuals.daylight_color(1440), visuals.daylight_color(0)),
		"day wraps back to the night colour")
	var morning := visuals.daylight_color(435)
	_check(morning.r > 0.98 and morning.r < 1.04,
		"morning interpolates between the golden and noon keys")

	# --- Seasonal and weather multipliers ---
	var spring_noon := visuals.tint(720, "spring", "clear")
	var winter_noon := visuals.tint(720, "winter", "clear")
	_check(winter_noon.b > spring_noon.b and winter_noon.r < spring_noon.r,
		"winter noon is paler and bluer than spring noon")
	var autumn_noon := visuals.tint(720, "autumn", "clear")
	_check(autumn_noon.r > autumn_noon.b,
		"autumn noon leans amber")
	var storm_noon := visuals.tint(720, "summer", "storm")
	var clear_noon := visuals.tint(720, "summer", "clear")
	_check(storm_noon.r < clear_noon.r and storm_noon.g < clear_noon.g,
		"storm darkens the screen")
	var rain_noon := visuals.tint(720, "spring", "rain")
	_check(rain_noon.b > rain_noon.r, "rain leans blue-grey")
	_check(_close(visuals.tint(720, "unknown_season", "unknown_weather"),
		visuals.daylight_color(720)),
		"unknown season and weather leave the daylight unchanged")
	var night := visuals.tint(0, "winter", "storm")
	_check(night.r > 0.0 and night.b > night.r,
		"winter storm night stays visible, never fully black")
	var bright := visuals.tint(720, "summer", "clear")
	_check(bright.r <= 1.15 and bright.g <= 1.15 and bright.b <= 1.15,
		"combined tint is clamped")

	# --- Asset inventory records what exists and what is missing ---
	var inventory: Dictionary = visuals.asset_inventory
	_check((inventory.get("characters", {}) as Dictionary).has("mira"),
		"inventory lists Mira's sprite")
	_check((inventory.get("missing", []) as Array).size() >= 4,
		"inventory lists the missing asset groups")

	# --- Main scene applies the tint to both views ---
	var packed_scene: PackedScene = load("res://scenes/main.tscn")
	var main = packed_scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	_check(main._canvas_modulate != null, "main view has a tint node")
	_check(main._mini_modulate != null, "mini window has a tint node")
	_check(_close(main._canvas_modulate.color, main._mini_modulate.color),
		"main view and mini window share the tint")
	_check(_close(main._canvas_modulate.color, main._screen_tint()),
		"applied tint matches the computed screen tint")
	_check(_close(main._daylight_color(720), Color(1.03, 1.02, 0.98)),
		"main daylight helper reads the data keys")

	if failures.is_empty():
		print("Visuals (appendix W.5 step 1) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
