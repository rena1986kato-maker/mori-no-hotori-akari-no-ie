extends RefCounted
## Raids and defence as one system (appendix V.3), moved out of
## main_controller.gd in the large-unit controller split
## (2027-01-02): scheduling and shifting around blocked days,
## the omen, tonight's resolution (fence breakage, loot, the
## monster material), automatic fence repair, the ON/OFF
## switch with its toggle, and the defence panel's
## construction, refresh and buttons all live here. Line
## wording still comes from defense_panel_text.gd (split step
## 5); the pure raid logic stays in raid_system.gd. The clock,
## inventory, notifications and the other systems stay in the
## controller, which passes world state in through setup() and
## is called back through Callables. Raid state itself stays
## in the save's raids section, reached through the
## world_extras Callable; the ON/OFF switch stays a global
## setting. Nothing on screen or in the save changes.

const RaidSystemScript = preload(
	"res://scripts/simulation/raid_system.gd")
const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const PanelWidgetsScript = preload(
	"res://scripts/ui/panel_widgets.gd")
const DefensePanelTextScript = preload(
	"res://scripts/ui/defense_panel_text.gd")

var _ctx: Dictionary = {}
var _area_view: Node
var _settler: Node
var _mini_area: Node
var _clock = null
var _seasons = null
var _rita = null
var _needs = null
var _crafting = null
# Pure raid logic (appendix V.3); the controller reaches it
# through its _raids property, as before the split.
var _raids = RaidSystemScript.new()
var _raid_enabled: bool = true
var _raid_toggle: CheckBox
var _defense_panel: PanelContainer
var _defense_panel_box: VBoxContainer
var _defense_panel_text: String = ""


func setup(context: Dictionary) -> void:
	_ctx = context
	_area_view = context["area_view"]
	_settler = context["settler"]
	_mini_area = context["mini_area"]
	_clock = context["clock"]
	_seasons = context["seasons"]
	_rita = context["rita"]
	_needs = context["needs"]
	_crafting = context["crafting"]


func _world_extras_ref() -> Dictionary:
	return (_ctx["world_extras"] as Callable).call()


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _notify(kind: String, text: String,
			actions: Array = []) -> void:
	(_ctx["notify"] as Callable).call(kind, text, actions)


func _refresh_inventory_ui() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _autosave_call(trigger: String) -> void:
	(_ctx["autosave"] as Callable).call(trigger)


func _traveler_state_call() -> Dictionary:
	return (_ctx["traveler_state"] as Callable).call()


func _is_unlocked_call(unlock_id: String) -> bool:
	return bool((_ctx["is_unlocked"] as Callable).call(unlock_id))


func _resident_count_call() -> int:
	return int((_ctx["resident_count"] as Callable).call())


func _accept_immigrants_call() -> bool:
	return bool((_ctx["accept_immigrants"] as Callable).call())


func _weather_state_call() -> Dictionary:
	return (_ctx["weather_state"] as Callable).call()


func _saves_ref():
	return (_ctx["saves"] as Callable).call()


func _refresh_construction_list_call() -> void:
	(_ctx["refresh_construction_list"] as Callable).call()


func _on_recipe_pressed_call(recipe_id: String) -> void:
	(_ctx["on_recipe_pressed"] as Callable).call(recipe_id)


## The raid ON/OFF toggle and the defence panel button in the
## left stack, as they stood in the controller's HUD build.
func build_toggle(stack: VBoxContainer) -> void:
	_raid_toggle = CheckBox.new()
	_raid_toggle.name = "RaidToggle"
	_raid_toggle.text = _raids.message("toggle_label", "襲撃が来る")
	_raid_toggle.tooltip_text = _raids.message("toggle_tooltip",
		"外すと予兆も襲撃もなくなる（全体設定）")
	_raid_toggle.button_pressed = _raid_enabled
	_raid_toggle.toggled.connect(set_raid_enabled)
	stack.add_child(_raid_toggle)
	var defense_button := Button.new()
	defense_button.name = "DefensePanelButton"
	defense_button.text = _raids.message("panel_button",
		"備えを見る（防衛値）")
	HudStyleScript.style_button(defense_button)
	defense_button.pressed.connect(open_defense_panel)
	stack.add_child(defense_button)


# --- Raids (appendix V.3, V.5 step 2) ---

## Raid state, normalized in place. Old saves without the
## section read as "next raid not set yet" (V.5); it is then
## scheduled from the current day, never in spring of year 1.
func _raid_state() -> Dictionary:
	var state = _world_extras_ref().get("raids", {})
	if not state is Dictionary:
		state = {}
		_world_extras_ref()["raids"] = state
	for key in ["next_day", "omen_for_day", "resolved_day",
			"firewood_warned_day", "repair_notice_day"]:
		if not state.has(key):
			state[key] = -1
	for key in ["threat", "raid_count"]:
		if not state.has(key):
			state[key] = 0
	if not state.get("broken_fences") is Array:
		state["broken_fences"] = []
	if not state.get("report_pending") is Dictionary:
		state["report_pending"] = {}
	if not state.get("last_result") is Dictionary:
		state["last_result"] = {}
	return state


func get_raid_state() -> Dictionary:
	return _raid_state().duplicate(true)


func is_raid_enabled() -> bool:
	return _raid_enabled


## Raid ON/OFF is a global setting (V.3/V.5). While OFF there
## is no omen and no raid, and the next raid day does not
## advance; turning it back on reschedules into the future so
## a raid never lands without its omen.
func set_raid_enabled(enabled: bool) -> void:
	_raid_enabled = enabled
	if is_instance_valid(_raid_toggle):
		_raid_toggle.set_pressed_no_signal(enabled)
	var settings: Dictionary = _saves_ref().load_settings()
	settings["raid_enabled"] = enabled
	_saves_ref().save_settings(settings)
	if enabled:
		var state := _raid_state()
		if int(state["next_day"]) <= _clock.total_day_index:
			state["next_day"] = -1
			_ensure_raid_schedule()
	_refresh_defense_panel()


func _ward_lamp_known() -> bool:
	var learned: Dictionary = _traveler_state_call().get("learned", {})
	return bool(learned.get("ward_lamp", false)) \
		or _is_unlocked_call("winter_handwork")


func _object_kind_count(kind: String) -> int:
	var count := 0
	for object_data in _area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) == kind:
			count += 1
	return count


## Whether fences and gates (with water and rock) close the
## base in (appendix E): flood fill from the map edge must not
## reach the hut. The gate tile itself counts as closed for
## monsters while residents walk through it.
func fence_enclosed() -> bool:
	var barrier: Dictionary = {}
	for object_data in _area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) in ["fence", "gate"]:
			var anchor: Array = object_data.get("anchor", [0, 0])
			barrier[Vector2i(int(anchor[0]), int(anchor[1]))] = true
	if barrier.is_empty():
		return false
	var target := Vector2i(39, 29)
	var buildings: Array = _area_view.get_building_snapshot()
	if not buildings.is_empty():
		var anchor_data: Array = buildings[0].get("anchor", [36, 27])
		target = Vector2i(int(anchor_data[0]) + 2,
			int(anchor_data[1]) + 2)
	return _area_view.fence_encloses(barrier, target)


## Defence context from the current base (part 2 section 8.3).
## Firewood is wood beyond the reserve; the solo path (no new
## immigrants accepted, one resident) boosts equipment x1.5.
func defense_context() -> Dictionary:
	var reserve: Dictionary = _world_extras_ref().get("reserve_settings", {})
	var firewood_item := str(_raids.defense_config.get(
		"campfire_firewood_item", "wood"))
	var learned: Dictionary = _traveler_state_call().get("learned", {})
	return {
		"fence_count": _object_kind_count("fence"),
		"fence_enclosed": fence_enclosed(),
		"campfire_present": _object_kind_count("campfire") > 0,
		"firewood_available": int(_inventory().get(firewood_item, 0))
			- int(reserve.get(firewood_item, 0)),
		"ward_lamp_count": _object_kind_count("ward_lamp"),
		"watchtower_present": _object_kind_count("watchtower") > 0,
		"residents": _resident_count_call(),
		"dog_present": bool(learned.get("dog_present", false)),
		"solo_path": not _accept_immigrants_call() and _resident_count_call() <= 1,
	}


func defense_breakdown() -> Dictionary:
	return _raids.defense_breakdown(defense_context())


func _raid_wealth() -> int:
	var wealth := _resident_count_call() * 10
	for item_id in _inventory():
		wealth += int(_inventory()[item_id])
	return wealth


## Days a raid must not land on: storm, the lantern night,
## Rita's visit day and a traveler's arrival day (V.3). The
## raid shifts to a later day instead.
func _raid_day_blocked(day: int) -> bool:
	var seed_value := int(_weather_state_call()["seed"])
	if _seasons.weather_for_day(seed_value, day) == "storm":
		return true
	var event: Dictionary = _seasons.event_for_day(day)
	if str(event.get("id", "")) == "lantern_night":
		return true
	if _rita.is_visit_day(day):
		return true
	var travelers := _traveler_state_call()
	if int(travelers.get("next_visit_day", -1)) == day:
		return true
	var current: Dictionary = travelers.get("current", {})
	if not current.is_empty() \
			and int(current.get("arrival_day", -1)) == day:
		return true
	return false


func _shift_raid_day(day: int) -> int:
	var shifted := day
	for attempt in range(21):
		if not _raid_day_blocked(shifted):
			return shifted
		shifted += 1
	return shifted


## Schedule the next raid if none is set. Nothing is scheduled
## in spring of year 1; the first raid lands in summer with
## threat 1, later raids follow the season interval (V.3).
func _ensure_raid_schedule() -> void:
	var state := _raid_state()
	if int(state["next_day"]) >= 0:
		return
	var today: int = _clock.total_day_index
	var cal: Dictionary = _seasons.calendar(today)
	if int(cal["year"]) == 1 and str(cal["season_id"]) == "spring":
		return
	var seed_value := int(_weather_state_call()["seed"])
	var candidate: int
	if int(state["raid_count"]) <= 0 and today < 56:
		candidate = maxi(_raids.first_raid_day(seed_value), today + 2)
	else:
		candidate = today + _raids.interval_days(seed_value,
			int(state["raid_count"]), int(cal["year"]),
			str(cal["season_id"]))
	state["next_day"] = _shift_raid_day(candidate)
	state["omen_for_day"] = -1


func _schedule_after_raid(raid_day: int) -> void:
	var state := _raid_state()
	var cal: Dictionary = _seasons.calendar(raid_day)
	var seed_value := int(_weather_state_call()["seed"])
	var candidate := raid_day + _raids.interval_days(seed_value,
		int(state["raid_count"]), int(cal["year"]),
		str(cal["season_id"]))
	state["next_day"] = _shift_raid_day(candidate)
	state["omen_for_day"] = -1
	state["threat"] = 0


## Omen the evening before, the raid itself in the small
## hours, the report at 6:00, and fence repair from the next
## morning (V.3). Called as time advances.
func check_raid_events() -> void:
	_advance_fence_repair()
	if not _raid_enabled:
		return
	_ensure_raid_schedule()
	var state := _raid_state()
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	var next_day := int(state["next_day"])
	if next_day < 0:
		return
	# A blocked day (storm, lantern night, a visit) shifts the
	# raid instead of cancelling it.
	if next_day <= today + 1 and _raid_day_blocked(next_day) \
			and int(state["resolved_day"]) != next_day:
		state["next_day"] = _shift_raid_day(next_day + 1)
		next_day = int(state["next_day"])
	# Omen at 18:00 the day before, with the defence panel one
	# click away; threat is fixed here so it cannot re-roll.
	if next_day == today + 1 and minute >= _raids.omen_minute() \
			and int(state["omen_for_day"]) != next_day:
		state["omen_for_day"] = next_day
		var cal: Dictionary = _seasons.calendar(next_day)
		state["threat"] = _raids.threat_for(
			int(_weather_state_call()["seed"]), int(state["raid_count"]),
			int(cal["year"]), str(cal["season_id"]), _raid_wealth())
		_notify("important",
			_raids.message("omen",
				"森の様子がおかしい。今夜、魔物が近づくかもしれない。"),
			[{"kind": "defense_panel"}])
		_settler.show_bubble(_raids.message("omen_bubble",
			"森の様子がおかしい…今夜は気をつけよう。"))
		var context := defense_context()
		if bool(context["campfire_present"]) \
				and float(defense_breakdown()["campfire"]) <= 0.0 \
				and int(state["firewood_warned_day"]) != today:
			state["firewood_warned_day"] = today
			_notify("info", _raids.message("firewood_short",
				"焚き火を夜通し焚く薪が足りない。"))
	# The raid itself, 0:00-4:00 on the scheduled day.
	if next_day == today and int(state["resolved_day"]) != today \
			and minute >= _raids.raid_minute(
				int(_weather_state_call()["seed"]),
				int(state["raid_count"])):
		_resolve_raid(today)
	# Morning report at 6:00.
	var report: Dictionary = state.get("report_pending", {})
	if not report.is_empty() and today >= int(report.get("day", 0)) \
			and minute >= _raids.report_minute():
		state["report_pending"] = {}
		_notify("important", str(report.get("text", "")))
	if is_defense_panel_visible():
		_refresh_defense_panel()


## Resolve tonight's raid: defence against threat, damage
## limited to fences and stock, monster material on a full
## defence, autosave right after (V.3).
func _resolve_raid(today: int) -> void:
	var state := _raid_state()
	if int(state["threat"]) <= 0:
		var cal: Dictionary = _seasons.calendar(today)
		state["threat"] = _raids.threat_for(
			int(_weather_state_call()["seed"]), int(state["raid_count"]),
			int(cal["year"]), str(cal["season_id"]), _raid_wealth())
	var threat := int(state["threat"])
	var context := defense_context()
	var breakdown := _raids.defense_breakdown(context)
	var outcome := _raids.outcome_for(
		float(breakdown["total"]), threat)
	# Firewood for the all-night fire, and the watchtower
	# watch leaves residents a little tired (section 8.3).
	if float(breakdown["campfire"]) > 0.0:
		var firewood_item := str(_raids.defense_config.get(
			"campfire_firewood_item", "wood"))
		_inventory()[firewood_item] = maxi(
			int(_inventory().get(firewood_item, 0))
			- int(_raids.defense_config.get(
				"campfire_firewood_count", 2)), 0)
	if bool(context["watchtower_present"]):
		_needs.energy = clampf(_needs.energy
			- float(_raids.defense_config.get(
				"watchtower_energy_cost", 5.0)), 0.0, 100.0)
	# Broken fences are removed and remembered for repair.
	var broken := _raids.fences_broken_for(outcome,
		int(context["fence_count"]))
	var broken_now := 0
	if broken > 0:
		var fences: Array = []
		for object_data in _area_view.get_object_snapshot():
			if str(object_data.get("kind", "")) == "fence":
				fences.append(object_data)
		# Deterministic choice: the fences nearest the hut go
		# first, so a reload cannot pick different ones.
		fences.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var aa: Array = a.get("anchor", [0, 0])
			var bb: Array = b.get("anchor", [0, 0])
			return str(a.get("id", "")) < str(b.get("id", "")) \
				if int(aa[0]) + int(aa[1]) == int(bb[0]) + int(bb[1]) \
				else int(aa[0]) + int(aa[1]) < int(bb[0]) + int(bb[1]))
		for index in range(mini(broken, fences.size())):
			var removed: Dictionary = _area_view.remove_object(
				str(fences[index].get("id", "")))
			if not removed.is_empty():
				broken_now += 1
				(state["broken_fences"] as Array).append({
					"anchor": removed.get("anchor", [0, 0]),
					"broken_day": today,
					"repair_finish_abs_minute": -1,
					"repair_paid": false,
				})
		if is_instance_valid(_mini_area):
			_mini_area.sync_state_from(_area_view)
	# Loot: a skirmish that broke a fence takes no food; with
	# no fence it takes food instead (section 8.4).
	var loot: Dictionary = {}
	if outcome == "damage" or (outcome == "skirmish" and broken_now == 0):
		loot = _raids.loot_for(outcome, _inventory(),
			_world_extras_ref().get("reserve_settings", {}))
		for item_id in loot:
			_inventory()[item_id] = maxi(
				int(_inventory().get(item_id, 0)) - int(loot[item_id]), 0)
	var loot_total := 0
	for item_id in loot:
		loot_total += int(loot[item_id])
	if outcome == "full":
		var material := str(_raids.outcome_config.get(
			"monster_material_item", "monster_material"))
		_inventory()[material] = int(_inventory().get(material, 0)) \
			+ int(_raids.outcome_config.get(
				"monster_material_count", 1))
		_settler.show_bubble(_raids.message("full_bubble", "追い払った！"))
	var text := ""
	match outcome:
		"full":
			text = _raids.message("full_report",
				"昨夜の襲撃は追い払った。被害はない。")
		"skirmish":
			if broken_now > 0:
				text = _raids.message("skirmish_fence_report",
					"昨夜、小競り合いがあった。柵が%dか所壊れた。") \
					% broken_now
			elif loot_total > 0:
				text = _raids.message("skirmish_food_report",
					"昨夜、小競り合いがあった。食料を%d個持っていかれた。") \
					% loot_total
			else:
				text = _raids.message("skirmish_report",
					"昨夜、小競り合いがあったが、大きな被害はない。")
		"damage":
			text = _raids.message("damage_report",
				"昨夜、襲撃の被害があった。柵の破損%dか所、奪われた品%d個。") \
				% [broken_now, loot_total]
	if loot_total > 0:
		var parts: Array[String] = []
		for item_id in loot:
			parts.append("%s×%d" % [_raids.item_name(str(item_id)),
				int(loot[item_id])])
		text += _raids.message("loot_detail", "奪われた品：%s") \
			% "、".join(parts)
	state["resolved_day"] = today
	state["raid_count"] = int(state["raid_count"]) + 1
	state["last_result"] = {
		"day": today, "threat": threat,
		"defense": float(breakdown["total"]), "outcome": outcome,
		"fences_broken": broken_now, "loot": loot,
	}
	state["report_pending"] = {"day": today, "text": text}
	_schedule_after_raid(today)
	_refresh_inventory_ui()
	_refresh_construction_list_call()
	_autosave_call("raid_end")


## Broken fences are repaired automatically from the next
## morning when materials are at hand (reserve excluded);
## without materials a shortage notice says so once a day.
## Repair runs even while raids are OFF.
func _advance_fence_repair() -> void:
	var state := _raid_state()
	var broken: Array = state.get("broken_fences", [])
	if broken.is_empty():
		return
	var today: int = _clock.total_day_index
	var abs_minute: int = today * 1440 + _clock.minute_of_day
	var reserve: Dictionary = _world_extras_ref().get("reserve_settings", {})
	var changed := false
	for entry in broken.duplicate():
		if today <= int(entry.get("broken_day", today)):
			continue
		if not bool(entry.get("repair_paid", false)):
			if _clock.minute_of_day < _raids.repair_start_minute():
				continue
			var costs := _raids.repair_costs()
			var affordable := true
			for item_id in costs:
				if int(_inventory().get(str(item_id), 0)) \
						- int(reserve.get(str(item_id), 0)) \
						< int(costs[item_id]):
					affordable = false
			if not affordable:
				if int(state["repair_notice_day"]) != today:
					state["repair_notice_day"] = today
					_notify("shortage",
						_raids.message("repair_shortage",
							"壊れた柵を直す材料が足りない。"))
				continue
			for item_id in costs:
				_inventory()[item_id] = int(_inventory()[item_id]) \
					- int(costs[item_id])
			entry["repair_paid"] = true
			entry["repair_finish_abs_minute"] = abs_minute \
				+ _raids.repair_minutes()
			changed = true
			_notify("info", _raids.message("repair_started",
				"壊れた柵の修理を始めた。"))
		if int(entry.get("repair_finish_abs_minute", -1)) >= 0 \
				and abs_minute >= int(entry["repair_finish_abs_minute"]):
			var anchor_data: Array = entry.get("anchor", [0, 0])
			var anchor := Vector2i(int(anchor_data[0]),
				int(anchor_data[1]))
			if _area_view.place_object(
					_crafting.get_recipe("fence"), anchor):
				broken.erase(entry)
				changed = true
				_notify("info",
					_raids.message("repair_done", "壊れた柵を修理した。"))
				if is_instance_valid(_mini_area):
					_mini_area.sync_state_from(_area_view)
	if changed:
		_refresh_inventory_ui()


# --- Defence panel (V.3): breakdown and guidance ---

func _build_defense_panel(canvas: CanvasLayer) -> void:
	_defense_panel = PanelContainer.new()
	_defense_panel.name = "DefensePanel"
	_defense_panel.position = Vector2(420, 60)
	_defense_panel.custom_minimum_size = Vector2(440, 0)
	_defense_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_defense_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	_defense_panel.visible = false
	canvas.add_child(_defense_panel)
	_defense_panel_box = VBoxContainer.new()
	_defense_panel_box.add_theme_constant_override("separation", 6)
	_defense_panel.add_child(_defense_panel_box)


func open_defense_panel() -> void:
	_defense_panel.visible = true
	_refresh_defense_panel()


func close_defense_panel() -> void:
	_defense_panel.visible = false


func is_defense_panel_visible() -> bool:
	return is_instance_valid(_defense_panel) and _defense_panel.visible


func defense_panel_text() -> String:
	return _defense_panel_text


# Panel label/button builders live in scripts/ui/panel_widgets.gd
# (controller split step 3). Delegates keep old names and defaults.
func _defense_panel_label(text: String, size: int = 13) -> void:
	PanelWidgetsScript.add_label(_defense_panel_box, text, size)


func _refresh_defense_panel() -> void:
	if not is_instance_valid(_defense_panel_box):
		return
	for child in _defense_panel_box.get_children():
		child.queue_free()
	var context := defense_context()
	var lines: Array[String] = DefensePanelTextScript.panel_lines(
		_raids.message, _raid_enabled, _raid_state(), context,
		_raids.defense_breakdown(context))
	_defense_panel_text = "\n".join(lines)
	for line in lines:
		_defense_panel_label(line, 15 if line == lines[0] else 13)
	var fence_button := Button.new()
	fence_button.name = "DefenseMakeFenceButton"
	fence_button.text = _raids.message("make_fence_button", "柵を作る")
	HudStyleScript.style_button(fence_button)
	fence_button.pressed.connect(func() -> void:
		close_defense_panel()
		_on_recipe_pressed_call("fence"))
	_defense_panel_box.add_child(fence_button)
	var lamp_button := Button.new()
	lamp_button.name = "DefenseMakeWardLampButton"
	lamp_button.text = _raids.message("make_ward_lamp_button",
		"魔除けの灯りを作る")
	HudStyleScript.style_button(lamp_button)
	lamp_button.pressed.connect(func() -> void:
		close_defense_panel()
		_on_recipe_pressed_call("ward_lamp"))
	_defense_panel_box.add_child(lamp_button)
	var close_button := Button.new()
	close_button.name = "DefenseCloseButton"
	close_button.text = _raids.message("close_button", "閉じる")
	HudStyleScript.style_button(close_button)
	close_button.pressed.connect(close_defense_panel)
	_defense_panel_box.add_child(close_button)
