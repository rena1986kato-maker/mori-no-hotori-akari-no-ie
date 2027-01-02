extends RefCounted
## The title screen and the save / load flow as one system
## (appendix M), moved out of main_controller.gd in the
## large-unit controller split (2027-01-02): building the
## title screen, starting a new game, loading and saving
## slots, the autosave and its indicator, the save picker,
## and taking / applying the full world snapshot all live
## here.
##
## The controller keeps the world state and passes it in
## through setup(): itself as host, both views' nodes, the
## clock, needs, the shared inventory and harvest-order
## queue, the save system, the other systems' modules and
## logic objects, plus Callables for the world extras, the
## view focus, the pending resource and the refresh / event
## checks the flow triggers. The title layer, game-started
## flag, play time and loading flag live here; the
## controller keeps compatibility properties onto them, so
## call sites and tests are unchanged. Nothing on screen
## or in the save changes.

const SaveSystemScript = preload("res://scripts/save/save_system.gd")
const TitleScreenScript = preload("res://scripts/ui/title_screen.gd")

var _ctx: Dictionary = {}
var _host: Node
var _area_view: Node
var _settler: Node
var _mini_area: Node2D
var _clock = null
var _needs = null
var _saves = null
var _areas = null
var _seasons = null
var _immigrants = null
var _hud = null
var _order_panel = null
var _construction_ui = null
var _resident_autonomy = null
var _rita_trade = null
var _immigrant_ui = null
var _inventory: Dictionary = {}
var _harvest_orders: Array[Dictionary] = []
var _title_layer: CanvasLayer
var _title_screen: Control
var _game_started: bool = false
var _play_seconds: float = 0.0
var _saving_label_remaining: float = 0.0
var _loading: bool = false


func setup(context: Dictionary) -> void:
	_ctx = context
	_host = context["host"]
	_area_view = context["area_view"]
	_settler = context["settler"]
	_mini_area = context["mini_area"]
	_clock = context["clock"]
	_needs = context["needs"]
	_saves = context["saves"]
	_areas = context["areas"]
	_seasons = context["seasons"]
	_immigrants = context["immigrants"]
	_hud = context["hud"]
	_order_panel = context["order_panel"]
	_construction_ui = context["construction_ui"]
	_resident_autonomy = context["resident_autonomy"]
	_rita_trade = context["rita_trade"]
	_immigrant_ui = context["immigrant_ui"]
	_inventory = context["inventory"]
	_harvest_orders = context["harvest_orders"]


static func default_world_extras() -> Dictionary:
	return {
		"weather": {"type": "clear"},
		"reserve_settings": {},
		"unlocks": {},
		"immigrants": {},
		"crops": {},
		"money": {"copper": 30},
		"merchant_rita": {"orders": [], "trade_count": 0},
		"travelers": {},
		"records": {"gallery": [], "today": []},
		"raids": {},
		"exploration": {},
	}


func _build_title_screen() -> void:
	_title_layer = CanvasLayer.new()
	_title_layer.name = "TitleLayer"
	_title_layer.layer = 10
	_host.add_child(_title_layer)
	_title_screen = TitleScreenScript.new()
	_title_screen.name = "TitleScreen"
	_title_layer.add_child(_title_screen)
	_title_screen.new_game_requested.connect(start_new_game)
	_title_screen.load_requested.connect(load_from_slot)
	_title_screen.save_requested.connect(save_to_slot)
	_title_screen.closed.connect(_close_save_picker)
	_title_screen.setup(_saves)
	# Game time does not advance on the title screen (M.1).
	_clock.paused = true
	_settler.movement_paused = true

func is_title_visible() -> bool:
	return is_instance_valid(_title_layer) and _title_layer.visible

func start_new_game() -> void:
	var _world_extras: Dictionary = (_ctx["get_world_extras"] as Callable).call()
	(_ctx["set_area_graph"] as Callable).call(_areas.generate(randi()))
	# Fresh world seed for deterministic weather; unlocks reset
	# (V.1). The first 14 days stay storm-free so the opening
	# goals are never stalled by weather.
	var world_seed := randi()
	for attempt in range(100):
		var calm := true
		for day in range(14):
			if _seasons.weather_for_day(world_seed, day) == "storm":
				calm = false
				break
		if calm:
			break
		world_seed = randi()
	_world_extras["weather"] = {"seed": world_seed, "type": "clear",
		"day": -1, "announced_season_day": -1,
		"announced_event_day": -1, "storm_announced_day": -1}
	_world_extras["unlocks"] = {}
	_world_extras["raids"] = {}
	_world_extras["exploration"] = {}
	(_ctx["_refresh_map_panel"] as Callable).call()
	(_ctx["_update_mini_title"] as Callable).call()
	_game_started = true
	_play_seconds = 0.0
	_title_layer.visible = false
	_clock.paused = false
	_settler.movement_paused = false
	# Autosave right after a new game starts (M.3).
	_hud._goal_index = -1
	_hud._refresh_goal_card(false)
	if _hud._goal_index >= 0 and _hud._goal_index < _hud._goals.goals.size():
		_hud._show_goal_bubble(_hud._goal_index)
	autosave_now("new_game_start")
	(_ctx["_refresh_mira_presence"] as Callable).call()
	(_ctx["_refresh_mira_panel"] as Callable).call()
	(_ctx["_refresh_immigrant_presence"] as Callable).call()
	(_ctx["check_season_events"] as Callable).call()
	(_ctx["check_raid_events"] as Callable).call()
	(_ctx["check_mira_events"] as Callable).call()
	(_ctx["check_rita_events"] as Callable).call()
	(_ctx["check_traveler_events"] as Callable).call()
	(_ctx["set_status_text"] as Callable).call("森のほとりに着いた。素材をクリックして採取を指示しよう。")
	(_ctx["_update_clock_display"] as Callable).call()

func load_from_slot(slot_id: String) -> bool:
	var result: Dictionary = _saves.load_game(slot_id)
	if not bool(result.get("ok", false)):
		var message := "そのスロットは読み込めませんでした。データはそのまま残しています。"
		if str(result.get("error", "")) == "unsupported_version":
			message = "そのスロットは新しい形式（v%d）で、この版では読み込めません。データはそのまま残しています。" % int(result.get("schema_version", 0))
		elif bool(result.get("backup_available", false)):
			message += "「前の保存に戻す」でバックアップから戻せます。"
		_title_screen.set_message(message)
		_title_screen.show_slot_picker("load")
		return false
	_loading = true
	apply_world(result.get("world", {}))
	_loading = false
	_play_seconds = float(result.get("meta", {}).get("play_seconds", 0))
	_game_started = true
	_title_layer.visible = false
	_clock.paused = false
	_settler.movement_paused = false
	_hud._goal_index = -1
	_hud._refresh_goal_card(false)
	# Appearance / replenishment that fell due while away, and a
	# queued Mira order resumes walking (S.1/S.5).
	(_ctx["check_season_events"] as Callable).call()
	(_ctx["check_raid_events"] as Callable).call()
	(_ctx["check_mira_events"] as Callable).call()
	(_ctx["check_rita_events"] as Callable).call()
	(_ctx["check_traveler_events"] as Callable).call()
	(_ctx["_dispatch_mira_action"] as Callable).call()
	(_ctx["set_status_text"] as Callable).call("ロードした。続きをどうぞ。")
	(_ctx["_refresh_inventory"] as Callable).call()
	_order_panel.refresh_list()
	(_ctx["_update_clock_display"] as Callable).call()
	(_ctx["_update_needs_display"] as Callable).call()
	return true

func save_to_slot(slot_id: String) -> bool:
	if _loading:
		return false
	var result: Dictionary = _saves.save_game(slot_id, snapshot_world(),
		{"play_seconds": int(_play_seconds)})
	if bool(result.get("ok", false)):
		_show_saving_indicator()
		_close_save_picker()
		(_ctx["set_status_text"] as Callable).call("セーブした。")
		(_ctx["add_notification"] as Callable).call("info", "セーブした。")
		return true
	_title_screen.set_message("セーブできませんでした。")
	return false

## Autosave (appendix M.3): morning 6:00, important events (immigrant
## move-in, raid end, unlocks - wired as those systems land), and right
## after a new game starts. Never starts while loading (M.3 exception).
func autosave_now(_trigger: String) -> bool:
	if _loading or not _game_started:
		return false
	var result: Dictionary = _saves.save_game(SaveSystemScript.AUTOSAVE_SLOT,
		snapshot_world(), {"play_seconds": int(_play_seconds)})
	if bool(result.get("ok", false)):
		_show_saving_indicator()
		return true
	return false

func _show_saving_indicator() -> void:
	# Small "保存中…" in the corner; play is not stopped (M.3).
	if is_instance_valid(_hud._saving_label):
		_saving_label.visible = true
	_saving_label_remaining = 1.2

func _on_save_pressed() -> void:
	if not _game_started:
		return
	_clock.paused = true
	_settler.movement_paused = true
	_title_layer.visible = true
	_title_screen.set_message("")
	_title_screen.show_slot_picker("save")

func _close_save_picker() -> void:
	_title_layer.visible = false
	if _game_started:
		_clock.paused = false
		_settler.movement_paused = false
		(_ctx["_update_clock_display"] as Callable).call()

## Every world key from data/save_format.json (appendix M.4). Sections
## whose systems are not built yet are carried in _world_extras.
func snapshot_world() -> Dictionary:
	var _world_extras: Dictionary = (_ctx["get_world_extras"] as Callable).call()
	var gard := {
		"id": "gard",
		"x": _settler.position.x,
		"y": _settler.position.y,
	}
	gard.merge(_needs.get_state())
	_resident_autonomy.snapshot_into(gard)
	var world := {
		"clock": {
			"year": _clock.year,
			"season_index": _clock.season_index,
			"day_of_season": _clock.day_of_season,
			"minute_of_day": _clock.minute_of_day,
			"total_day_index": _clock.total_day_index,
		},
		"residents": [gard],
		"buildings": _area_view.get_building_snapshot(),
		"furniture": _area_view.get_object_snapshot(),
		"construction": _construction_ui.snapshot(),
		"inventory": _inventory.duplicate(true),
		"work_orders": {
			"harvest_orders": (_ctx["get_harvest_order_snapshots"] as Callable).call(),
			"next_harvest_order_id": _order_panel.next_order_id(),
			"pending_resource_id": (_ctx["get_pending_resource_id"] as Callable).call(),
		},
		"areas": {
			"resources": _area_view.get_resource_snapshot(),
			"main_focus": (_ctx["get_main_focus"] as Callable).call(),
			"mini_focus": (_ctx["get_mini_focus"] as Callable).call(),
			"graph": (_ctx["_area_state"] as Callable).call().duplicate(true),
			"selected_field": (_ctx["get_selected_field"] as Callable).call(),
			"visited": _areas.ids_in_state((_ctx["_area_state"] as Callable).call(), "visited"),
			"known": _areas.ids_in_state((_ctx["_area_state"] as Callable).call(), "known"),
		},
	}
	(_ctx["_mira_state"] as Callable).call()
	(_ctx["_immigrant_state"] as Callable).call()
	(_ctx["_rita_state"] as Callable).call()
	(_ctx["_raid_state"] as Callable).call()
	(_ctx["_exploration_state"] as Callable).call()
	for key in _world_extras:
		world[key] = _world_extras[key].duplicate(true) \
			if _world_extras[key] is Dictionary or _world_extras[key] is Array \
			else _world_extras[key]
	return world

func apply_world(world: Dictionary) -> void:
	var clock: Dictionary = world.get("clock", {})
	_clock.year = int(clock.get("year", 1))
	_clock.season_index = clampi(int(clock.get("season_index", 0)), 0, 3)
	_clock.day_of_season = int(clock.get("day_of_season", 1))
	_clock.minute_of_day = clampi(int(clock.get("minute_of_day", 360)), 0, 1439)
	_clock.total_day_index = int(clock.get("total_day_index", 0))
	var inventory: Dictionary = world.get("inventory", {})
	for item_id in _inventory:
		_inventory[item_id] = int(inventory.get(item_id, 0))
	# Later-stage sections: keep whatever the save carries, default the rest.
	var _world_extras: Dictionary = default_world_extras()
	(_ctx["set_world_extras"] as Callable).call(_world_extras)
	for key in _world_extras:
		if world.has(key):
			_world_extras[key] = world[key].duplicate(true) \
				if world[key] is Dictionary or world[key] is Array else world[key]
	# Buildings, placed objects and resource amounts (M.4). Older saves
	# without these keys keep the current area as-is.
	var areas: Dictionary = world.get("areas", {}) if world.get("areas") is Dictionary else {}
	if world.has("buildings") or world.has("furniture") or areas.has("resources"):
		_area_view.apply_state_snapshot(
			world.get("buildings", []), world.get("furniture", []),
			areas.get("resources", []))
		if is_instance_valid(_mini_area):
			_mini_area.sync_state_from(area_view)
	# Area graph (U.4): old saves without it read as the initial
	# world; a walk in progress resumes as a queued order.
	(_ctx["set_area_graph"] as Callable).call(_areas.normalize_state(areas.get("graph", {})))
	for area_order in (_ctx["_area_orders"] as Callable).call():
		if str(area_order.get("phase", "")) == "walking":
			area_order["phase"] = "waiting"
	(_ctx["_refresh_map_panel"] as Callable).call()
	(_ctx["_update_mini_title"] as Callable).call()
	if str(areas.get("main_focus", "")) in ["base", "field"] \
			and str(areas.get("mini_focus", "")) in ["base", "field"]:
		(_ctx["set_main_focus"] as Callable).call(str(areas["main_focus"]))
		(_ctx["set_mini_focus"] as Callable).call(str(areas["mini_focus"]))
		(_ctx["_update_mini_title"] as Callable).call()
	var construction: Dictionary = world.get("construction", {}) \
		if world.get("construction") is Dictionary else {}
	_construction_ui.restore(construction)
	var orders: Dictionary = world.get("work_orders", {}) \
		if world.get("work_orders") is Dictionary else {}
	_harvest_orders.clear()
	for entry in orders.get("harvest_orders", []):
		if entry is Dictionary:
			var order: Dictionary = entry.duplicate(true)
			for key in ["id", "quantity", "collected"]:
				order[key] = int(order.get(key, 0))
			if not order.has("kind"):
				order["kind"] = "normal"
			order["urgent"] = bool(order.get("urgent", false))
			_harvest_orders.append(order)
	_order_panel.set_next_order_id(int(orders.get(
		"next_harvest_order_id", _harvest_orders.size() + 1)))
	(_ctx["set_pending_resource_id"] as Callable).call(
		str(orders.get("pending_resource_id", "")))
	_order_panel.clear_notice()
	var residents: Array = world.get("residents", [])
	_settler.stop_moving()
	if not residents.is_empty() and residents[0] is Dictionary:
		var gard: Dictionary = residents[0]
		if gard.has("x") and gard.has("y"):
			_settler.position = Vector2(float(gard["x"]), float(gard["y"]))
		if gard.has("meal_marks") or gard.has("sleeping"):
			_needs.apply_state(gard)
		else:
			# Saves from before the full state: stats only, wake up.
			_needs.fullness = float(gard.get("fullness", _needs.fullness))
			_needs.energy = float(gard.get("energy", _needs.energy))
			_needs.body_temperature = float(gard.get("body_temperature", _needs.body_temperature))
			_needs.wake_up()
	_settler.set_sleeping(_needs.sleeping)
	_resident_autonomy.restore_from(residents)
	# Mira scenario (S.5): old saves without immigrants read as
	# not_appeared; a walk in progress resumes as a queued order.
	var mira_state: Dictionary = (_ctx["_mira_state"] as Callable).call()
	if str(mira_state.get("pending_phase", "")) == "walking":
		mira_state["pending_phase"] = "waiting"
	if int(mira_state.get("stove_completed_day", -1)) < 0 \
			and str(mira_state.get("state", "")) == "not_appeared" \
			and (_ctx["_stove_present"] as Callable).call():
		# Stove built before this state was recorded (old save):
		# treat it as finished before today, so she appears at
		# the next 9:00 at the latest.
		mira_state["stove_completed_day"] = _clock.total_day_index - 1
	if str(mira_state.get("state", "")) == "request" \
			and int(mira_state.get("last_nail_check_day", -1)) < 0:
		mira_state["last_nail_check_day"] = _clock.total_day_index
	(_ctx["_refresh_mira_presence"] as Callable).call()
	(_ctx["_refresh_mira_panel"] as Callable).call()
	# Candidate system (U.4): a walk in progress resumes queued;
	# stay / resident figures are redrawn from the loaded state.
	for candidate_id in _immigrants.candidate_ids():
		var entry: Dictionary = (_ctx["_immigrant_entry"] as Callable).call(candidate_id)
		if str(entry.get("pending_phase", "")) == "walking":
			entry["pending_phase"] = "waiting"
	(_ctx["_sync_immigrant_slots"] as Callable).call()
	(_ctx["_refresh_immigrant_presence"] as Callable).call()
	_immigrant_ui.refresh()
	_order_panel.refresh_list()
	_rita_trade.clear_basket()
	_rita_trade.close_panel()
	(_ctx["_refresh_rita_presence"] as Callable).call()
	_resident_autonomy.sync_reserve_ui()
	(_ctx["_normalize_season_state_on_load"] as Callable).call(world)
	_construction_ui.refresh_recipe_buttons()
	(_ctx["_update_camera_targets"] as Callable).call()
	(_ctx["_update_daylight"] as Callable).call()
	(_ctx["_update_clock_display"] as Callable).call()
