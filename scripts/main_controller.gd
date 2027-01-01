extends Node2D

const CraftingSystem = preload("res://scripts/crafting/crafting_system.gd")
const WorldClockScript = preload("res://scripts/simulation/world_clock.gd")
const NeedSimulationScript = preload("res://scripts/simulation/need_simulation.gd")
const AreaViewScript = preload("res://scripts/world/area_view.gd")
const SettlerScript = preload("res://scripts/actors/settler.gd")
const SaveSystemScript = preload("res://scripts/save/save_system.gd")
const TitleScreenScript = preload("res://scripts/ui/title_screen.gd")
const NotificationListScript = preload("res://scripts/ui/notification_list.gd")
const GoalTrackerScript = preload("res://scripts/ui/goal_tracker.gd")
const RangeSelectionScript = preload("res://scripts/world/range_selection.gd")
const ConstructionSystemScript = preload("res://scripts/construction/construction_system.gd")
const AutonomySystemScript = preload("res://scripts/simulation/autonomy_system.gd")
const MiraSystemScript = preload("res://scripts/simulation/mira_system.gd")
const MiraScript = preload("res://scripts/actors/mira.gd")
const MerchantRitaSystemScript = preload("res://scripts/simulation/merchant_rita_system.gd")
const MerchantRitaScript = preload("res://scripts/actors/merchant_rita.gd")
const TravelerSystemScript = preload("res://scripts/simulation/traveler_system.gd")
const TravelerScript = preload("res://scripts/actors/traveler.gd")
const AreaSystemScript = preload("res://scripts/simulation/area_system.gd")
const ImmigrantSystemScript = preload("res://scripts/simulation/immigrant_system.gd")
const ImmigrantCandidateScript = preload("res://scripts/actors/immigrant_candidate.gd")
const SeasonSystemScript = preload("res://scripts/simulation/season_system.gd")
const RaidSystemScript = preload("res://scripts/simulation/raid_system.gd")
const ExplorationSystemScript = preload("res://scripts/simulation/exploration_system.gd")

@onready var area_view = $AreaView
@onready var settler = $AreaView/Settler
var _status_label: Label
var _inventory_label: Label
var _needs_label: Label
var _clock_label: Label
var _mini_title_label: Label
var _mini_container: SubViewportContainer
var _sleep_skip_button: Button
var _canvas_modulate: CanvasModulate
var _mini_modulate: CanvasModulate
var _main_camera: Camera2D
var _mini_camera: Camera2D
var _mini_area: Node2D
var _mini_settler: Node2D
var _harvest_quantity: SpinBox
var _harvest_target_toggle: CheckBox
var _harvest_urgent_toggle: CheckBox
var _order_messages: Dictionary = {}
var _order_max_quantity: int = 99
var _range_min_drag_pixels: float = 12.0
# Range-drag state (appendix P.2). A press only becomes a range order
# once it moves past the threshold; a small drag stays a click.
var _drag_start_local: Vector2 = Vector2.ZERO
var _drag_current_local: Vector2 = Vector2.ZERO
var _drag_pending: bool = false
var _range_overlay: Node2D
var _harvest_order_list: VBoxContainer
var _harvest_order_notice: Label
var _main_focus: String = "base"
var _mini_focus: String = "field"
var _inventory: Dictionary = {
	"wood": 0,
	"branch": 0,
	"stone": 0,
	"grass": 0,
	"clay": 0,
	"berries": 0,
	"plank": 0,
	"stone_material": 0,
	"torch": 0,
	"old_nail": 0,
	# Trade goods bought from Rita (appendix K/T.2). Shown in the
	# inventory only while at least one is held.
	"soil_potato_seed": 0,
	"greens_seed": 0,
	"pumpkin_seed": 0,
	"akane_root_seed": 0,
	"wheat_seed": 0,
	"beans_seed": 0,
	"salt": 0,
	"sugar": 0,
	"iron_ore": 0,
	"cloth": 0,
	# Traveler thanks / letter gifts (appendix L / T.5).
	"rope": 0,
	"mushroom": 0,
	"herb": 0,
	"medicinal_herb": 0,
	"flower_seed": 0,
	# Seasonal unlock products (appendix V.2).
	"preserved_food": 0,
	"winter_clothes": 0,
	# Raid defence chain (appendix V.3): charcoal and iron for
	# the lantern, monster material from a repelled raid.
	"charcoal": 0,
	"iron_ingot": 0,
	"lantern": 0,
	"monster_material": 0,
	# Exploration finds (appendix V.4).
	"gem_crystal": 0,
}
var _pending_resource_id: String = ""
var _harvest_orders: Array[Dictionary] = []
var _next_harvest_order_id: int = 1
var _pending_placement_recipe_id: String = ""
var _pending_placement_anchor: Vector2i = Vector2i(-1, -1)
# Blueprint ghosts (appendix Q): placed in order, carried to, built,
# and only then turned into real objects. Materials already carried
# sit in each ghost's "delivered" pile, out of the inventory.
var _construction = ConstructionSystemScript.new()
var _ghosts: Array[Dictionary] = []
var _next_ghost_sequence: int = 1
var _selected_ghost_id: String = ""
var _selected_recipe_id: String = ""
# Q.6 step 2: ghost list UI, selected finished object, furniture
# move mode and the two-step demolish confirmation.
var _ghost_list_box: VBoxContainer
var _selected_object_id: String = ""
var _move_object_id: String = ""
var _demolish_confirm_id: String = ""
var _pending_move: Dictionary = {}
var _crafting = CraftingSystem.new()
var _clock = WorldClockScript.new()
var _needs = NeedSimulationScript.new()
var _fast_forward_multiplier: float = 3.0
var _ui_refresh_remaining: float = 0.0
var _last_warm_note_day: int = -1
# Resident autonomy (appendix R): current life action (moving to /
# doing sleep, eat, warm), auto-craft progress and its global switch.
var _autonomy = AutonomySystemScript.new()
var _life_action: Dictionary = {}
var _auto_craft_job: Dictionary = {}
var _auto_craft_enabled: bool = true
var _auto_craft_toggle: CheckBox
# R.5 step 2: leisure action (priority 9), per-resident auto-craft
# switch, reserve (locked material) UI and conversation cooldown.
var _leisure_action: Dictionary = {}
var _leisure_rotation: int = 0
var _last_leisure_bubble_msec: int = -1000000
var _resident_auto_craft: Dictionary = {"gard": true}
var _resident_auto_craft_toggle: CheckBox
var _reserve_spinboxes: Dictionary = {}
var _conversation_last_minute: int = -1
# First immigrant Mira (appendix S, S.5 step 1): scenario state lives
# in _world_extras["immigrants"]["mira"]; nodes mirror her at the
# beast-trail entrance in the main view and the mini window.
var _mira = MiraSystemScript.new()
var _mira_node: Node2D
var _mini_mira_node: Node2D
var _mira_panel: PanelContainer
var _mira_panel_box: VBoxContainer
var _mira_panel_text: String = ""
var _accept_immigrants: bool = true
var _accept_immigrants_toggle: CheckBox
var _mira_cell: Vector2i = Vector2i(39, 75)
# Merchant Rita (appendix K/T.1-T.2): state lives in
# _world_extras["merchant_rita"], money in _world_extras["money"];
# the basket is panel-local and discarded at 18:00 (T.1).
var _rita = MerchantRitaSystemScript.new()
var _rita_node: Node2D
var _mini_rita_node: Node2D
var _rita_panel: PanelContainer
var _rita_panel_box: VBoxContainer
var _rita_panel_text: String = ""
var _rita_basket_buy: Dictionary = {}
var _rita_basket_sell: Dictionary = {}
var _rita_cell: Vector2i = Vector2i(39, 75)
# Travelers (appendix L/T.4-T.5): state in
# _world_extras["travelers"], thanks and letters in records.
var _travelers = TravelerSystemScript.new()
var _traveler_node: Node2D
var _mini_traveler_node: Node2D
var _traveler_panel: PanelContainer
var _traveler_panel_box: VBoxContainer
var _traveler_panel_text: String = ""
var _traveler_cell: Vector2i = Vector2i(39, 75)
# Areas and the mini window (appendix G/U, U.5 step 1): the graph
# state (seed, nodes, edges, selected field, queued signpost
# orders) is saved under world["areas"]["graph"].
var _areas = AreaSystemScript.new()
# Immigrant candidates beyond Mira (appendix U.3): slots and
# candidate states live in
# _world_extras["immigrants"]["candidate_system"]. Drawn nodes
# (no dedicated sprites yet) mirror stay / resident candidates
# in both views, keyed by candidate id.
var _immigrants = ImmigrantSystemScript.new()
var _immigrant_nodes: Dictionary = {}
var _mini_immigrant_nodes: Dictionary = {}
var _immigrant_cells: Dictionary = {}
var _immigrant_panel: PanelContainer
var _immigrant_panel_box: VBoxContainer
var _immigrant_panel_text: String = ""
var _immigrant_panel_house: String = ""
var _area_graph: Dictionary = {}
var _map_panel: PanelContainer
var _map_area: Control
var _map_info_label: Label
var _map_actions_box: VBoxContainer
var _map_panel_text: String = ""
var _saves = SaveSystemScript.new()
var _title_layer: CanvasLayer
var _title_screen: Control
var _game_started: bool = false
var _play_seconds: float = 0.0
var _saving_label: Label
var _saving_label_remaining: float = 0.0
var _loading: bool = false
# HUD visibility (appendix N): panel id -> Control, toggle buttons, and
# the notification list. Visibility is a global setting (M.4), not part
# of a save slot.
var _hud_panels: Dictionary = {}
var _hud_toggle_buttons: Dictionary = {}
var _hud_all_hidden: bool = false
var _notifications = NotificationListScript.new()
var _notification_list_box: VBoxContainer
var _notification_empty_label: Label
# Tutorial goals and help (appendix O): judged from the world state,
# guidance only. Card visibility is a global setting (M.4).
var _goals = GoalTrackerScript.new()
var _goal_card: PanelContainer
var _goal_label: Label
var _goal_index: int = -1
var _goal_bubble_day: Dictionary = {}
var _help_panel: PanelContainer
var _help_goal_toggle: CheckBox
# World-state sections whose systems arrive in later stages (weather,
# immigrants, crops, Rita, travelers, records...). They are saved and
# restored as-is from now on (appendix M.4) so those stages only fill
# them in. Money starts at copper 30 (appendix K).
var _world_extras: Dictionary = _default_world_extras()
# Seasons, weather and unlocks (appendix V.5 step 1): state lives
# in _world_extras["weather"] / ["unlocks"] so saves carry it.
var _seasons = SeasonSystemScript.new()
# Raids (appendix V.3): state in _world_extras["raids"]; the
# ON/OFF switch is a global setting, not part of a save (V.5).
var _raids = RaidSystemScript.new()
# Exploration (appendix V.4): state in _world_extras["exploration"];
# the trip itself rides the area-order queue as kind "explore".
var _exploration = ExplorationSystemScript.new()
var _raid_enabled: bool = true
var _raid_toggle: CheckBox
var _defense_panel: PanelContainer
var _defense_panel_box: VBoxContainer
var _defense_panel_text: String = ""
var _recipe_buttons: Dictionary = {}
var _work_minutes_carry: float = 0.0
var _gather_carry: Dictionary = {}

static func _default_world_extras() -> Dictionary:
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

func _ready() -> void:
	_load_simulation_config()
	_build_world_views()
	_build_hud()
	settler.destination_reached.connect(_on_settler_arrived)
	area_view.state_changed.connect(_on_world_state_changed)
	_refresh_inventory()
	_update_clock_display()
	_update_needs_display()
	_refresh_mira_presence()
	_refresh_mira_panel()
	_refresh_rita_presence()
	_refresh_traveler_presence()
	_refresh_immigrant_presence()
	_build_title_screen()

func _load_simulation_config() -> void:
	var file := FileAccess.open("res://data/simulation.json", FileAccess.READ)
	if file == null:
		push_error("シミュレーション設定を開けない")
		return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("シミュレーション設定の形式が正しくない")
		return
	_clock.configure(data.get("clock", {}))
	_autonomy.load_config()
	_mira.load_config()
	_rita.load_config()
	_travelers.load_config()
	_areas.load_config()
	_immigrants.load_config()
	_seasons.load_config()
	_raids.load_config()
	_exploration.load_config()
	if _area_graph.is_empty():
		_area_graph = _areas.normalize_state({})
	var saved_settings: Dictionary = _saves.load_settings()
	_accept_immigrants = bool(saved_settings.get("accept_immigrants", true))
	_raid_enabled = bool(saved_settings.get("raid_enabled", true))
	_auto_craft_enabled = bool(saved_settings.get("auto_craft_enabled",
		_autonomy.auto_craft.get("enabled_default", true)))
	var saved_by_resident = saved_settings.get("auto_craft_enabled_by_resident", {})
	if saved_by_resident is Dictionary:
		for resident_id in saved_by_resident:
			_resident_auto_craft[str(resident_id)] = bool(saved_by_resident[resident_id])
	var needs_config: Dictionary = (data.get("needs", {}) as Dictionary).duplicate(true)
	# Appendix R is canonical for meal windows and the wake level.
	if not _autonomy.life.is_empty():
		needs_config["meal_windows"] = _autonomy.life.get("meal_windows", needs_config.get("meal_windows", []))
		needs_config["wake_energy"] = float(_autonomy.life.get("wake_energy", 90.0))
	_needs.configure(needs_config)
	# Work-order rules (appendix P): kinds, priority, wording.
	var orders_file := FileAccess.open("res://data/orders.json", FileAccess.READ)
	if orders_file != null:
		var orders_data = JSON.parse_string(orders_file.get_as_text())
		if orders_data is Dictionary:
			_order_messages = orders_data.get("messages", {})
			_order_max_quantity = int(orders_data.get("max_quantity", 99))
			_range_min_drag_pixels = float(orders_data.get("range_drag", {}).get("min_drag_pixels", 12))
	_fast_forward_multiplier = float(data.get("clock", {}).get("fast_forward_multiplier", 3.0))
	_crafting.load_catalog()
	_construction.load_config()

func _build_world_views() -> void:
	_main_camera = Camera2D.new()
	_main_camera.name = "MainCamera"
	_main_camera.position_smoothing_enabled = true
	_main_camera.position_smoothing_speed = 6.0
	_main_camera.limit_left = 0
	_main_camera.limit_top = 0
	_main_camera.limit_right = area_view.map_width * area_view.tile_size
	_main_camera.limit_bottom = area_view.map_height * area_view.tile_size
	area_view.add_child(_main_camera)
	_main_camera.make_current()
	_canvas_modulate = CanvasModulate.new()
	_canvas_modulate.name = "DayNightTint"
	add_child(_canvas_modulate)
	var viewport := SubViewport.new()
	viewport.name = "MiniViewport"
	viewport.size = Vector2i(320, 180)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_mini_modulate = CanvasModulate.new()
	_mini_modulate.name = "MiniDayNightTint"
	viewport.add_child(_mini_modulate)
	_mini_area = Node2D.new()
	_mini_area.name = "FieldAreaView"
	_mini_area.set_script(AreaViewScript)
	viewport.add_child(_mini_area)
	_mini_settler = Node2D.new()
	_mini_settler.name = "SettlerMirror"
	_mini_settler.z_index = 4
	_mini_settler.set_script(SettlerScript)
	_mini_settler.set("movement_paused", true)
	_mini_area.add_child(_mini_settler)
	_mira_node = Node2D.new()
	_mira_node.name = "Mira"
	_mira_node.z_index = 4
	_mira_node.set_script(MiraScript)
	area_view.add_child(_mira_node)
	_mini_mira_node = Node2D.new()
	_mini_mira_node.name = "MiraMirror"
	_mini_mira_node.z_index = 4
	_mini_mira_node.set_script(MiraScript)
	_mini_area.add_child(_mini_mira_node)
	_rita_node = Node2D.new()
	_rita_node.name = "MerchantRita"
	_rita_node.z_index = 4
	_rita_node.set_script(MerchantRitaScript)
	area_view.add_child(_rita_node)
	_mini_rita_node = Node2D.new()
	_mini_rita_node.name = "MerchantRitaMirror"
	_mini_rita_node.z_index = 4
	_mini_rita_node.set_script(MerchantRitaScript)
	_mini_area.add_child(_mini_rita_node)
	_traveler_node = Node2D.new()
	_traveler_node.name = "Traveler"
	_traveler_node.z_index = 4
	_traveler_node.set_script(TravelerScript)
	area_view.add_child(_traveler_node)
	_mini_traveler_node = Node2D.new()
	_mini_traveler_node.name = "TravelerMirror"
	_mini_traveler_node.z_index = 4
	_mini_traveler_node.set_script(TravelerScript)
	_mini_area.add_child(_mini_traveler_node)
	for candidate_id in _immigrants.candidate_ids():
		var node := Node2D.new()
		node.name = "Immigrant_" + candidate_id
		node.z_index = 4
		node.set_script(ImmigrantCandidateScript)
		area_view.add_child(node)
		_immigrant_nodes[candidate_id] = node
		var mini_node := Node2D.new()
		mini_node.name = "ImmigrantMirror_" + candidate_id
		mini_node.z_index = 4
		mini_node.set_script(ImmigrantCandidateScript)
		_mini_area.add_child(mini_node)
		_mini_immigrant_nodes[candidate_id] = mini_node
	_mini_camera = Camera2D.new()
	_mini_camera.name = "FieldCamera"
	_mini_camera.zoom = Vector2(0.58, 0.58)
	_mini_area.add_child(_mini_camera)
	_mini_container = SubViewportContainer.new()
	_mini_container.name = "MiniWindow"
	_mini_container.stretch = true
	_mini_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_mini_container.custom_minimum_size = Vector2(320, 180)
	_mini_container.size = Vector2(320, 180)
	_mini_container.gui_input.connect(_on_mini_window_input)
	_mini_container.add_child(viewport)
	_range_overlay = Node2D.new()
	_range_overlay.name = "RangeSelection"
	_range_overlay.z_index = 50
	_range_overlay.set_script(RangeSelectionScript)
	_range_overlay.visible = false
	area_view.add_child(_range_overlay)
	_update_camera_targets()


func _panel_style() -> StyleBoxFlat:
	# 木の看板のような半透明パネル
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.13, 0.09, 0.86)
	style.border_color = Color("8a6c48")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 3)
	return style

func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(6)
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 2)
	return style

func _style_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _button_style(Color(0.30, 0.24, 0.16, 0.95), Color("8a6c48")))
	button.add_theme_stylebox_override("hover", _button_style(Color(0.42, 0.33, 0.20, 0.98), Color("c9a86a")))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.24, 0.19, 0.12, 0.98), Color("c9a86a")))
	button.add_theme_stylebox_override("disabled", _button_style(Color(0.20, 0.18, 0.15, 0.7), Color("5a5148")))
	button.add_theme_color_override("font_color", Color("f0e6cf"))
	button.add_theme_color_override("font_hover_color", Color("fff6dd"))
	button.add_theme_color_override("font_disabled_color", Color("9a9184"))
	button.add_theme_font_size_override("font_size", 14)

func _style_label(label: Label, size: int = 14, color: Color = Color("ece1c8")) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 4)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	add_child(canvas)
	var panel := PanelContainer.new()
	panel.name = "MainPanel"
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(390, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	canvas.add_child(panel)
	_hud_panels["main"] = panel
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 7)
	panel.add_child(stack)
	var title := Label.new()
	title.text = "森のほとり、灯りの家"
	_style_label(title, 19, Color("f5d9a0"))
	stack.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "M4｜暮らしの試作"
	_style_label(subtitle, 12, Color("b8a888"))
	stack.add_child(subtitle)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text = "素材をクリックして採取。レシピを選ぶと作成または設置を指示できる。"
	_style_label(_status_label)
	stack.add_child(_status_label)
	_inventory_label = Label.new()
	_inventory_label.name = "Inventory"
	_style_label(_inventory_label)
	stack.add_child(_inventory_label)
	_needs_label = Label.new()
	_needs_label.name = "Needs"
	_style_label(_needs_label)
	stack.add_child(_needs_label)
	var harvest_controls := HBoxContainer.new()
	var quantity_label := Label.new()
	quantity_label.text = "採取数"
	_style_label(quantity_label)
	harvest_controls.add_child(quantity_label)
	_harvest_quantity = SpinBox.new()
	_harvest_quantity.name = "HarvestQuantity"
	_harvest_quantity.min_value = 1
	_harvest_quantity.max_value = _order_max_quantity
	_harvest_quantity.step = 1
	_harvest_quantity.value = 1
	_harvest_quantity.custom_minimum_size.x = 90
	harvest_controls.add_child(_harvest_quantity)
	var quantity_help := Label.new()
	quantity_help.text = "素材をクリックして予約"
	_style_label(quantity_help, 12, Color("b8a888"))
	harvest_controls.add_child(quantity_help)
	stack.add_child(harvest_controls)
	var order_kind_controls := HBoxContainer.new()
	_harvest_target_toggle = CheckBox.new()
	_harvest_target_toggle.name = "HarvestTargetToggle"
	_harvest_target_toggle.text = "目標数まで"
	_harvest_target_toggle.tooltip_text = "採取数を「在庫が何個になるまで」として指示する"
	order_kind_controls.add_child(_harvest_target_toggle)
	_harvest_urgent_toggle = CheckBox.new()
	_harvest_urgent_toggle.name = "HarvestUrgentToggle"
	_harvest_urgent_toggle.text = "緊急"
	_harvest_urgent_toggle.tooltip_text = "指示リストの先頭へ割り込ませる"
	order_kind_controls.add_child(_harvest_urgent_toggle)
	stack.add_child(order_kind_controls)
	_harvest_order_notice = Label.new()
	_harvest_order_notice.name = "HarvestOrderNotice"
	_harvest_order_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_harvest_order_notice)
	stack.add_child(_harvest_order_notice)
	var order_scroll := ScrollContainer.new()
	order_scroll.custom_minimum_size = Vector2(350, 85)
	stack.add_child(order_scroll)
	_harvest_order_list = VBoxContainer.new()
	_harvest_order_list.name = "HarvestOrderList"
	_harvest_order_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_scroll.add_child(_harvest_order_list)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 150)
	stack.add_child(scroll)
	var recipe_list := VBoxContainer.new()
	recipe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(recipe_list)
	for recipe in _crafting.get_all_recipes():
		var button := Button.new()
		button.text = str(recipe.get("name", recipe.get("id", "")))
		button.custom_minimum_size = Vector2(340, 32)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_style_button(button)
		button.pressed.connect(_on_recipe_pressed.bind(str(recipe.get("id", ""))))
		_recipe_buttons[str(recipe.get("id", ""))] = button
		recipe_list.add_child(button)
	var ghost_title := Label.new()
	ghost_title.text = "工事（設計図・完成物の移動と撤去）"
	_style_label(ghost_title, 13, Color("f5d9a0"))
	stack.add_child(ghost_title)
	var ghost_scroll := ScrollContainer.new()
	ghost_scroll.custom_minimum_size = Vector2(350, 95)
	stack.add_child(ghost_scroll)
	_ghost_list_box = VBoxContainer.new()
	_ghost_list_box.name = "GhostList"
	_ghost_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ghost_scroll.add_child(_ghost_list_box)
	_auto_craft_toggle = CheckBox.new()
	_auto_craft_toggle.name = "AutoCraftToggle"
	_auto_craft_toggle.text = "手が空いたら自動で作る（松明・工事の板材）"
	_auto_craft_toggle.tooltip_text = "住人が手の空いた時間に、松明を3本まで、板材は工事の不足分だけ作る"
	_auto_craft_toggle.button_pressed = _auto_craft_enabled
	_auto_craft_toggle.toggled.connect(set_auto_craft_enabled)
	stack.add_child(_auto_craft_toggle)
	_resident_auto_craft_toggle = CheckBox.new()
	_resident_auto_craft_toggle.name = "GardAutoCraftToggle"
	_resident_auto_craft_toggle.text = "ガルド：自動作成をする"
	_resident_auto_craft_toggle.tooltip_text = "住人ごとの自動作成ON/OFF（全体がOFFのときは誰も作らない）"
	_resident_auto_craft_toggle.button_pressed = bool(_resident_auto_craft.get("gard", true))
	_resident_auto_craft_toggle.toggled.connect(
		func(enabled: bool) -> void: set_resident_auto_craft_enabled("gard", enabled))
	stack.add_child(_resident_auto_craft_toggle)
	_accept_immigrants_toggle = CheckBox.new()
	_accept_immigrants_toggle.name = "AcceptImmigrantsToggle"
	_accept_immigrants_toggle.text = _mira.message(
		"accept_immigrants_label", "新しい移民を受け入れる")
	_accept_immigrants_toggle.tooltip_text = "外すと一人の道：移民の登場通知を出さず、進行中のシナリオはその段階で止まる"
	_accept_immigrants_toggle.button_pressed = _accept_immigrants
	_accept_immigrants_toggle.toggled.connect(set_accept_immigrants)
	stack.add_child(_accept_immigrants_toggle)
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
	_style_button(defense_button)
	defense_button.pressed.connect(open_defense_panel)
	stack.add_child(defense_button)
	var reserve_title := Label.new()
	reserve_title.text = "取り置き（自動作成に使わない材料）"
	_style_label(reserve_title, 13, Color("f5d9a0"))
	stack.add_child(reserve_title)
	var reserve_names: Dictionary = _autonomy.config.get("reserve", {}).get("item_names", {})
	for item_id in _autonomy.reserve_items():
		var row := HBoxContainer.new()
		var item_label := Label.new()
		item_label.text = str(reserve_names.get(str(item_id), str(item_id)))
		item_label.custom_minimum_size.x = 60
		_style_label(item_label)
		row.add_child(item_label)
		var spin := SpinBox.new()
		spin.name = "Reserve_" + str(item_id)
		spin.min_value = 0
		spin.max_value = int(_autonomy.config.get("reserve", {}).get("max", 99))
		spin.step = 1
		spin.value = int(_world_extras.get("reserve_settings", {}).get(str(item_id), 0))
		spin.custom_minimum_size.x = 90
		spin.value_changed.connect(
			func(value: float) -> void: set_reserve(str(item_id), int(value)))
		row.add_child(spin)
		_reserve_spinboxes[str(item_id)] = spin
		stack.add_child(row)
	var clock_panel := PanelContainer.new()
	clock_panel.name = "ClockPanel"
	clock_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock_panel.position = Vector2(-375, 16)
	clock_panel.custom_minimum_size = Vector2(355, 0)
	clock_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	clock_panel.add_theme_stylebox_override("panel", _panel_style())
	canvas.add_child(clock_panel)
	_hud_panels["clock"] = clock_panel
	var clock_stack := VBoxContainer.new()
	clock_panel.add_child(clock_stack)
	_clock_label = Label.new()
	_clock_label.name = "Clock"
	_style_label(_clock_label, 15, Color("f5d9a0"))
	clock_stack.add_child(_clock_label)
	var controls := HBoxContainer.new()
	clock_stack.add_child(controls)
	var pause_button := Button.new()
	pause_button.text = "一時停止"
	pause_button.pressed.connect(_on_pause_pressed)
	_style_button(pause_button)
	controls.add_child(pause_button)
	var speed_button := Button.new()
	speed_button.text = "早送り ×3"
	speed_button.pressed.connect(_on_speed_pressed)
	_style_button(speed_button)
	controls.add_child(speed_button)
	_sleep_skip_button = Button.new()
	_sleep_skip_button.text = "朝まで進める"
	_sleep_skip_button.visible = false
	_sleep_skip_button.pressed.connect(_on_sleep_skip_pressed)
	_style_button(_sleep_skip_button)
	controls.add_child(_sleep_skip_button)
	var save_button := Button.new()
	save_button.name = "SaveButton"
	save_button.text = "セーブ"
	save_button.pressed.connect(_on_save_pressed)
	_style_button(save_button)
	controls.add_child(save_button)
	var mini_panel := PanelContainer.new()
	mini_panel.name = "MiniPanel"
	mini_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mini_panel.position = Vector2(-352, -235)
	mini_panel.custom_minimum_size = Vector2(336, 208)
	mini_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	mini_panel.add_theme_stylebox_override("panel", _panel_style())
	canvas.add_child(mini_panel)
	_hud_panels["mini"] = mini_panel
	var mini_stack := VBoxContainer.new()
	mini_stack.name = "MiniStack"
	mini_panel.add_child(mini_stack)
	_mini_title_label = Label.new()
	_style_label(_mini_title_label, 13, Color("f5d9a0"))
	mini_stack.add_child(_mini_title_label)
	mini_stack.add_child(_mini_container)
	_build_notification_panel(canvas)
	_build_mira_panel(canvas)
	_build_rita_panel(canvas)
	_build_traveler_panel(canvas)
	_build_map_panel(canvas)
	_build_immigrant_panel(canvas)
	_build_defense_panel(canvas)
	_build_hud_toolbar(canvas)
	_build_goal_card(canvas)
	_build_help_panel(canvas)
	_apply_saved_hud_visibility()
	_saving_label = Label.new()
	_saving_label.name = "SavingLabel"
	_saving_label.text = "保存中…"
	_saving_label.position = Vector2(1180, 682)
	_saving_label.visible = false
	_style_label(_saving_label, 13, Color("f5d9a0"))
	canvas.add_child(_saving_label)
	_mini_camera.make_current()
	_mini_area.sync_state_from(area_view)
	_update_mini_title()
	_refresh_harvest_order_list()
	_refresh_ghost_list()
	_refresh_recipe_buttons()

# --- HUD visibility and notifications (appendix N) ---

func _build_notification_panel(canvas: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	panel.name = "NotificationPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-352, 150)
	panel.custom_minimum_size = Vector2(336, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _panel_style())
	canvas.add_child(panel)
	_hud_panels["notifications"] = panel
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	panel.add_child(stack)
	var heading := Label.new()
	heading.text = "お知らせ"
	_style_label(heading, 13, Color("f5d9a0"))
	stack.add_child(heading)
	_notification_empty_label = Label.new()
	_notification_empty_label.name = "NotificationEmpty"
	_notification_empty_label.text = "まだ何もない。静かな朝だ。"
	_style_label(_notification_empty_label, 12, Color("b8a888"))
	stack.add_child(_notification_empty_label)
	_notification_list_box = VBoxContainer.new()
	_notification_list_box.name = "NotificationList"
	_notification_list_box.add_theme_constant_override("separation", 4)
	stack.add_child(_notification_list_box)


func _build_hud_toolbar(canvas: CanvasLayer) -> void:
	# The one always-visible row (appendix N.1): toggles each panel.
	var bar := HBoxContainer.new()
	bar.name = "HudToolbar"
	bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bar.position = Vector2(-205, 10)
	bar.add_theme_constant_override("separation", 6)
	canvas.add_child(bar)
	for panel_def in NotificationListScript.load_config().get("panels", []):
		var panel_id := str(panel_def.get("id", ""))
		var button := Button.new()
		button.name = "HudToggle_" + panel_id
		button.toggle_mode = true
		button.button_pressed = bool(panel_def.get("default_visible", true))
		button.text = "%s %s" % [panel_def.get("label", panel_id), panel_def.get("key", "")]
		button.tooltip_text = "表示／非表示（キー %s、Tabで全部）" % panel_def.get("key", "")
		_style_button(button)
		button.toggled.connect(_on_hud_toggle.bind(panel_id))
		bar.add_child(button)
		_hud_toggle_buttons[panel_id] = button
	# Help button at the right end of the row (appendix O.3).
	var help_button := Button.new()
	help_button.name = "HelpButton"
	help_button.text = "？ H"
	help_button.tooltip_text = "ヘルプ（キー H）"
	_style_button(help_button)
	help_button.pressed.connect(toggle_help)
	bar.add_child(help_button)
	var map_button := Button.new()
	map_button.name = "MapButton"
	map_button.text = "地図 M"
	map_button.tooltip_text = "地図（キー M）"
	_style_button(map_button)
	map_button.pressed.connect(toggle_map_panel)
	bar.add_child(map_button)


func _on_hud_toggle(enabled: bool, panel_id: String) -> void:
	set_panel_visible(panel_id, enabled)


func set_panel_visible(panel_id: String, visible: bool) -> void:
	if _hud_panels.has(panel_id):
		_hud_panels[panel_id].visible = visible
	if _hud_toggle_buttons.has(panel_id):
		_hud_toggle_buttons[panel_id].set_pressed_no_signal(visible)
	_save_hud_visibility()
	_refresh_goal_card(false)
	_refresh_harvest_order_list()


func is_panel_visible(panel_id: String) -> bool:
	return _hud_panels.has(panel_id) and _hud_panels[panel_id].visible


func toggle_all_hud() -> void:
	_hud_all_hidden = not _hud_all_hidden
	for panel_id in _hud_panels:
		_hud_panels[panel_id].visible = not _hud_all_hidden
		if _hud_toggle_buttons.has(panel_id):
			_hud_toggle_buttons[panel_id].set_pressed_no_signal(not _hud_all_hidden)
	_save_hud_visibility()


func _apply_saved_hud_visibility() -> void:
	var saved: Dictionary = _saves.load_settings().get("hud_visibility", {})
	for panel_id in _hud_panels:
		if saved.has(panel_id):
			var visible := bool(saved[panel_id])
			_hud_panels[panel_id].visible = visible
			if _hud_toggle_buttons.has(panel_id):
				_hud_toggle_buttons[panel_id].set_pressed_no_signal(visible)


func _save_hud_visibility() -> void:
	var settings: Dictionary = _saves.load_settings()
	var visibility := {}
	for panel_id in _hud_panels:
		visibility[panel_id] = _hud_panels[panel_id].visible
	settings["hud_visibility"] = visibility
	_saves.save_settings(settings)


## Adds a quiet notification (appendix C / N.2). Same kind+text is
## reported at most once per game day; important ones always show.
func add_notification(kind: String, text: String, actions: Array = []) -> int:
	var entry_id: int = _notifications.add(
		kind, text, _clock.total_day_index, _clock.minute_of_day, actions)
	if entry_id >= 0:
		_refresh_notification_list()
	return entry_id


func dismiss_notification(entry_id: int) -> void:
	if _notifications.dismiss(entry_id):
		_refresh_notification_list()


func _refresh_notification_list() -> void:
	if _notification_list_box == null:
		return
	for child in _notification_list_box.get_children():
		child.queue_free()
	var entries: Array[Dictionary] = _notifications.visible_entries()
	_notification_empty_label.visible = entries.is_empty()
	for entry in entries:
		var entry_box := VBoxContainer.new()
		entry_box.add_theme_constant_override("separation", 3)
		var row := HBoxContainer.new()
		var label := Label.new()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mark := "！" if entry["kind"] == "important" else "・"
		label.text = "%s %s %s" % [
			NotificationListScript.time_text(entry), mark, entry["text"]]
		_style_label(label, 12,
			Color("f5d9a0") if entry["kind"] == "important" else Color("ece1c8"))
		row.add_child(label)
		var close := Button.new()
		close.text = "×"
		close.tooltip_text = "このお知らせを消す"
		_style_button(close)
		close.pressed.connect(dismiss_notification.bind(int(entry["id"])))
		row.add_child(close)
		entry_box.add_child(row)
		# Shortage notices carry a per-material order button (P.3).
		# Nothing is ordered until the player presses it.
		for action in entry.get("actions", []):
			if not action is Dictionary:
				continue
			if str(action.get("kind", "")) == "defense_panel":
				var defense_action := Button.new()
				defense_action.name = "DefensePanelActionButton"
				defense_action.text = _raids.message(
					"defense_panel_action", "備えを見る")
				_style_button(defense_action)
				defense_action.pressed.connect(open_defense_panel)
				entry_box.add_child(defense_action)
				continue
			var action_button := Button.new()
			action_button.name = "ShortageOrderButton_" + str(action.get("item_id", ""))
			action_button.text = str(_order_messages.get(
				"shortage_order_button", "%sの採取指示を出す")) % action.get("name", "素材")
			action_button.tooltip_text = "不足分を目標数として採取指示を出す"
			_style_button(action_button)
			action_button.pressed.connect(order_shortage_material.bind(
				str(action.get("item_id", "")), int(action.get("deficit", 0))))
			entry_box.add_child(action_button)
		_notification_list_box.add_child(entry_box)


# --- Tutorial goals and help (appendix O) ---

func _build_goal_card(canvas: CanvasLayer) -> void:
	_goal_card = PanelContainer.new()
	_goal_card.name = "GoalCard"
	_goal_card.position = Vector2(16, 16)
	_goal_card.custom_minimum_size = Vector2(300, 0)
	_goal_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_card.add_theme_stylebox_override("panel", _panel_style())
	canvas.add_child(_goal_card)
	_goal_label = Label.new()
	_goal_label.name = "GoalLabel"
	_goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_goal_label, 13, Color("f5d9a0"))
	_goal_card.add_child(_goal_label)
	_goal_card.visible = bool(_saves.load_settings().get("goal_card_visible", true))
	_refresh_goal_card(false)


func _build_help_panel(canvas: CanvasLayer) -> void:
	_help_panel = PanelContainer.new()
	_help_panel.name = "HelpPanel"
	_help_panel.set_anchors_preset(Control.PRESET_CENTER)
	_help_panel.position = Vector2(-320, -300)
	_help_panel.custom_minimum_size = Vector2(640, 0)
	_help_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_panel.add_theme_stylebox_override("panel", _panel_style())
	_help_panel.visible = false
	canvas.add_child(_help_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	_help_panel.add_child(stack)
	var heading := Label.new()
	heading.text = "暮らしの手引き（H／Escで閉じる。時間は止まりません）"
	_style_label(heading, 15, Color("f5d9a0"))
	stack.add_child(heading)
	for section in _goals.help_sections:
		var title := Label.new()
		title.text = "■ " + str(section.get("title", ""))
		_style_label(title, 13, Color("f5d9a0"))
		stack.add_child(title)
		for line in section.get("lines", []):
			var label := Label.new()
			label.text = "　" + str(line)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_style_label(label, 12)
			stack.add_child(label)
	_help_goal_toggle = CheckBox.new()
	_help_goal_toggle.name = "GoalCardToggle"
	_help_goal_toggle.text = "目標札を表示する"
	_help_goal_toggle.button_pressed = _goal_card.visible
	_help_goal_toggle.toggled.connect(set_goal_card_visible)
	stack.add_child(_help_goal_toggle)


func toggle_help() -> void:
	_help_panel.visible = not _help_panel.visible


func is_help_visible() -> bool:
	return is_instance_valid(_help_panel) and _help_panel.visible


func set_goal_card_visible(visible: bool) -> void:
	_goal_card.visible = visible
	if is_instance_valid(_help_goal_toggle):
		_help_goal_toggle.set_pressed_no_signal(visible)
	var settings: Dictionary = _saves.load_settings()
	settings["goal_card_visible"] = visible
	_saves.save_settings(settings)


func current_goal_index() -> int:
	return _goal_index


func goal_card_text() -> String:
	return _goal_label.text if is_instance_valid(_goal_label) else ""


## Re-judges goals from the world state (O.1). With announce, newly
## completed goals add a notification and the next goal gets a guiding
## bubble; loading/starting re-judges silently. The same goal's bubble
## shows at most once per game day (O.2).
func _refresh_goal_card(announce: bool) -> void:
	if not is_instance_valid(_goal_label):
		return
	var index: int = _goals.current_index(
		area_view.get_building_snapshot(), area_view.get_object_snapshot())
	if announce and _goal_index >= 0 and index > _goal_index:
		for i in range(_goal_index, index):
			add_notification("info", str(_goals.goals[i].get("done_text", "")))
	var switched := index != _goal_index
	_goal_index = index
	if index >= _goals.goals.size():
		_goal_label.text = "目標：%s" % _goals.all_done_text
	else:
		var goal: Dictionary = _goals.goals[index]
		var parts: PackedStringArray = []
		var costs: Dictionary = _goals.costs_for(goal)
		for item_id in costs:
			parts.append("%s %d/%d" % [_goals.item_name(str(item_id)),
				int(_inventory.get(str(item_id), 0)), int(costs[item_id])])
		_goal_label.text = "目標：%s\n%s" % [goal.get("name", ""), "　".join(parts)]
	# Sit below the instruction panel at the top-left (O.2); when that
	# panel is hidden the card takes the corner itself.
	var main_panel: Control = _hud_panels.get("main")
	_goal_card.position = Vector2(16, 16 + (main_panel.size.y + 8.0
		if main_panel != null and main_panel.visible else 0.0))
	if announce and switched and index < _goals.goals.size():
		_show_goal_bubble(index)


func _show_goal_bubble(index: int) -> void:
	var goal: Dictionary = _goals.goals[index]
	var goal_id := str(goal.get("id", ""))
	if int(_goal_bubble_day.get(goal_id, -1)) == _clock.total_day_index:
		return
	_goal_bubble_day[goal_id] = _clock.total_day_index
	settler.show_bubble(str(goal.get("bubble", "")))


# --- Seasons, weather and unlocks (appendix V.5 step 1) ---

## Weather state, normalized in place. Old saves without a seed
## read as clear today with the default seed (V.5).
func _weather_state() -> Dictionary:
	var state = _world_extras.get("weather", {})
	if not state is Dictionary:
		state = {}
		_world_extras["weather"] = state
	if not state.has("seed"):
		state["seed"] = _seasons.default_seed()
		state["type"] = str(state.get("type", "clear"))
		state["day"] = _clock.total_day_index
	for key in ["announced_season_day", "announced_event_day",
			"storm_announced_day"]:
		if not state.has(key):
			state[key] = -1
	return state


func _unlocks_state() -> Dictionary:
	var state = _world_extras.get("unlocks", {})
	if not state is Dictionary:
		state = {}
		_world_extras["unlocks"] = state
	return state


func is_unlocked(unlock_id: String) -> bool:
	return _unlocks_state().has(unlock_id)


func get_unlocks() -> Dictionary:
	return _unlocks_state().duplicate(true)


## Today's weather, derived from the world seed and the day so a
## reload never re-rolls it (V.1).
func today_weather() -> String:
	var state := _weather_state()
	if int(state.get("day", -1)) != _clock.total_day_index:
		state["type"] = _seasons.weather_for_day(
			int(state["seed"]), _clock.total_day_index)
		state["day"] = _clock.total_day_index
	return str(state.get("type", "clear"))


func tomorrow_weather() -> String:
	var state := _weather_state()
	return _seasons.weather_for_day(
		int(state["seed"]), _clock.total_day_index + 1)


## Buildings for the shortcut unlock: the initial hut plus placed
## houses (the only building recipe so far).
func building_count() -> int:
	var count: int = area_view.get_building_snapshot().size()
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) == "vacant_house":
			count += 1
	return count


func _unlock_context() -> Dictionary:
	return {
		"total_day": _clock.total_day_index,
		"residents": resident_count(),
		"buildings": building_count(),
		"vacant_house_ready": not ready_vacant_house_ids().is_empty() \
			or not _immigrant_state().get("slots", []).is_empty(),
		"yona_resident": _yona_resident(),
	}


## Season change, unlocks, seasonal event and storm notice.
## Called as time advances and right after a building completes
## or a resident moves in (V.2). Unlocks notify once, bubble and
## autosave; already-unlocked flags are never lost.
func check_season_events() -> void:
	var state := _weather_state()
	var weather := today_weather()
	var cal := _seasons.calendar(_clock.total_day_index)
	if int(cal["day_of_season"]) == 1 \
			and _clock.total_day_index > 0 \
			and _clock.minute_of_day >= 360 \
			and int(state["announced_season_day"]) \
			!= _clock.total_day_index:
		state["announced_season_day"] = _clock.total_day_index
		var text := _seasons.message("season_changed", "%sになった。") \
			% str(cal["season_name"])
		add_notification("info", text)
		settler.show_bubble(text)
	var context := _unlock_context() \
		if _unlocks_state().size() < _seasons.unlock_entries().size() \
		else {}
	var unlocked_any := false
	for entry in _seasons.unlock_entries():
		var unlock_id := str(entry.get("id", ""))
		if unlock_id.is_empty() or is_unlocked(unlock_id):
			continue
		if _seasons.unlock_due(entry, context):
			_unlocks_state()[unlock_id] = _clock.total_day_index
			unlocked_any = true
			add_notification("important",
				str(entry.get("message", unlock_id)))
			settler.show_bubble(_seasons.message(
				"unlock_bubble", "できることが増えた。"))
	if unlocked_any:
		_refresh_recipe_buttons()
		autosave_now("unlock")
	if weather == "storm" and int(state["storm_announced_day"]) \
			!= _clock.total_day_index:
		state["storm_announced_day"] = _clock.total_day_index
		add_notification("info", _seasons.message("storm_stopped",
			"嵐のため屋外の作業を止めて、屋内で過ごす。指示は明日に持ち越す。"))
	var event := _seasons.event_for_day(_clock.total_day_index)
	if not event.is_empty() \
			and _clock.minute_of_day >= int(event.get("minute", 1080)) \
			and int(state["announced_event_day"]) \
			!= _clock.total_day_index:
		state["announced_event_day"] = _clock.total_day_index
		var large := is_unlocked("village_festival")
		var text := str(event.get("large_text" if large else "text", ""))
		add_notification("info", text)
		settler.show_bubble(text)
	_update_clock_display()


## Old saves: weather reads as clear today (handled in
## _weather_state) and unlocks are re-judged from the day count
## silently, so returning in autumn does not replay notices (V.5).
func _normalize_season_state_on_load(world: Dictionary) -> void:
	_weather_state()
	today_weather()
	var context := _unlock_context()
	for entry in _seasons.unlock_entries():
		var unlock_id := str(entry.get("id", ""))
		if unlock_id.is_empty() or is_unlocked(unlock_id):
			continue
		var condition: Dictionary = entry.get("condition", {})
		if str(condition.get("type", "")) in ["total_day", "new_crops"] \
				and _seasons.unlock_due(entry, context):
			_unlocks_state()[unlock_id] = _clock.total_day_index


## Recipe buttons carry the locked reason in their label (V.2).
func _refresh_recipe_buttons() -> void:
	for recipe_id in _recipe_buttons:
		var button: Button = _recipe_buttons[recipe_id]
		if not is_instance_valid(button):
			continue
		var recipe: Dictionary = _crafting.get_recipe(str(recipe_id))
		var label := str(recipe.get("name", recipe_id))
		var unlock_id := str(recipe.get("unlock_id", ""))
		if not unlock_id.is_empty() and not is_unlocked(unlock_id):
			label += "（%s）" % _seasons.locked_reason(unlock_id)
		button.text = label


func recipe_button_text(recipe_id: String) -> String:
	var button: Button = _recipe_buttons.get(recipe_id)
	return button.text if is_instance_valid(button) else ""

# --- Raids (appendix V.3, V.5 step 2) ---

## Raid state, normalized in place. Old saves without the
## section read as "next raid not set yet" (V.5); it is then
## scheduled from the current day, never in spring of year 1.
func _raid_state() -> Dictionary:
	var state = _world_extras.get("raids", {})
	if not state is Dictionary:
		state = {}
		_world_extras["raids"] = state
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
	var settings: Dictionary = _saves.load_settings()
	settings["raid_enabled"] = enabled
	_saves.save_settings(settings)
	if enabled:
		var state := _raid_state()
		if int(state["next_day"]) <= _clock.total_day_index:
			state["next_day"] = -1
			_ensure_raid_schedule()
	_refresh_defense_panel()


func _ward_lamp_known() -> bool:
	var learned: Dictionary = _traveler_state().get("learned", {})
	return bool(learned.get("ward_lamp", false)) \
		or is_unlocked("winter_handwork")


func _object_kind_count(kind: String) -> int:
	var count := 0
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) == kind:
			count += 1
	return count


## Whether fences and gates (with water and rock) close the
## base in (appendix E): flood fill from the map edge must not
## reach the hut. The gate tile itself counts as closed for
## monsters while residents walk through it.
func fence_enclosed() -> bool:
	var barrier: Dictionary = {}
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) in ["fence", "gate"]:
			var anchor: Array = object_data.get("anchor", [0, 0])
			barrier[Vector2i(int(anchor[0]), int(anchor[1]))] = true
	if barrier.is_empty():
		return false
	var target := Vector2i(39, 29)
	var buildings: Array = area_view.get_building_snapshot()
	if not buildings.is_empty():
		var anchor_data: Array = buildings[0].get("anchor", [36, 27])
		target = Vector2i(int(anchor_data[0]) + 2,
			int(anchor_data[1]) + 2)
	return area_view.fence_encloses(barrier, target)


## Defence context from the current base (part 2 section 8.3).
## Firewood is wood beyond the reserve; the solo path (no new
## immigrants accepted, one resident) boosts equipment x1.5.
func defense_context() -> Dictionary:
	var reserve: Dictionary = _world_extras.get("reserve_settings", {})
	var firewood_item := str(_raids.defense_config.get(
		"campfire_firewood_item", "wood"))
	var learned: Dictionary = _traveler_state().get("learned", {})
	return {
		"fence_count": _object_kind_count("fence"),
		"fence_enclosed": fence_enclosed(),
		"campfire_present": _object_kind_count("campfire") > 0,
		"firewood_available": int(_inventory.get(firewood_item, 0))
			- int(reserve.get(firewood_item, 0)),
		"ward_lamp_count": _object_kind_count("ward_lamp"),
		"watchtower_present": _object_kind_count("watchtower") > 0,
		"residents": resident_count(),
		"dog_present": bool(learned.get("dog_present", false)),
		"solo_path": not _accept_immigrants and resident_count() <= 1,
	}


func defense_breakdown() -> Dictionary:
	return _raids.defense_breakdown(defense_context())


func _raid_wealth() -> int:
	var wealth := resident_count() * 10
	for item_id in _inventory:
		wealth += int(_inventory[item_id])
	return wealth


## Days a raid must not land on: storm, the lantern night,
## Rita's visit day and a traveler's arrival day (V.3). The
## raid shifts to a later day instead.
func _raid_day_blocked(day: int) -> bool:
	var seed_value := int(_weather_state()["seed"])
	if _seasons.weather_for_day(seed_value, day) == "storm":
		return true
	var event := _seasons.event_for_day(day)
	if str(event.get("id", "")) == "lantern_night":
		return true
	if _rita.is_visit_day(day):
		return true
	var travelers := _traveler_state()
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
	var cal := _seasons.calendar(today)
	if int(cal["year"]) == 1 and str(cal["season_id"]) == "spring":
		return
	var seed_value := int(_weather_state()["seed"])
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
	var cal := _seasons.calendar(raid_day)
	var seed_value := int(_weather_state()["seed"])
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
		var cal := _seasons.calendar(next_day)
		state["threat"] = _raids.threat_for(
			int(_weather_state()["seed"]), int(state["raid_count"]),
			int(cal["year"]), str(cal["season_id"]), _raid_wealth())
		add_notification("important",
			_raids.message("omen",
				"森の様子がおかしい。今夜、魔物が近づくかもしれない。"),
			[{"kind": "defense_panel"}])
		settler.show_bubble(_raids.message("omen_bubble",
			"森の様子がおかしい…今夜は気をつけよう。"))
		var context := defense_context()
		if bool(context["campfire_present"]) \
				and float(defense_breakdown()["campfire"]) <= 0.0 \
				and int(state["firewood_warned_day"]) != today:
			state["firewood_warned_day"] = today
			add_notification("info", _raids.message("firewood_short",
				"焚き火を夜通し焚く薪が足りない。"))
	# The raid itself, 0:00-4:00 on the scheduled day.
	if next_day == today and int(state["resolved_day"]) != today \
			and minute >= _raids.raid_minute(
				int(_weather_state()["seed"]),
				int(state["raid_count"])):
		_resolve_raid(today)
	# Morning report at 6:00.
	var report: Dictionary = state.get("report_pending", {})
	if not report.is_empty() and today >= int(report.get("day", 0)) \
			and minute >= _raids.report_minute():
		state["report_pending"] = {}
		add_notification("important", str(report.get("text", "")))
	if is_defense_panel_visible():
		_refresh_defense_panel()


## Resolve tonight's raid: defence against threat, damage
## limited to fences and stock, monster material on a full
## defence, autosave right after (V.3).
func _resolve_raid(today: int) -> void:
	var state := _raid_state()
	if int(state["threat"]) <= 0:
		var cal := _seasons.calendar(today)
		state["threat"] = _raids.threat_for(
			int(_weather_state()["seed"]), int(state["raid_count"]),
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
		_inventory[firewood_item] = maxi(
			int(_inventory.get(firewood_item, 0))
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
		for object_data in area_view.get_object_snapshot():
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
			var removed: Dictionary = area_view.remove_object(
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
			_mini_area.sync_state_from(area_view)
	# Loot: a skirmish that broke a fence takes no food; with
	# no fence it takes food instead (section 8.4).
	var loot: Dictionary = {}
	if outcome == "damage" or (outcome == "skirmish" and broken_now == 0):
		loot = _raids.loot_for(outcome, _inventory,
			_world_extras.get("reserve_settings", {}))
		for item_id in loot:
			_inventory[item_id] = maxi(
				int(_inventory.get(item_id, 0)) - int(loot[item_id]), 0)
	var loot_total := 0
	for item_id in loot:
		loot_total += int(loot[item_id])
	if outcome == "full":
		var material := str(_raids.outcome_config.get(
			"monster_material_item", "monster_material"))
		_inventory[material] = int(_inventory.get(material, 0)) \
			+ int(_raids.outcome_config.get(
				"monster_material_count", 1))
		settler.show_bubble(_raids.message("full_bubble", "追い払った！"))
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
	_refresh_inventory()
	_refresh_ghost_list()
	autosave_now("raid_end")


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
	var reserve: Dictionary = _world_extras.get("reserve_settings", {})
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
				if int(_inventory.get(str(item_id), 0)) \
						- int(reserve.get(str(item_id), 0)) \
						< int(costs[item_id]):
					affordable = false
			if not affordable:
				if int(state["repair_notice_day"]) != today:
					state["repair_notice_day"] = today
					add_notification("shortage",
						_raids.message("repair_shortage",
							"壊れた柵を直す材料が足りない。"))
				continue
			for item_id in costs:
				_inventory[item_id] = int(_inventory[item_id]) \
					- int(costs[item_id])
			entry["repair_paid"] = true
			entry["repair_finish_abs_minute"] = abs_minute \
				+ _raids.repair_minutes()
			changed = true
			add_notification("info", _raids.message("repair_started",
				"壊れた柵の修理を始めた。"))
		if int(entry.get("repair_finish_abs_minute", -1)) >= 0 \
				and abs_minute >= int(entry["repair_finish_abs_minute"]):
			var anchor_data: Array = entry.get("anchor", [0, 0])
			var anchor := Vector2i(int(anchor_data[0]),
				int(anchor_data[1]))
			if area_view.place_object(
					_crafting.get_recipe("fence"), anchor):
				broken.erase(entry)
				changed = true
				add_notification("info",
					_raids.message("repair_done", "壊れた柵を修理した。"))
				if is_instance_valid(_mini_area):
					_mini_area.sync_state_from(area_view)
	if changed:
		_refresh_inventory()


# --- Defence panel (V.3): breakdown and guidance ---

func _build_defense_panel(canvas: CanvasLayer) -> void:
	_defense_panel = PanelContainer.new()
	_defense_panel.name = "DefensePanel"
	_defense_panel.position = Vector2(420, 60)
	_defense_panel.custom_minimum_size = Vector2(440, 0)
	_defense_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_defense_panel.add_theme_stylebox_override("panel", _panel_style())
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


func _defense_panel_label(text: String, size: int = 13) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(label, size)
	_defense_panel_box.add_child(label)


func _refresh_defense_panel() -> void:
	if not is_instance_valid(_defense_panel_box):
		return
	for child in _defense_panel_box.get_children():
		child.queue_free()
	var lines: Array[String] = []
	lines.append(_raids.message("panel_title", "備え（防衛値）"))
	var state := _raid_state()
	if not _raid_enabled:
		lines.append(_raids.message("panel_off",
			"襲撃はOFFになっている。"))
	elif int(state.get("omen_for_day", -1)) \
			== int(state.get("next_day", -2)) \
			and int(state.get("next_day", -1)) >= 0:
		lines.append(_raids.message("panel_omen",
			"今夜、脅威度%dの襲撃が来そうだ。")
			% int(state.get("threat", 1)))
	else:
		lines.append(_raids.message("panel_next",
			"次の襲撃はまだ先のようだ。"))
	var context := defense_context()
	var breakdown := _raids.defense_breakdown(context)
	if int(context["fence_count"]) > 0:
		lines.append(_raids.message(
			"panel_fence_enclosed" if bool(context["fence_enclosed"])
			else "panel_fence_partial", "柵がある。"))
	else:
		lines.append(_raids.message("panel_fence_none", "柵がない。"))
	if bool(context["campfire_present"]):
		lines.append(_raids.message(
			"panel_campfire" if float(breakdown["campfire"]) > 0.0
			else "panel_campfire_short", "焚き火。"))
	else:
		lines.append(_raids.message("panel_campfire_none",
			"焚き火がない。"))
	if int(context["ward_lamp_count"]) > 0:
		lines.append(_raids.message("panel_ward_lamp",
			"魔除けの灯り%d基：+%.1f")
			% [int(context["ward_lamp_count"]),
				float(breakdown["ward_lamp"])])
	else:
		lines.append(_raids.message("panel_ward_lamp_none",
			"魔除けの灯りがない。"))
	lines.append(_raids.message(
		"panel_watchtower" if bool(context["watchtower_present"])
		else "panel_watchtower_none", "見張り台。"))
	lines.append(_raids.message("panel_residents",
		"住人%d人：+%.1f") % [int(context["residents"]),
		float(breakdown["people"])])
	if bool(context["dog_present"]):
		lines.append(_raids.message("panel_dog", "犬：+1.0"))
	if bool(context["solo_path"]):
		lines.append(_raids.message("panel_solo",
			"一人の道：設備の防衛値×1.5"))
	var broken_count: int = (state.get("broken_fences", []) as Array).size()
	if broken_count > 0:
		lines.append(_raids.message("panel_broken",
			"壊れた柵が%dか所ある。") % broken_count)
	lines.append(_raids.message("panel_total", "防衛値の合計：%.1f")
		% float(breakdown["total"]))
	_defense_panel_text = "\n".join(lines)
	for line in lines:
		_defense_panel_label(line, 15 if line == lines[0] else 13)
	var fence_button := Button.new()
	fence_button.name = "DefenseMakeFenceButton"
	fence_button.text = _raids.message("make_fence_button", "柵を作る")
	_style_button(fence_button)
	fence_button.pressed.connect(func() -> void:
		close_defense_panel()
		_on_recipe_pressed("fence"))
	_defense_panel_box.add_child(fence_button)
	var lamp_button := Button.new()
	lamp_button.name = "DefenseMakeWardLampButton"
	lamp_button.text = _raids.message("make_ward_lamp_button",
		"魔除けの灯りを作る")
	_style_button(lamp_button)
	lamp_button.pressed.connect(func() -> void:
		close_defense_panel()
		_on_recipe_pressed("ward_lamp"))
	_defense_panel_box.add_child(lamp_button)
	var close_button := Button.new()
	close_button.name = "DefenseCloseButton"
	close_button.text = _raids.message("close_button", "閉じる")
	_style_button(close_button)
	close_button.pressed.connect(close_defense_panel)
	_defense_panel_box.add_child(close_button)



## Outdoor work minutes after weather / darkness scaling, with a
## fractional carry so small advances are not lost (V.1).
func _scaled_outdoor_minutes(minutes: int) -> int:
	if minutes <= 0:
		return 0
	var cell := _settler_cell()
	var near_light: bool = area_view.is_near_fire(cell, 4) \
		or area_view.is_sheltered(cell)
	var multiplier := _seasons.work_multiplier(today_weather(),
		_clock.season_index, _clock.minute_of_day, near_light)
	_work_minutes_carry += float(minutes) * multiplier
	var scaled := floori(_work_minutes_carry)
	_work_minutes_carry -= float(scaled)
	return scaled


## Seasonal gather yield with a fractional carry per item, so
## winter x0.7 and summer berries x1.5 average out (V.1).
func _seasonal_gather_amount(item_id: String, amount: int) -> int:
	var multiplier := _seasons.gather_multiplier(
		_clock.season_index, item_id)
	if is_equal_approx(multiplier, 1.0):
		return amount
	var total := float(amount) * multiplier \
		+ float(_gather_carry.get(item_id, 0.0))
	var gained := floori(total)
	_gather_carry[item_id] = total - float(gained)
	return gained


func _process(delta: float) -> void:
	settler.movement_paused = _clock.paused
	if _game_started and not _clock.paused:
		_play_seconds += delta
	settler.movement_speed_multiplier = _clock.speed_multiplier \
		* _seasons.movement_multiplier(today_weather())
	var absolute_start_minute: int = _clock.total_day_index * 1440 + _clock.minute_of_day
	var previous_day_index: int = _clock.total_day_index
	var advanced_minutes: int = _clock.advance(delta)
	if _saving_label_remaining > 0.0:
		_saving_label_remaining -= delta
		if _saving_label_remaining <= 0.0 and is_instance_valid(_saving_label):
			_saving_label.visible = false
	if advanced_minutes > 0:
		if _clock.total_day_index != previous_day_index:
			area_view.advance_day(_clock.total_day_index)
			# Regenerating far-gather spots refill (U.1).
			_areas.regenerate_spots(_area_state())
			# Morning guidance bubble, once a day (appendix O.2).
			if _game_started and _goal_index >= 0 \
					and _goal_index < _goals.goals.size():
				_show_goal_bubble(_goal_index)
		# Autosave every morning at 6:00 (appendix M.3): fire once when
		# the clock crosses a 6:00 boundary while playing.
		if _game_started:
			var absolute_now: int = _clock.total_day_index * 1440 + _clock.minute_of_day
			if floori(float(absolute_start_minute - 360) / 1440.0) \
					< floori(float(absolute_now - 360) / 1440.0):
				autosave_now("morning_0600")
		var current_cell: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
		var sheltered: bool = area_view.is_sheltered(current_cell)
		var near_fire: bool = area_view.is_near_fire(current_cell, 4)
		_needs.advance(advanced_minutes, absolute_start_minute, settler.is_moving, sheltered, near_fire,
			_seasons.cold_multiplier(today_weather(), _clock.season_index,
				int(_inventory.get("winter_clothes", 0)) > 0))
	if _game_started:
		_handle_autonomous_action()
		# Mira scenario (S.1/S.2): appearance at 9:00, old-nail
		# replenishment in the morning, and dispatching a queued
		# visit/delivery once the resident is free (next morning
		# after an evening order, S.1).
		if advanced_minutes > 0:
			check_season_events()
			check_raid_events()
			check_mira_events()
			check_rita_events()
			check_traveler_events()
			check_immigrant_events()
		_dispatch_mira_action()
		if advanced_minutes > 0:
			var outdoor_minutes := _scaled_outdoor_minutes(advanced_minutes)
			advance_area_orders(outdoor_minutes)
			advance_immigrant_orders(outdoor_minutes)
		_dispatch_area_order()
		_dispatch_immigrant_action()
		# Construction (Q.2/Q.3): the resident carries and builds
		# when no harvest order or escape move claims them; sleep
		# interrupts and progress is kept. Walking to Mira claims
		# the resident the same way, so carried materials cannot
		# eat into the delivery on the way.
		if advanced_minutes > 0 and not _needs.sleeping and _life_action.is_empty() \
				and _harvest_orders.is_empty() \
				and _pending_placement_recipe_id.is_empty() \
				and not _mira_walking() and not _area_order_active() \
				and not _immigrant_action_active():
			advance_construction(_scaled_outdoor_minutes(advanced_minutes))
			_send_settler_to_construction()
			_advance_auto_craft(advanced_minutes)
			_advance_or_start_leisure(advanced_minutes)
	_update_camera_targets()
	_update_daylight()
	_ui_refresh_remaining -= delta
	if _ui_refresh_remaining <= 0.0:
		_ui_refresh_remaining = 0.25
		_update_clock_display()
		_update_needs_display()

## Life actions (appendix R.1): walk to the bed / food / fire first,
## recover only after arriving. Interrupted harvest orders and
## construction keep their progress and resume afterwards.
func _handle_autonomous_action() -> void:
	if not _life_action.is_empty():
		_advance_life_action()
		return
	var cell: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	var sheltered: bool = area_view.is_sheltered(cell)
	var near_fire: bool = area_view.is_near_fire(cell, 4)
	var action: String = _needs.choose_action(_clock.total_day_index, _clock.minute_of_day, int(_inventory["berries"]), sheltered, near_fire)
	match action:
		"sleep", "eat", "warm":
			_begin_life_action(action)
		"wake":
			_needs.wake_up()
			settler.set_sleeping(false)
			_resume_pending_instruction()
			settler.show_bubble(_autonomy.message("wake", "朝だな。"))
			_sleep_skip_button.visible = false
		"hungry":
			settler.show_bubble(_autonomy.message("hungry", "食べ物がないな。"))


func _settler_cell() -> Vector2i:
	return area_view.world_to_tile(area_view.to_local(settler.global_position))


## Nearest walkable cell beside any object of the given kinds
## (adjacent counts; the footprint itself may be unwalkable).
func _cell_beside_kinds(kinds: Array, start: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_distance := 2147483647
	for object_data in area_view.get_object_snapshot():
		if not kinds.has(str(object_data.get("kind", ""))):
			continue
		var anchor_data: Array = object_data.get("anchor", [0, 0])
		var size_data: Array = object_data.get("footprint", [1, 1])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		for y in range(anchor.y - 1, anchor.y + size.y + 1):
			for x in range(anchor.x - 1, anchor.x + size.x + 1):
				var candidate := Vector2i(x, y)
				if not area_view.is_tile_walkable(candidate):
					continue
				var distance := candidate.distance_squared_to(start)
				if distance < best_distance and not area_view.find_path(start, candidate).is_empty():
					best_distance = distance
					best = candidate
	return best


func _indoor_cell(start: Vector2i) -> Vector2i:
	for building in area_view.get_building_snapshot():
		if not bool(building.get("is_room", false)):
			continue
		var anchor_data: Array = building.get("anchor", [0, 0])
		var size_data: Array = building.get("footprint", [0, 0])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		var best := Vector2i(-1, -1)
		var best_distance := 2147483647
		for y in range(anchor.y + 1, anchor.y + size.y - 1):
			for x in range(anchor.x + 1, anchor.x + size.x - 1):
				var candidate := Vector2i(x, y)
				if area_view.is_tile_walkable(candidate) \
						and candidate.distance_squared_to(start) < best_distance \
						and not area_view.find_path(start, candidate).is_empty():
					best_distance = candidate.distance_squared_to(start)
					best = candidate
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


## Where a life action happens: {cell, place_kind, fallback}.
## Sleep: own bed/grass bed, else beside the fire, else indoors,
## else here. Eat: storage box / stove, else here (stockpile).
## Warm: beside fire/stove within the radius, else indoors, else here.
func _life_action_place(kind: String) -> Dictionary:
	var start := _settler_cell()
	match kind:
		"sleep":
			for place_kind in ["bed", "grass_bed"]:
				var cell := _cell_beside_kinds([place_kind], start)
				if cell.x >= 0:
					return {"cell": cell, "place_kind": place_kind, "fallback": false}
			var fire_cell := _cell_beside_kinds(["campfire", "stove"], start)
			if fire_cell.x >= 0:
				return {"cell": fire_cell, "place_kind": "ground", "fallback": false}
			var indoor := _indoor_cell(start)
			if indoor.x >= 0:
				return {"cell": indoor, "place_kind": "ground", "fallback": false}
		"eat":
			var cell := _cell_beside_kinds(_autonomy.life.get("food_place_kinds", ["storage_box", "stove"]), start)
			if cell.x >= 0:
				return {"cell": cell, "place_kind": "food", "fallback": false}
			return {"cell": start, "place_kind": "food", "fallback": false}
		"warm":
			var radius := int(_autonomy.life.get("warm_radius_tiles", 4))
			if area_view.is_near_fire(start, radius) or area_view.is_indoor(start):
				return {"cell": start, "place_kind": "warm", "fallback": false}
			var fire_cell := _cell_beside_kinds(["campfire", "stove"], start)
			if fire_cell.x >= 0:
				return {"cell": fire_cell, "place_kind": "warm", "fallback": false}
			var indoor := _indoor_cell(start)
			if indoor.x >= 0:
				return {"cell": indoor, "place_kind": "warm", "fallback": false}
	return {"cell": start, "place_kind": "ground", "fallback": true}


func _begin_life_action(kind: String) -> void:
	var place := _life_action_place(kind)
	var cell: Vector2i = place["cell"]
	_life_action = {
		"kind": kind,
		"phase": "moving",
		"target": [cell.x, cell.y],
		"place_kind": str(place.get("place_kind", "ground")),
		"fallback": bool(place.get("fallback", false)),
	}
	# Interrupting work keeps its progress (orders stay queued,
	# ghost progress is stored on the ghost); auto-craft restarts.
	_auto_craft_job = {}
	_leisure_action = {}
	if _mira_walking():
		_mira_state()["pending_phase"] = "waiting"
	settler.stop_moving()
	var bubble_key: String = str({"sleep": "go_sleep", "eat": "go_eat", "warm": "go_warm"}.get(kind, ""))
	if cell == _settler_cell():
		_arrive_life_action()
	else:
		settler.show_bubble(_autonomy.message(bubble_key, ""))
		var path: Array[Vector2i] = area_view.find_path(_settler_cell(), cell)
		if path.is_empty():
			_life_action["fallback"] = true
			_life_action["target"] = [_settler_cell().x, _settler_cell().y]
			_arrive_life_action()
		else:
			settler.follow_path(path, area_view.tile_size)


func _arrive_life_action() -> void:
	_life_action["phase"] = "doing"
	match str(_life_action.get("kind", "")):
		"sleep":
			var quality := _autonomy.sleep_quality(str(_life_action.get("place_kind", "ground")))
			if bool(_life_action.get("fallback", false)):
				quality *= float(_autonomy.life.get("unreachable_recovery_factor", 0.5))
			_needs.sleep_quality = quality
			var daytime_recovery: bool = _clock.minute_of_day >= 360 and _clock.minute_of_day < 1320
			_needs.begin_sleep(daytime_recovery)
			settler.set_sleeping(true)
			settler.show_bubble(_autonomy.message("sleep_here", "眠くなった。おやすみ。"))
			_sleep_skip_button.visible = not daytime_recovery
		"eat":
			if int(_inventory["berries"]) > 0:
				_inventory["berries"] = int(_inventory["berries"]) - 1
				_needs.eat(_clock.total_day_index, _clock.minute_of_day)
				settler.show_bubble(_autonomy.message("eat", "木の実を食べる。"))
				_refresh_inventory()
			_finish_life_action()
		"warm":
			_needs.warm_fallback = bool(_life_action.get("fallback", false))
			if _last_warm_note_day != _clock.total_day_index:
				_last_warm_note_day = _clock.total_day_index
				settler.show_bubble(_autonomy.message("warm", "あたたかい。"))


func _finish_life_action() -> void:
	_life_action = {}
	_needs.warm_fallback = false
	_resume_pending_instruction()


func _advance_life_action() -> void:
	var kind := str(_life_action.get("kind", ""))
	if str(_life_action.get("phase", "")) == "moving":
		if not settler.is_moving:
			_arrive_life_action()
		return
	match kind:
		"sleep":
			var action: String = _needs.choose_action(_clock.total_day_index,
				_clock.minute_of_day, int(_inventory["berries"]), false, false)
			if action == "wake":
				_needs.wake_up()
				settler.set_sleeping(false)
				_sleep_skip_button.visible = false
				settler.show_bubble(_autonomy.message("wake", "朝だな。"))
				_finish_life_action()
		"warm":
			if _needs.body_temperature >= float(_autonomy.life.get("warm_target_temperature", 70.0)):
				_finish_life_action()
		_:
			_finish_life_action()


## Auto-craft (R.2): only with free hands. Torches to the stock
## target; planks only for a waiting ghost's deficit. Materials are
## taken on completion, so an interruption loses nothing.
func _advance_auto_craft(minutes: int) -> void:
	if minutes <= 0 or not _auto_craft_enabled \
			or not bool(_resident_auto_craft.get("gard", true)):
		return
	if _auto_craft_job.is_empty():
		if _autonomy.evening_blocks_new_work(_clock.minute_of_day):
			return
		# Construction that can proceed claims the resident first;
		# auto-craft fills the wait (e.g. planks for a ghost).
		for ghost in _ghosts:
			if ConstructionSystemScript.is_fully_delivered(ghost):
				return
			for item_id in ConstructionSystemScript.remaining_materials(ghost):
				if int(_inventory.get(item_id, 0)) > 0:
					return
		var remaining_list: Array = []
		for ghost in _ghosts:
			remaining_list.append(ConstructionSystemScript.remaining_materials(ghost))
		var reserve: Dictionary = _world_extras.get("reserve_settings", {})
		var plan: Dictionary = _autonomy.plan_auto_craft(_inventory, remaining_list,
			reserve, _auto_craft_enabled and bool(_resident_auto_craft.get("gard", true)))
		if plan.is_empty():
			return
		_auto_craft_job = {"item_id": str(plan["item_id"]),
			"costs": plan["costs"], "progress_minutes": 0}
	_auto_craft_job["progress_minutes"] = int(_auto_craft_job.get("progress_minutes", 0)) + minutes
	if int(_auto_craft_job["progress_minutes"]) < _autonomy.craft_minutes():
		return
	var costs: Dictionary = _auto_craft_job.get("costs", {})
	for item_id in costs:
		if int(_inventory.get(item_id, 0)) < int(costs[item_id]):
			_auto_craft_job = {}
			return
	for item_id in costs:
		_inventory[item_id] = int(_inventory[item_id]) - int(costs[item_id])
	var made := str(_auto_craft_job.get("item_id", ""))
	_inventory[made] = int(_inventory.get(made, 0)) + 1
	_auto_craft_job = {}
	settler.show_bubble(_autonomy.message("auto_craft_" + made, "作った。"))
	_refresh_inventory()


func set_auto_craft_enabled(enabled: bool) -> void:
	_auto_craft_enabled = enabled
	if not enabled:
		_auto_craft_job = {}
	var settings: Dictionary = _saves.load_settings()
	settings["auto_craft_enabled"] = enabled
	_saves.save_settings(settings)


func get_life_action_snapshot() -> Dictionary:
	return _life_action.duplicate(true)


## --- R.5 step 2: leisure, reserve UI, per-resident switch, chat ---

func set_resident_auto_craft_enabled(resident_id: String, enabled: bool) -> void:
	_resident_auto_craft[resident_id] = enabled
	if not enabled and resident_id == "gard":
		_auto_craft_job = {}
	var settings: Dictionary = _saves.load_settings()
	settings["auto_craft_enabled_by_resident"] = _resident_auto_craft.duplicate(true)
	_saves.save_settings(settings)
	if resident_id == "gard" and is_instance_valid(_resident_auto_craft_toggle):
		_resident_auto_craft_toggle.set_pressed_no_signal(enabled)


func get_reserve_settings() -> Dictionary:
	return (_world_extras.get("reserve_settings", {}) as Dictionary).duplicate(true)


## Reserve (lock) materials auto-craft must not touch (R.2). Stored
## in the world state, so each save slot keeps its own reserve.
func set_reserve(item_id: String, amount: int) -> void:
	var reserve: Dictionary = _world_extras.get("reserve_settings", {})
	var clamped := _autonomy.clamp_reserve(amount)
	if clamped > 0:
		reserve[item_id] = clamped
	else:
		reserve.erase(item_id)
	_world_extras["reserve_settings"] = reserve
	_sync_reserve_ui()
	_refresh_mira_panel()


func _sync_reserve_ui() -> void:
	var reserve: Dictionary = _world_extras.get("reserve_settings", {})
	for item_id in _reserve_spinboxes:
		var spin: SpinBox = _reserve_spinboxes[item_id]
		if is_instance_valid(spin):
			spin.set_value_no_signal(int(reserve.get(str(item_id), 0)))


func get_leisure_snapshot() -> Dictionary:
	return _leisure_action.duplicate(true)


func _present_object_kinds() -> Array:
	var kinds: Array = []
	for object_data in area_view.get_object_snapshot():
		var kind := str(object_data.get("kind", ""))
		if not kinds.has(kind):
			kinds.append(kind)
	return kinds


## Leisure (R.3, priority 9): only with truly free hands - no life
## action, no orders, no construction/auto-craft claiming the
## resident. Evening leisure is the point of the 18:00 rule.
func _leisure_idle() -> bool:
	return _life_action.is_empty() and not _needs.sleeping \
		and _harvest_orders.is_empty() and _pending_resource_id.is_empty() \
		and _pending_placement_recipe_id.is_empty() and _auto_craft_job.is_empty()


func _advance_or_start_leisure(minutes: int) -> void:
	if minutes <= 0:
		return
	if not _leisure_idle():
		_leisure_action = {}
		return
	if _leisure_action.is_empty():
		# Auto-craft (priority 7) claims free hands before leisure,
		# except in the evening when no new work starts.
		if not _autonomy.evening_blocks_new_work(_clock.minute_of_day) \
				and _auto_craft_enabled \
				and bool(_resident_auto_craft.get("gard", true)):
			var remaining_list: Array = []
			for ghost in _ghosts:
				remaining_list.append(ConstructionSystemScript.remaining_materials(ghost))
			if not _autonomy.plan_auto_craft(_inventory, remaining_list,
					get_reserve_settings(), true).is_empty():
				return
		_start_leisure()
		return
	_advance_leisure(minutes)


func _start_leisure() -> void:
	var activity := _autonomy.choose_leisure(
		_present_object_kinds(), _leisure_rotation, _needs.energy)
	if activity.is_empty():
		return
	var kinds: Array = activity.get("place_kinds", [])
	var cell := _settler_cell()
	var place_kind := ""
	if not kinds.is_empty():
		cell = _cell_beside_kinds(kinds, cell)
		if cell.x < 0:
			return
		for kind in kinds:
			if _present_object_kinds().has(str(kind)):
				place_kind = str(kind)
				break
	else:
		# A walk: a nearby walkable cell, rotating direction.
		var offsets := [Vector2i(3, 0), Vector2i(0, 3), Vector2i(-3, 0), Vector2i(0, -3),
			Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]
		for i in offsets.size():
			var candidate: Vector2i = _settler_cell() + offsets[(_leisure_rotation + i) % offsets.size()]
			if area_view.is_tile_walkable(candidate) \
					and not area_view.find_path(_settler_cell(), candidate).is_empty():
				cell = candidate
				break
	_leisure_action = {
		"id": str(activity.get("id", "walk")),
		"label": str(activity.get("label", "休憩中")),
		"bubble": str(activity.get("bubble", "")),
		"phase": "moving",
		"target": [cell.x, cell.y],
		"place_kind": place_kind,
		"remaining_minutes": _autonomy.leisure_minutes(activity, _leisure_rotation),
	}
	if cell == _settler_cell():
		_arrive_leisure()
	else:
		var path: Array[Vector2i] = area_view.find_path(_settler_cell(), cell)
		if path.is_empty():
			_leisure_action = {}
			_leisure_rotation += 1
		else:
			settler.follow_path(path, area_view.tile_size)


func _arrive_leisure() -> void:
	_leisure_action["phase"] = "doing"
	var now_msec := Time.get_ticks_msec()
	if now_msec - _last_leisure_bubble_msec \
			>= int(_autonomy.leisure_bubble_interval_seconds() * 1000.0):
		_last_leisure_bubble_msec = now_msec
		var bubble := str(_leisure_action.get("bubble", ""))
		if not bubble.is_empty():
			settler.show_bubble(bubble)


func _advance_leisure(minutes: int) -> void:
	if str(_leisure_action.get("phase", "")) == "moving":
		if not settler.is_moving:
			_arrive_leisure()
		return
	# A nap recovers like sleep, scaled by the bed (R.3).
	if str(_leisure_action.get("id", "")) == "nap":
		var quality := _autonomy.sleep_quality(str(_leisure_action.get("place_kind", "grass_bed")))
		_needs.energy = minf(100.0, _needs.energy + 15.0 * quality * float(minutes) / 60.0)
	_leisure_action["remaining_minutes"] = \
		int(_leisure_action.get("remaining_minutes", 0)) - minutes
	if int(_leisure_action["remaining_minutes"]) <= 0:
		_leisure_action = {}
		_leisure_rotation += 1


## Conversation bubble when another resident is near (3.4). The
## second resident arrives in stage 3; this hook is what that
## system calls, with the radius/cooldown from data/autonomy.json.
func try_conversation(partner_name: String, partner_cell: Vector2i) -> bool:
	var distance := float(_settler_cell().distance_to(partner_cell))
	var now_absolute: int = int(_clock.total_day_index) * 1440 + int(_clock.minute_of_day)
	if not _autonomy.can_converse(distance, _conversation_last_minute, now_absolute):
		return false
	_conversation_last_minute = now_absolute
	settler.show_bubble(_autonomy.conversation_line(_leisure_rotation, partner_name))
	return true


# --- First immigrant Mira (appendix S) ---
# Appearance, candidate panel, visit/delivery as walked orders,
# old-nail replenishment (S.1/S.2), then the one-day stay with
# axe sharpening, migration judgement and resident life (S.3/S.4).
# While "accept immigrants" is off (the alone path) the scenario
# freezes in place and no appearance notification is shown.

## Scenario state, stored in the save's immigrants section (S.5).
## The returned dictionary is the stored one; mutate it in place.
func _mira_state() -> Dictionary:
	if _mira.config.is_empty():
		_mira.load_config()
	var immigrants = _world_extras.get("immigrants", {})
	if not immigrants is Dictionary:
		immigrants = {}
		_world_extras["immigrants"] = immigrants
	var normalized := _mira.normalize_state(immigrants.get("mira", {}))
	immigrants["mira"] = normalized
	return normalized


func get_mira_state() -> Dictionary:
	return _mira_state().duplicate(true)


func mira_state_id() -> String:
	return str(_mira_state().get("state", "not_appeared"))


func is_mira_present() -> bool:
	return _mira.is_present(_mira_state())


func _mira_walking() -> bool:
	var state := _mira_state()
	return not str(state.get("pending_action", "")).is_empty() \
		and str(state.get("pending_phase", "")) == "walking"


func _stove_present() -> bool:
	return _present_object_kinds().has("stove")


func _note_stove_completed() -> void:
	var state := _mira_state()
	if int(state.get("stove_completed_day", -1)) < 0:
		state["stove_completed_day"] = _clock.total_day_index


## Mirror Mira (and her cart / marker) into both views (S.1).
func _refresh_mira_presence() -> void:
	var state := _mira_state()
	var present := _mira.is_present(state)
	var cart_fixed := str(state.get("state", "")) in [
		"awaiting_one_day_stay", "one_day_stay",
		"awaiting_migration", "resident"]
	var state_id := str(state.get("state", ""))
	if state_id in ["one_day_stay", "resident"]:
		_mira_cell = _mira_base_cell()
	else:
		_mira_cell = _mira.appearance_tile()
	var center: Vector2 = area_view.tile_center(_mira_cell)
	for node in [_mira_node, _mini_mira_node]:
		if not is_instance_valid(node):
			continue
		node.position = center
		node.set("working_bubble", _mira.message("working_bubble", ""))
		node.call("set_present", present, cart_fixed,
			present and state_id != "resident",
			state_id not in ["one_day_stay", "resident"])


func _mira_at(local_position: Vector2) -> bool:
	if not is_mira_present():
		return false
	var center: Vector2 = area_view.tile_center(_mira_cell)
	return center.distance_to(local_position) <= 34.0


## Time-driven scenario events: stove completion polling (covers
## stoves placed before this state existed), appearance at 9:00
## with a one-time notification, and the morning old-nail check.
func set_accept_immigrants(enabled: bool) -> void:
	_accept_immigrants = enabled
	if is_instance_valid(_accept_immigrants_toggle):
		_accept_immigrants_toggle.set_pressed_no_signal(enabled)
	var settings: Dictionary = _saves.load_settings()
	settings["accept_immigrants"] = enabled
	_saves.save_settings(settings)
	if enabled:
		check_mira_events()
		check_immigrant_events()


## Move-in-ready vacant house (S.4): a finished vacant_house with
## a bed inside its footprint or directly beside it (indoor bed
## placement inside a placed house arrives with the stage-4
## interior work; beside the house counts until then). Returns
## the house object id, or "" when none is ready. The house Mira
## already lives in counts as hers.
func ready_vacant_house_id() -> String:
	var beds: Array = []
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) == "bed":
			beds.append(object_data)
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) != "vacant_house":
			continue
		# A house a migrated candidate lives in is not Mira's (H.3).
		var taken := false
		for candidate_id in _immigrants.candidate_ids():
			var entry := _immigrant_entry(candidate_id)
			if str(entry.get("state", "")) == "resident" \
					and str(entry.get("house_id", "")) \
						== str(object_data.get("id", "")):
				taken = true
		if taken:
			continue
		var anchor_data: Array = object_data.get("anchor", [0, 0])
		var size_data: Array = object_data.get("footprint", [6, 5])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		for bed in beds:
			var bed_anchor: Array = bed.get("anchor", [0, 0])
			var bed_size: Array = bed.get("footprint", [2, 1])
			var bx := int(bed_anchor[0])
			var by := int(bed_anchor[1])
			if bx + int(bed_size[0]) >= anchor.x - 1 \
					and bx <= anchor.x + size.x + 1 \
					and by + int(bed_size[1]) >= anchor.y - 1 \
					and by <= anchor.y + size.y + 1:
				return str(object_data.get("id", ""))
	return ""


func mira_migration_check() -> Dictionary:
	var residents := 2 if mira_state_id() == "resident" else 1
	return _mira.migration_check(
		not ready_vacant_house_id().is_empty(), _stove_present(),
		int(_inventory.get("berries", 0)), residents)


## Where Mira spends the stay / resident life: beside the fire,
## stove or storage box, else beside the hut (S.3, appendix R.3).
func _mira_base_cell() -> Vector2i:
	var kinds: Array = _mira.stay.get("leisure_place_kinds",
		["campfire", "stove", "storage_box"])
	var cell := _cell_beside_kinds(kinds, _settler_cell())
	if cell.x >= 0:
		return cell
	return _indoor_cell(_settler_cell()) \
		if _indoor_cell(_settler_cell()).x >= 0 else _settler_cell()


func check_mira_events() -> void:
	if _stove_present():
		_note_stove_completed()
	if not _accept_immigrants and mira_state_id() != "resident":
		return
	var state := _mira_state()
	if _mira.appearance_due(state, _clock.total_day_index,
			_clock.minute_of_day):
		state["state"] = "awaiting_meeting"
		state["appeared_day"] = _clock.total_day_index
		if not bool(state.get("appearance_notified", false)):
			state["appearance_notified"] = true
			add_notification(
				str(_mira.appearance.get("notification_kind", "info")),
				str(_mira.appearance.get("notification_text",
					"獣道の方で、誰かが荷車を直しているようだ")))
		_refresh_mira_presence()
		_refresh_mira_panel()
	_check_mira_nail_replenishment()
	_check_mira_stay_and_migration()
	if mira_state_id() == "resident":
		try_conversation(str(_mira.candidate.get("name", "ミラ")),
			_mira_cell)


## S.3/S.4: stay arrival and axe sharpening, the shared meal,
## evening return or overnight stay, next-morning migration
## judgement, and the invited arrival from awaiting_migration.
func _check_mira_stay_and_migration() -> void:
	var state := _mira_state()
	var state_id := str(state.get("state", ""))
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	if _mira.stay_due(state, today, minute):
		state["state"] = "one_day_stay"
		state["stay_day"] = today
		state["stay_ate"] = false
		var sharpen_now := not bool(state.get("axe_sharpened", false))
		if sharpen_now:
			state["axe_sharpened"] = true
		_refresh_mira_presence()
		add_notification("info", _mira.message("stay_arrived",
			"ミラが拠点へ来た。"))
		if is_instance_valid(_mira_node):
			_mira_node.call("show_bubble",
				_mira.message("stay_bubble", "いい場所だね"))
		if sharpen_now:
			add_notification("info", _mira.message("axe_sharpened",
				"ミラが斧を研いでくれた。"))
			_refresh_inventory()
		_refresh_mira_panel()
		return
	if state_id == "one_day_stay":
		if not bool(state.get("stay_ate", false)) \
				and minute >= int(_mira.stay.get("meal_minute", 720)):
			state["stay_ate"] = true
			if int(_inventory.get("berries", 0)) > 0:
				_inventory["berries"] = int(_inventory["berries"]) - 1
				_refresh_inventory()
				if is_instance_valid(_mira_node):
					_mira_node.call("show_bubble",
						_mira.message("stay_meal_bubble", "一緒に食べよう"))
		if today > int(state.get("stay_day", -1)) \
				and minute >= int(_mira.migration.get("arrive_minute", 540)):
			_judge_mira_migration()
		elif minute >= int(_mira.stay.get("leave_minute", 1080)) \
				and ready_vacant_house_id().is_empty():
			# No house to stay in: back to the trail at 18:00,
			# the stay still counts as complete (S.3).
			state["state"] = "awaiting_migration"
			_refresh_mira_presence()
			add_notification("info", _mira.message(
				"stay_leave_no_house", "ミラは獣道へ帰った。"))
			_refresh_mira_panel()
		return
	if state_id == "awaiting_migration" \
			and int(state.get("invite_day", -1)) >= 0 \
			and today >= int(state["invite_day"]) \
			and minute >= int(_mira.migration.get("arrive_minute", 540)):
		state["invite_day"] = -1
		_judge_mira_migration()


## Migration judgement shared by the stay's next morning and the
## invited arrival: ready -> resident, missing -> back to the
## trail as awaiting_migration with one line about what is short.
func _judge_mira_migration() -> void:
	var check := mira_migration_check()
	var state := _mira_state()
	if bool(check.get("ready", false)):
		state["state"] = "resident"
		state["resident_day"] = _clock.total_day_index
		state["vacant_house_id"] = ready_vacant_house_id()
		_resident_auto_craft["mira"] = bool(
			_resident_auto_craft.get("mira", true))
		_refresh_mira_presence()
		add_notification(
			str(_mira.migration.get("notification_kind", "important")),
			str(_mira.migration.get("notification_text",
				"ミラが移り住んだ")))
		if bool(check.get("food_warning", false)):
			add_notification("info", _mira.message(
				"migration_food_warning", "食料が少し心配だ。"))
		settler.show_bubble(_mira.message("welcome_bubble",
			"今夜は歓迎の夕食だ"))
		if is_instance_valid(_mira_node):
			_mira_node.call("show_bubble",
				_mira.message("resident_bubble", "ここが私の家か"))
		_refresh_mira_panel()
		autosave_now("mira_resident")
		check_season_events()
		return
	state["state"] = "awaiting_migration"
	var missing: Array = check.get("missing", [])
	var line := _mira.message("migration_missing_house",
		"住む家がまだないみたい。") if missing.has("house") \
		else _mira.message("migration_missing_stove",
			"かまどがあれば暮らせる。")
	add_notification("info", line)
	_refresh_mira_presence()
	_refresh_mira_panel()


## Panel button from awaiting_migration (S.4): she comes at
## 9:00 tomorrow and the judgement runs again. The request and
## stay are not repeated.
func order_mira_invite() -> bool:
	var state := _mira_state()
	if str(state.get("state", "")) != "awaiting_migration":
		return false
	if not bool(mira_migration_check().get("ready", false)):
		_status_label.text = _mira.message("invite_not_ready",
			"まだ条件が揃っていない。")
		_refresh_mira_panel()
		return false
	_mira_state()["invite_day"] = _clock.total_day_index + 1
	_status_label.text = _mira.message("invite_ordered",
		"明日、ミラが来る。")
	_refresh_mira_panel()
	return true


## S.2: while the request is open, if inventory + unharvested old
## nails fell below the request amount, put the deficit back
## around the hut the next morning so gathering never dead-ends.
func _check_mira_nail_replenishment() -> void:
	var state := _mira_state()
	if str(state.get("state", "")) != "request":
		return
	if _clock.minute_of_day < int(_mira.old_nails.get(
			"replenish_minute", 360)):
		return
	if int(state.get("last_nail_check_day", -1)) >= _clock.total_day_index:
		return
	state["last_nail_check_day"] = _clock.total_day_index
	var deficit := _mira.nail_replenishment(
		int(_inventory.get("old_nail", 0)),
		area_view.total_resource_amount("old_nail"))
	if deficit <= 0:
		return
	if area_view.add_resource_amount("old_nail", deficit) > 0:
		add_notification("info", _mira.message("nails_replenished",
			"小屋の周りで、古い釘がまた見つかった。"))
		_refresh_mira_panel()


## Queue "会いに行く" as an ordinary order (S.1): Gard walks to
## the beast-trail entrance; after 18:00 it carries to tomorrow.
func order_mira_visit() -> bool:
	var state := _mira_state()
	if str(state.get("state", "")) != "awaiting_meeting":
		return false
	if not str(state.get("pending_action", "")).is_empty():
		return false
	state["pending_action"] = "visit"
	state["pending_phase"] = "waiting"
	_status_label.text = _mira.message(
		"visit_waiting_evening" if _autonomy.evening_blocks_new_work(
			_clock.minute_of_day) else "visit_ordered",
		"ミラに会いに行く指示を予約した。")
	_refresh_mira_panel()
	_dispatch_mira_action()
	return true


## Queue "渡す" (S.2): nothing is consumed until Gard arrives;
## materials are taken from the inventory only on arrival.
func order_mira_delivery() -> bool:
	var state := _mira_state()
	if str(state.get("state", "")) != "request":
		return false
	if not str(state.get("pending_action", "")).is_empty():
		return false
	if not _mira.request_fulfilled(_inventory, get_reserve_settings()):
		_status_label.text = _mira.message("request_short",
			"材料がまだ足りない。")
		_refresh_mira_panel()
		return false
	state["pending_action"] = "deliver"
	state["pending_phase"] = "waiting"
	_status_label.text = _mira.message("deliver_ordered",
		"材料をミラに渡しに行く指示を予約した。")
	_refresh_mira_panel()
	_dispatch_mira_action()
	return true


func cancel_mira_order() -> bool:
	var state := _mira_state()
	if str(state.get("pending_action", "")).is_empty():
		return false
	state["pending_action"] = ""
	state["pending_phase"] = ""
	settler.stop_moving()
	_status_label.text = _mira.message("order_cancelled",
		"ミラへの指示を取り消した。")
	_refresh_mira_panel()
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()
	return true


## The panel's per-material gather button (S.2, same wording as
## the shortage notice in P.3). Only queues when pressed.
func order_mira_material(item_id: String) -> int:
	for row in _mira.request_rows(_inventory, get_reserve_settings()):
		if str(row["item_id"]) != item_id:
			continue
		var order_id := order_shortage_material(
			item_id, int(row["deficit"]))
		_refresh_mira_panel()
		return order_id
	return -1


## Walkable tile beside Mira with the shortest path from Gard,
## or his own tile when he is already next to her.
func _mira_visit_cell() -> Vector2i:
	var mira_tile := _mira.appearance_tile()
	var start := _settler_cell()
	if start.distance_to(mira_tile) <= 1.5 \
			and area_view.is_tile_walkable(start):
		return start
	var best := Vector2i(-1, -1)
	var best_length := 2147483647
	for offset in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1),
			Vector2i(-1, 1), Vector2i(1, 1), Vector2i.ZERO]:
		var candidate: Vector2i = mira_tile + offset
		if not area_view.is_tile_walkable(candidate):
			continue
		var path: Array[Vector2i] = area_view.find_path(start, candidate)
		if not path.is_empty() and path.size() < best_length:
			best_length = path.size()
			best = candidate
	return best


## Start walking for a queued Mira order when the resident is
## free: behind harvest orders, never after 18:00 (S.1), and
## interrupting leisure / auto-craft like a player order should.
func _dispatch_mira_action() -> bool:
	var state := _mira_state()
	if str(state.get("pending_action", "")).is_empty():
		return false
	if str(state.get("pending_phase", "")) == "walking":
		return true
	if _needs.sleeping or not _life_action.is_empty() \
			or not _harvest_orders.is_empty() \
			or not _pending_placement_recipe_id.is_empty():
		return false
	if _autonomy.evening_blocks_new_work(_clock.minute_of_day):
		return false
	var target := _mira_visit_cell()
	if target.x < 0:
		state["pending_action"] = ""
		state["pending_phase"] = ""
		_status_label.text = str(_order_messages.get("no_path",
			"そこまでの道が見つからない。"))
		settler.show_bubble(str(_order_messages.get(
			"no_path_bubble", "道が分からない…")))
		add_notification("info", _status_label.text)
		_refresh_mira_panel()
		return false
	_leisure_action = {}
	_auto_craft_job = {}
	state["pending_phase"] = "walking"
	_refresh_mira_panel()
	if target == _settler_cell():
		_complete_mira_action()
		return true
	var path: Array[Vector2i] = area_view.find_path(
		_settler_cell(), target)
	settler.follow_path(path, area_view.tile_size)
	return true


## Arrival at Mira: the meeting conversation (S.1) or the
## hand-over (S.2). Important progress autosaves right after (S.5).
func _complete_mira_action() -> void:
	var state := _mira_state()
	var action := str(state.get("pending_action", ""))
	state["pending_action"] = ""
	state["pending_phase"] = ""
	if action == "visit" \
			and str(state.get("state", "")) == "awaiting_meeting":
		state["state"] = "request"
		# First nail check is tomorrow morning (S.2).
		state["last_nail_check_day"] = _clock.total_day_index
		settler.show_bubble(_mira.message("meeting_gard",
			"荷車、直すのを手伝おうか"))
		if is_instance_valid(_mira_node):
			_mira_node.call("show_bubble",
				_mira.message("meeting_mira", "私はミラ。職人をしてる")
				+ "。" + _mira.message("meeting_request",
					"木材と古い釘がいるんだ"))
		_status_label.text = _mira.message("meeting_done",
			"ミラと出会った。")
		add_notification("info", _status_label.text)
		_refresh_mira_presence()
		open_mira_panel()
		autosave_now("mira_meeting")
	elif action == "deliver" \
			and str(state.get("state", "")) == "request":
		if _mira.request_fulfilled(_inventory, get_reserve_settings()):
			for item_id in _mira.request_items():
				_inventory[str(item_id)] = int(_inventory.get(
					str(item_id), 0)) - int(
					_mira.request_items()[item_id])
			state["state"] = "awaiting_one_day_stay"
			state["request_done_day"] = _clock.total_day_index
			settler.show_bubble(_mira.message("deliver_gard",
				"材料を持ってきたよ"))
			if is_instance_valid(_mira_node):
				_mira_node.call("show_bubble",
					_mira.message("deliver_mira", "ありがとう。これで直る。"))
			_status_label.text = _mira.message("deliver_done",
				"ミラに材料を渡した。")
			add_notification("info", _status_label.text)
			_refresh_inventory()
			_refresh_mira_presence()
			_refresh_mira_panel()
			autosave_now("mira_request_done")
		else:
			# Materials went to other uses on the way (S.2): the
			# request stays open, the panel shows the shortage.
			_status_label.text = _mira.message("deliver_short",
				"材料が足りなくなっていた。")
			settler.show_bubble(_status_label.text)
			open_mira_panel()
	_refresh_mira_panel()
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()


# --- Candidate panel (S.1/S.2) ---

func _build_mira_panel(canvas: CanvasLayer) -> void:
	_mira_panel = PanelContainer.new()
	_mira_panel.name = "MiraPanel"
	_mira_panel.position = Vector2(460, 420)
	_mira_panel.custom_minimum_size = Vector2(360, 0)
	_mira_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_mira_panel.add_theme_stylebox_override("panel", _panel_style())
	_mira_panel.visible = false
	canvas.add_child(_mira_panel)
	_mira_panel_box = VBoxContainer.new()
	_mira_panel_box.add_theme_constant_override("separation", 6)
	_mira_panel.add_child(_mira_panel_box)


func open_mira_panel() -> void:
	if not is_mira_present():
		return
	_refresh_mira_panel()
	if is_instance_valid(_mira_panel):
		_mira_panel.visible = true


func close_mira_panel() -> void:
	if is_instance_valid(_mira_panel):
		_mira_panel.visible = false


func is_mira_panel_visible() -> bool:
	return is_instance_valid(_mira_panel) and _mira_panel.visible


func mira_panel_text() -> String:
	return _mira_panel_text


func _mira_panel_label(text: String, size: int = 14,
		color: Color = Color("ece1c8")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(label, size, color)
	_mira_panel_box.add_child(label)
	return label


func _mira_panel_button(text: String, action: Callable,
		disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	_style_button(button)
	button.pressed.connect(action)
	_mira_panel_box.add_child(button)
	return button


## Name / job / specialty / current state / next operation, the
## request counts excluding reserve, and the action buttons.
func _refresh_mira_panel() -> void:
	if not is_instance_valid(_mira_panel_box):
		return
	for child in _mira_panel_box.get_children():
		_mira_panel_box.remove_child(child)
		child.queue_free()
	var state := _mira_state()
	var state_id := str(state.get("state", "not_appeared"))
	var pending := str(state.get("pending_action", ""))
	var lines: Array[String] = []
	lines.append("%s：%s" % [_mira.message("panel_title", "移民候補"),
		str(_mira.candidate.get("name", "ミラ"))])
	lines.append("職業：%s" % str(_mira.candidate.get("job", "職人")))
	lines.append("得意分野：%s" % str(
		_mira.candidate.get("specialty", "")))
	lines.append("現在の状態：%s（%s）" % [_mira.state_label(state_id),
		str(_mira.appearance.get("place_name", "獣道の入口"))])
	lines.append("次の操作：%s" % _mira.next_operation(state_id))
	_mira_panel_label(lines[0], 16, Color("f5d9a0"))
	for line in lines.slice(1):
		_mira_panel_label(line, 13)
	if state_id in ["request", "awaiting_one_day_stay"]:
		for row in _mira.request_rows(_inventory,
				get_reserve_settings()):
			var row_text := "%s %d/%d" % [str(row["name"]),
				mini(int(row["current"]), int(row["required"])),
				int(row["required"])]
			lines.append(row_text)
			_mira_panel_label(row_text, 13,
				Color("b8d9a0") if int(row["deficit"]) <= 0
				else Color("f0c8a0"))
			if state_id == "request" and int(row["deficit"]) > 0:
				var already := false
				for order in _harvest_orders:
					if str(order.get("kind", "")) == "target" \
							and str(order.get("item_id", "")) \
							== str(row["item_id"]):
						already = true
				_mira_panel_button(
					_mira.message("gather_button", "%sの採取指示を出す")
						% str(row["name"]),
					order_mira_material.bind(str(row["item_id"])),
					already)
	if state_id in ["one_day_stay", "awaiting_migration", "resident"]:
		var check := mira_migration_check()
		var house_line := _mira.message("house_ready", "空き家：あり") \
			if not ready_vacant_house_id().is_empty() \
			else _mira.message("house_missing", "空き家：まだない")
		var stove_line := _mira.message("stove_ready", "かまど：あり") \
			if _stove_present() \
			else _mira.message("stove_missing", "かまど：まだない")
		for line in [house_line, stove_line]:
			lines.append(line)
			_mira_panel_label(line, 13)
		if bool(check.get("food_warning", false)) and state_id != "resident":
			var food_line := _mira.message("food_warning", "食料の注意")
			lines.append(food_line)
			_mira_panel_label(food_line, 13, Color("f0c8a0"))
	if not pending.is_empty():
		_mira_panel_button(_mira.message("cancel_order_button",
			"指示を取り消す"), cancel_mira_order)
	elif state_id == "awaiting_meeting":
		_mira_panel_button(_mira.message("visit_button", "会いに行く"),
			order_mira_visit)
	elif state_id == "awaiting_migration":
		_mira_panel_button(_mira.message("invite_button", "迎えに行く"),
			order_mira_invite,
			not bool(mira_migration_check().get("ready", false))
				or int(state.get("invite_day", -1)) >= 0)
	elif state_id == "request":
		_mira_panel_button(_mira.message("deliver_button", "渡す"),
			order_mira_delivery,
			not _mira.request_fulfilled(_inventory,
				get_reserve_settings()))
	_mira_panel_button(_mira.message("close_button", "閉じる"),
		close_mira_panel)
	_mira_panel_text = "\n".join(lines)


## --- Immigrant candidates (appendix U.3) ---
## Slots on move-in-ready vacant houses, rumors of at most two
## candidates the next morning, invite / meeting / request
## hand-over and field work (U.5 step 2), then the one-day stay,
## migration judgement and resident life (step 3). State lives
## under immigrants["candidate_system"].

## Candidate-system state, stored in the save's immigrants
## section beside Mira (U.4). The returned dictionary is the
## stored one; mutate it in place.
func _immigrant_state() -> Dictionary:
	if _immigrants.config.is_empty():
		_immigrants.load_config()
	var immigrants: Dictionary = _world_extras.get("immigrants", {})
	if not immigrants is Dictionary:
		immigrants = {}
	var normalized := _immigrants.normalize_state(
		immigrants.get("candidate_system", {}))
	immigrants["candidate_system"] = normalized
	_world_extras["immigrants"] = immigrants
	return normalized


func get_immigrant_state() -> Dictionary:
	return _immigrant_state().duplicate(true)


func immigrant_candidate_state(candidate_id: String) -> String:
	return str(_immigrant_state().get("candidates", {}).get(
		candidate_id, {}).get("state", ""))


func _immigrant_entry(candidate_id: String) -> Dictionary:
	var candidates: Dictionary = _immigrant_state()["candidates"]
	if not candidates.has(candidate_id):
		candidates[candidate_id] = \
			_immigrants.default_candidate_state()
	return candidates[candidate_id]


func _immigrant_name(candidate_id: String) -> String:
	return str(_immigrants.candidate_data(candidate_id).get(
		"name", candidate_id))


## Houses already lived in (Mira or a migrated candidate) are
## not vacant, so they get no candidate slot (H.1/H.3).
func _occupied_house_ids() -> Array[String]:
	var ids: Array[String] = []
	if mira_state_id() == "resident":
		var mira_house := str(_mira_state().get(
			"vacant_house_id", ""))
		if not mira_house.is_empty():
			ids.append(mira_house)
	for candidate_id in _immigrants.candidate_ids():
		var entry := _immigrant_entry(candidate_id)
		if str(entry.get("state", "")) == "resident":
			var house_id := str(entry.get("house_id", ""))
			if not house_id.is_empty() and not ids.has(house_id):
				ids.append(house_id)
	return ids


## Gard + Mira + migrated candidates, for the food warning (H.5).
func resident_count() -> int:
	var count := 1
	if mira_state_id() == "resident":
		count += 1
	for candidate_id in _immigrants.candidate_ids():
		if immigrant_candidate_state(candidate_id) == "resident":
			count += 1
	return count


## All move-in-ready vacant houses (finished + bed, appendix E),
## excluding houses somebody already lives in.
func ready_vacant_house_ids() -> Array[String]:
	var beds: Array = []
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) == "bed":
			beds.append(object_data)
	var occupied := _occupied_house_ids()
	var ids: Array[String] = []
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) != "vacant_house":
			continue
		var house_id := str(object_data.get("id", ""))
		if house_id.is_empty() or occupied.has(house_id):
			continue
		var anchor_data: Array = object_data.get("anchor", [0, 0])
		var size_data: Array = object_data.get("footprint", [6, 5])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		for bed in beds:
			var bed_anchor: Array = bed.get("anchor", [0, 0])
			var bed_size: Array = bed.get("footprint", [2, 1])
			var bx := int(bed_anchor[0])
			var by := int(bed_anchor[1])
			if bx + int(bed_size[0]) >= anchor.x - 1 \
					and bx <= anchor.x + size.x + 1 \
					and by + int(bed_size[1]) >= anchor.y - 1 \
					and by <= anchor.y + size.y + 1:
				ids.append(house_id)
				break
	return ids


func _known_area_kinds() -> Array[String]:
	var kinds: Array[String] = []
	for node in _area_state().get("nodes", []):
		if str(node.get("state", "")) in ["known", "visited"]:
			var kind := str(node.get("kind", ""))
			if not kinds.has(kind):
				kinds.append(kind)
	return kinds


## One-way minutes to a candidate's meeting area (appendix G.3),
## from the nearest known area of that kind; base is on site.
func _immigrant_travel_minutes(candidate_id: String) -> int:
	var kind := str(_immigrants.candidate_data(candidate_id).get(
		"meeting_area_kind", "base"))
	if kind == "base":
		return 0
	var best := -1
	for node in _area_state().get("nodes", []):
		if str(node.get("kind", "")) != kind:
			continue
		if not str(node.get("state", "")) in ["known", "visited"]:
			continue
		var distance := int(node.get("distance", 1))
		if best < 0 or distance < best:
			best = distance
	return _areas.travel_minutes(maxi(best, 1))


func _facility_present(facility_id: String) -> bool:
	if facility_id == "stove":
		return _stove_present()
	return _present_object_kinds().has(facility_id)


func _immigrant_missing_facilities(candidate_id: String) -> Array[String]:
	var missing: Array[String] = []
	for facility_id in _immigrants.migration_facilities(candidate_id):
		if not _facility_present(facility_id):
			missing.append(_immigrants.facility_label(facility_id))
	return missing


func _immigrant_food_warning() -> bool:
	return _immigrants.food_warning(
		int(_inventory.get("berries", 0)), resident_count())


## Slot bookkeeping (H.1/H.3): a ready house without a slot gets
## one; a slot whose house stops being ready is dropped, and an
## in-progress candidate keeps their stage unbound until a new
## ready house rebinds them. Paused candidates claim a new slot
## before any new rumor.
func _sync_immigrant_slots() -> void:
	var state := _immigrant_state()
	var ready := ready_vacant_house_ids()
	var kept: Array = []
	for slot in state["slots"]:
		var house_id := str(slot.get("house_id", ""))
		if ready.has(house_id):
			kept.append(slot)
			continue
		var candidate_id := str(slot.get("candidate_id", ""))
		if not candidate_id.is_empty():
			var entry := _immigrant_entry(candidate_id)
			# A migrated candidate keeps their house and slot;
			# the house is occupied, so no new rumor uses it (H.3).
			if str(entry.get("state", "")) == "resident":
				kept.append(slot)
				continue
			if str(entry.get("house_id", "")) == house_id:
				entry["house_id"] = ""
				entry["pending_action"] = ""
				entry["pending_phase"] = ""
				entry["remaining"] = 0
				entry["invite_day"] = -1
				if str(entry.get("state", "")) == "stay":
					# House lost mid-stay: keep the stage, the
					# stay runs again once a house rebinds (H.3).
					entry["state"] = "stay_wait"
					entry["request_done_day"] = \
						_clock.total_day_index
					entry["stay_ate"] = false
				_status_label.text = _immigrants.message(
					"house_paused", "%sのシナリオは保持される。") \
					% _immigrant_name(candidate_id)
				add_notification("info", _status_label.text)
		for presented_id in slot.get("presented", []):
			var presented := _immigrant_entry(str(presented_id))
			if str(presented.get("state", "")) == "rumor":
				presented["state"] = ""
				presented["deprioritized"] = true
	state["slots"] = kept
	var slotted: Array[String] = []
	for slot in kept:
		slotted.append(str(slot.get("house_id", "")))
	for house_id in ready:
		if slotted.has(house_id):
			continue
		var slot := {"house_id": house_id, "state": "waiting",
			"presented": [], "candidate_id": "",
			"ready_day": _clock.total_day_index, "rumor_day": -1}
		for candidate_id in _immigrants.candidate_ids():
			var entry := _immigrant_entry(candidate_id)
			if str(entry.get("state", "")) in ["invited", "request",
					"stay_wait", "stay", "move_wait"] \
					and str(entry.get("house_id", "")).is_empty():
				entry["house_id"] = house_id
				slot["state"] = "active"
				slot["candidate_id"] = candidate_id
				_status_label.text = _immigrants.message(
					"house_rebound", "%sのシナリオが再開する。") \
					% _immigrant_name(candidate_id)
				add_notification("info", _status_label.text)
				break
		kept.append(slot)


## Present a rumor on one slot now: at most two eligible
## candidates (H.1). Returns how many were presented.
func _present_rumor(slot: Dictionary) -> int:
	var state := _immigrant_state()
	var eligible := _immigrants.eligible_ids(state, _known_area_kinds())
	var presented: Array = []
	for candidate_id in eligible:
		if presented.size() >= _immigrants.presented_max():
			break
		presented.append(candidate_id)
	if presented.is_empty():
		return 0
	for candidate_id in presented:
		var entry := _immigrant_entry(str(candidate_id))
		entry["state"] = "rumor"
		entry["presented_count"] = int(entry.get(
			"presented_count", 0)) + 1
		entry["deprioritized"] = false
	slot["state"] = "rumor"
	slot["presented"] = presented
	slot["rumor_day"] = _clock.total_day_index
	var names: Array[String] = []
	for candidate_id in presented:
		names.append(_immigrant_name(str(candidate_id)))
	_status_label.text = _immigrants.message("rumor_notification",
		"空き家の噂が届いた：%s") % "と".join(names)
	add_notification("info", _status_label.text)
	autosave_now("immigrant_rumor")
	_refresh_immigrant_panel()
	return presented.size()


## Time-driven candidate events: slots sync with the ready
## houses, stay / migration events run (U.5 step 3), and a house
## that became ready yesterday or earlier gets its rumor at 6:00
## (H.1), unless two scenarios already run. On the alone path
## scenarios freeze in place; residents keep living (U.3).
func check_immigrant_events() -> void:
	_sync_immigrant_slots()
	_refresh_immigrant_presence()
	for candidate_id in _immigrants.candidate_ids():
		if immigrant_candidate_state(candidate_id) == "resident":
			try_conversation(_immigrant_name(candidate_id),
				_immigrant_cells.get(candidate_id,
					Vector2i(-1, -1)))
	if not _accept_immigrants:
		return
	_check_immigrant_stay_and_migration()
	if _clock.minute_of_day < _immigrants.rumor_minute():
		return
	var state := _immigrant_state()
	for slot in state["slots"]:
		if str(slot.get("state", "")) != "waiting":
			continue
		if _clock.total_day_index <= int(slot.get("ready_day", -1)):
			continue
		if _immigrants.active_count(state) \
				>= _immigrants.max_concurrent():
			continue
		_present_rumor(slot)


## Where a staying / resident candidate spends the day: beside
## the fire, stove or storage box, offset per candidate so
## several residents do not stack (U.3, same shape as Mira).
func _immigrant_base_cell(candidate_id: String) -> Vector2i:
	var base := _mira_base_cell()
	var index := _immigrants.candidate_ids().find(candidate_id)
	var offsets := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(2, 0),
		Vector2i(-2, 0)]
	for step in range(offsets.size()):
		var candidate: Vector2i = base \
			+ offsets[(index + step) % offsets.size()]
		if area_view.is_tile_walkable(candidate):
			return candidate
	return base


func is_immigrant_present(candidate_id: String) -> bool:
	return immigrant_candidate_state(candidate_id) \
		in ["stay", "resident"]


## Mirror staying / resident candidates into both views (U.3).
## Drawn figures in per-candidate colors until dedicated
## sprites arrive in stage 4.
func _refresh_immigrant_presence() -> void:
	if _immigrants.config.is_empty():
		_immigrants.load_config()
	for candidate_id in _immigrants.candidate_ids():
		var present := is_immigrant_present(candidate_id)
		var cell := _immigrant_base_cell(candidate_id)
		_immigrant_cells[candidate_id] = cell
		var center: Vector2 = area_view.tile_center(cell)
		var data := _immigrants.candidate_data(candidate_id)
		var color := Color(str(data.get("color", "8a6c48")))
		for node in [_immigrant_nodes.get(candidate_id),
				_mini_immigrant_nodes.get(candidate_id)]:
			if not is_instance_valid(node):
				continue
			node.position = center
			node.call("set_present", present, color,
				_immigrant_name(candidate_id))


func _immigrant_bubble(candidate_id: String, text: String) -> void:
	for node in [_immigrant_nodes.get(candidate_id),
			_mini_immigrant_nodes.get(candidate_id)]:
		if is_instance_valid(node):
			node.call("show_bubble", text)


## Migration judgement inputs for one candidate (H.5): the bound
## house must still be move-in-ready; facilities per candidate.
func immigrant_migration_check(candidate_id: String) -> Dictionary:
	var entry := _immigrant_entry(candidate_id)
	var house_ready := ready_vacant_house_ids().has(
		str(entry.get("house_id", "")))
	return _immigrants.migration_check(house_ready,
		_immigrant_missing_facilities(candidate_id),
		int(_inventory.get("berries", 0)), resident_count())


## U.5 step 3: stay arrival at 9:00 the morning after the
## request, the shared meal, evening return when no house is
## ready, next-morning judgement, and the invited arrival from
## move_wait. Nobody is assigned work during the stay (H.3).
func _check_immigrant_stay_and_migration() -> void:
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	for candidate_id in _immigrants.candidate_ids():
		var entry := _immigrant_entry(candidate_id)
		var state_id := str(entry.get("state", ""))
		if _immigrants.stay_due(entry, today, minute):
			entry["state"] = "stay"
			entry["stay_day"] = today
			entry["stay_ate"] = false
			_refresh_immigrant_presence()
			_status_label.text = _immigrants.message(
				"stay_arrived", "%sが一日滞在に来た。") \
				% _immigrant_name(candidate_id)
			add_notification("info", _status_label.text)
			_immigrant_bubble(candidate_id, str(_immigrants
				.candidate_data(candidate_id).get("stay_text", "")))
			_refresh_immigrant_panel()
			continue
		if state_id == "stay":
			if not bool(entry.get("stay_ate", false)) \
					and minute >= _immigrants.stay_meal_minute():
				entry["stay_ate"] = true
				var food_item := str(_immigrants.rules.get(
					"stay_meal_food_item", "berries"))
				var food_amount := int(_immigrants.rules.get(
					"stay_meal_food_amount", 1))
				if int(_inventory.get(food_item, 0)) >= food_amount:
					_inventory[food_item] = int(
						_inventory[food_item]) - food_amount
					_refresh_inventory()
					_immigrant_bubble(candidate_id,
						_immigrants.message("stay_meal_bubble",
							"一緒に食べよう"))
			if today > int(entry.get("stay_day", -1)) \
					and minute >= _immigrants \
						.migration_judge_minute():
				_judge_immigrant_migration(candidate_id)
			elif minute >= _immigrants.stay_leave_minute() \
					and not ready_vacant_house_ids().has(
						str(entry.get("house_id", ""))):
				# No house to stay in: back in the evening, the
				# stay still counts as complete (H.3).
				entry["state"] = "move_wait"
				entry["stay_done"] = true
				entry["invite_day"] = -1
				_refresh_immigrant_presence()
				_status_label.text = _immigrants.message(
					"stay_leave_no_house",
					"%sは夕方、元の場所へ帰った。") \
					% _immigrant_name(candidate_id)
				add_notification("info", _status_label.text)
				_refresh_immigrant_panel()
			continue
		if state_id == "move_wait" \
				and int(entry.get("invite_day", -1)) >= 0 \
				and today >= int(entry["invite_day"]) \
				and minute >= _immigrants.migration_judge_minute():
			entry["invite_day"] = -1
			_judge_immigrant_migration(candidate_id)


## Shared judgement (H.5): ready -> resident with the house as
## theirs, missing -> move_wait with one line about what is
## short. The request and stay are never repeated.
func _judge_immigrant_migration(candidate_id: String) -> void:
	var entry := _immigrant_entry(candidate_id)
	var check := immigrant_migration_check(candidate_id)
	entry["stay_done"] = true
	if bool(check.get("ready", false)):
		entry["state"] = "resident"
		entry["resident_day"] = _clock.total_day_index
		entry["invite_day"] = -1
		_resident_auto_craft[candidate_id] = bool(
			_resident_auto_craft.get(candidate_id, true))
		_sync_immigrant_slots()
		_refresh_immigrant_presence()
		_status_label.text = _immigrants.message("moved_in",
			"%sが移り住んだ") % _immigrant_name(candidate_id)
		add_notification("important", _status_label.text)
		if bool(check.get("food_warning", false)):
			add_notification("info", _immigrants.message(
				"migration_food_warning", "食料が少し心配だ。"))
		settler.show_bubble(_immigrants.message("welcome_bubble",
			"今夜は歓迎の夕食だ"))
		_immigrant_bubble(candidate_id, str(_immigrants
			.candidate_data(candidate_id).get("resident_text", "")))
		_refresh_immigrant_panel()
		autosave_now("immigrant_resident")
		check_season_events()
		return
	entry["state"] = "move_wait"
	var missing: Array = check.get("missing", [])
	_status_label.text = _immigrants.message("migration_missing",
		"%sはまだ移り住めない：%s") % [
		_immigrant_name(candidate_id), "、".join(missing)]
	add_notification("info", _status_label.text)
	_refresh_immigrant_presence()
	_refresh_immigrant_panel()


## Panel button from move_wait (H.5): they come at 9:00 tomorrow
## and the judgement runs again.
func order_immigrant_invite(candidate_id: String) -> bool:
	var entry := _immigrant_entry(candidate_id)
	if str(entry.get("state", "")) != "move_wait":
		return false
	if not bool(immigrant_migration_check(candidate_id).get(
			"ready", false)):
		_status_label.text = _immigrants.message(
			"invite_not_ready", "まだ移住条件が揃っていない。")
		_refresh_immigrant_panel()
		return false
	entry["invite_day"] = _clock.total_day_index + 1
	_status_label.text = _immigrants.message("invite_ordered",
		"明日、%sが来る。") % _immigrant_name(candidate_id)
	_refresh_immigrant_panel()
	return true


func _immigrant_slot(house_id: String) -> Dictionary:
	for slot in _immigrant_state()["slots"]:
		if str(slot.get("house_id", "")) == house_id:
			return slot
	return {}


## Invite one presented candidate (H.1): the other presented
## candidate is not lost, only deprioritized next time.
func invite_immigrant(candidate_id: String) -> bool:
	var state := _immigrant_state()
	if _immigrants.active_count(state) >= _immigrants.max_concurrent():
		_status_label.text = _immigrants.message("concurrent_full",
			"同時に進められる招待は2人まで。")
		_refresh_immigrant_panel()
		return false
	for slot in state["slots"]:
		if str(slot.get("state", "")) != "rumor" \
				or not slot.get("presented", []).has(candidate_id):
			continue
		for other_id in slot.get("presented", []):
			if str(other_id) == candidate_id:
				continue
			var other := _immigrant_entry(str(other_id))
			other["state"] = ""
			other["deprioritized"] = true
		var entry := _immigrant_entry(candidate_id)
		entry["state"] = "invited"
		entry["house_id"] = str(slot.get("house_id", ""))
		entry["deprioritized"] = false
		slot["state"] = "active"
		slot["candidate_id"] = candidate_id
		slot["presented"] = []
		_status_label.text = _immigrants.message("invited",
			"%sを招待した。") % _immigrant_name(candidate_id)
		add_notification("info", _status_label.text)
		autosave_now("immigrant_invited")
		_refresh_immigrant_panel()
		return true
	return false


## "今は迎えない" (H.1): the rumor closes with no penalty and
## can be heard again from the house panel.
func decline_rumor(house_id: String) -> bool:
	var slot := _immigrant_slot(house_id)
	if slot.is_empty() or str(slot.get("state", "")) != "rumor":
		return false
	for presented_id in slot.get("presented", []):
		var entry := _immigrant_entry(str(presented_id))
		entry["state"] = ""
		entry["deprioritized"] = true
	slot["presented"] = []
	slot["state"] = "closed"
	_refresh_immigrant_panel()
	return true


## "噂を聞く" (H.1): re-present from a closed or waiting slot.
func hear_rumor(house_id: String) -> bool:
	_sync_immigrant_slots()
	var slot := _immigrant_slot(house_id)
	if slot.is_empty() \
			or not str(slot.get("state", "")) in ["closed", "waiting"]:
		return false
	if not _accept_immigrants:
		return false
	if _immigrants.active_count(_immigrant_state()) \
			>= _immigrants.max_concurrent():
		_status_label.text = _immigrants.message("concurrent_full",
			"同時に進められる招待は2人まで。")
		_refresh_immigrant_panel()
		return false
	slot["state"] = "waiting"
	return _present_rumor(slot) > 0


## Queue a candidate action as an ordinary order (H.3/H.4):
## visit (meeting), deliver (hand over items; nothing is
## consumed until arrival) or help (half-day field work).
func order_immigrant_action(candidate_id: String,
		action: String) -> bool:
	var entry := _immigrant_entry(candidate_id)
	if not str(entry.get("pending_action", "")).is_empty():
		return false
	var state_id := str(entry.get("state", ""))
	if action == "visit" and state_id != "invited":
		return false
	if action in ["deliver", "help"] and state_id != "request":
		return false
	if action == "deliver":
		if bool(entry.get("items_done", false)) \
				or _immigrants.request_items(candidate_id).is_empty():
			return false
		if not _immigrants.request_items_fulfilled(candidate_id,
				_inventory, get_reserve_settings()):
			_status_label.text = _immigrants.message(
				"request_short", "材料がまだ足りない。")
			_refresh_immigrant_panel()
			return false
	if action == "help" and (bool(entry.get("field_work_done", false))
			or not _immigrants.has_field_work(candidate_id)):
		return false
	entry["pending_action"] = action
	entry["pending_phase"] = "waiting"
	entry["remaining"] = 0
	var key: String = {"visit": "visit_ordered",
		"deliver": "deliver_ordered",
		"help": "help_ordered"}.get(action, "visit_ordered")
	_status_label.text = _immigrants.message(key,
		"%sへの指示を予約した。") % _immigrant_name(candidate_id)
	_refresh_immigrant_panel()
	_dispatch_immigrant_action()
	return true


func cancel_immigrant_order(candidate_id: String) -> bool:
	var entry := _immigrant_entry(candidate_id)
	if str(entry.get("pending_action", "")).is_empty():
		return false
	entry["pending_action"] = ""
	entry["pending_phase"] = ""
	entry["remaining"] = 0
	settler.stop_moving()
	_status_label.text = _immigrants.message("order_cancelled",
		"候補者への指示を取り消した。")
	_refresh_immigrant_panel()
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()
	return true


## The panel's per-material gather button (H.4, same wording as
## the shortage notice). Only queues when pressed.
func order_immigrant_material(candidate_id: String,
		item_id: String) -> int:
	for row in _immigrants.request_rows(candidate_id, _inventory,
			get_reserve_settings()):
		if str(row["item_id"]) != item_id:
			continue
		var order_id := order_shortage_material(
			item_id, int(row["deficit"]))
		_refresh_immigrant_panel()
		return order_id
	return -1


func _immigrant_action_minutes(candidate_id: String,
		action: String) -> int:
	var minutes := _immigrant_travel_minutes(candidate_id) * 2
	if action == "visit":
		minutes += _immigrants.meeting_minutes()
	elif action == "deliver":
		minutes += _immigrants.deliver_minutes()
	elif action == "help":
		minutes += _immigrants.field_work_minutes()
	return minutes


func _immigrant_pending_id() -> String:
	for candidate_id in _immigrants.candidate_ids():
		var entry := _immigrant_entry(candidate_id)
		if not str(entry.get("pending_action", "")).is_empty():
			return candidate_id
	return ""


func _immigrant_action_active() -> bool:
	var candidate_id := _immigrant_pending_id()
	if candidate_id.is_empty():
		return false
	return str(_immigrant_entry(candidate_id).get(
		"pending_phase", "")) in ["walking", "working"]


## Start a queued candidate action when the resident is free:
## behind harvest orders, Mira and signpost orders, and only
## when the round trip still returns by 18:00 (H.4/G.3);
## otherwise it stays queued for tomorrow with the reason shown.
func _dispatch_immigrant_action() -> bool:
	var candidate_id := _immigrant_pending_id()
	if candidate_id.is_empty():
		return false
	var entry := _immigrant_entry(candidate_id)
	if str(entry.get("pending_phase", "")) != "waiting":
		return true
	if _needs.sleeping or not _life_action.is_empty() \
			or not _harvest_orders.is_empty() or _mira_walking() \
			or _area_order_active() \
			or not _pending_placement_recipe_id.is_empty():
		return false
	var action := str(entry.get("pending_action", ""))
	if _clock.minute_of_day + _immigrant_action_minutes(
			candidate_id, action) > _areas.return_by_minute():
		_status_label.text = _immigrants.message("deferred_evening",
			"18:00までに戻れないため、明日に持ち越す。")
		return false
	_leisure_action = {}
	_auto_craft_job = {}
	entry["pending_phase"] = "walking"
	var cell := _signpost_cell()
	if cell.x < 0 or cell == _settler_cell():
		_begin_immigrant_work(candidate_id)
		return true
	var path: Array[Vector2i] = area_view.find_path(
		_settler_cell(), cell)
	if path.is_empty():
		_begin_immigrant_work(candidate_id)
		return true
	settler.follow_path(path, area_view.tile_size)
	_refresh_immigrant_panel()
	return true


func _begin_immigrant_work(candidate_id: String) -> void:
	var entry := _immigrant_entry(candidate_id)
	entry["pending_phase"] = "working"
	entry["remaining"] = _immigrant_action_minutes(candidate_id,
		str(entry.get("pending_action", "")))
	_refresh_immigrant_panel()


## Advance the working candidate-action timer by game minutes.
## Completion moves the scenario forward, notifies and
## autosaves (U.4).
func advance_immigrant_orders(minutes: int) -> bool:
	if minutes <= 0:
		return false
	var candidate_id := _immigrant_pending_id()
	if candidate_id.is_empty():
		return false
	var entry := _immigrant_entry(candidate_id)
	if str(entry.get("pending_phase", "")) != "working":
		return false
	entry["remaining"] = int(entry.get("remaining", 0)) - minutes
	if int(entry["remaining"]) > 0:
		return false
	_complete_immigrant_action(candidate_id)
	return true


func _complete_immigrant_action(candidate_id: String) -> void:
	var entry := _immigrant_entry(candidate_id)
	var action := str(entry.get("pending_action", ""))
	entry["pending_action"] = ""
	entry["pending_phase"] = ""
	entry["remaining"] = 0
	var name := _immigrant_name(candidate_id)
	if action == "visit" \
			and str(entry.get("state", "")) == "invited":
		entry["state"] = "request"
		settler.show_bubble(str(_immigrants.candidate_data(
			candidate_id).get("request_text", "")))
		_status_label.text = _immigrants.message("meeting_done",
			"%sと出会った。") % name
		add_notification("info", _status_label.text)
		autosave_now("immigrant_meeting")
	elif action == "deliver" \
			and str(entry.get("state", "")) == "request":
		if _immigrants.request_items_fulfilled(candidate_id,
				_inventory, get_reserve_settings()):
			for item_id in _immigrants.request_items(candidate_id):
				_inventory[str(item_id)] = int(_inventory.get(
					str(item_id), 0)) - int(_immigrants
					.request_items(candidate_id)[item_id])
			entry["items_done"] = true
			_status_label.text = _immigrants.message(
				"deliver_done", "%sに材料を渡した。") % name
			add_notification("info", _status_label.text)
			_refresh_inventory()
		else:
			_status_label.text = _immigrants.message(
				"deliver_short", "材料が足りなくなっていた。")
			settler.show_bubble(_status_label.text)
	elif action == "help" \
			and str(entry.get("state", "")) == "request":
		entry["field_work_done"] = true
		for item_id in _immigrants.reward_items(candidate_id):
			_inventory[str(item_id)] = int(_inventory.get(
				str(item_id), 0)) + int(_immigrants
				.reward_items(candidate_id)[item_id])
		_status_label.text = _immigrants.message("help_done",
			"%sの手伝いが終わった。") % name
		add_notification("info", _status_label.text)
		_refresh_inventory()
	if str(entry.get("state", "")) == "request" \
			and _immigrants.request_complete(candidate_id, entry):
		entry["state"] = "stay_wait"
		entry["request_done_day"] = _clock.total_day_index
		_status_label.text = _immigrants.message("request_done",
			"%sのお願いがかなった。") % name
		add_notification("info", _status_label.text)
		autosave_now("immigrant_request_done")
	_refresh_immigrant_panel()
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()


# --- Candidate / rumor panel (H.6) ---

func _build_immigrant_panel(canvas: CanvasLayer) -> void:
	_immigrant_panel = PanelContainer.new()
	_immigrant_panel.name = "ImmigrantPanel"
	_immigrant_panel.position = Vector2(420, 300)
	_immigrant_panel.custom_minimum_size = Vector2(440, 0)
	_immigrant_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_immigrant_panel.add_theme_stylebox_override("panel", _panel_style())
	_immigrant_panel.visible = false
	canvas.add_child(_immigrant_panel)
	_immigrant_panel_box = VBoxContainer.new()
	_immigrant_panel_box.add_theme_constant_override("separation", 6)
	_immigrant_panel.add_child(_immigrant_panel_box)


## Open the panel for one vacant house's slot (H.6). With no
## house given, the first slot is shown.
func open_immigrant_panel(house_id: String = "") -> void:
	_sync_immigrant_slots()
	var slots: Array = _immigrant_state()["slots"]
	if slots.is_empty():
		return
	_immigrant_panel_house = house_id
	if _immigrant_slot(house_id).is_empty():
		_immigrant_panel_house = str(slots[0].get("house_id", ""))
	_refresh_immigrant_panel()
	if is_instance_valid(_immigrant_panel):
		_immigrant_panel.visible = true


func close_immigrant_panel() -> void:
	if is_instance_valid(_immigrant_panel):
		_immigrant_panel.visible = false


func is_immigrant_panel_visible() -> bool:
	return is_instance_valid(_immigrant_panel) \
		and _immigrant_panel.visible


func immigrant_panel_text() -> String:
	return _immigrant_panel_text


func _immigrant_panel_label(text: String, size: int = 13,
		color: Color = Color("ece1c8")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(label, size, color)
	_immigrant_panel_box.add_child(label)
	return label


func _immigrant_panel_button(text: String, action: Callable,
		disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	_style_button(button)
	button.pressed.connect(action)
	_immigrant_panel_box.add_child(button)
	return button


## One candidate card: name / job / specialty / meeting place /
## request and migration conditions with what is missing, so
## the choice is by person, not by numbers (H.6).
func _immigrant_card_lines(candidate_id: String) -> Array[String]:
	var data := _immigrants.candidate_data(candidate_id)
	var lines: Array[String] = []
	lines.append("%s（%s）得意分野：%s" % [
		str(data.get("name", candidate_id)),
		str(data.get("job", "")), str(data.get("specialty", ""))])
	lines.append("出会いの場所：%s" % str(data.get("meeting_place", "")))
	lines.append(str(data.get("meeting_text", "")))
	var request_parts: Array[String] = []
	for row in _immigrants.request_rows(candidate_id, _inventory,
			get_reserve_settings()):
		request_parts.append("%s×%d" % [str(row["name"]),
			int(row["required"])])
	if _immigrants.has_field_work(candidate_id):
		request_parts.append(str(data.get("request", {}).get(
			"field_work_note", "現地作業（半日）")))
	if not request_parts.is_empty():
		lines.append("お願い：" + "、".join(request_parts))
	var missing := _immigrant_missing_facilities(candidate_id)
	if missing.is_empty():
		lines.append(_immigrants.message("facility_ready",
			"移住条件は揃っている。"))
	else:
		lines.append(_immigrants.message("facility_missing",
			"移住条件がまだ足りない：%s") % "、".join(missing))
	return lines


func _refresh_immigrant_panel() -> void:
	if not is_instance_valid(_immigrant_panel_box):
		return
	for child in _immigrant_panel_box.get_children():
		_immigrant_panel_box.remove_child(child)
		child.queue_free()
	var slot := _immigrant_slot(_immigrant_panel_house)
	var lines: Array[String] = []
	if slot.is_empty():
		_immigrant_panel_text = ""
		return
	var slot_state := str(slot.get("state", "waiting"))
	var title := _immigrants.message("rumor_panel_title",
		"移民候補の噂") if slot_state == "rumor" \
		else _immigrants.message("candidate_panel_title", "移民候補")
	lines.append(title)
	_immigrant_panel_label(title, 16, Color("f5d9a0"))
	if _immigrant_food_warning():
		var food_line := _immigrants.message("food_warning",
			"食料の蓄えが少ない。")
		lines.append(food_line)
		_immigrant_panel_label(food_line, 13, Color("f0c8a0"))
	if slot_state == "waiting":
		var waiting := _immigrants.message("slot_waiting",
			"噂はまだ届いていない。")
		if _immigrants.eligible_ids(_immigrant_state(),
				_known_area_kinds()).is_empty() \
				and _clock.total_day_index \
				> int(slot.get("ready_day", -1)):
			waiting = _immigrants.message("no_candidates",
				"近くの噂は聞き尽くした。")
			if _immigrants.has_unknown_candidate(
					_immigrant_state(), _known_area_kinds()):
				waiting += _immigrants.message(
					"unknown_somewhere",
					"まだ見ぬ土地に、暮らしを探す人がいるらしい。")
		lines.append(waiting)
		_immigrant_panel_label(waiting)
	elif slot_state == "closed":
		var closed := _immigrants.message("slot_closed",
			"今は迎えないことにしている。")
		lines.append(closed)
		_immigrant_panel_label(closed)
		_immigrant_panel_button(_immigrants.message(
			"hear_rumor_button", "噂を聞く"),
			hear_rumor.bind(_immigrant_panel_house))
	elif slot_state == "rumor":
		for candidate_id in slot.get("presented", []):
			for line in _immigrant_card_lines(str(candidate_id)):
				lines.append(line)
				_immigrant_panel_label(line)
			_immigrant_panel_button(_immigrants.message(
				"invite_button", "%sを招待する")
				% _immigrant_name(str(candidate_id)),
				invite_immigrant.bind(str(candidate_id)))
		_immigrant_panel_button(_immigrants.message(
			"decline_button", "今は迎えない"),
			decline_rumor.bind(_immigrant_panel_house))
	elif slot_state == "active":
		var candidate_id := str(slot.get("candidate_id", ""))
		var entry := _immigrant_entry(candidate_id)
		var state_id := str(entry.get("state", ""))
		for line in _immigrant_card_lines(candidate_id):
			lines.append(line)
			_immigrant_panel_label(line)
		var state_line := "現在の状態：%s" % _immigrants.state_label(
			state_id)
		var next_line := "次の操作：%s" % _immigrants.next_operation(
			state_id)
		lines.append(state_line)
		lines.append(next_line)
		_immigrant_panel_label(state_line)
		_immigrant_panel_label(next_line)
		if state_id == "request":
			if bool(entry.get("items_done", false)):
				var done_line := _immigrants.message("items_done",
					"渡す物：済み")
				lines.append(done_line)
				_immigrant_panel_label(done_line, 13,
					Color("b8d9a0"))
			else:
				for row in _immigrants.request_rows(candidate_id,
						_inventory, get_reserve_settings()):
					var row_text := "%s %d/%d" % [str(row["name"]),
						mini(int(row["current"]),
							int(row["required"])),
						int(row["required"])]
					lines.append(row_text)
					_immigrant_panel_label(row_text, 13,
						Color("b8d9a0") if int(row["deficit"]) <= 0
						else Color("f0c8a0"))
					if int(row["deficit"]) > 0:
						_immigrant_panel_button(_immigrants.message(
							"gather_button", "%sの採取指示を出す")
							% str(row["name"]),
							order_immigrant_material.bind(
								candidate_id, str(row["item_id"])))
			if _immigrants.has_field_work(candidate_id):
				var work_line := _immigrants.message(
					"field_work_done", "現地作業：済み") \
					if bool(entry.get("field_work_done", false)) \
					else _immigrants.message("field_work_row",
						"現地作業：%s（半日）") % str(_immigrants
						.candidate_data(candidate_id).get(
						"request", {}).get("field_work_note",
						"手伝う"))
				lines.append(work_line)
				_immigrant_panel_label(work_line)
		if state_id in ["stay_wait", "stay", "move_wait",
				"resident"]:
			var stay_line := _immigrants.message("stay_row",
				"一日滞在：済み") if bool(entry.get(
					"stay_done", false)) or state_id == "stay" \
				else _immigrants.message("stay_pending_row",
					"一日滞在：お願い完了の翌朝9:00に来る")
			lines.append(stay_line)
			_immigrant_panel_label(stay_line, 13,
				Color("b8d9a0"))
		var pending := str(entry.get("pending_action", ""))
		if not pending.is_empty():
			_immigrant_panel_button(_immigrants.message(
				"cancel_order_button", "指示を取り消す"),
				cancel_immigrant_order.bind(candidate_id))
		elif state_id == "move_wait":
			_immigrant_panel_button(_immigrants.message(
				"invite_button_move", "迎えに行く"),
				order_immigrant_invite.bind(candidate_id),
				not bool(immigrant_migration_check(
					candidate_id).get("ready", false))
					or int(entry.get("invite_day", -1)) >= 0)
		elif state_id == "invited":
			_immigrant_panel_button(_immigrants.message(
				"visit_button", "会いに行く"),
				order_immigrant_action.bind(candidate_id, "visit"))
		elif state_id == "request":
			if not bool(entry.get("items_done", false)) \
					and not _immigrants.request_items(
						candidate_id).is_empty():
				_immigrant_panel_button(_immigrants.message(
					"deliver_button", "渡す"),
					order_immigrant_action.bind(
						candidate_id, "deliver"),
					not _immigrants.request_items_fulfilled(
						candidate_id, _inventory,
						get_reserve_settings()))
			if _immigrants.has_field_work(candidate_id) \
					and not bool(entry.get("field_work_done", false)):
				_immigrant_panel_button(_immigrants.message(
					"help_button", "手伝いに行く"),
					order_immigrant_action.bind(
						candidate_id, "help"))
	_immigrant_panel_button(_immigrants.message("close_button",
		"閉じる"), close_immigrant_panel)
	_immigrant_panel_text = "\n".join(lines)


## --- Merchant Rita: visits and trade (appendix K / T.1-T.2) ---

## Merchant state, stored in the save's merchant_rita section
## (T.6). The returned dictionary is the stored one; mutate in place.
func _rita_state() -> Dictionary:
	if _rita.config.is_empty():
		_rita.load_config()
	var saved = _world_extras.get("merchant_rita", {})
	if not saved is Dictionary:
		saved = {}
	saved.merge(_rita.normalize_state(saved), true)
	_world_extras["merchant_rita"] = saved
	return saved


func get_rita_state() -> Dictionary:
	return _rita_state().duplicate(true)


func get_money_copper() -> int:
	var money = _world_extras.get("money", {})
	if money is Dictionary:
		return int(money.get("copper", _rita.starting_copper()))
	return _rita.starting_copper()


func _set_money_copper(amount: int) -> void:
	_world_extras["money"] = {"copper": maxi(amount, 0)}


func is_rita_present() -> bool:
	return _rita.is_present(_clock.total_day_index,
		_clock.minute_of_day)


func rita_cell() -> Vector2i:
	return _rita_cell


func _yona_resident() -> bool:
	# Yona migrates through the candidate system (U.3); the old
	# immigrants["yona"] shape is read as a fallback.
	if immigrant_candidate_state("yona") == "resident":
		return true
	var immigrants = _world_extras.get("immigrants", {})
	if immigrants is Dictionary:
		var yona = immigrants.get("yona", {})
		if yona is Dictionary:
			return str(yona.get("state", "")) == "resident"
	return false


## Mirror Rita and her cart into both views (T.1). When Mira is
## standing at the beast-trail entrance, Rita shifts one tile aside.
func _refresh_rita_presence() -> void:
	_rita_cell = _rita.cell()
	if is_mira_present() and _mira_cell == _rita_cell:
		_rita_cell = _rita_cell + Vector2i(-1, 0)
	var center: Vector2 = area_view.tile_center(_rita_cell)
	for node in [_rita_node, _mini_rita_node]:
		if not is_instance_valid(node):
			continue
		node.position = center
		node.call("set_present", is_rita_present())


func _rita_at(local_position: Vector2) -> bool:
	if not is_rita_present():
		return false
	var center: Vector2 = area_view.tile_center(_rita_cell)
	return center.distance_to(local_position) <= 40.0


## Time-driven visit events (T.1): stock the cart on the visit day,
## the eve notice at 18:00 the day before, the arrival notice at
## 9:00, and closing the panel (basket discarded) at 18:00.
func check_rita_events() -> void:
	var state := _rita_state()
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	if _rita.is_visit_day(today) \
			and int(state.get("current_visit_day", -1)) != today:
		state["current_visit_day"] = today
		state["visit_count"] = int(state.get("visit_count", 0)) + 1
		state["stock_remaining"] = _rita.visit_stock(today,
			int(state.get("orders_delivered", 0)), _yona_resident())
		state["buyback_total_copper"] = 0
		_rita_basket_buy = {}
		_rita_basket_sell = {}
		# Small order (T.3): present one per visit unless the
		# previous one is still within its deadline (this visit).
		var active_order: Dictionary = state.get("current_order", {})
		if active_order.is_empty() or today > int(
				active_order.get("deadline_day", -1)):
			state["current_order"] = _rita.make_order(
				int(state.get("orders_presented", 0)), today)
			state["orders_presented"] = int(
				state.get("orders_presented", 0)) + 1
	var tomorrow := today + 1
	if _rita.is_visit_day(tomorrow) \
			and minute >= int(_rita.visit.get("eve_notice_minute", 1080)) \
			and int(state.get("eve_notice_for_day", -1)) != tomorrow:
		state["eve_notice_for_day"] = tomorrow
		add_notification(
			str(_rita.visit.get("notification_kind", "info")),
			_rita.message("eve_notice", "明日、リタが来る"))
	if is_rita_present() \
			and int(state.get("arrival_notice_for_day", -1)) != today:
		state["arrival_notice_for_day"] = today
		add_notification(
			str(_rita.visit.get("notification_kind", "info")),
			_rita.message("arrival_notice",
				"リタが獣道の入口に荷車を置いた。"))
	if not is_rita_present() and is_rita_panel_visible():
		close_rita_panel()
		_rita_basket_buy = {}
		_rita_basket_sell = {}
	_refresh_rita_presence()
	if is_rita_panel_visible():
		_refresh_rita_panel()


func _build_rita_panel(canvas: CanvasLayer) -> void:
	_rita_panel = PanelContainer.new()
	_rita_panel.name = "RitaTradePanel"
	_rita_panel.position = Vector2(420, 60)
	_rita_panel.custom_minimum_size = Vector2(440, 600)
	_rita_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_rita_panel.add_theme_stylebox_override("panel", _panel_style())
	_rita_panel.visible = false
	canvas.add_child(_rita_panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(412, 572)
	_rita_panel.add_child(scroll)
	_rita_panel_box = VBoxContainer.new()
	_rita_panel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rita_panel_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_rita_panel_box)


func open_rita_panel() -> void:
	if not is_rita_present():
		return
	_refresh_rita_panel()
	if is_instance_valid(_rita_panel):
		_rita_panel.visible = true


func close_rita_panel() -> void:
	if is_instance_valid(_rita_panel):
		_rita_panel.visible = false


func is_rita_panel_visible() -> bool:
	return is_instance_valid(_rita_panel) and _rita_panel.visible


func rita_panel_text() -> String:
	return _rita_panel_text


func get_rita_basket() -> Dictionary:
	return {
		"buy": _rita_basket_buy.duplicate(true),
		"sell": _rita_basket_sell.duplicate(true),
	}


## Set one basket row, clamped to the cart stock / sellable count
## (reserve excluded). Zero removes the row.
func set_rita_basket_buy(item_id: String, count: int) -> void:
	var stock: Dictionary = _rita_state().get("stock_remaining", {})
	var clamped := clampi(count, 0, int(stock.get(item_id, 0)))
	if clamped <= 0:
		_rita_basket_buy.erase(item_id)
	else:
		_rita_basket_buy[item_id] = clamped
	_refresh_rita_panel()


func set_rita_basket_sell(item_id: String, count: int) -> void:
	var sellable := _rita.sellable_counts(_inventory,
		get_reserve_settings())
	var clamped := clampi(count, 0, int(sellable.get(item_id, 0)))
	if clamped <= 0:
		_rita_basket_sell.erase(item_id)
	else:
		_rita_basket_sell[item_id] = clamped
	_refresh_rita_panel()


func rita_basket_evaluation() -> Dictionary:
	var state := _rita_state()
	return _rita.evaluate_basket(_rita_basket_buy, _rita_basket_sell,
		_inventory, get_reserve_settings(), get_money_copper(),
		state.get("stock_remaining", {}),
		int(state.get("buyback_total_copper", 0)))


## Confirm the basket as one atomic trade (T.2): inventory, money,
## remaining stock, buyback total and trade count move together,
## then autosave. Refused baskets change nothing.
func confirm_rita_trade() -> bool:
	if not is_rita_present():
		return false
	var evaluation := rita_basket_evaluation()
	if not bool(evaluation.get("ok", false)):
		_refresh_rita_panel()
		return false
	var state := _rita_state()
	var stock: Dictionary = state.get("stock_remaining", {})
	for item_id in _rita_basket_buy:
		var count := int(_rita_basket_buy[item_id])
		_inventory[str(item_id)] = int(
			_inventory.get(str(item_id), 0)) + count
		stock[str(item_id)] = maxi(
			int(stock.get(str(item_id), 0)) - count, 0)
	for item_id in _rita_basket_sell:
		var count := int(_rita_basket_sell[item_id])
		_inventory[str(item_id)] = maxi(
			int(_inventory.get(str(item_id), 0)) - count, 0)
	state["stock_remaining"] = stock
	state["buyback_total_copper"] = int(
		evaluation.get("buyback_after", 0))
	state["trade_count"] = int(state.get("trade_count", 0)) + 1
	_set_money_copper(int(evaluation.get("money_after", 0)))
	_rita_basket_buy = {}
	_rita_basket_sell = {}
	add_notification("info", _rita.message("trade_done",
		"リタと取引した。差額%d枚、所持金は銅貨%d枚。") % [
		int(evaluation.get("diff", 0)), get_money_copper()])
	_refresh_inventory()
	_refresh_rita_panel()
	autosave_now("rita_trade")
	return true


func get_rita_order() -> Dictionary:
	return (_rita_state().get("current_order", {}) as Dictionary) \
		.duplicate(true)


## Deliver the small order (T.3): paid at 1.5x the sell price,
## outside the buyback cap; two deliveries bring iron ore from
## summer (K.4). Reserve stock is never taken.
func deliver_rita_order() -> bool:
	if not is_rita_present():
		return false
	var state := _rita_state()
	var order: Dictionary = state.get("current_order", {})
	if order.is_empty():
		return false
	var item_id := str(order.get("item_id", ""))
	var count := int(order.get("count", 0))
	var sellable := _rita.sellable_counts(_inventory,
		get_reserve_settings())
	if int(sellable.get(item_id, 0)) < count:
		_status_label.text = _rita.message("order_short",
			"注文の品がまだ足りない。")
		_refresh_rita_panel()
		return false
	_inventory[item_id] = maxi(
		int(_inventory.get(item_id, 0)) - count, 0)
	_set_money_copper(get_money_copper()
		+ int(order.get("reward_copper", 0)))
	state["orders_delivered"] = int(
		state.get("orders_delivered", 0)) + 1
	state["current_order"] = {}
	add_notification("info", _rita.message("order_delivered",
		"注文を納品した。銅貨%d枚を受け取った。")
		% int(order.get("reward_copper", 0)))
	_refresh_inventory()
	_refresh_rita_panel()
	autosave_now("rita_order")
	return true


## Declining an order has no penalty; the same order may be
## presented again on a later visit (T.3).
func decline_rita_order() -> bool:
	if not is_rita_present():
		return false
	var state := _rita_state()
	if (state.get("current_order", {}) as Dictionary).is_empty():
		return false
	state["current_order"] = {}
	add_notification("info", _rita.message("order_declined",
		"注文を断った。不利益はない。"))
	_refresh_rita_panel()
	return true


func _rita_panel_label(text: String, size: int = 13,
		color: Color = Color("ece1c8")) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(label, size, color)
	_rita_panel_box.add_child(label)
	return label


func _rita_basket_row(label_text: String, count: int,
		on_minus: Callable, on_plus: Callable,
		plus_disabled: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(label, 13)
	row.add_child(label)
	var minus := Button.new()
	minus.text = "−"
	minus.disabled = count <= 0
	_style_button(minus)
	minus.pressed.connect(on_minus)
	row.add_child(minus)
	var count_label := Label.new()
	count_label.text = str(count)
	count_label.custom_minimum_size = Vector2(28, 0)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(count_label, 14, Color("f5d9a0"))
	row.add_child(count_label)
	var plus := Button.new()
	plus.text = "＋"
	plus.disabled = plus_disabled
	_style_button(plus)
	plus.pressed.connect(on_plus)
	row.add_child(plus)
	_rita_panel_box.add_child(row)


## Trade panel (T.2): buy rows with remaining stock, sell rows
## (reserve excluded), basket totals and money after, in one view.
func _refresh_rita_panel() -> void:
	if not is_instance_valid(_rita_panel_box):
		return
	for child in _rita_panel_box.get_children():
		_rita_panel_box.remove_child(child)
		child.queue_free()
	var state := _rita_state()
	var stock: Dictionary = state.get("stock_remaining", {})
	var lines: Array[String] = []
	var title := _rita.message("panel_title", "行商人リタとの取引")
	lines.append(title)
	_rita_panel_label(title, 16, Color("f5d9a0"))
	var greeting := _rita.message("greeting", "")
	lines.append(greeting)
	_rita_panel_label(greeting, 12, Color("b8a888"))
	var money_line := _rita.message("money", "所持金：銅貨%d枚") \
		% get_money_copper()
	lines.append(money_line)
	_rita_panel_label(money_line, 14, Color("f5d9a0"))
	# Small order (T.3) and letter reply (L.4) sections.
	var order: Dictionary = state.get("current_order", {})
	var order_title := _rita.message("order_title", "小さな注文")
	lines.append(order_title)
	_rita_panel_label(order_title, 14, Color("b8d9a0"))
	if order.is_empty():
		var none_order := _rita.message("order_none", "今の注文はない。")
		lines.append(none_order)
		_rita_panel_label(none_order, 12, Color("b8a888"))
	else:
		var order_text := str(order.get("text", ""))
		lines.append(order_text)
		_rita_panel_label(order_text, 12)
		var order_item := str(order.get("item_id", ""))
		var order_sellable := _rita.sellable_counts(_inventory,
			get_reserve_settings())
		var order_line := _rita.message("order_line",
			"%s（所持%d／必要%d、納品で銅貨%d枚）") % [
			str(_rita.sell_row(order_item).get("name", order_item)),
			int(order_sellable.get(order_item, 0)),
			int(order.get("count", 0)),
			int(order.get("reward_copper", 0))]
		lines.append(order_line)
		_rita_panel_label(order_line, 12, Color("f5d9a0"))
		var deliver := Button.new()
		deliver.text = _rita.message("order_deliver_button",
			"注文を納品する")
		deliver.disabled = int(order_sellable.get(order_item, 0)) \
			< int(order.get("count", 0))
		_style_button(deliver)
		deliver.pressed.connect(deliver_rita_order)
		_rita_panel_box.add_child(deliver)
		var decline := Button.new()
		decline.text = _rita.message("order_decline_button",
			"注文を断る")
		_style_button(decline)
		decline.pressed.connect(decline_rita_order)
		_rita_panel_box.add_child(decline)
	if not str(_traveler_state().get(
			"reply_pending_group_id", "")).is_empty():
		var reply := Button.new()
		reply.text = _travelers.message("reply_button",
			"手紙の返事をリタに預ける")
		_style_button(reply)
		reply.pressed.connect(entrust_letter_reply)
		_rita_panel_box.add_child(reply)
	_rita_panel_label(_rita.message("buy_title", "買う品"), 14,
		Color("b8d9a0"))
	for item in _rita.buy_items:
		var item_id := str(item.get("id", ""))
		if not stock.has(item_id):
			continue
		var count := int(_rita_basket_buy.get(item_id, 0))
		var row_text := "%s　%d枚（%s）" % [str(item.get("name", item_id)),
			int(item.get("price", 0)),
			_rita.message("stock", "在庫%d") % int(stock[item_id])]
		lines.append(row_text)
		_rita_basket_row(row_text, count,
			set_rita_basket_buy.bind(item_id, count - 1),
			set_rita_basket_buy.bind(item_id, count + 1),
			count >= int(stock[item_id]))
	_rita_panel_label(_rita.message("sell_title", "売る品"), 14,
		Color("b8d9a0"))
	var sellable := _rita.sellable_counts(_inventory,
		get_reserve_settings())
	if sellable.is_empty():
		var none_line := _rita.message("sell_none", "売れる品がない。")
		lines.append(none_line)
		_rita_panel_label(none_line, 12, Color("b8a888"))
	for item in _rita.sell_items:
		var item_id := str(item.get("id", ""))
		if not sellable.has(item_id):
			continue
		var count := int(_rita_basket_sell.get(item_id, 0))
		var row_text := "%s　%d枚（%s）" % [str(item.get("name", item_id)),
			int(item.get("price", 0)),
			_rita.message("owned", "所持%d") % int(sellable[item_id])]
		lines.append(row_text)
		_rita_basket_row(row_text, count,
			set_rita_basket_sell.bind(item_id, count - 1),
			set_rita_basket_sell.bind(item_id, count + 1),
			count >= int(sellable[item_id]))
	var evaluation := rita_basket_evaluation()
	var basket_line := _rita.message("basket",
		"籠：買う合計 %d枚 − 売る合計 %d枚 ＝ 差額 %d枚") % [
		int(evaluation.get("buy_total", 0)),
		int(evaluation.get("sell_total", 0)),
		int(evaluation.get("diff", 0))]
	lines.append(basket_line)
	_rita_panel_label(basket_line, 14, Color("f5d9a0"))
	var after_line := _rita.message("money_after",
		"確定後の所持金：銅貨%d枚") % int(
		evaluation.get("money_after", get_money_copper()))
	lines.append(after_line)
	_rita_panel_label(after_line, 13)
	var reason := str(evaluation.get("reason", ""))
	var reason_line := ""
	match reason:
		"empty":
			reason_line = _rita.message("empty_basket", "籠が空だ。")
		"shortage":
			reason_line = _rita.message("shortage",
				"銅貨が%d枚足りない。") % int(
				evaluation.get("shortage", 0))
		"cart_full":
			reason_line = _rita.message("cart_full",
				"荷車がいっぱい。")
	if not reason_line.is_empty():
		lines.append(reason_line)
		_rita_panel_label(reason_line, 12, Color("f0c8a0"))
	var confirm := Button.new()
	confirm.text = _rita.message("confirm_button", "取引を確定する")
	confirm.disabled = not bool(evaluation.get("ok", false))
	_style_button(confirm)
	confirm.pressed.connect(confirm_rita_trade)
	_rita_panel_box.add_child(confirm)
	var close := Button.new()
	close.text = _rita.message("close_button", "閉じる")
	_style_button(close)
	close.pressed.connect(close_rita_panel)
	_rita_panel_box.add_child(close)
	_rita_panel_text = "\n".join(lines)


## --- Travelers: visits, stays, thanks and letters (appendix L / T.4-T.5) ---

## Traveler state, stored in the save's travelers section (T.6).
## The returned dictionary is the stored one; mutate in place.
func _traveler_state() -> Dictionary:
	if _travelers.config.is_empty():
		_travelers.load_config()
	var saved = _world_extras.get("travelers", {})
	if not saved is Dictionary:
		saved = {}
	# Merge in place: callers hold this dictionary (and its nested
	# current visit) across helper calls, so replacing it would
	# silently drop their writes.
	saved.merge(_travelers.normalize_state(saved), true)
	_world_extras["travelers"] = saved
	return saved


func get_traveler_state() -> Dictionary:
	return _traveler_state().duplicate(true)


## Records (gallery) section: thanks, teachings and letters land
## here (T.5). The returned dictionary is the stored one.
func _records() -> Dictionary:
	var records = _world_extras.get("records", {})
	if not records is Dictionary:
		records = {}
	if not records.get("gallery") is Array:
		records["gallery"] = []
	if not records.get("today") is Array:
		records["today"] = []
	_world_extras["records"] = records
	return records


func get_records() -> Dictionary:
	return _records().duplicate(true)


func _add_record(record_id: String, title: String, text: String) -> void:
	var gallery: Array = _records()["gallery"]
	for entry in gallery:
		if entry is Dictionary \
				and str(entry.get("id", "")) == record_id:
			return
	gallery.append({
		"id": record_id,
		"title": title,
		"text": text,
		"day": _clock.total_day_index,
	})


func _traveler_current() -> Dictionary:
	var current = _traveler_state().get("current", {})
	return current if current is Dictionary else {}


func traveler_group_id() -> String:
	return str(_traveler_current().get("group_id", ""))


func is_traveler_present() -> bool:
	var current := _traveler_current()
	if current.is_empty():
		return false
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	match str(current.get("phase", "")):
		"waiting", "meal":
			return today == int(current.get("arrival_day", -1)) \
				and minute >= _travelers.arrive_minute() \
				and minute < _travelers.choose_deadline_minute()
		"staying":
			return today >= int(current.get("arrival_day", -1)) \
				and today < int(current.get("depart_day", -1))
		"departing":
			return today == int(current.get("depart_day", -1)) \
				and minute >= _travelers.bento_start_minute() \
				and minute < _travelers.depart_minute()
	return false


func traveler_cell() -> Vector2i:
	return _traveler_cell


## Beside the fire or stove while staying (L.2), else the
## beast-trail entrance, shifted aside when Mira or Rita is there.
func _refresh_traveler_presence() -> void:
	var current := _traveler_current()
	var group_id := str(current.get("group_id", ""))
	var row := _travelers.group_row(group_id)
	if str(current.get("phase", "")) == "staying":
		var cell := _cell_beside_kinds(
			["campfire", "stove", "storage_box"], _settler_cell())
		_traveler_cell = cell if cell.x >= 0 else _settler_cell()
	else:
		_traveler_cell = _travelers.cell()
		if is_mira_present() and _mira_cell == _traveler_cell:
			_traveler_cell += Vector2i(1, 0)
		if is_rita_present() and _rita_cell == _traveler_cell:
			_traveler_cell += Vector2i(1, 0)
	var center: Vector2 = area_view.tile_center(_traveler_cell)
	var staying := str(current.get("phase", "")) == "staying"
	for node in [_traveler_node, _mini_traveler_node]:
		if not is_instance_valid(node):
			continue
		node.position = center
		node.call("set_present", is_traveler_present(),
			str(row.get("name", "")), int(row.get("members", 1)),
			Color(str(row.get("color", "5e7a4a"))),
			str(row.get("bubble", "")) if staying else "",
			not staying)


func _traveler_at(local_position: Vector2) -> bool:
	if not is_traveler_present():
		return false
	var center: Vector2 = area_view.tile_center(_traveler_cell)
	return center.distance_to(local_position) <= 40.0


## Time-driven traveler events (T.4-T.6): arrival at 10:00 with
## the next visit scheduled and stored at once, the 18:00 choice
## deadline, dinners, final-evening thanks, departure at 9:00
## after the last night, and letters arriving with Rita.
func check_traveler_events() -> void:
	var state := _traveler_state()
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	var current := _traveler_current()
	if current.is_empty() \
			and today >= int(state.get("next_visit_day", 6)) \
			and minute >= _travelers.arrive_minute():
		_traveler_arrive(today)
		current = _traveler_current()
	if not current.is_empty():
		var phase := str(current.get("phase", ""))
		var arrival_day := int(current.get("arrival_day", today))
		if phase in ["waiting", "meal"] \
				and (today > arrival_day or minute \
					>= _travelers.choose_deadline_minute()):
			# No choice by 18:00 counts as seeing them off (L.2);
			# a meal-only visit ends the same way. No penalty.
			if phase == "waiting":
				_traveler_seen_off()
			else:
				state["current"] = {}
				close_traveler_panel()
			current = _traveler_current()
	if not current.is_empty():
		_traveler_dinner_and_thanks(today, minute)
		current = _traveler_current()
	if not current.is_empty() \
			and str(current.get("phase", "")) == "staying" \
			and today >= int(current.get("depart_day", today + 1)):
		current["phase"] = "departing"
		state["current"] = current
	if not current.is_empty() \
			and str(current.get("phase", "")) == "departing" \
			and (today > int(current.get("depart_day", today)) \
				or minute >= _travelers.depart_minute()):
		_traveler_depart()
	_deliver_pending_letters()
	_refresh_traveler_presence()
	if is_traveler_panel_visible():
		_refresh_traveler_panel()


func _traveler_arrive(today: int) -> void:
	var state := _traveler_state()
	var group_id := str(state.get("next_group_id", "finn"))
	if _travelers.group_row(group_id).is_empty():
		group_id = "finn"
	state["visit_total"] = int(state.get("visit_total", 0)) + 1
	state["current"] = {
		"group_id": group_id,
		"phase": "waiting",
		"arrival_day": today,
		"depart_day": -1,
		"dinner_days": [],
		"thanks_done": false,
		"bento": false,
	}
	# Schedule the next visit now and store it (L.1): spacing and
	# group cannot be redrawn by reloading. The current group is
	# held out of the next draw so nobody comes twice in a row.
	var next_day := _travelers.next_arrival_day(
		today, int(state["visit_total"]))
	var cycle: Array = (state.get("cycle_done", []) as Array).duplicate()
	if not cycle.has(group_id):
		cycle.append(group_id)
	var welcomed: Dictionary = (state.get(
		"welcomed_counts", {}) as Dictionary).duplicate()
	welcomed[group_id] = int(welcomed.get(group_id, 0)) + 1
	state["next_visit_day"] = next_day
	state["next_group_id"] = _travelers.choose_group(
		next_day, cycle, welcomed, int(state["visit_total"]))
	var row := _travelers.group_row(group_id)
	add_notification("important", _travelers.message("arrival_notice",
		"%sが獣道の入口で待っている。") % str(row.get("name", "")))
	_refresh_traveler_presence()
	autosave_now("traveler_arrival")


func _traveler_seen_off() -> void:
	var state := _traveler_state()
	var row := _travelers.group_row(traveler_group_id())
	state["current"] = {}
	close_traveler_panel()
	add_notification("info", _travelers.message("declined",
		"%sを見送った。") % str(row.get("name", "")))
	_refresh_traveler_presence()


## Welcome / meal only / see off (L.2). None of them carries a
## penalty; thanks and teachings wait for a welcomed stay.
func choose_traveler(choice: String) -> bool:
	var state := _traveler_state()
	var current := _traveler_current()
	if current.is_empty() \
			or str(current.get("phase", "")) != "waiting":
		return false
	var group_id := str(current.get("group_id", ""))
	var row := _travelers.group_row(group_id)
	match choice:
		"welcome":
			current["phase"] = "staying"
			current["depart_day"] = int(current["arrival_day"]) \
				+ _travelers.stay_nights(group_id)
			var welcomed: Dictionary = state.get("welcomed_counts", {})
			welcomed[group_id] = int(welcomed.get(group_id, 0)) + 1
			state["welcomed_counts"] = welcomed
			var cycle: Array = state.get("cycle_done", [])
			if not cycle.has(group_id):
				cycle.append(group_id)
			if cycle.size() >= _travelers.group_ids().size():
				cycle = []
			state["cycle_done"] = cycle
			add_notification("info", _travelers.message("welcomed",
				"%sを迎えた。") % str(row.get("name", "")))
		"meal":
			current["phase"] = "meal"
			add_notification("info", _travelers.message(
				"meal_chosen", "%sと夕食を共にすることにした。")
				% str(row.get("name", "")))
		"decline":
			state["current"] = {}
			close_traveler_panel()
			add_notification("info", _travelers.message("declined",
				"%sを見送った。") % str(row.get("name", "")))
			_refresh_traveler_presence()
			return true
		_:
			return false
	state["current"] = current
	# Choosing after the dinner hour still shares that dinner.
	_traveler_dinner_and_thanks(
		_clock.total_day_index, _clock.minute_of_day)
	_refresh_traveler_presence()
	_refresh_traveler_panel()
	return true


func _traveler_dinner_and_thanks(today: int, minute: int) -> void:
	var state := _traveler_state()
	var current := _traveler_current()
	if current.is_empty():
		return
	var phase := str(current.get("phase", ""))
	if phase not in ["meal", "staying"]:
		return
	var arrival_day := int(current.get("arrival_day", today))
	var final_day := arrival_day if phase == "meal" \
		else int(current.get("depart_day", arrival_day + 1)) - 1
	var dinner_days: Array = current.get("dinner_days", [])
	# Dinner: one serving per group per day from stock, or their
	# own food when there is none (L.2). Reserve is never touched
	# because the dinner item is not a reserve material.
	if today >= arrival_day and today <= final_day \
			and minute >= _travelers.dinner_minute() \
			and not dinner_days.has(today):
		dinner_days.append(today)
		current["dinner_days"] = dinner_days
		var food_item := str(_travelers.rules.get(
			"dinner_food_item", "berries"))
		var food_count := int(_travelers.rules.get(
			"dinner_food_count", 1))
		var row := _travelers.group_row(
			str(current.get("group_id", "")))
		if int(_inventory.get(food_item, 0)) >= food_count:
			_inventory[food_item] = int(
				_inventory.get(food_item, 0)) - food_count
			add_notification("info", _travelers.message(
				"dinner_ate", "%sと夕食を囲んだ。")
				% str(row.get("name", "")))
			_refresh_inventory()
		else:
			add_notification("info", _travelers.message(
				"dinner_own_food", "%sは携帯食で済ませた。")
				% str(row.get("name", "")))
	# Thanks on the final evening, once (L.3 / T.5).
	if phase == "staying" and today >= final_day \
			and minute >= _travelers.thanks_minute() \
			and not bool(current.get("thanks_done", false)):
		current["thanks_done"] = true
		state["current"] = current
		_apply_traveler_thanks(str(current.get("group_id", "")))
	state["current"] = current


## Apply one group's thanks to inventory / records / learned
## flags (T.5). Map marks, the dog and Sana's seed sales connect
## later from the same flags.
func _apply_traveler_thanks(group_id: String) -> void:
	var state := _traveler_state()
	var row := _travelers.group_row(group_id)
	var stage := int((state.get("welcomed_counts", {}) as Dictionary)
		.get(group_id, 1))
	var repeat := stage >= 2
	var text := str(row.get("thanks_repeat_text", "")) if repeat \
		else str(row.get("thanks_text", ""))
	var learned: Dictionary = state.get("learned", {})
	match str(row.get("thanks_kind", "")):
		"song":
			_add_record("finn_song_2" if repeat else "finn_song",
				"フィンの歌", text)
			if repeat:
				learned["humming"] = true
		"past_fragment":
			if stage <= 3:
				_add_record("gawain_fragment_%d" % stage,
					"ガウェンの昔話", text)
			else:
				_add_record("gawain_tale_%d" % _clock.total_day_index,
					"ガウェンの昔話", text)
		"medicinal_herb", "flower_seed":
			var item_id := str(row.get("thanks_item", ""))
			_inventory[item_id] = int(_inventory.get(item_id, 0)) \
				+ int(row.get("thanks_count", 1))
			_add_record(group_id + "_thanks_%d" % stage,
				str(row.get("name", "")) + "のお礼", text)
			_refresh_inventory()
		"ward_lamp":
			learned["ward_lamp"] = true
			_add_record("elma_ward_lamp", "魔除けの灯りの作り方",
				text)
		"jin_story":
			if repeat:
				learned["dog_pending"] = true
				_add_record("jin_fragment", "ジンの話", text)
			else:
				_add_record("jin_wary", "ジンとの夕食", text)
	state["learned"] = learned
	add_notification("info", _travelers.message("thanks_notice",
		"%sからお礼があった：%s") % [str(row.get("name", "")), text])
	autosave_now("traveler_thanks")


## Bento on the departure morning, 6:00-9:00 (L.4 / T.5).
func give_traveler_bento() -> bool:
	var state := _traveler_state()
	var current := _traveler_current()
	if current.is_empty() \
			or str(current.get("phase", "")) != "departing" \
			or bool(current.get("bento", false)):
		return false
	var food_item := str(_travelers.rules.get(
		"bento_food_item", "berries"))
	var food_count := int(_travelers.rules.get("bento_food_count", 1))
	if int(_inventory.get(food_item, 0)) < food_count:
		_status_label.text = _travelers.message(
			"bento_none", "弁当になる食料がない。")
		return false
	_inventory[food_item] = int(_inventory.get(food_item, 0)) \
		- food_count
	current["bento"] = true
	state["current"] = current
	var row := _travelers.group_row(str(current.get("group_id", "")))
	add_notification("info", _travelers.message("bento_done",
		"%sに弁当を持たせた。") % str(row.get("name", "")))
	_refresh_inventory()
	_refresh_traveler_panel()
	return true


func _traveler_depart() -> void:
	var state := _traveler_state()
	var current := _traveler_current()
	var group_id := str(current.get("group_id", ""))
	var row := _travelers.group_row(group_id)
	var letters: Array = state.get("pending_letters", [])
	letters.append({
		"group_id": group_id,
		"bento": bool(current.get("bento", false)),
		"depart_day": int(current.get("depart_day",
			_clock.total_day_index)),
	})
	state["pending_letters"] = letters
	state["current"] = {}
	close_traveler_panel()
	add_notification("info", _travelers.message("departed",
		"%sが出発した。") % str(row.get("name", "")))
	_refresh_traveler_presence()
	autosave_now("traveler_departure")


## Letters ride Rita's cart (L.4): delivered on her next visit
## day, with a small gift when a bento was given.
func _deliver_pending_letters() -> void:
	var state := _traveler_state()
	var letters: Array = state.get("pending_letters", [])
	if letters.is_empty() or not is_rita_present():
		return
	var today: int = _clock.total_day_index
	var remaining: Array = []
	for letter in letters:
		if int(letter.get("depart_day", today)) >= today:
			remaining.append(letter)
			continue
		var group_id := str(letter.get("group_id", ""))
		var row := _travelers.group_row(group_id)
		state["letters_received"] = int(
			state.get("letters_received", 0)) + 1
		_add_record("letter_%s_%d" % [group_id,
			int(state["letters_received"])],
			str(row.get("name", "")) + "からの手紙",
			str(row.get("letter_text", "")))
		add_notification("info", _travelers.message("letter_notice",
			"リタが%sからの手紙を届けてくれた。")
			% str(row.get("name", "")))
		if bool(letter.get("bento", false)):
			var gift_id := "medicinal_herb" \
				if int(state["letters_received"]) % 2 == 1 \
				else "flower_seed"
			var gift_name := "薬草" if gift_id == "medicinal_herb" \
				else "花の種"
			_inventory[gift_id] = int(_inventory.get(gift_id, 0)) + 1
			add_notification("info", _travelers.message(
				"letter_gift", "手紙に%sが添えられていた。")
				% gift_name)
			_refresh_inventory()
		state["reply_pending_group_id"] = group_id
	state["pending_letters"] = remaining


## A reply is free and rides with Rita (L.4).
func entrust_letter_reply() -> bool:
	var state := _traveler_state()
	var group_id := str(state.get("reply_pending_group_id", ""))
	if group_id.is_empty() or not is_rita_present():
		return false
	state["reply_pending_group_id"] = ""
	_add_record("letter_reply_%s_%d" % [group_id,
		_clock.total_day_index], "手紙の返事",
		_travelers.message("reply_done", "返事をリタに預けた。"))
	add_notification("info", _travelers.message("reply_done",
		"返事をリタに預けた。"))
	_refresh_rita_panel()
	return true


func _build_traveler_panel(canvas: CanvasLayer) -> void:
	_traveler_panel = PanelContainer.new()
	_traveler_panel.name = "TravelerPanel"
	_traveler_panel.position = Vector2(420, 60)
	_traveler_panel.custom_minimum_size = Vector2(440, 0)
	_traveler_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_traveler_panel.add_theme_stylebox_override("panel", _panel_style())
	_traveler_panel.visible = false
	canvas.add_child(_traveler_panel)
	_traveler_panel_box = VBoxContainer.new()
	_traveler_panel_box.add_theme_constant_override("separation", 6)
	_traveler_panel.add_child(_traveler_panel_box)


func open_traveler_panel() -> void:
	if not is_traveler_present():
		return
	_refresh_traveler_panel()
	if is_instance_valid(_traveler_panel):
		_traveler_panel.visible = true


func close_traveler_panel() -> void:
	if is_instance_valid(_traveler_panel):
		_traveler_panel.visible = false


func is_traveler_panel_visible() -> bool:
	return is_instance_valid(_traveler_panel) \
		and _traveler_panel.visible


func traveler_panel_text() -> String:
	return _traveler_panel_text


func _traveler_panel_label(text: String, size: int = 13,
		color: Color = Color("ece1c8")) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(label, size, color)
	_traveler_panel_box.add_child(label)


func _traveler_panel_button(text: String, action: Callable,
		disabled: bool = false) -> void:
	var button := Button.new()
	button.text = text
	button.disabled = disabled
	_style_button(button)
	button.pressed.connect(action)
	_traveler_panel_box.add_child(button)


func _refresh_traveler_panel() -> void:
	if not is_instance_valid(_traveler_panel_box):
		return
	for child in _traveler_panel_box.get_children():
		_traveler_panel_box.remove_child(child)
		child.queue_free()
	var current := _traveler_current()
	var lines: Array[String] = []
	if current.is_empty():
		_traveler_panel_text = ""
		return
	var group_id := str(current.get("group_id", ""))
	var row := _travelers.group_row(group_id)
	var title := _travelers.message("panel_title", "旅人：%s") \
		% str(row.get("name", ""))
	lines.append(title)
	_traveler_panel_label(title, 16, Color("f5d9a0"))
	var greeting := str(row.get("greeting", ""))
	lines.append(greeting)
	_traveler_panel_label(greeting, 12, Color("b8a888"))
	var phase := str(current.get("phase", ""))
	if phase == "waiting":
		var status := _travelers.message("waiting_status", "")
		lines.append(status)
		_traveler_panel_label(status, 12)
		_traveler_panel_button(_travelers.message("welcome_button",
			"迎える（%d泊）") % _travelers.stay_nights(group_id),
			choose_traveler.bind("welcome"))
		_traveler_panel_button(_travelers.message("meal_button",
			"食事だけ"), choose_traveler.bind("meal"))
		_traveler_panel_button(_travelers.message("decline_button",
			"見送る"), choose_traveler.bind("decline"))
	elif phase == "staying":
		var night: int = _clock.total_day_index \
			- int(current.get("arrival_day", 0)) + 1
		var status := _travelers.message("staying_status",
			"%sは滞在中。") % [str(row.get("name", "")), night,
			_travelers.stay_nights(group_id)]
		lines.append(status)
		_traveler_panel_label(status, 12)
	elif phase == "departing":
		var status := _travelers.message("departing_status",
			"%sは出発の朝だ。") % str(row.get("name", ""))
		lines.append(status)
		_traveler_panel_label(status, 12)
		_traveler_panel_button(_travelers.message("bento_button",
			"弁当を持たせる"), give_traveler_bento,
			bool(current.get("bento", false)))
	_traveler_panel_button(_travelers.message("close_button",
		"閉じる"), close_traveler_panel)
	_traveler_panel_text = "\n".join(lines)


func _update_clock_display() -> void:
	var weather_text := _seasons.message("weather_today", "天気：%s") \
		% _seasons.weather_name(today_weather())
	if _clock.minute_of_day >= _seasons.forecast_minute():
		weather_text += "　" + _seasons.message(
			"weather_forecast", "明日の天気：%s") \
			% _seasons.weather_name(tomorrow_weather())
	_clock_label.text = "%s　%s　%s\n%s　｜　表示: %s" % [
		weather_text,
		_clock.date_text(),
		_clock.time_text(),
		"停止中" if _clock.paused else ("早送り ×3" if is_equal_approx(_clock.speed_multiplier, _fast_forward_multiplier) else "通常速度"),
		"拠点" if _main_focus == "base" else _field_display_name()
	]

func _update_needs_display() -> void:
	var life_text: String = str({"sleep": "寝床へ移動中", "eat": "食事へ移動中", "warm": "暖を取りに移動中"}.get(
		str(_life_action.get("kind", "")), ""))
	var action_text: String = "睡眠中" if _needs.sleeping else (
		life_text if not _life_action.is_empty() and str(_life_action.get("phase", "")) == "moving"
		else ("暖まっている" if str(_life_action.get("kind", "")) == "warm"
		else (str(_leisure_action.get("label", "休憩中")) if not _leisure_action.is_empty()
		else ("移動・作業中" if settler.is_moving else "休憩中"))))
	_needs_label.text = "満腹 %d　体力 %d　体温 %d\nいま: %s" % [
		roundi(_needs.fullness), roundi(_needs.energy), roundi(_needs.body_temperature), action_text
	]

# 時刻（分）→ 色調。朝の金色、昼の白、夕方の橙、夜の青へなめらかに移る。
const DAYLIGHT_KEYS := [
	[0, Color(0.34, 0.42, 0.58)],
	[300, Color(0.38, 0.46, 0.60)],
	[390, Color(0.98, 0.78, 0.58)],
	[480, Color(1.04, 0.99, 0.90)],
	[720, Color(1.03, 1.02, 0.98)],
	[960, Color(1.02, 0.94, 0.84)],
	[1080, Color(1.05, 0.72, 0.50)],
	[1140, Color(0.72, 0.55, 0.58)],
	[1230, Color(0.40, 0.47, 0.62)],
	[1440, Color(0.34, 0.42, 0.58)],
]

func _daylight_color(minute: int) -> Color:
	for i in range(DAYLIGHT_KEYS.size() - 1):
		var a: Array = DAYLIGHT_KEYS[i]
		var b: Array = DAYLIGHT_KEYS[i + 1]
		if minute >= int(a[0]) and minute <= int(b[0]):
			var span := float(int(b[0]) - int(a[0]))
			var t := 0.0 if span <= 0.0 else float(minute - int(a[0])) / span
			# なめらかな補間
			t = t * t * (3.0 - 2.0 * t)
			return (a[1] as Color).lerp(b[1] as Color, t)
	return Color.WHITE

func _update_daylight() -> void:
	var color := _daylight_color(_clock.minute_of_day)
	_canvas_modulate.color = color
	if is_instance_valid(_mini_modulate):
		_mini_modulate.color = color

func _update_camera_targets() -> void:
	if _main_focus == "base":
		_main_camera.global_position = settler.global_position
	else:
		_main_camera.position = area_view.tile_center(Vector2i(40, 72))
	if _mini_focus == "base":
		_mini_camera.position = area_view.to_local(settler.global_position)
	else:
		_mini_camera.position = area_view.tile_center(Vector2i(40, 72))
	if is_instance_valid(_mini_settler):
		_mini_settler.sync_visual_state_from(settler)

func swap_views() -> void:
	var previous_main := _main_focus
	_main_focus = _mini_focus
	_mini_focus = previous_main
	_update_camera_targets()
	_update_mini_title()
	_update_clock_display()

func get_main_view_role() -> String:
	return _main_focus

func get_mini_view_role() -> String:
	return _mini_focus

func _update_mini_title() -> void:
	if _mini_title_label == null:
		return
	_mini_title_label.text = "小窓: %s（クリックで入れ替え）" % ("拠点" if _mini_focus == "base" else _field_display_name())

func _on_mini_window_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		swap_views()
		_mini_container.accept_event()

func _on_world_state_changed() -> void:
	if is_instance_valid(_mini_area):
		_mini_area.sync_state_from(area_view)
	_refresh_goal_card(_game_started)

func _on_pause_pressed() -> void:
	_clock.paused = not _clock.paused
	settler.movement_paused = _clock.paused
	if not _clock.paused and not settler.is_moving:
		call_deferred("_on_settler_arrived")
	_update_clock_display()

func _on_speed_pressed() -> void:
	var is_fast := is_equal_approx(_clock.speed_multiplier, 1.0)
	_clock.set_fast_forward(is_fast, _fast_forward_multiplier)
	_update_clock_display()

func _on_sleep_skip_pressed() -> void:
	if not _needs.sleeping:
		return
	if _clock.minute_of_day >= 360 and _clock.minute_of_day < 1320:
		return
	var absolute_start_minute: int = _clock.total_day_index * 1440 + _clock.minute_of_day
	var advanced_minutes: int = _clock.skip_to_morning()
	var cell: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	_needs.advance(advanced_minutes, absolute_start_minute, false, area_view.is_sheltered(cell), area_view.is_near_fire(cell, 4))
	_needs.wake_up()
	settler.set_sleeping(false)
	_life_action = {}
	_resume_pending_instruction()
	settler.show_bubble(_autonomy.message("wake", "朝だな。"))
	_sleep_skip_button.visible = false
	area_view.advance_day(_clock.total_day_index)
	_update_clock_display()
	_update_needs_display()
	# Skipping to the morning crosses 6:00, so autosave (appendix M.3).
	if _game_started:
		autosave_now("morning_0600")
		check_mira_events()
		check_rita_events()
		check_traveler_events()

func _on_recipe_pressed(recipe_id: String) -> void:
	_selected_recipe_id = ""
	area_view.hide_placement_preview()
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty():
		return
	# Seasonal unlock gate (V.2): locked recipes show their reason,
	# distinct from a material shortage, and cannot be ordered yet.
	var unlock_id := str(recipe.get("unlock_id", ""))
	if not unlock_id.is_empty() and not is_unlocked(unlock_id):
		_status_label.text = _seasons.message("recipe_locked",
			"%sはまだ作れない（%s）。") % [
			str(recipe.get("name", recipe_id)),
			_seasons.locked_reason(unlock_id)]
		settler.show_bubble(_status_label.text)
		return
	var facility_id := str(recipe.get("requires_facility", ""))
	if not facility_id.is_empty() and not _facility_present(facility_id):
		_status_label.text = _seasons.message("recipe_needs_facility",
			"%sには%sが必要だ。") % [
			str(recipe.get("name", recipe_id)),
			str(recipe.get("requires_facility_name", facility_id))]
		settler.show_bubble(_status_label.text)
		return
	if recipe_id == "ward_lamp" and not _ward_lamp_known():
		_status_label.text = _raids.message("ward_lamp_locked",
			"魔除けの灯りの作り方はまだ知らない。")
		settler.show_bubble(_status_label.text)
		return
	if str(recipe.get("kind", "")) == "material":
		var result: Dictionary = _crafting.craft_material(recipe_id, _inventory)
		if result.is_empty():
			_notify_recipe_shortage(recipe_id)
			return
		_refresh_inventory()
		_status_label.text = "%sを作った。" % recipe.get("name", "中間材")
		return
	_selected_recipe_id = recipe_id
	_selected_ghost_id = ""
	if str(recipe.get("kind", "")) == "repair":
		_status_label.text = "修理する猟師小屋をクリックする。材料が足りなくても設計図は置ける。Escで取り消せる。"
		return
	if not _crafting.can_afford(recipe_id, _inventory):
		# Shortage notice with gathering buttons (P.3), but the
		# blueprint can still be placed and will wait (Q.1).
		_notify_recipe_shortage(recipe_id)
		_status_label.text = "材料が足りなくても設計図を置ける。置きたい場所をクリックする。Escで取り消せる。"
	else:
		_status_label.text = "緑の場所に設計図を置ける。置きたい場所をクリックする。Escで取り消せる。"
	_update_placement_preview(area_view.get_global_mouse_position())

func _missing_text(recipe_id: String) -> String:
	var missing: Dictionary = _crafting.missing_materials(recipe_id, _inventory)
	var item_names := {
		"wood": "木材", "branch": "枝", "stone": "石", "grass": "草",
		"clay": "粘土", "plank": "板材", "berries": "木の実", "old_nail": "古い釘"
	}
	var parts: PackedStringArray = []
	for item_id in missing:
		parts.append("%s %d" % [item_names.get(str(item_id), str(item_id)), int(missing[item_id])])
	return "材料が足りない: " + "、".join(parts)


## Shortage notice with a "採取指示を出す" button per missing material
## (appendix P.3). Planks are gathered as wood (plank = wood x1).
func _notify_recipe_shortage(recipe_id: String) -> void:
	_status_label.text = _missing_text(recipe_id)
	var item_names := {
		"wood": "木材", "branch": "枝", "stone": "石", "grass": "草",
		"clay": "粘土", "plank": "板材", "berries": "木の実", "old_nail": "古い釘"
	}
	var actions: Array = []
	for item_id in _crafting.missing_materials(recipe_id, _inventory):
		var harvest_item := "wood" if str(item_id) == "plank" else str(item_id)
		if area_view.get_available_resource_ids(harvest_item).is_empty():
			continue
		actions.append({
			"item_id": harvest_item,
			"name": item_names.get(harvest_item, harvest_item),
			"deficit": int(_crafting.missing_materials(recipe_id, _inventory)[item_id]),
		})
	add_notification("shortage", _status_label.text, actions)


## Pressing a shortage button queues a target-count order for the
## deficit plus what is already in stock (appendix P.3).
func order_shortage_material(item_id: String, deficit: int) -> int:
	if deficit <= 0:
		return -1
	var resource_ids: Array[String] = area_view.get_available_resource_ids(item_id)
	if resource_ids.is_empty():
		_status_label.text = "その素材は今は採れる場所がない。"
		return -1
	var target := int(_inventory.get(item_id, 0)) + deficit
	var order_id := enqueue_harvest_order(resource_ids[0], target, "target")
	if order_id > 0:
		var resource: Dictionary = area_view.get_resource_by_id(resource_ids[0])
		_status_label.text = str(_order_messages.get(
			"shortage_ordered", "%sを在庫%d個まで集める指示を予約した。")) % [
			resource.get("name", "素材"), target]
	return order_id

func _unhandled_input(event: InputEvent) -> void:
	if not _game_started:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M:
			toggle_map_panel()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_H:
			toggle_help()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and is_help_visible():
			_help_panel.visible = false
			get_viewport().set_input_as_handled()
			return
		# Panel toggles (appendix N.1): 1=指示 2=時計 3=小窓 4=通知、Tab=全部。
		var panel_by_key := {KEY_1: "main", KEY_2: "clock", KEY_3: "mini", KEY_4: "notifications"}
		if event.keycode == KEY_TAB:
			toggle_all_hud()
			get_viewport().set_input_as_handled()
			return
		if panel_by_key.has(event.keycode):
			var panel_id: String = panel_by_key[event.keycode]
			set_panel_visible(panel_id, not is_panel_visible(panel_id))
			get_viewport().set_input_as_handled()
			return
	if _needs.sleeping:
		_cancel_range_drag()
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _drag_pending:
			_cancel_range_drag()
			_status_label.text = "範囲指定を取り消した。"
			return
		if not _move_object_id.is_empty():
			_move_object_id = ""
			area_view.hide_placement_preview()
			_status_label.text = "移動を取り消した。"
			return
		if _selected_recipe_id.is_empty() and not _selected_ghost_id.is_empty():
			cancel_ghost(_selected_ghost_id)
			return
		_selected_recipe_id = ""
		_pending_placement_recipe_id = ""
		_pending_placement_anchor = Vector2i(-1, -1)
		area_view.hide_placement_preview()
		_status_label.text = "指示を取り消した。"
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT \
			and event.pressed and _drag_pending:
		_cancel_range_drag()
		_status_label.text = "範囲指定を取り消した。"
		return
	if event is InputEventMouseMotion:
		if not _move_object_id.is_empty():
			_update_move_preview(area_view.get_global_mouse_position())
			return
		if not _selected_recipe_id.is_empty():
			_update_placement_preview(area_view.get_global_mouse_position())
			return
		if _drag_pending:
			_drag_current_local = area_view.to_local(area_view.get_global_mouse_position())
			_update_range_overlay()
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var local_click: Vector2 = area_view.to_local(area_view.get_global_mouse_position())
	if event.pressed:
		if not _move_object_id.is_empty():
			_handle_move_click(local_click)
			return
		if not _selected_recipe_id.is_empty():
			_handle_recipe_click(local_click)
			return
		if not _pending_placement_recipe_id.is_empty():
			return
		# Begin a possible range drag (P.2); a short drag stays a click.
		_drag_start_local = local_click
		_drag_current_local = local_click
		_drag_pending = true
		return
	# Left button released: confirm the range, or treat as a click.
	if not _drag_pending:
		return
	_drag_current_local = local_click
	var drag_distance := _drag_start_local.distance_to(_drag_current_local)
	var drag_start := _drag_start_local
	_cancel_range_drag()
	if drag_distance >= _range_min_drag_pixels:
		_confirm_range_drag(drag_start, local_click)
		return
	if not _pending_placement_recipe_id.is_empty():
		return
	if _mira_at(local_click):
		open_mira_panel()
		return
	if _rita_at(local_click):
		open_rita_panel()
		return
	if _traveler_at(local_click):
		open_traveler_panel()
		return
	var clicked_ghost: Dictionary = area_view.get_ghost_at(local_click)
	if not clicked_ghost.is_empty():
		_selected_ghost_id = str(clicked_ghost.get("id", ""))
		_status_label.text = _construction.message("ghost_selected",
			"%sの設計図。Escを押すと取り消して、運んだ材料は全量戻る。") % clicked_ghost.get("name", "建物")
		_selected_object_id = ""
		_demolish_confirm_id = ""
		_refresh_ghost_list()
		return
	var clicked_object: Dictionary = area_view.get_object_at(local_click)
	if not clicked_object.is_empty() \
			and str(clicked_object.get("kind", "")) == "vacant_house":
		_selected_object_id = str(clicked_object.get("id", ""))
		_selected_ghost_id = ""
		_demolish_confirm_id = ""
		_refresh_ghost_list()
		open_immigrant_panel(_selected_object_id)
		return
	if not clicked_object.is_empty():
		_selected_object_id = str(clicked_object.get("id", ""))
		_selected_ghost_id = ""
		_demolish_confirm_id = ""
		var movable := _construction.is_movable(str(clicked_object.get("kind", "")))
		_status_label.text = _construction.message(
			"object_selected" if movable else "object_selected_fixed",
			"%s。左の「工事」欄から移動・撤去できる。") % clicked_object.get("name", "家具")
		_refresh_ghost_list()
		return
	var clicked_building: Dictionary = area_view.get_building_at(local_click)
	if not clicked_building.is_empty() and bool(clicked_building.get("is_room", false)) \
			and not area_view.is_tile_walkable(area_view.world_to_tile(local_click)):
		# Occupied house: never demolishable (E.5).
		_status_label.text = _construction.message("demolish_occupied",
			"住んでいる家は撤去できない。先に別の空き家へ引っ越す指示が要る。")
		return
	var resource: Dictionary = area_view.get_resource_at(local_click)
	if not resource.is_empty():
		_order_harvest(resource)
		return
	if not _harvest_orders.is_empty():
		_status_label.text = "採取指示を実行中。取り消すか順番を変えてから移動先を指定する。"
		return
	if not _immigrant_pending_id().is_empty():
		_status_label.text = _immigrants.message("order_cancelled",
			"候補者への指示を実行中。候補者パネルから取り消せる。")
		return
	if not str(_mira_state().get("pending_action", "")).is_empty():
		_status_label.text = _mira.message("click_busy",
			"ミラへの指示を実行中。候補者パネルから取り消せる。")
		return
	_pending_resource_id = ""
	var target: Vector2i = area_view.world_to_tile(local_click)
	if not area_view.is_tile_walkable(target):
		_status_label.text = "そこは通れない地面だ。素材をクリックすると採取できる。"
		return
	var start: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	var path: Array[Vector2i] = area_view.find_path(start, target)
	if path.is_empty():
		# Lost / no route (appendix C/P.3): bubble + quiet notification.
		_status_label.text = str(_order_messages.get("no_path", "そこまでの道が見つからない。"))
		settler.show_bubble(str(_order_messages.get("no_path_bubble", "道が分からない…")))
		add_notification("info", _status_label.text)
		return
	settler.follow_path(path, area_view.tile_size)
	_status_label.text = "移動先を指示した。ガルドが自動で歩いている。"

func _cancel_range_drag() -> void:
	_drag_pending = false
	if is_instance_valid(_range_overlay):
		_range_overlay.hide_selection()


func _range_rect(start: Vector2, end: Vector2) -> Rect2:
	return Rect2(start, end - start).abs()


## Same-material resources inside the drag rectangle (P.2): the kind
## comes from the drag start, or the first resource found in the rect.
func select_range_resources(start: Vector2, end: Vector2) -> Dictionary:
	var in_rect: Array[Dictionary] = area_view.get_resources_in_rect(_range_rect(start, end))
	if in_rect.is_empty():
		return {"resources": [], "item_id": "", "name": "", "total": 0, "count": 0}
	var start_resource: Dictionary = area_view.get_resource_at(start)
	var item_id := str(start_resource.get("item_id", "")) \
		if not start_resource.is_empty() else str(in_rect[0].get("item_id", ""))
	var selected: Array[Dictionary] = []
	var total := 0
	for resource in in_rect:
		if str(resource.get("item_id", "")) == item_id:
			selected.append(resource)
			total += int(resource.get("amount", 0))
	return {
		"resources": selected,
		"item_id": item_id,
		"name": str(selected[0].get("name", "素材")) if not selected.is_empty() else "",
		"total": total,
		"count": selected.size(),
	}


func _update_range_overlay() -> void:
	if _drag_start_local.distance_to(_drag_current_local) < _range_min_drag_pixels:
		_range_overlay.hide_selection()
		return
	var selection := select_range_resources(_drag_start_local, _drag_current_local)
	var text := str(_order_messages.get("range_none", "その範囲に採れる素材がない。"))
	if int(selection.get("count", 0)) > 0:
		text = str(_order_messages.get("range_dragging", "%s %dか所・合計%d個")) % [
			selection.get("name", "素材"), int(selection["count"]), int(selection["total"])]
	_range_overlay.show_selection(_range_rect(_drag_start_local, _drag_current_local), text)


## Confirms a range drag as one order (P.2). The quantity is capped by
## the total left in the rectangle; a harvest count above 1 caps it
## further, otherwise the whole range is ordered.
func enqueue_range_harvest_order(start: Vector2, end: Vector2,
		requested_quantity: int = -1, kind: String = "normal",
		urgent: bool = false) -> int:
	var selection := select_range_resources(start, end)
	if int(selection.get("count", 0)) == 0:
		_status_label.text = str(_order_messages.get(
			"range_none", "その範囲に採れる素材がない。"))
		return -1
	var total := int(selection["total"])
	var quantity := total
	if requested_quantity > 1:
		quantity = mini(requested_quantity, total)
	if kind == "target":
		quantity = int(_inventory.get(str(selection["item_id"]), 0)) + quantity
	var resources: Array = selection["resources"]
	var resource_ids: Array[String] = []
	for resource in resources:
		resource_ids.append(str(resource.get("id", "")))
	var order_id := enqueue_harvest_order(resource_ids[0], quantity, kind, urgent)
	if order_id > 0:
		for order in _harvest_orders:
			if int(order.get("id", -1)) == order_id:
				order["resource_ids"] = resource_ids
		_status_label.text = str(_order_messages.get(
			"range_order", "%sを範囲で%dか所、合計%d個集める指示を予約した。")) % [
			selection.get("name", "素材"), int(selection["count"]),
			quantity if kind != "target" else quantity - int(_inventory.get(str(selection["item_id"]), 0))]
		_refresh_harvest_order_list()
	elif order_id == 0:
		_status_label.text = str(_order_messages.get(
			"target_already_met", "%sはもう目標の%d個ある。")) % [
			selection.get("name", "素材"), quantity]
	return order_id


func _confirm_range_drag(start: Vector2, end: Vector2) -> void:
	var requested := roundi(_harvest_quantity.value) \
		if is_instance_valid(_harvest_quantity) else -1
	var kind := "target" if is_instance_valid(_harvest_target_toggle) \
		and _harvest_target_toggle.button_pressed else "normal"
	var urgent := is_instance_valid(_harvest_urgent_toggle) \
		and _harvest_urgent_toggle.button_pressed
	enqueue_range_harvest_order(start, end, requested, kind, urgent)


func _handle_recipe_click(local_click: Vector2) -> void:
	var recipe: Dictionary = _crafting.get_recipe(_selected_recipe_id)
	if str(recipe.get("kind", "")) == "repair":
		var building: Dictionary = area_view.get_building_at(local_click)
		if str(building.get("id", "")) != str(recipe.get("target_id", "")):
			_status_label.text = "修理対象の猟師小屋をクリックする。"
			return
		if bool(building.get("roof_repaired", false)):
			_status_label.text = "屋根はもう修理済みだ。"
			_clear_selected_recipe()
			return
		for ghost in _ghosts:
			if str(ghost.get("kind", "")) == "repair" \
					and str(ghost.get("target_id", "")) == str(recipe.get("target_id", "")):
				_selected_ghost_id = str(ghost.get("id", ""))
				_status_label.text = _construction.message("repair_already_planned",
					"屋根修理はもう設計図がある。材料が揃うのを待とう。")
				_clear_selected_recipe()
				return
		var anchor_data: Array = building.get("anchor", [0, 0])
		var size_data: Array = building.get("footprint", [1, 1])
		_place_ghost(_selected_recipe_id,
			Vector2i(int(anchor_data[0]), int(anchor_data[1])),
			Vector2i(int(size_data[0]), int(size_data[1])))
		return
	var anchor: Vector2i = area_view.world_to_tile(local_click)
	var reason: String = area_view.placement_reason(recipe, anchor)
	if not reason.is_empty():
		# One-line reason only; no penalty for trying (Q.1).
		_status_label.text = reason
		return
	var settler_cell: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	if _tile_in_placement_footprint(recipe, anchor, settler_cell):
		var escape_path: Array[Vector2i] = _find_placement_escape_path(recipe, anchor, settler_cell)
		if escape_path.is_empty():
			_status_label.text = "主人公が退避できる空きタイルがない。別の場所を選ぶ。"
			return
		_pending_placement_recipe_id = _selected_recipe_id
		_pending_placement_anchor = anchor
		settler.follow_path(escape_path, area_view.tile_size)
		_status_label.text = "建築場所を空けるため、ガルドが近くへ移動している。"
		_clear_selected_recipe()
		return
	_place_ghost(_selected_recipe_id, anchor)


## Place a blueprint ghost (Q.1). It stands even when materials are
## short; the shortage notice offers gathering buttons (P.3) and
## carrying starts on its own once stock arrives (Q.2).
func _place_ghost(recipe_id: String, anchor: Vector2i, footprint: Vector2i = Vector2i.ZERO) -> Dictionary:
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty():
		return {}
	if footprint == Vector2i.ZERO:
		var size_data: Array = recipe.get("footprint", [1, 1])
		footprint = Vector2i(int(size_data[0]), int(size_data[1]))
	var ghost: Dictionary = _construction.make_ghost(recipe, anchor, footprint, _next_ghost_sequence)
	_next_ghost_sequence += 1
	_ghosts.append(ghost)
	_selected_ghost_id = str(ghost.get("id", ""))
	area_view.set_ghosts(_ghosts)
	if is_instance_valid(_mini_area):
		_mini_area.sync_state_from(area_view)
	_clear_selected_recipe()
	var missing := _ghost_missing_materials(ghost)
	if missing.is_empty():
		_status_label.text = _construction.message("ghost_placed",
			"%sの設計図を置いた。材料が揃えば運んで作り始める。") % ghost.get("name", "建物")
		if str(ghost.get("kind", "")) == "repair":
			_status_label.text = _construction.message("repair_ghost_placed",
				"屋根修理の設計図を置いた。材料が揃えば修理を始める。")
	else:
		_status_label.text = _construction.message("ghost_placed_shortage",
			"%sの設計図を置いた。材料が足りない分は、揃うまでそのまま待つ。") % ghost.get("name", "建物")
		_notify_ghost_shortage(ghost, missing)
	_refresh_ghost_list()
	return ghost


## Materials a ghost still needs beyond delivered + inventory.
func _ghost_missing_materials(ghost: Dictionary) -> Dictionary:
	var missing: Dictionary = {}
	for item_id in ConstructionSystemScript.remaining_materials(ghost):
		var deficit := int(ConstructionSystemScript.remaining_materials(ghost)[item_id]) \
			- int(_inventory.get(item_id, 0))
		if deficit > 0:
			missing[item_id] = deficit
	return missing


func _notify_ghost_shortage(ghost: Dictionary, missing: Dictionary) -> void:
	var item_names := {
		"wood": "木材", "branch": "枝", "stone": "石", "grass": "草",
		"clay": "粘土", "plank": "板材", "berries": "木の実", "old_nail": "古い釘"
	}
	var parts: PackedStringArray = []
	var actions: Array = []
	for item_id in missing:
		parts.append("%s %d" % [item_names.get(str(item_id), str(item_id)), int(missing[item_id])])
		var harvest_item := "wood" if str(item_id) == "plank" else str(item_id)
		if area_view.get_available_resource_ids(harvest_item).is_empty():
			continue
		actions.append({
			"item_id": harvest_item,
			"name": item_names.get(harvest_item, harvest_item),
			"deficit": int(missing[item_id]),
		})
	add_notification("shortage",
		"%sの材料が足りない: %s" % [ghost.get("name", "建物"), "、".join(parts)], actions)


func get_ghost_snapshots() -> Array[Dictionary]:
	return _ghosts.duplicate(true)


## Cancel a blueprint; carried materials return in full (Q.4) and
## the reserved tiles are freed at once.
func cancel_ghost(ghost_id: String) -> bool:
	for index in range(_ghosts.size()):
		if str(_ghosts[index].get("id", "")) != ghost_id:
			continue
		var ghost: Dictionary = _ghosts[index]
		_construction.cancel_refund(ghost, _inventory)
		_ghosts.remove_at(index)
		if _selected_ghost_id == ghost_id:
			_selected_ghost_id = ""
		area_view.set_ghosts(_ghosts)
		if is_instance_valid(_mini_area):
			_mini_area.sync_state_from(area_view)
		_refresh_inventory()
		_status_label.text = _construction.message("ghost_cancelled",
			"%sの設計図を取り消した。運んだ材料は全量戻った。") % ghost.get("name", "建物")
		_refresh_ghost_list()
		return true
	return false


## Mark one ghost to build first (Q.2/Q.6 step 2); the mark is
## saved with the ghost and moves when another ghost is marked.
func prioritize_ghost(ghost_id: String) -> bool:
	if not ConstructionSystemScript.set_priority(_ghosts, ghost_id):
		return false
	_selected_ghost_id = ghost_id
	for ghost in _ghosts:
		if str(ghost.get("id", "")) == ghost_id:
			_status_label.text = _construction.message("priority_set",
				"%sを先に作ることにした。") % ghost.get("name", "建物")
	_refresh_ghost_list()
	return true


## One-line state for the ghost list (Q.6 step 2).
func _ghost_state_text(ghost: Dictionary) -> String:
	var prefix := "★" if bool(ghost.get("priority", false)) else "　"
	var state := ""
	if ConstructionSystemScript.is_fully_delivered(ghost):
		var percent := int(100.0 * float(int(ghost.get("progress_minutes", 0)))
			/ float(maxi(int(ghost.get("build_minutes", 30)), 1)))
		state = "工事中 %d%%" % mini(percent, 100)
	elif not _ghost_missing_materials(ghost).is_empty():
		state = "材料待ち"
	else:
		state = "運搬中"
	return "%s%s（%s）" % [prefix, ghost.get("name", "建物"), state]


## Ghost list rows in work order, for tests and the HUD (Q.6).
func get_ghost_list_rows() -> Array[String]:
	var rows: Array[String] = []
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		rows.append(_ghost_state_text(ghost))
	return rows


## Rebuild the construction panel: ghosts in work order with
## 先に作る/取消, plus 移動/撤去 for the selected finished object.
func _refresh_ghost_list() -> void:
	if not is_instance_valid(_ghost_list_box):
		return
	for child in _ghost_list_box.get_children():
		_ghost_list_box.remove_child(child)
		child.queue_free()
	if _ghosts.is_empty() and _selected_object_id.is_empty():
		var empty_label := Label.new()
		empty_label.text = _construction.message("ghost_list_empty", "工事中の設計図はない。")
		_style_label(empty_label, 13, Color("b8a888"))
		_ghost_list_box.add_child(empty_label)
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		var row := HBoxContainer.new()
		row.name = "GhostRow_%s" % str(ghost.get("id", ""))
		var label := Label.new()
		label.text = _ghost_state_text(ghost)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_label(label, 13)
		row.add_child(label)
		var priority_button := Button.new()
		priority_button.text = "先に作る"
		priority_button.disabled = bool(ghost.get("priority", false))
		priority_button.pressed.connect(prioritize_ghost.bind(str(ghost.get("id", ""))))
		_style_button(priority_button)
		row.add_child(priority_button)
		var cancel_button := Button.new()
		cancel_button.text = "取消"
		cancel_button.pressed.connect(cancel_ghost.bind(str(ghost.get("id", ""))))
		_style_button(cancel_button)
		row.add_child(cancel_button)
		_ghost_list_box.add_child(row)
	if not _selected_object_id.is_empty():
		var object_data := _find_object(_selected_object_id)
		if object_data.is_empty():
			_selected_object_id = ""
			return
		var object_row := HBoxContainer.new()
		object_row.name = "ObjectRow_%s" % _selected_object_id
		var object_label := Label.new()
		object_label.text = str(object_data.get("name", "家具"))
		object_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_label(object_label, 13)
		object_row.add_child(object_label)
		if _construction.is_movable(str(object_data.get("kind", ""))):
			var move_button := Button.new()
			move_button.text = "移動"
			move_button.pressed.connect(begin_move_object.bind(_selected_object_id))
			_style_button(move_button)
			object_row.add_child(move_button)
		var demolish_button := Button.new()
		demolish_button.text = "撤去する" if _demolish_confirm_id == _selected_object_id else "撤去"
		demolish_button.pressed.connect(request_demolish_object.bind(_selected_object_id))
		_style_button(demolish_button)
		object_row.add_child(demolish_button)
		_ghost_list_box.add_child(object_row)


func _find_object(object_id: String) -> Dictionary:
	for object_data in area_view.get_object_snapshot():
		if str(object_data.get("id", "")) == object_id:
			return object_data
	return {}


## Recipe behind a finished object; older saves lack recipe_id,
## so fall back to the kind (ids match for current recipes).
func _object_recipe(object_data: Dictionary) -> Dictionary:
	var recipe_id := str(object_data.get("recipe_id", ""))
	if recipe_id.is_empty():
		recipe_id = str(object_data.get("kind", ""))
	return _crafting.get_recipe(recipe_id)


## Two-step demolition (Q.4/E.5): first press explains the half
## refund, second press executes. Occupied houses never reach
## here; they are buildings, not placed objects.
func request_demolish_object(object_id: String) -> bool:
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		return false
	if _demolish_confirm_id != object_id:
		_demolish_confirm_id = object_id
		_status_label.text = _construction.message("demolish_confirm",
			"%sを撤去する？ 材料の半分（端数切り上げ）が戻る。もう一度「撤去」を押すと実行する。") % object_data.get("name", "家具")
		_refresh_ghost_list()
		return false
	return demolish_object(object_id)


## Demolish now: half the materials back (rounded up), tiles
## freed at once (Q.4/E.5).
func demolish_object(object_id: String) -> bool:
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		return false
	var recipe := _object_recipe(object_data)
	var removed: Dictionary = area_view.remove_object(object_id)
	if removed.is_empty():
		return false
	_construction.demolish_refund(recipe.get("costs", {}), _inventory,
		str(object_data.get("kind", "")))
	if _selected_object_id == object_id:
		_selected_object_id = ""
	if _move_object_id == object_id:
		_move_object_id = ""
		area_view.hide_placement_preview()
	if str(_pending_move.get("object_id", "")) == object_id:
		_pending_move = {}
	_demolish_confirm_id = ""
	if is_instance_valid(_mini_area):
		_mini_area.sync_state_from(area_view)
	_refresh_inventory()
	_status_label.text = _construction.message("demolished",
		"%sを撤去した。材料の半分が戻った。") % object_data.get("name", "家具")
	_refresh_ghost_list()
	return true


## Start choosing a destination for a piece of furniture (E.5).
func begin_move_object(object_id: String) -> bool:
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		return false
	if not _construction.is_movable(str(object_data.get("kind", ""))):
		_status_label.text = _construction.message("move_not_movable",
			"%sは運べない。撤去して作り直す形になる。") % object_data.get("name", "家具")
		return false
	_move_object_id = object_id
	_selected_object_id = object_id
	_demolish_confirm_id = ""
	_status_label.text = _construction.message("move_pick",
		"%sの移動先をクリックする。材料は要らない。") % object_data.get("name", "家具")
	_refresh_ghost_list()
	return true


func _update_move_preview(global_position: Vector2) -> void:
	var object_data := _find_object(_move_object_id)
	if object_data.is_empty():
		return
	var recipe := _object_recipe(object_data)
	if recipe.is_empty():
		return
	var local_position: Vector2 = area_view.to_local(global_position)
	area_view.show_placement_preview(area_view.world_to_tile(local_position), recipe)


## Confirm a move destination; carrying takes move_minutes game
## minutes and the piece stays put until it arrives (E.5).
func _handle_move_click(local_click: Vector2) -> void:
	var object_id := _move_object_id
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		_move_object_id = ""
		area_view.hide_placement_preview()
		return
	var recipe := _object_recipe(object_data)
	var anchor: Vector2i = area_view.world_to_tile(local_click)
	var reason: String = area_view.placement_reason(recipe, anchor, "", object_id)
	if not reason.is_empty():
		_status_label.text = reason
		return
	_move_object_id = ""
	area_view.hide_placement_preview()
	_pending_move = {
		"object_id": object_id,
		"anchor": [anchor.x, anchor.y],
		"minutes_left": _construction.move_minutes,
	}
	_status_label.text = _construction.message("move_started",
		"%sを運んでいる。") % object_data.get("name", "家具")


func _advance_pending_move(minutes: int) -> void:
	if _pending_move.is_empty():
		return
	var left := int(_pending_move.get("minutes_left", 0)) - minutes
	if left > 0:
		_pending_move["minutes_left"] = left
		return
	var object_id := str(_pending_move.get("object_id", ""))
	var anchor_data: Array = _pending_move.get("anchor", [0, 0])
	var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
	var object_data := _find_object(object_id)
	_pending_move = {}
	if object_data.is_empty():
		return
	if area_view.move_object(object_id, anchor):
		if is_instance_valid(_mini_area):
			_mini_area.sync_state_from(area_view)
		_status_label.text = _construction.message("move_done",
			"%sを移した。") % object_data.get("name", "家具")
		_refresh_ghost_list()


## Advance construction by game minutes (Q.2/Q.3). Ghosts are worked
## in placed order; one waiting for materials does not stop the
## others. Completion is the first moment the object functions.
func advance_construction(minutes: int) -> void:
	if minutes <= 0:
		return
	_advance_pending_move(minutes)
	if _ghosts.is_empty():
		return
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		# R.3: after 18:00 do not start new construction; work
		# already carried to or in progress may finish.
		if _autonomy.evening_blocks_new_work(_clock.minute_of_day) \
				and int(ghost.get("progress_minutes", 0)) <= 0 \
				and (ghost.get("delivered", {}) as Dictionary).is_empty():
			continue
		var state: String = _construction.advance(ghost, minutes, _inventory)
		if state == "waiting_materials":
			continue
		_refresh_inventory()
		area_view.refresh_ghosts()
		if state == "complete":
			_finish_ghost(ghost)
		_refresh_ghost_list()
		return


func _finish_ghost(ghost: Dictionary) -> void:
	var recipe: Dictionary = _crafting.get_recipe(str(ghost.get("recipe_id", "")))
	var anchor_data: Array = ghost.get("anchor", [0, 0])
	var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
	var finished := false
	if str(ghost.get("kind", "")) == "repair":
		finished = area_view.repair_roof(str(ghost.get("target_id", "")))
		if finished:
			_status_label.text = _construction.message("repair_done", "猟師小屋の屋根を修理した。")
			add_notification("info", _status_label.text)
	else:
		finished = area_view.place_object(recipe, anchor, str(ghost.get("id", "")))
		if finished:
			_status_label.text = _construction.message("construction_done",
				"%sができた。") % ghost.get("name", "建物")
			add_notification("info", _status_label.text)
			settler.show_bubble(_status_label.text)
	if not finished:
		# Should not happen (the tiles were reserved); keep the ghost
		# rather than losing the carried materials.
		_status_label.text = "工事を仕上げられなかった。設計図はそのまま残っている。"
		return
	if finished and str(recipe.get("object_kind", "")) == "stove":
		_note_stove_completed()
	_ghosts.erase(ghost)
	if _selected_ghost_id == str(ghost.get("id", "")):
		_selected_ghost_id = ""
	area_view.set_ghosts(_ghosts)
	if is_instance_valid(_mini_area):
		_mini_area.sync_state_from(area_view)
	_refresh_inventory()
	_refresh_goal_card(_game_started)
	_refresh_ghost_list()
	# Building-count unlocks judge right away (V.2).
	check_season_events()


## Walk the resident toward the first workable ghost so carrying and
## building are visible; progress itself is timed in
## advance_construction.
func _send_settler_to_construction() -> void:
	if _ghosts.is_empty() or settler.is_moving or _needs.sleeping:
		return
	var start: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		if _ghost_missing_materials(ghost).size() > 0 \
				and ConstructionSystemScript.remaining_materials(ghost).size() > 0 \
				and not _construction.is_fully_delivered(ghost):
			# Still short overall; only walk over once something can
			# actually be carried or built.
			var can_carry := false
			for item_id in ConstructionSystemScript.remaining_materials(ghost):
				if int(_inventory.get(item_id, 0)) > 0:
					can_carry = true
			if not can_carry:
				continue
		var target := _construction_work_tile(ghost, start)
		if target.x < 0 or target == start:
			return
		var path: Array[Vector2i] = area_view.find_path(start, target)
		if not path.is_empty():
			settler.follow_path(path, area_view.tile_size)
		return


func _construction_work_tile(ghost: Dictionary, start: Vector2i) -> Vector2i:
	var work_tile: Array = ghost.get("work_tile", [])
	if work_tile.size() == 2:
		var cell := Vector2i(int(work_tile[0]), int(work_tile[1]))
		if area_view.is_tile_walkable(cell):
			return cell
	# Furniture and repairs: nearest walkable tile beside the footprint.
	var best := Vector2i(-1, -1)
	var best_distance := 2147483647
	for cell in ConstructionSystemScript.footprint_cells(ghost):
		for offset in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var candidate: Vector2i = cell + offset
			if not area_view.is_tile_walkable(candidate):
				continue
			var distance := candidate.distance_squared_to(start)
			if distance < best_distance:
				best_distance = distance
				best = candidate
	return best


func _update_placement_preview(global_position: Vector2) -> void:
	var recipe: Dictionary = _crafting.get_recipe(_selected_recipe_id)
	if str(recipe.get("kind", "")) != "placeable":
		return
	var local_position: Vector2 = area_view.to_local(global_position)
	area_view.show_placement_preview(area_view.world_to_tile(local_position), recipe)

func _clear_selected_recipe() -> void:
	_selected_recipe_id = ""
	area_view.hide_placement_preview()

func _tile_in_placement_footprint(recipe: Dictionary, anchor: Vector2i, cell: Vector2i) -> bool:
	var size_data: Array = recipe.get("footprint", [])
	if size_data.size() != 2:
		return false
	return cell.x >= anchor.x and cell.y >= anchor.y and cell.x < anchor.x + int(size_data[0]) and cell.y < anchor.y + int(size_data[1])

func _find_placement_escape_path(recipe: Dictionary, anchor: Vector2i, start: Vector2i) -> Array[Vector2i]:
	var size_data: Array = recipe.get("footprint", [])
	if size_data.size() != 2:
		return []
	var size := Vector2i(int(size_data[0]), int(size_data[1]))
	for radius in range(1, 9):
		var candidates: Array[Vector2i] = []
		for y in range(anchor.y - radius, anchor.y + size.y + radius):
			for x in range(anchor.x - radius, anchor.x + size.x + radius):
				var cell := Vector2i(x, y)
				var on_ring := x == anchor.x - radius or x == anchor.x + size.x + radius - 1 or y == anchor.y - radius or y == anchor.y + size.y + radius - 1
				if not on_ring or _tile_in_placement_footprint(recipe, anchor, cell) or not area_view.is_tile_walkable(cell):
					continue
				var path: Array[Vector2i] = area_view.find_path(start, cell)
				if not path.is_empty():
					candidates.append(cell)
		if not candidates.is_empty():
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return a.distance_squared_to(start) < b.distance_squared_to(start)
			)
			return area_view.find_path(start, candidates[0])
	return []

func _resume_pending_instruction() -> void:
	if not _pending_placement_recipe_id.is_empty():
		var recipe: Dictionary = _crafting.get_recipe(_pending_placement_recipe_id)
		var anchor := _pending_placement_anchor
		var start: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
		if _tile_in_placement_footprint(recipe, anchor, start):
			var escape_path: Array[Vector2i] = _find_placement_escape_path(recipe, anchor, start)
			if not escape_path.is_empty():
				settler.follow_path(escape_path, area_view.tile_size)
		else:
			_complete_pending_placement()
		return
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()
		return
	if _dispatch_mira_action():
		return
	if _dispatch_area_order():
		return
	_resume_pending_resource_order()

func _resume_pending_resource_order() -> void:
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()
		return
	if _pending_resource_id.is_empty() or _needs.sleeping:
		return
	var start: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	var target: Vector2i = area_view.get_resource_work_tile(_pending_resource_id, start)
	if target.x < 0:
		return
	var path: Array[Vector2i] = area_view.find_path(start, target)
	if not path.is_empty():
		settler.follow_path(path, area_view.tile_size)

func _complete_pending_placement() -> void:
	var recipe_id := _pending_placement_recipe_id
	var anchor := _pending_placement_anchor
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty() or not area_view.placement_reason(recipe, anchor).is_empty():
		_pending_placement_recipe_id = ""
		_pending_placement_anchor = Vector2i(-1, -1)
		_status_label.text = "建築場所を確保できなかった。別の場所を選ぶ。"
		return
	var settler_cell: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	if _tile_in_placement_footprint(recipe, anchor, settler_cell):
		var escape_path: Array[Vector2i] = _find_placement_escape_path(recipe, anchor, settler_cell)
		if not escape_path.is_empty():
			settler.follow_path(escape_path, area_view.tile_size)
			return
		_pending_placement_recipe_id = ""
		_pending_placement_anchor = Vector2i(-1, -1)
		_status_label.text = "主人公が退避できる空きタイルがない。"
		return
	_pending_placement_recipe_id = ""
	_pending_placement_anchor = Vector2i(-1, -1)
	_place_ghost(recipe_id, anchor)


func _order_harvest(resource: Dictionary) -> void:
	var quantity := roundi(_harvest_quantity.value) if is_instance_valid(_harvest_quantity) else 1
	var kind := "target" if is_instance_valid(_harvest_target_toggle) and _harvest_target_toggle.button_pressed else "normal"
	var urgent := is_instance_valid(_harvest_urgent_toggle) and _harvest_urgent_toggle.button_pressed
	var order_id := enqueue_harvest_order(str(resource.get("id", "")), quantity, kind, urgent)
	if order_id < 0:
		_status_label.text = "その素材はもう採れない。"
		return
	if order_id == 0:
		_status_label.text = str(_order_messages.get("target_already_met", "%sはもう目標の%d個ある。")) % [resource.get("name", "素材"), quantity]
		return
	if kind == "target":
		_status_label.text = "%sを在庫%d個まで集める指示を予約した。" % [resource.get("name", "素材"), quantity]
	else:
		_status_label.text = "%sを%d個集める指示を予約した。" % [resource.get("name", "素材"), quantity]


## Priority rank (appendix P.1): urgent first, then normal, then target.
func _order_rank(order: Dictionary) -> int:
	if bool(order.get("urgent", false)):
		return 0
	return 2 if str(order.get("kind", "normal")) == "target" else 1


func _target_met(order: Dictionary) -> bool:
	return str(order.get("kind", "normal")) == "target" and int(_inventory.get(str(order.get("item_id", "")), 0)) >= int(order.get("quantity", 0))


## Queues a harvest order. kind "normal" collects `quantity` more;
## kind "target" collects until the inventory holds `quantity` (judged
## from the inventory, so other work counts too). Returns the order id,
## 0 when a target is already met, -1 when the material cannot be taken.
func enqueue_harvest_order(resource_id: String, quantity: int, kind: String = "normal", urgent: bool = false) -> int:
	if quantity <= 0:
		return -1
	quantity = mini(quantity, _order_max_quantity)
	var resource: Dictionary = area_view.get_resource_by_id(resource_id)
	if resource.is_empty() or int(resource.get("amount", 0)) <= 0:
		return -1
	var item_id := str(resource.get("item_id", ""))
	if kind == "target":
		if int(_inventory.get(item_id, 0)) >= quantity:
			return 0
		# One target per material: raise the existing one instead of
		# queueing a duplicate that would collect twice (P.1).
		for existing in _harvest_orders:
			if str(existing.get("kind", "normal")) == "target" and str(existing.get("item_id", "")) == item_id:
				existing["quantity"] = maxi(int(existing.get("quantity", 0)), quantity)
				if urgent:
					existing["urgent"] = true
				_refresh_harvest_order_list()
				return int(existing.get("id", 0))
	var order_id := _next_harvest_order_id
	_next_harvest_order_id += 1
	var order := {
		"id": order_id,
		"item_id": item_id,
		"name": str(resource.get("name", "素材")),
		"quantity": quantity,
		"collected": 0,
		"resource_id": resource_id,
		"kind": kind,
		"urgent": urgent,
	}
	var rank := _order_rank(order)
	var insert_index := _harvest_orders.size()
	for index in range(_harvest_orders.size()):
		if _order_rank(_harvest_orders[index]) > rank:
			insert_index = index
			break
	_harvest_orders.insert(insert_index, order)
	_harvest_order_notice.text = ""
	_refresh_harvest_order_list()
	if insert_index == 0:
		if _harvest_orders.size() > 1:
			settler.stop_moving()
		_dispatch_current_harvest_order()
	return order_id

func get_harvest_order_snapshots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for order in _harvest_orders:
		result.append(order.duplicate(true))
	return result

func cancel_harvest_order(order_id: int) -> bool:
	for index in range(_harvest_orders.size()):
		if int(_harvest_orders[index].get("id", -1)) != order_id:
			continue
		var was_active := index == 0
		_harvest_orders.remove_at(index)
		_refresh_harvest_order_list()
		if was_active:
			settler.stop_moving()
			_dispatch_current_harvest_order()
		return true
	return false

func move_harvest_order(order_id: int, direction: int) -> bool:
	if direction == 0:
		return false
	for index in range(_harvest_orders.size()):
		if int(_harvest_orders[index].get("id", -1)) != order_id:
			continue
		var target_index := index + (-1 if direction < 0 else 1)
		if target_index < 0 or target_index >= _harvest_orders.size():
			return false
		var moved_order: Dictionary = _harvest_orders[index]
		_harvest_orders[index] = _harvest_orders[target_index]
		_harvest_orders[target_index] = moved_order
		_refresh_harvest_order_list()
		if mini(index, target_index) == 0:
			settler.stop_moving()
			_dispatch_current_harvest_order()
		return true
	return false

func _refresh_harvest_order_list() -> void:
	if not is_instance_valid(_harvest_order_list):
		return
	for child in _harvest_order_list.get_children():
		_harvest_order_list.remove_child(child)
		child.queue_free()
	for index in range(_harvest_orders.size()):
		var order: Dictionary = _harvest_orders[index]
		var row := HBoxContainer.new()
		row.name = "HarvestOrderRow_%d" % int(order.get("id", 0))
		var label := Label.new()
		var state_prefix := "▶ " if index == 0 else "　"
		var urgent_prefix := "【緊急】" if bool(order.get("urgent", false)) else ""
		if str(order.get("kind", "normal")) == "target":
			label.text = "%s%s%s 目標%d個（在庫%d）" % [state_prefix, urgent_prefix, order.get("name", "素材"), int(order.get("quantity", 0)), int(_inventory.get(str(order.get("item_id", "")), 0))]
		else:
			label.text = "%s%s%s %d/%d個" % [state_prefix, urgent_prefix, order.get("name", "素材"), int(order.get("collected", 0)), int(order.get("quantity", 0))]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_label(label, 13)
		row.add_child(label)
		var up_button := Button.new()
		up_button.text = "↑"
		up_button.disabled = index == 0
		up_button.pressed.connect(move_harvest_order.bind(int(order["id"]), -1))
		_style_button(up_button)
		row.add_child(up_button)
		var down_button := Button.new()
		down_button.text = "↓"
		down_button.disabled = index >= _harvest_orders.size() - 1
		down_button.pressed.connect(move_harvest_order.bind(int(order["id"]), 1))
		_style_button(down_button)
		row.add_child(down_button)
		var cancel_button := Button.new()
		cancel_button.text = "取消"
		cancel_button.pressed.connect(cancel_harvest_order.bind(int(order["id"])))
		_style_button(cancel_button)
		row.add_child(cancel_button)
		_harvest_order_list.add_child(row)
	# Far-gather orders share the instruction list, with the
	# material and area name shown (G.4/U.2).
	var area_orders := _area_orders()
	for index in range(area_orders.size()):
		var area_order: Dictionary = area_orders[index]
		if str(area_order.get("kind", "")) not in ["gather", "explore"]:
			continue
		var gather_row := HBoxContainer.new()
		gather_row.name = "FarGatherOrderRow_%d" % index
		var gather_label := Label.new()
		if str(area_order.get("kind", "")) == "explore":
			gather_label.text = _exploration.message("order_row",
				"探索：%s（危険度%d）") % [
				_areas.display_name(_area_state(),
					str(area_order.get("to", ""))),
				int(area_order.get("danger", 0))]
		else:
			gather_label.text = _areas.message("far_gather_order_row",
				"遠出採取：%s・%s×%d") % [
				_areas.display_name(_area_state(),
					str(area_order.get("to", ""))),
				_areas.item_name(str(area_order.get("item_id", ""))),
				int(area_order.get("quantity", 0))]
		if bool(area_order.get("deferred", false)):
			gather_label.text += "（明日に持ち越し）"
		gather_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_label(gather_label, 13)
		gather_row.add_child(gather_label)
		var gather_cancel := Button.new()
		gather_cancel.text = "取消"
		gather_cancel.pressed.connect(cancel_area_order.bind(index))
		_style_button(gather_cancel)
		gather_row.add_child(gather_cancel)
		_harvest_order_list.add_child(gather_row)

func _find_resource_for_order(order: Dictionary, start: Vector2i) -> String:
	var resource_ids: Array[String] = area_view.get_available_resource_ids(str(order.get("item_id", "")))
	var range_ids: Array = order.get("resource_ids", [])
	if not range_ids.is_empty():
		var in_range: Array[String] = []
		for resource_id in resource_ids:
			if range_ids.has(resource_id):
				in_range.append(resource_id)
		resource_ids = in_range
	var preferred_id := str(order.get("resource_id", ""))
	if resource_ids.has(preferred_id):
		resource_ids.erase(preferred_id)
		resource_ids.push_front(preferred_id)
	var best_resource_id := ""
	var best_path_length := 2147483647
	for resource_id in resource_ids:
		var target: Vector2i = area_view.get_resource_work_tile(resource_id, start)
		if target.x < 0:
			continue
		var path: Array[Vector2i] = area_view.find_path(start, target)
		if not path.is_empty() and path.size() < best_path_length:
			best_resource_id = resource_id
			best_path_length = path.size()
	return best_resource_id

func _dispatch_current_harvest_order() -> void:
	if today_weather() == "storm":
		# Storm (V.1): outdoor work stops, orders carry to tomorrow.
		_harvest_order_notice.text = _seasons.message("storm_stopped",
			"嵐のため屋外の作業を止めて、屋内で過ごす。指示は明日に持ち越す。")
		return
	if _area_order_active():
		return
	while not _harvest_orders.is_empty():
		if _needs.sleeping:
			return
		var order: Dictionary = _harvest_orders[0]
		# R.3: after 18:00 do not start a new (non-urgent) order;
		# one already under way may finish.
		if int(order.get("collected", 0)) <= 0 and _autonomy.evening_blocks_new_work(
				_clock.minute_of_day, bool(order.get("urgent", false))):
			_refresh_harvest_order_list()
			return
		if _target_met(order):
			add_notification("info", str(_order_messages.get("target_done", "%sが目標の%d個になった。")) % [order.get("name", "素材"), int(order.get("quantity", 0))])
			_harvest_orders.pop_front()
			_refresh_harvest_order_list()
			continue
		var start: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
		var resource_id := _find_resource_for_order(order, start)
		if resource_id.is_empty():
			_fail_current_harvest_order(order)
			continue
		order["resource_id"] = resource_id
		var target: Vector2i = area_view.get_resource_work_tile(resource_id, start)
		var path: Array[Vector2i] = area_view.find_path(start, target)
		if path.is_empty():
			order["resource_id"] = ""
			continue
		settler.follow_path(path, area_view.tile_size)
		_refresh_harvest_order_list()
		return
	_refresh_harvest_order_list()
	_dispatch_mira_action()
	_dispatch_area_order()

func _fail_current_harvest_order(order: Dictionary) -> void:
	var material_name := str(order.get("name", "素材"))
	var message := str(_order_messages.get("exhausted", "%sが尽きた。採れる場所がないため次の指示へ進む。")) % material_name
	_harvest_order_notice.text = message
	settler.show_bubble(message)
	add_notification("shortage", message)
	_status_label.text = message
	_harvest_orders.pop_front()
	_refresh_harvest_order_list()

func _finish_current_harvest_order() -> void:
	_harvest_orders.pop_front()
	_refresh_harvest_order_list()
	_dispatch_current_harvest_order()

func _harvest_for_current_order() -> void:
	if _harvest_orders.is_empty():
		return
	var order: Dictionary = _harvest_orders[0]
	var resource_id := str(order.get("resource_id", ""))
	var result: Dictionary = area_view.harvest_one(resource_id, _clock.total_day_index)
	if result.is_empty():
		order["resource_id"] = ""
		_dispatch_current_harvest_order()
		return
	var item_id := str(result.get("item_id", ""))
	var amount := _seasonal_gather_amount(item_id,
		int(result.get("amount", 1)))
	_inventory[item_id] = int(_inventory.get(item_id, 0)) + amount
	order["collected"] = int(order.get("collected", 0)) + amount
	_refresh_inventory()
	if _target_met(order):
		add_notification("info", str(_order_messages.get("target_done", "%sが目標の%d個になった。")) % [order.get("name", "素材"), int(order.get("quantity", 0))])
		_finish_current_harvest_order()
		return
	if str(order.get("kind", "normal")) != "target" and int(order["collected"]) >= int(order["quantity"]):
		_finish_current_harvest_order()
		return
	if int(result.get("remaining", 0)) <= 0:
		order["resource_id"] = ""
	_dispatch_current_harvest_order()
	_refresh_harvest_order_list()

func _on_settler_arrived() -> void:
	if _clock.paused or _needs.sleeping or not _life_action.is_empty():
		return
	if _area_order_walking():
		_begin_area_work()
		return
	if _mira_walking():
		_complete_mira_action()
		return
	var immigrant_id := _immigrant_pending_id()
	if not immigrant_id.is_empty() and str(_immigrant_entry(
			immigrant_id).get("pending_phase", "")) == "walking":
		_begin_immigrant_work(immigrant_id)
		return
	if not _pending_placement_recipe_id.is_empty():
		_complete_pending_placement()
		return
	if not _harvest_orders.is_empty():
		_harvest_for_current_order()
		return
	if not _ghosts.is_empty() and _pending_resource_id.is_empty():
		return
	if _pending_resource_id.is_empty():
		return
	var result: Dictionary = area_view.harvest_one(_pending_resource_id, _clock.total_day_index)
	_pending_resource_id = ""
	if result.is_empty():
		_status_label.text = "その素材は採り尽くされていた。"
		return
	var item_id := str(result.get("item_id", ""))
	_inventory[item_id] = int(_inventory.get(item_id, 0)) \
		+ _seasonal_gather_amount(item_id, int(result.get("amount", 1)))
	_refresh_inventory()
	_status_label.text = "%sを1個集めた。残り%d個。" % [result.get("name", "素材"), result.get("remaining", 0)]

func _refresh_inventory() -> void:
	_inventory_label.text = "在庫　木材 %d　枝 %d　石 %d\n　　　草 %d　粘土 %d　木の実 %d\n　　　板材 %d　石材 %d　松明 %d　古い釘 %d" % [
		_inventory["wood"], _inventory["branch"], _inventory["stone"],
		_inventory["grass"], _inventory["clay"], _inventory["berries"], _inventory["plank"],
		int(_inventory.get("stone_material", 0)),
		int(_inventory.get("torch", 0)), int(_inventory.get("old_nail", 0))
	]
	_inventory_label.text += "\n" + _rita.message("money",
		"所持金：銅貨%d枚") % get_money_copper()
	var trade_parts: Array[String] = []
	for entry in _rita.config.get("inventory_display", []):
		var trade_id := str(entry.get("id", ""))
		var held := int(_inventory.get(trade_id, 0))
		if held >= 1:
			trade_parts.append("%s %d" % [
				str(entry.get("name", trade_id)), held])
	if not trade_parts.is_empty():
		_inventory_label.text += "\n　　　" + "　".join(trade_parts)
	var request_parts: Array[String] = []
	for request_id in ["rope", "mushroom", "herb"]:
		var held_count := int(_inventory.get(request_id, 0))
		if held_count >= 1:
			request_parts.append("%s %d" % [
				_immigrants.item_name(request_id), held_count])
	if not request_parts.is_empty():
		_inventory_label.text += "\n　　　" + "　".join(request_parts)
	var seasonal_parts: Array[String] = []
	for seasonal in [["preserved_food", "保存食"],
			["winter_clothes", "冬服"], ["charcoal", "炭"],
			["iron_ingot", "鉄インゴット"], ["lantern", "ランタン"],
			["monster_material", "魔物の素材"],
			["gem_crystal", "宝石・水晶"]]:
		var held_seasonal := int(_inventory.get(seasonal[0], 0))
		if held_seasonal >= 1:
			seasonal_parts.append("%s %d" % [seasonal[1], held_seasonal])
	if not seasonal_parts.is_empty():
		_inventory_label.text += "\n　　　" + "　".join(seasonal_parts)
	if bool(_mira_state().get("axe_sharpened", false)):
		_inventory_label.text += "\n" + str(_mira.stay.get(
			"axe_name_sharpened", "ガルドの斧（研いだ）")) \
			+ "　伐採速度×%.1f" % _mira.axe_speed_multiplier(_mira_state())
	_refresh_goal_card(false)
	_refresh_mira_panel()
	_refresh_immigrant_panel()





# --- Areas, signposts, map and mini window (appendix G/U) ---
# Graph generation and states, "道を調べる" / "行ってみる" as
# queued instructions, the node-diagram map, selecting the field
# shown in the mini window, save/restore, and far gathering from
# visited areas (U.5 step 3).

func _area_state() -> Dictionary:
	if _areas.config.is_empty():
		_areas.load_config()
	if _area_graph.is_empty():
		_area_graph = _areas.normalize_state({})
	return _area_graph


func get_area_state() -> Dictionary:
	return _area_state().duplicate(true)


func area_node(node_id: String) -> Dictionary:
	return _areas.node_by_id(_area_state(), node_id).duplicate(true)


func get_selected_field() -> String:
	return str(_area_state().get("selected_field", ""))


func _field_display_name() -> String:
	var selected := get_selected_field()
	if selected.is_empty():
		return "獣道"
	return _areas.display_name(_area_state(), selected)


func _area_orders() -> Array:
	var state := _area_state()
	if not state.get("orders") is Array:
		state["orders"] = []
	return state["orders"]


func _area_order_active() -> bool:
	var orders := _area_orders()
	return not orders.is_empty() \
		and str(orders[0].get("phase", "")) in ["walking", "working"]


func _area_order_walking() -> bool:
	var orders := _area_orders()
	return not orders.is_empty() \
		and str(orders[0].get("phase", "")) == "walking"


## Map click on a visited area selects it as the field shown in the
## mini window (U.2); clicking base swaps main/mini back, known
## areas only show their information.
func select_field_area(node_id: String) -> bool:
	var state := _area_state()
	var node := _areas.node_by_id(state, node_id)
	if node.is_empty():
		return false
	var node_state := str(node.get("state", ""))
	if node_id == "base":
		if _main_focus != "base":
			swap_views()
		_status_label.text = _areas.message("selected",
			"選んだフィールド：%s") % "拠点"
		return true
	if node_state == "visited":
		state["selected_field"] = node_id
		_status_label.text = _areas.message("selected",
			"選んだフィールド：%s") % _areas.display_name(state, node_id)
		_update_mini_title()
		_update_clock_display()
		_refresh_map_panel()
		return true
	if node_state == "known":
		_status_label.text = _areas.message("known_info",
			"%s（%s）主な素材：%s。行ってみると訪問済みになる。") % [
			_areas.kind_name(str(node.get("kind", ""))),
			str(_areas.kinds.get(str(node.get("kind", "")),
				{}).get("category", "")),
			_areas.kind_materials_text(str(node.get("kind", "")))]
		_refresh_map_panel()
		return false
	_status_label.text = _areas.message("unknown_name", "？")
	_refresh_map_panel()
	return false


func order_survey(from_id: String, to_id: String) -> bool:
	return _queue_area_order("survey", from_id, to_id)


func order_visit(from_id: String, to_id: String) -> bool:
	return _queue_area_order("visit", from_id, to_id)


## Far gathering (U.2/G.3): queue a trip to a visited area's
## gathering spot, bringing back at most the carry capacity.
## The order list shows the material and area name.
func order_far_gather(node_id: String, item_id: String,
		quantity: int = 0) -> bool:
	var state := _area_state()
	if not _areas.can_far_gather(state, node_id, item_id):
		return false
	for existing in _area_orders():
		if str(existing.get("kind", "")) == "gather" \
				and str(existing.get("to", "")) == node_id \
				and str(existing.get("item_id", "")) == item_id:
			return false
	var node := _areas.node_by_id(state, node_id)
	var remaining := int(_areas.spot_for(node, item_id).get(
		"remaining", 0))
	var wanted := quantity if quantity > 0 \
		else _areas.carry_capacity()
	var planned := mini(wanted,
		mini(_areas.carry_capacity(), remaining))
	_area_orders().append({"kind": "gather", "from": "base",
		"to": node_id, "item_id": item_id, "quantity": planned,
		"phase": "waiting", "remaining": 0, "deferred": false})
	_status_label.text = _areas.message("far_gather_ordered",
		"%sへ%sを採りに行く指示を予約した（最大%d個）。") % [
		_areas.display_name(state, node_id),
		_areas.item_name(item_id), planned]
	if _areas.is_danger_kind(str(node.get("kind", ""))):
		_status_label.text += _areas.message(
			"far_gather_danger_light", "松明を持って行く。") \
			if int(_inventory.get("torch", 0)) > 0 \
			else _areas.message("far_gather_danger_no_light",
				"灯りがないため、危険エリアでは採取がゆっくりになる。")
	add_notification("info", _status_label.text)
	_refresh_map_panel()
	_refresh_harvest_order_list()
	_dispatch_area_order()
	return true



## Exploration state, normalized in place. Old saves without the
## section read as no trips yet (V.5).
func _exploration_state() -> Dictionary:
	var state = _world_extras.get("exploration", {})
	if not state is Dictionary:
		state = {}
		_world_extras["exploration"] = state
	if not state.has("count"):
		state["count"] = 0
	if not state.get("log") is Array:
		state["log"] = []
	if not state.get("explored_nodes") is Array:
		state["explored_nodes"] = []
	return state


func get_exploration_state() -> Dictionary:
	return _exploration_state().duplicate(true)


## Preparation at hand right now, reserve excluded (V.4).
func exploration_preparation(kind_id: String) -> Dictionary:
	var reserve := get_reserve_settings()
	var available: Dictionary = {}
	for item_id in _inventory:
		available[item_id] = maxi(int(_inventory[item_id])
			- int(reserve.get(item_id, 0)), 0)
	return _exploration.preparation(kind_id, available,
		_object_kind_count("ward_lamp"))


## Queue an exploration trip to a visited danger area (V.4).
## Missing preparation is shown but never blocks the order.
func order_exploration(node_id: String) -> bool:
	var state := _area_state()
	var node := _areas.node_by_id(state, node_id)
	if node.is_empty() or str(node.get("state", "")) != "visited":
		return false
	var kind_id := str(node.get("kind", ""))
	if not _exploration.is_explorable(kind_id):
		return false
	for existing in _area_orders():
		if str(existing.get("kind", "")) == "explore" \
				and str(existing.get("to", "")) == node_id:
			return false
	var danger := _exploration.danger_for(kind_id)
	_area_orders().append({"kind": "explore", "from": "base",
		"to": node_id, "danger": danger,
		"phase": "waiting", "remaining": 0, "deferred": false})
	var prep := exploration_preparation(kind_id)
	_status_label.text = _exploration.message("ordered",
		"%sへの探索指示を予約した（危険度%d）。") % [
		_areas.display_name(state, node_id), danger]
	_status_label.text += _exploration.message("prep_missing",
		"足りない備え：%s。") % _exploration.missing_text(prep) \
		if not (prep.get("missing", []) as Array).is_empty() \
		else _exploration.message("prep_ready", "準備を確認した。")
	add_notification("info", _status_label.text)
	_refresh_map_panel()
	_refresh_harvest_order_list()
	_dispatch_area_order()
	return true


## Cancel a queued far-gather order by its index in the area
## order queue (the instruction list's 取消 button).
func cancel_area_order(index: int) -> bool:
	var orders := _area_orders()
	if index < 0 or index >= orders.size():
		return false
	var was_active := index == 0 \
		and str(orders[0].get("phase", "")) in ["walking", "working"]
	var cancelled_kind := str(orders[index].get("kind", ""))
	orders.remove_at(index)
	if was_active:
		settler.stop_moving()
	_status_label.text = _exploration.message("cancelled",
		"探索の指示を取り消した。") \
		if cancelled_kind == "explore" \
		else _areas.message("order_cancelled",
			"指示を取り消した。")
	_refresh_map_panel()
	_refresh_harvest_order_list()
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()
	else:
		_dispatch_area_order()
	return true


func _queue_area_order(kind: String, from_id: String,
		to_id: String) -> bool:
	var state := _area_state()
	if not _areas.can_order(state, kind, from_id, to_id):
		return false
	for existing in _area_orders():
		if str(existing.get("kind", "")) == kind \
				and str(existing.get("to", "")) == to_id:
			return false
	_area_orders().append({"kind": kind, "from": from_id,
		"to": to_id, "phase": "waiting", "remaining": 0,
		"deferred": false})
	var target_name := _areas.display_name(state, to_id)
	_status_label.text = _areas.message("survey_ordered",
		"道標を調べる指示を予約した。") if kind == "survey" \
		else _areas.message("visit_ordered",
			"%sへ行ってみる指示を予約した。") % target_name
	_refresh_map_panel()
	_dispatch_area_order()
	return true


## Items this far-gather trip will actually bring back: the
## ordered quantity, capped by carry capacity and spot stock.
func _far_gather_planned(order: Dictionary) -> int:
	var node := _areas.node_by_id(_area_state(),
		str(order.get("to", "")))
	var spot := _areas.spot_for(node, str(order.get("item_id", "")))
	var wanted := int(round(float(int(order.get("quantity",
		_areas.carry_capacity()))) * _seasons.gather_multiplier(
		_clock.season_index, str(order.get("item_id", "")))))
	return mini(maxi(wanted, 0),
		mini(_areas.carry_capacity(),
			int(spot.get("remaining", 0))))


func _far_gather_has_light(order: Dictionary) -> bool:
	var node := _areas.node_by_id(_area_state(),
		str(order.get("to", "")))
	if not _areas.is_danger_kind(str(node.get("kind", ""))):
		return true
	return int(_inventory.get("torch", 0)) > 0


## Start the head area order when the resident is free, behind
## harvest orders and Mira. An order that cannot return by 18:00
## stays queued for tomorrow with the reason shown (U.2/G.3).
func _dispatch_area_order() -> bool:
	var orders := _area_orders()
	if today_weather() == "storm":
		if not orders.is_empty() \
				and str(orders[0].get("kind", "")) == "explore" \
				and str(orders[0].get("phase", "")) == "waiting" \
				and not bool(orders[0].get("deferred", false)):
			orders[0]["deferred"] = true
			orders[0]["deferred_reason"] = "storm"
			_status_label.text = _exploration.message(
				"deferred_storm", "嵐のため、探索は明日に持ち越す。")
			_refresh_map_panel()
		return false
	if orders.is_empty():
		return false
	var order: Dictionary = orders[0]
	if str(order.get("phase", "")) != "waiting":
		return true
	if _needs.sleeping or not _life_action.is_empty() \
			or not _harvest_orders.is_empty() or _mira_walking() \
			or not _pending_placement_recipe_id.is_empty():
		return false
	var target := _areas.node_by_id(_area_state(),
		str(order.get("to", "")))
	var distance := int(target.get("distance", 1))
	# Exploration does not depart on a raid-omen day (V.4).
	if str(order.get("kind", "")) == "explore" and _raid_enabled \
			and int(_raid_state().get("next_day", -1)) \
				== _clock.total_day_index + 1:
		if not bool(order.get("deferred", false)):
			order["deferred"] = true
			order["deferred_reason"] = "omen"
			_status_label.text = _exploration.message(
				"deferred_omen",
				"襲撃の予兆があるため、探索は明日に持ち越す。")
			_refresh_map_panel()
			_refresh_harvest_order_list()
		return false
	var gather_minutes := 0
	if str(order.get("kind", "")) == "explore":
		gather_minutes = _exploration.onsite_minutes()
	if str(order.get("kind", "")) == "gather":
		if _far_gather_planned(order) <= 0:
			orders.pop_front()
			_status_label.text = _areas.message("far_gather_empty",
				"%sの%sはもう残っていない。") % [
				_areas.display_name(_area_state(),
					str(order.get("to", ""))),
				_areas.item_name(str(order.get("item_id", "")))]
			add_notification("info", _status_label.text)
			_refresh_map_panel()
			_refresh_harvest_order_list()
			return _dispatch_area_order()
		gather_minutes = _areas.gather_minutes(
			str(target.get("kind", "")),
			_far_gather_planned(order),
			_far_gather_has_light(order))
	if not _areas.can_finish_by(_clock.minute_of_day,
			str(order.get("kind", "")), distance, gather_minutes,
			today_weather() == "snow", is_unlocked("shortcut")):
		if not bool(order.get("deferred", false)):
			order["deferred"] = true
			order["deferred_reason"] = "evening"
			_status_label.text = _areas.message("deferred_evening",
				"18:00までに戻れないため、明日に持ち越す。")
			_refresh_map_panel()
		return false
	order["deferred"] = false
	_leisure_action = {}
	_auto_craft_job = {}
	order["phase"] = "walking"
	var cell := _signpost_cell()
	if cell.x < 0 or cell == _settler_cell():
		_begin_area_work()
		return true
	var path: Array[Vector2i] = area_view.find_path(
		_settler_cell(), cell)
	if path.is_empty():
		_begin_area_work()
		return true
	settler.follow_path(path, area_view.tile_size)
	_refresh_map_panel()
	return true


func _signpost_cell() -> Vector2i:
	var signpost := _areas.signpost_tile()
	var start := _settler_cell()
	var best := Vector2i(-1, -1)
	var best_length := 2147483647
	for offset in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1),
			Vector2i(-1, 1), Vector2i(1, 1), Vector2i.ZERO]:
		var candidate: Vector2i = signpost + offset
		if not area_view.is_tile_walkable(candidate):
			continue
		if candidate == start:
			return start
		var path: Array[Vector2i] = area_view.find_path(
			start, candidate)
		if not path.is_empty() and path.size() < best_length:
			best_length = path.size()
			best = candidate
	return best


func _begin_area_work() -> void:
	var orders := _area_orders()
	if orders.is_empty():
		return
	var order: Dictionary = orders[0]
	var target := _areas.node_by_id(_area_state(),
		str(order.get("to", "")))
	order["phase"] = "working"
	var kind := str(order.get("kind", ""))
	if kind == "survey":
		order["remaining"] = _areas.survey_minutes()
	elif kind == "gather":
		# Round trip plus gathering; a torch is consumed as the
		# light for a danger area (appendix F: 1回分).
		var planned := _far_gather_planned(order)
		order["planned"] = planned
		var has_light := _far_gather_has_light(order)
		if _areas.is_danger_kind(str(target.get("kind", ""))) \
				and has_light:
			_inventory["torch"] = int(_inventory.get("torch", 0)) - 1
			_refresh_inventory()
		order["remaining"] = _areas.order_minutes("gather",
			int(target.get("distance", 1)),
			_areas.gather_minutes(str(target.get("kind", "")),
				planned, has_light),
			today_weather() == "snow", is_unlocked("shortcut"))
	elif kind == "explore":
		# Preparation is settled at departure: one meal and a
		# torch are consumed, rope and herbs come back (V.4).
		var prep := exploration_preparation(
			str(target.get("kind", "")))
		order["prep"] = prep
		order["residents"] = resident_count()
		if bool(prep.get("has_food", false)):
			var food_item := str(prep.get("food_item", ""))
			_inventory[food_item] = int(
				_inventory.get(food_item, 0)) - 1
		if bool(prep.get("consume_torch", false)):
			_inventory["torch"] = int(
				_inventory.get("torch", 0)) - 1
		_refresh_inventory()
		order["remaining"] = _areas.order_minutes("explore",
			int(target.get("distance", 1)),
			_exploration.onsite_minutes(),
			today_weather() == "snow", is_unlocked("shortcut"))
	else:
		order["remaining"] = _areas.travel_minutes(
			int(target.get("distance", 1)),
			today_weather() == "snow", is_unlocked("shortcut"))
	_refresh_map_panel()
	_refresh_harvest_order_list()


## Advance the working area-order timer by game minutes.
## Completion moves the state forward (or brings the far-gather
## haul home), notifies, autosaves where U.4 lists it, and lets
## the next queued instruction start.
func advance_area_orders(minutes: int) -> bool:
	var orders := _area_orders()
	if orders.is_empty() or minutes <= 0:
		return false
	var order: Dictionary = orders[0]
	if str(order.get("phase", "")) != "working":
		return false
	order["remaining"] = int(order.get("remaining", 0)) - minutes
	if int(order["remaining"]) > 0:
		return false
	orders.pop_front()
	var state := _area_state()
	var to_id := str(order.get("to", ""))
	var node := _areas.node_by_id(state, to_id)
	if str(order.get("kind", "")) == "survey":
		_areas.advance_state(state, to_id, "known")
		_status_label.text = _areas.message("survey_done",
			"道の先は%sだった。主な素材：%s") % [
			_areas.kind_name(str(node.get("kind", ""))),
			_areas.kind_materials_text(str(node.get("kind", "")))]
		autosave_now("area_known")
	elif str(order.get("kind", "")) == "gather":
		var item_id := str(order.get("item_id", ""))
		var spot := _areas.spot_for(node, item_id)
		var brought := mini(int(order.get("planned",
			order.get("quantity", 0))),
			int(spot.get("remaining", 0)))
		if not spot.is_empty():
			spot["remaining"] = int(spot.get("remaining", 0)) \
				- brought
		if brought > 0:
			_inventory[item_id] = int(_inventory.get(item_id, 0)) \
				+ brought
			_refresh_inventory()
		_status_label.text = _areas.message("far_gather_done",
			"%sから%s×%dを持ち帰った。") % [
			_areas.display_name(state, to_id),
			_areas.item_name(item_id), brought]
	elif str(order.get("kind", "")) == "explore":
		_complete_exploration(order, node, to_id)
	else:
		_areas.advance_state(state, to_id, "visited")
		state["selected_field"] = to_id
		_status_label.text = _areas.message("visit_done",
			"%sに着いた。小窓に表示する。") % _areas.display_name(
			state, to_id)
		autosave_now("area_visited")
	add_notification("info", _status_label.text)
	settler.show_bubble(_status_label.text)
	_update_mini_title()
	_update_clock_display()
	_refresh_map_panel()
	_refresh_harvest_order_list()
	if not _harvest_orders.is_empty():
		_dispatch_current_harvest_order()
	else:
		_dispatch_area_order()
	return true



## Exploration return (V.4): discoveries into the inventory, a
## record and a new gathering spot the first time a place is
## explored deep, the trip in the saved log, and a report.
func _complete_exploration(order: Dictionary, node: Dictionary,
		to_id: String) -> void:
	var kind_id := str(node.get("kind", ""))
	var prep: Dictionary = order.get("prep", {})
	if prep.is_empty():
		prep = exploration_preparation(kind_id)
	var state := _exploration_state()
	var result := _exploration.discoveries(kind_id, prep,
		int(order.get("residents", resident_count())),
		int(_weather_state().get("seed", 0)),
		int(state.get("count", 0)), to_id)
	var items: Dictionary = result.get("items", {})
	var parts: Array[String] = []
	for item_id in items:
		_inventory[item_id] = int(_inventory.get(item_id, 0)) \
			+ int(items[item_id])
		parts.append("%s×%d" % [
			_exploration.item_name(str(item_id)),
			int(items[item_id])])
	_refresh_inventory()
	var deep := bool(result.get("deep", false))
	var first_deep := deep \
		and not (state["explored_nodes"] as Array).has(to_id)
	if first_deep:
		(state["explored_nodes"] as Array).append(to_id)
		var kind_data: Dictionary = _exploration.kinds.get(
			kind_id, {})
		_add_record("exploration_" + to_id,
			str(kind_data.get("record_title", "探索の記録")),
			str(kind_data.get("record_text", "")))
		# A new gathering spot where the deep table points.
		var deep_table: Array = kind_data.get("deep", [])
		if not deep_table.is_empty():
			var spot_item := str(deep_table[0])
			if _areas.spot_for(node, spot_item).is_empty():
				(node.get("spots", []) as Array).append({
					"item": spot_item,
					"remaining": int(_exploration.rules.get(
						"new_spot_amount", 10)),
					"max": int(_exploration.rules.get(
						"new_spot_amount", 10))})
	state["count"] = int(state.get("count", 0)) + 1
	(state["log"] as Array).append({
		"day": _clock.total_day_index, "node_id": to_id,
		"kind": kind_id, "danger": _exploration.danger_for(kind_id),
		"deep": deep, "items": items.duplicate(true)})
	var area_name := _areas.display_name(_area_state(), to_id)
	_status_label.text = _exploration.message("report",
		"%sの探索から帰った。%sを持ち帰った。") % [
		area_name, "・".join(parts)] if not parts.is_empty() \
		else _exploration.message("report_empty",
			"%sの探索から帰った。") % area_name
	_status_label.text += _exploration.message("deep",
		"奥まで進んだ。") if deep else _exploration.message(
			"entrance_only", "入口付近だけを見て帰った。")
	if first_deep:
		_status_label.text += _exploration.message("new_spot",
			"新しい採取地点も見つけた。")
		_status_label.text += _exploration.message(
			"record_added", "記録をギャラリーに加えた。")
	autosave_now("exploration_return")


func _build_map_panel(canvas: CanvasLayer) -> void:
	_map_panel = PanelContainer.new()
	_map_panel.name = "MapPanel"
	_map_panel.position = Vector2(320, 80)
	_map_panel.custom_minimum_size = Vector2(640, 0)
	_map_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_panel.add_theme_stylebox_override("panel", _panel_style())
	_map_panel.visible = false
	canvas.add_child(_map_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	_map_panel.add_child(stack)
	var title := Label.new()
	title.text = _areas.message("map_title", "地図")
	_style_label(title, 16, Color("f5d9a0"))
	stack.add_child(title)
	var hint := Label.new()
	hint.text = _areas.message("map_hint", "")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(hint, 12, Color("b8a888"))
	stack.add_child(hint)
	_map_area = Control.new()
	_map_area.name = "MapArea"
	_map_area.custom_minimum_size = Vector2(600, 330)
	_map_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_map_area)
	_map_info_label = Label.new()
	_map_info_label.name = "MapInfo"
	_map_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_map_info_label, 12)
	stack.add_child(_map_info_label)
	_map_actions_box = VBoxContainer.new()
	_map_actions_box.name = "MapActions"
	_map_actions_box.add_theme_constant_override("separation", 4)
	stack.add_child(_map_actions_box)
	var close_button := Button.new()
	close_button.name = "MapCloseButton"
	close_button.text = _areas.message("close_button", "閉じる")
	_style_button(close_button)
	close_button.pressed.connect(close_map_panel)
	stack.add_child(close_button)
	_refresh_map_panel()


func open_map_panel() -> void:
	_refresh_map_panel()
	if is_instance_valid(_map_panel):
		_map_panel.visible = true


func close_map_panel() -> void:
	if is_instance_valid(_map_panel):
		_map_panel.visible = false


func toggle_map_panel() -> void:
	if is_instance_valid(_map_panel) and _map_panel.visible:
		close_map_panel()
	else:
		open_map_panel()


func is_map_panel_visible() -> bool:
	return is_instance_valid(_map_panel) and _map_panel.visible


func _refresh_map_panel() -> void:
	if not is_instance_valid(_map_area):
		return
	var state := _area_state()
	for child in _map_area.get_children():
		child.queue_free()
	var lines: Array[String] = []
	var size := Vector2(600, 330)
	for edge in state.get("edges", []):
		if not edge is Array or edge.size() != 2:
			continue
		var a := _areas.node_by_id(state, str(edge[0]))
		var b := _areas.node_by_id(state, str(edge[1]))
		if a.is_empty() or b.is_empty():
			continue
		var line := Line2D.new()
		line.width = 2.0
		line.default_color = Color(0.72, 0.60, 0.40, 0.7)
		line.points = PackedVector2Array([
			Vector2(float(a.get("x", 0.5)), float(a.get("y", 0.5))) * size,
			Vector2(float(b.get("x", 0.5)), float(b.get("y", 0.5))) * size])
		_map_area.add_child(line)
	for node in state.get("nodes", []):
		var node_id := str(node.get("id", ""))
		var label := _areas.display_name(state, node_id)
		if node_id == get_selected_field():
			label = "★" + label
		lines.append(label)
		var button := Button.new()
		button.name = "MapNode_" + node_id
		button.text = label
		button.custom_minimum_size = Vector2(104, 30)
		button.size = Vector2(104, 30)
		button.position = Vector2(
			float(node.get("x", 0.5)) * size.x - 52.0,
			float(node.get("y", 0.5)) * size.y - 15.0)
		if str(node.get("state", "")) != "undiscovered":
			button.tooltip_text = _areas.kind_materials_text(
				str(node.get("kind", "")))
		_style_button(button)
		button.pressed.connect(select_field_area.bind(node_id))
		_map_area.add_child(button)
	for child in _map_actions_box.get_children():
		child.queue_free()
	for action in _areas.frontier_actions(state):
		var kind := str(action.get("kind", ""))
		var text := "道標：%s → %s：%s" % [
			_areas.display_name(state, str(action.get("from", ""))),
			_areas.display_name(state, str(action.get("to", ""))),
			_areas.message("survey_button", "道を調べる")
				if kind == "survey"
				else _areas.message("visit_button", "行ってみる")]
		lines.append(text)
		var action_button := Button.new()
		action_button.name = "MapAction_%s_%s" % [kind,
			str(action.get("to", ""))]
		action_button.text = text
		_style_button(action_button)
		action_button.pressed.connect(_queue_area_order.bind(kind,
			str(action.get("from", "")), str(action.get("to", ""))))
		_map_actions_box.add_child(action_button)
	# Far gathering from the selected visited field (U.2): one
	# button per spot with stock left, danger noted in the text.
	var selected_node := _areas.node_by_id(state, get_selected_field())
	if not selected_node.is_empty() \
			and get_selected_field() != "base" \
			and str(selected_node.get("state", "")) == "visited":
		for spot in selected_node.get("spots", []):
			if not spot is Dictionary \
					or int(spot.get("remaining", 0)) <= 0:
				continue
			var item_id := str(spot.get("item", ""))
			var gather_text := _areas.message("far_gather_button",
				"%sで%sを採る（残り%d）") % [
				_areas.display_name(state, get_selected_field()),
				_areas.item_name(item_id),
				int(spot.get("remaining", 0))]
			if _areas.is_danger_kind(
					str(selected_node.get("kind", ""))):
				gather_text += "（危険：灯りがないとゆっくり）"
			lines.append(gather_text)
			var gather_button := Button.new()
			gather_button.name = "MapGather_%s" % item_id
			gather_button.text = gather_text
			_style_button(gather_button)
			gather_button.pressed.connect(order_far_gather.bind(
				get_selected_field(), item_id))
			_map_actions_box.add_child(gather_button)
	if not selected_node.is_empty() \
			and get_selected_field() != "base" \
			and str(selected_node.get("state", "")) == "visited" \
			and _exploration.is_explorable(
				str(selected_node.get("kind", ""))):
		var explore_kind := str(selected_node.get("kind", ""))
		var explore_text := _exploration.message("button",
			"%sを探索する（危険度%d）") % [
			_areas.display_name(state, get_selected_field()),
			_exploration.danger_for(explore_kind)]
		var explore_prep := exploration_preparation(explore_kind)
		if not (explore_prep.get("missing", []) as Array).is_empty():
			explore_text += "（足りない備え：%s）" \
				% _exploration.missing_text(explore_prep)
		lines.append(explore_text)
		var explore_button := Button.new()
		explore_button.name = "MapExplore"
		explore_button.text = explore_text
		_style_button(explore_button)
		explore_button.pressed.connect(order_exploration.bind(
			get_selected_field()))
		_map_actions_box.add_child(explore_button)
	for order in _area_orders():
		var order_label_text := _areas.message("survey_button",
			"道を調べる") if str(order.get("kind", "")) == "survey" \
			else _areas.message("visit_button", "行ってみる")
		if str(order.get("kind", "")) == "explore":
			order_label_text = _exploration.message("order_row",
				"探索：%s（危険度%d）") % [
				_areas.display_name(state, str(order.get("to", ""))),
				int(order.get("danger", 0))]
		elif str(order.get("kind", "")) == "gather":
			order_label_text = _areas.message("far_gather_order_row",
				"遠出採取：%s・%s×%d") % [
				_areas.display_name(state, str(order.get("to", ""))),
				_areas.item_name(str(order.get("item_id", ""))),
				int(order.get("quantity", 0))]
		var deferred_text := ""
		if bool(order.get("deferred", false)):
			deferred_text = _exploration.message(
				"deferred_" + str(order.get(
					"deferred_reason", "evening")),
				_areas.message("deferred_evening",
					"18:00までに戻れないため、明日に持ち越す。"))
		var order_text := "指示中：%s%s" % [order_label_text,
			deferred_text]
		lines.append(order_text)
		var order_label := Label.new()
		order_label.text = order_text
		_style_label(order_label, 12, Color("b8a888"))
		_map_actions_box.add_child(order_label)
	_map_panel_text = "\n".join(lines)
	if is_instance_valid(_map_info_label):
		_map_info_label.text = _status_label.text \
			if is_instance_valid(_status_label) else ""



# --- Title screen, new game, save / load (spec appendix M.1-M.4) ---
# M.5 step 3: the full world state is saved and restored (all world_keys
# in data/save_format.json), the morning 6:00 and important-event
# autosaves are wired, and corrupt / migrated slots are shown in the
# picker. Sections whose systems arrive in later stages ride along in
# _world_extras unchanged.

func _build_title_screen() -> void:
	_title_layer = CanvasLayer.new()
	_title_layer.name = "TitleLayer"
	_title_layer.layer = 10
	add_child(_title_layer)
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
	settler.movement_paused = true

func is_title_visible() -> bool:
	return is_instance_valid(_title_layer) and _title_layer.visible

func start_new_game() -> void:
	_area_graph = _areas.generate(randi())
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
	_refresh_map_panel()
	_update_mini_title()
	_game_started = true
	_play_seconds = 0.0
	_title_layer.visible = false
	_clock.paused = false
	settler.movement_paused = false
	# Autosave right after a new game starts (M.3).
	_goal_index = -1
	_refresh_goal_card(false)
	if _goal_index >= 0 and _goal_index < _goals.goals.size():
		_show_goal_bubble(_goal_index)
	autosave_now("new_game_start")
	_refresh_mira_presence()
	_refresh_mira_panel()
	_refresh_immigrant_presence()
	check_season_events()
	check_raid_events()
	check_mira_events()
	check_rita_events()
	check_traveler_events()
	_status_label.text = "森のほとりに着いた。素材をクリックして採取を指示しよう。"
	_update_clock_display()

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
	settler.movement_paused = false
	_goal_index = -1
	_refresh_goal_card(false)
	# Appearance / replenishment that fell due while away, and a
	# queued Mira order resumes walking (S.1/S.5).
	check_season_events()
	check_raid_events()
	check_mira_events()
	check_rita_events()
	check_traveler_events()
	_dispatch_mira_action()
	_status_label.text = "ロードした。続きをどうぞ。"
	_refresh_inventory()
	_refresh_harvest_order_list()
	_update_clock_display()
	_update_needs_display()
	return true

func save_to_slot(slot_id: String) -> bool:
	if _loading:
		return false
	var result: Dictionary = _saves.save_game(slot_id, snapshot_world(),
		{"play_seconds": int(_play_seconds)})
	if bool(result.get("ok", false)):
		_show_saving_indicator()
		_close_save_picker()
		_status_label.text = "セーブした。"
		add_notification("info", "セーブした。")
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
	if is_instance_valid(_saving_label):
		_saving_label.visible = true
	_saving_label_remaining = 1.2

func _on_save_pressed() -> void:
	if not _game_started:
		return
	_clock.paused = true
	settler.movement_paused = true
	_title_layer.visible = true
	_title_screen.set_message("")
	_title_screen.show_slot_picker("save")

func _close_save_picker() -> void:
	_title_layer.visible = false
	if _game_started:
		_clock.paused = false
		settler.movement_paused = false
		_update_clock_display()

## Every world key from data/save_format.json (appendix M.4). Sections
## whose systems are not built yet are carried in _world_extras.
func snapshot_world() -> Dictionary:
	var gard := {
		"id": "gard",
		"x": settler.position.x,
		"y": settler.position.y,
	}
	gard.merge(_needs.get_state())
	# R.4: current life action rides along; old saves read as idle.
	gard["life_action"] = _life_action.duplicate(true)
	gard["auto_craft_job"] = _auto_craft_job.duplicate(true)
	gard["leisure_action"] = _leisure_action.duplicate(true)
	gard["leisure_rotation"] = _leisure_rotation
	gard["conversation_last_minute"] = _conversation_last_minute
	var world := {
		"clock": {
			"year": _clock.year,
			"season_index": _clock.season_index,
			"day_of_season": _clock.day_of_season,
			"minute_of_day": _clock.minute_of_day,
			"total_day_index": _clock.total_day_index,
		},
		"residents": [gard],
		"buildings": area_view.get_building_snapshot(),
		"furniture": area_view.get_object_snapshot(),
		"construction": {
			"pending_placement_recipe_id": _pending_placement_recipe_id,
			"pending_placement_anchor": [_pending_placement_anchor.x, _pending_placement_anchor.y],
			"ghosts": ConstructionSystemScript.serialize_ghosts(_ghosts),
			"next_ghost_sequence": _next_ghost_sequence,
		},
		"inventory": _inventory.duplicate(true),
		"work_orders": {
			"harvest_orders": get_harvest_order_snapshots(),
			"next_harvest_order_id": _next_harvest_order_id,
			"pending_resource_id": _pending_resource_id,
		},
		"areas": {
			"resources": area_view.get_resource_snapshot(),
			"main_focus": _main_focus,
			"mini_focus": _mini_focus,
			"graph": _area_state().duplicate(true),
			"selected_field": get_selected_field(),
			"visited": _areas.ids_in_state(_area_state(), "visited"),
			"known": _areas.ids_in_state(_area_state(), "known"),
		},
	}
	_mira_state()
	_immigrant_state()
	_rita_state()
	_raid_state()
	_exploration_state()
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
	_world_extras = _default_world_extras()
	for key in _world_extras:
		if world.has(key):
			_world_extras[key] = world[key].duplicate(true) \
				if world[key] is Dictionary or world[key] is Array else world[key]
	# Buildings, placed objects and resource amounts (M.4). Older saves
	# without these keys keep the current area as-is.
	var areas: Dictionary = world.get("areas", {}) if world.get("areas") is Dictionary else {}
	if world.has("buildings") or world.has("furniture") or areas.has("resources"):
		area_view.apply_state_snapshot(
			world.get("buildings", []), world.get("furniture", []),
			areas.get("resources", []))
		if is_instance_valid(_mini_area):
			_mini_area.sync_state_from(area_view)
	# Area graph (U.4): old saves without it read as the initial
	# world; a walk in progress resumes as a queued order.
	_area_graph = _areas.normalize_state(areas.get("graph", {}))
	for area_order in _area_orders():
		if str(area_order.get("phase", "")) == "walking":
			area_order["phase"] = "waiting"
	_refresh_map_panel()
	_update_mini_title()
	if str(areas.get("main_focus", "")) in ["base", "field"] \
			and str(areas.get("mini_focus", "")) in ["base", "field"]:
		_main_focus = str(areas["main_focus"])
		_mini_focus = str(areas["mini_focus"])
		_update_mini_title()
	var construction: Dictionary = world.get("construction", {}) \
		if world.get("construction") is Dictionary else {}
	_pending_placement_recipe_id = str(construction.get("pending_placement_recipe_id", ""))
	var anchor: Array = construction.get("pending_placement_anchor", [-1, -1])
	_pending_placement_anchor = Vector2i(int(anchor[0]), int(anchor[1])) \
		if anchor.size() == 2 else Vector2i(-1, -1)
	_selected_recipe_id = ""
	area_view.hide_placement_preview()
	# Blueprint ghosts with delivered materials and progress (Q.5);
	# older saves without the key read as none.
	_ghosts = ConstructionSystemScript.deserialize_ghosts(construction.get("ghosts", []))
	_next_ghost_sequence = int(construction.get("next_ghost_sequence", _ghosts.size() + 1))
	_selected_ghost_id = ""
	_selected_object_id = ""
	_move_object_id = ""
	_demolish_confirm_id = ""
	_pending_move = {}
	area_view.set_ghosts(_ghosts)
	if is_instance_valid(_mini_area):
		_mini_area.sync_state_from(area_view)
	_refresh_ghost_list()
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
	_next_harvest_order_id = int(orders.get("next_harvest_order_id", _harvest_orders.size() + 1))
	_pending_resource_id = str(orders.get("pending_resource_id", ""))
	_harvest_order_notice.text = ""
	var residents: Array = world.get("residents", [])
	settler.stop_moving()
	if not residents.is_empty() and residents[0] is Dictionary:
		var gard: Dictionary = residents[0]
		if gard.has("x") and gard.has("y"):
			settler.position = Vector2(float(gard["x"]), float(gard["y"]))
		if gard.has("meal_marks") or gard.has("sleeping"):
			_needs.apply_state(gard)
		else:
			# Saves from before the full state: stats only, wake up.
			_needs.fullness = float(gard.get("fullness", _needs.fullness))
			_needs.energy = float(gard.get("energy", _needs.energy))
			_needs.body_temperature = float(gard.get("body_temperature", _needs.body_temperature))
			_needs.wake_up()
	_life_action = {}
	_auto_craft_job = {}
	if not residents.is_empty() and residents[0] is Dictionary:
		var saved_action = residents[0].get("life_action", {})
		if saved_action is Dictionary and not saved_action.is_empty():
			_life_action = saved_action.duplicate(true)
		var saved_job = residents[0].get("auto_craft_job", {})
		if saved_job is Dictionary:
			_auto_craft_job = saved_job.duplicate(true)
		var saved_leisure = residents[0].get("leisure_action", {})
		if saved_leisure is Dictionary and not saved_leisure.is_empty() \
				and _life_action.is_empty():
			_leisure_action = saved_leisure.duplicate(true)
		_leisure_rotation = int(residents[0].get("leisure_rotation", 0))
		_conversation_last_minute = int(residents[0].get("conversation_last_minute", -1))
	settler.set_sleeping(_needs.sleeping)
	# Resume walking to the life-action place after a load (R.4).
	if str(_life_action.get("phase", "")) == "moving" and not _needs.sleeping:
		var target_data: Array = _life_action.get("target", [])
		if target_data.size() == 2:
			var target := Vector2i(int(target_data[0]), int(target_data[1]))
			if target == _settler_cell():
				_arrive_life_action()
			else:
				var path: Array[Vector2i] = area_view.find_path(_settler_cell(), target)
				if path.is_empty():
					_life_action["fallback"] = true
					_arrive_life_action()
				else:
					settler.follow_path(path, area_view.tile_size)
	_sleep_skip_button.visible = _needs.sleeping \
		and not (_clock.minute_of_day >= 360 and _clock.minute_of_day < 1320)
	_last_warm_note_day = -1
	# Mira scenario (S.5): old saves without immigrants read as
	# not_appeared; a walk in progress resumes as a queued order.
	var mira_state := _mira_state()
	if str(mira_state.get("pending_phase", "")) == "walking":
		mira_state["pending_phase"] = "waiting"
	if int(mira_state.get("stove_completed_day", -1)) < 0 \
			and str(mira_state.get("state", "")) == "not_appeared" \
			and _stove_present():
		# Stove built before this state was recorded (old save):
		# treat it as finished before today, so she appears at
		# the next 9:00 at the latest.
		mira_state["stove_completed_day"] = _clock.total_day_index - 1
	if str(mira_state.get("state", "")) == "request" \
			and int(mira_state.get("last_nail_check_day", -1)) < 0:
		mira_state["last_nail_check_day"] = _clock.total_day_index
	_refresh_mira_presence()
	_refresh_mira_panel()
	# Candidate system (U.4): a walk in progress resumes queued;
	# stay / resident figures are redrawn from the loaded state.
	for candidate_id in _immigrants.candidate_ids():
		var entry := _immigrant_entry(candidate_id)
		if str(entry.get("pending_phase", "")) == "walking":
			entry["pending_phase"] = "waiting"
	_sync_immigrant_slots()
	_refresh_immigrant_presence()
	_refresh_immigrant_panel()
	_refresh_harvest_order_list()
	_rita_basket_buy = {}
	_rita_basket_sell = {}
	close_rita_panel()
	_refresh_rita_presence()
	_sync_reserve_ui()
	_normalize_season_state_on_load(world)
	_refresh_recipe_buttons()
	_update_camera_targets()
	_update_daylight()
	_update_clock_display()
