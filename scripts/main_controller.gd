extends Node2D

const CraftingSystem = preload("res://scripts/crafting/crafting_system.gd")
const WorldClockScript = preload("res://scripts/simulation/world_clock.gd")
const NeedSimulationScript = preload("res://scripts/simulation/need_simulation.gd")
const AreaViewScript = preload("res://scripts/world/area_view.gd")
const SettlerScript = preload("res://scripts/actors/settler.gd")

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
var _main_camera: Camera2D
var _mini_camera: Camera2D
var _mini_area: Node2D
var _mini_settler: Node2D
var _harvest_quantity: SpinBox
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
}
var _pending_resource_id: String = ""
var _harvest_orders: Array[Dictionary] = []
var _next_harvest_order_id: int = 1
var _pending_placement_recipe_id: String = ""
var _pending_placement_anchor: Vector2i = Vector2i(-1, -1)
var _selected_recipe_id: String = ""
var _crafting = CraftingSystem.new()
var _clock = WorldClockScript.new()
var _needs = NeedSimulationScript.new()
var _fast_forward_multiplier: float = 3.0
var _ui_refresh_remaining: float = 0.0
var _last_warm_note_day: int = -1

func _ready() -> void:
	_load_simulation_config()
	_build_world_views()
	_build_hud()
	settler.destination_reached.connect(_on_settler_arrived)
	area_view.state_changed.connect(_on_world_state_changed)
	_refresh_inventory()
	_update_clock_display()
	_update_needs_display()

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
	_needs.configure(data.get("needs", {}))
	_fast_forward_multiplier = float(data.get("clock", {}).get("fast_forward_multiplier", 3.0))
	_crafting.load_catalog()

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
	_update_camera_targets()

func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	add_child(canvas)
	var panel := PanelContainer.new()
	panel.name = "MainPanel"
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(390, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(panel)
	var stack := VBoxContainer.new()
	panel.add_child(stack)
	var title := Label.new()
	title.text = "M4｜暮らしの試作"
	stack.add_child(title)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text = "素材をクリックして採取。レシピを選ぶと作成または設置を指示できる。"
	stack.add_child(_status_label)
	_inventory_label = Label.new()
	_inventory_label.name = "Inventory"
	stack.add_child(_inventory_label)
	_needs_label = Label.new()
	_needs_label.name = "Needs"
	stack.add_child(_needs_label)
	var harvest_controls := HBoxContainer.new()
	var quantity_label := Label.new()
	quantity_label.text = "採取数"
	harvest_controls.add_child(quantity_label)
	_harvest_quantity = SpinBox.new()
	_harvest_quantity.name = "HarvestQuantity"
	_harvest_quantity.min_value = 1
	_harvest_quantity.max_value = 99
	_harvest_quantity.step = 1
	_harvest_quantity.value = 1
	_harvest_quantity.custom_minimum_size.x = 90
	harvest_controls.add_child(_harvest_quantity)
	var quantity_help := Label.new()
	quantity_help.text = "素材をクリックして予約"
	harvest_controls.add_child(quantity_help)
	stack.add_child(harvest_controls)
	_harvest_order_notice = Label.new()
	_harvest_order_notice.name = "HarvestOrderNotice"
	_harvest_order_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_harvest_order_notice)
	var order_scroll := ScrollContainer.new()
	order_scroll.custom_minimum_size = Vector2(350, 85)
	stack.add_child(order_scroll)
	_harvest_order_list = VBoxContainer.new()
	_harvest_order_list.name = "HarvestOrderList"
	_harvest_order_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order_scroll.add_child(_harvest_order_list)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 235)
	stack.add_child(scroll)
	var recipe_list := VBoxContainer.new()
	recipe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(recipe_list)
	for recipe in _crafting.get_all_recipes():
		var button := Button.new()
		button.text = str(recipe.get("name", recipe.get("id", "")))
		button.custom_minimum_size = Vector2(340, 30)
		button.pressed.connect(_on_recipe_pressed.bind(str(recipe.get("id", ""))))
		recipe_list.add_child(button)
	var clock_panel := PanelContainer.new()
	clock_panel.name = "ClockPanel"
	clock_panel.position = Vector2(905, 16)
	clock_panel.custom_minimum_size = Vector2(355, 0)
	clock_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(clock_panel)
	var clock_stack := VBoxContainer.new()
	clock_panel.add_child(clock_stack)
	_clock_label = Label.new()
	_clock_label.name = "Clock"
	clock_stack.add_child(_clock_label)
	var controls := HBoxContainer.new()
	clock_stack.add_child(controls)
	var pause_button := Button.new()
	pause_button.text = "一時停止"
	pause_button.pressed.connect(_on_pause_pressed)
	controls.add_child(pause_button)
	var speed_button := Button.new()
	speed_button.text = "早送り ×3"
	speed_button.pressed.connect(_on_speed_pressed)
	controls.add_child(speed_button)
	_sleep_skip_button = Button.new()
	_sleep_skip_button.text = "朝まで進める"
	_sleep_skip_button.visible = false
	_sleep_skip_button.pressed.connect(_on_sleep_skip_pressed)
	controls.add_child(_sleep_skip_button)
	var mini_panel := PanelContainer.new()
	mini_panel.name = "MiniPanel"
	mini_panel.position = Vector2(928, 485)
	mini_panel.custom_minimum_size = Vector2(336, 208)
	mini_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(mini_panel)
	var mini_stack := VBoxContainer.new()
	mini_stack.name = "MiniStack"
	mini_panel.add_child(mini_stack)
	_mini_title_label = Label.new()
	mini_stack.add_child(_mini_title_label)
	mini_stack.add_child(_mini_container)
	_mini_camera.make_current()
	_mini_area.sync_state_from(area_view)
	_update_mini_title()
	_refresh_harvest_order_list()

func _process(delta: float) -> void:
	settler.movement_paused = _clock.paused
	settler.movement_speed_multiplier = _clock.speed_multiplier
	var absolute_start_minute: int = _clock.total_day_index * 1440 + _clock.minute_of_day
	var previous_day_index: int = _clock.total_day_index
	var advanced_minutes: int = _clock.advance(delta)
	if advanced_minutes > 0:
		if _clock.total_day_index != previous_day_index:
			area_view.advance_day(_clock.total_day_index)
		var current_cell: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
		var sheltered: bool = area_view.is_sheltered(current_cell)
		var near_fire: bool = area_view.is_near_fire(current_cell, 4)
		_needs.advance(advanced_minutes, absolute_start_minute, settler.is_moving, sheltered, near_fire)
	_handle_autonomous_action()
	_update_camera_targets()
	_update_daylight()
	_ui_refresh_remaining -= delta
	if _ui_refresh_remaining <= 0.0:
		_ui_refresh_remaining = 0.25
		_update_clock_display()
		_update_needs_display()

func _handle_autonomous_action() -> void:
	var cell: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	var sheltered: bool = area_view.is_sheltered(cell)
	var near_fire: bool = area_view.is_near_fire(cell, 4)
	var action: String = _needs.choose_action(_clock.total_day_index, _clock.minute_of_day, int(_inventory["berries"]), sheltered, near_fire)
	match action:
		"sleep":
			var daytime_recovery: bool = _clock.minute_of_day >= 360 and _clock.minute_of_day < 1320
			_needs.begin_sleep(daytime_recovery)
			settler.set_sleeping(true)
			settler.show_bubble("眠くなった。おやすみ。")
			_sleep_skip_button.visible = not daytime_recovery
		"wake":
			_needs.wake_up()
			settler.set_sleeping(false)
			_resume_pending_instruction()
			settler.show_bubble("朝だな。")
			_sleep_skip_button.visible = false
		"eat":
			_inventory["berries"] = int(_inventory["berries"]) - 1
			_needs.eat(_clock.total_day_index, _clock.minute_of_day)
			settler.stop_moving()
			settler.show_bubble("木の実を食べる。")
			_resume_pending_resource_order()
			_refresh_inventory()
		"hungry":
			settler.show_bubble("食べ物がないな。")
		"warm":
			if _last_warm_note_day != _clock.total_day_index:
				_last_warm_note_day = _clock.total_day_index
				settler.show_bubble("あたたかい。")

func _update_clock_display() -> void:
	_clock_label.text = "%s　%s\n%s　｜　表示: %s" % [
		_clock.date_text(),
		_clock.time_text(),
		"停止中" if _clock.paused else ("早送り ×3" if is_equal_approx(_clock.speed_multiplier, _fast_forward_multiplier) else "通常速度"),
		"拠点" if _main_focus == "base" else "獣道"
	]

func _update_needs_display() -> void:
	var action_text := "睡眠中" if _needs.sleeping else ("移動・作業中" if settler.is_moving else "休憩中")
	_needs_label.text = "満腹 %d　体力 %d　体温 %d\nいま: %s" % [
		roundi(_needs.fullness), roundi(_needs.energy), roundi(_needs.body_temperature), action_text
	]

func _update_daylight() -> void:
	if _clock.is_night_at(_clock.minute_of_day):
		_canvas_modulate.color = Color(0.48, 0.56, 0.68)
	else:
		_canvas_modulate.color = Color.WHITE

func _update_camera_targets() -> void:
	if _main_focus == "base":
		_main_camera.global_position = settler.global_position
	else:
		_main_camera.position = area_view.tile_center(Vector2i(40, 70))
	if _mini_focus == "base":
		_mini_camera.position = area_view.to_local(settler.global_position)
	else:
		_mini_camera.position = area_view.tile_center(Vector2i(40, 70))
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
	_mini_title_label.text = "小窓: %s（クリックで入れ替え）" % ("拠点" if _mini_focus == "base" else "獣道")

func _on_mini_window_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		swap_views()
		_mini_container.accept_event()

func _on_world_state_changed() -> void:
	if is_instance_valid(_mini_area):
		_mini_area.sync_state_from(area_view)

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
	_resume_pending_instruction()
	settler.show_bubble("朝だな。")
	_sleep_skip_button.visible = false
	area_view.advance_day(_clock.total_day_index)
	_update_clock_display()
	_update_needs_display()

func _on_recipe_pressed(recipe_id: String) -> void:
	_selected_recipe_id = ""
	area_view.hide_placement_preview()
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty():
		return
	if str(recipe.get("kind", "")) == "material":
		var result: Dictionary = _crafting.craft_material(recipe_id, _inventory)
		if result.is_empty():
			_status_label.text = _missing_text(recipe_id)
			return
		_refresh_inventory()
		_status_label.text = "%sを作った。" % recipe.get("name", "中間材")
		return
	if not _crafting.can_afford(recipe_id, _inventory):
		_status_label.text = _missing_text(recipe_id)
		return
	_selected_recipe_id = recipe_id
	if str(recipe.get("kind", "")) == "repair":
		_status_label.text = "修理する猟師小屋をクリックする。Escで取り消せる。"
		return
	_status_label.text = "緑の場所に設置できる。置きたい場所をクリックする。Escで取り消せる。"
	_update_placement_preview(area_view.get_global_mouse_position())

func _missing_text(recipe_id: String) -> String:
	var missing: Dictionary = _crafting.missing_materials(recipe_id, _inventory)
	var item_names := {
		"wood": "木材", "branch": "枝", "stone": "石", "grass": "草",
		"clay": "粘土", "plank": "板材", "berries": "木の実"
	}
	var parts: PackedStringArray = []
	for item_id in missing:
		parts.append("%s %d" % [item_names.get(str(item_id), str(item_id)), int(missing[item_id])])
	return "材料が足りない: " + "、".join(parts)

func _unhandled_input(event: InputEvent) -> void:
	if _needs.sleeping:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_selected_recipe_id = ""
		_pending_placement_recipe_id = ""
		_pending_placement_anchor = Vector2i(-1, -1)
		area_view.hide_placement_preview()
		_status_label.text = "指示を取り消した。"
		return
	if event is InputEventMouseMotion and not _selected_recipe_id.is_empty():
		_update_placement_preview(area_view.get_global_mouse_position())
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return
	var local_click: Vector2 = area_view.to_local(area_view.get_global_mouse_position())
	if not _selected_recipe_id.is_empty():
		_handle_recipe_click(local_click)
		return
	if not _pending_placement_recipe_id.is_empty():
		return
	var resource: Dictionary = area_view.get_resource_at(local_click)
	if not resource.is_empty():
		_order_harvest(resource)
		return
	if not _harvest_orders.is_empty():
		_status_label.text = "採取指示を実行中。取り消すか順番を変えてから移動先を指定する。"
		return
	_pending_resource_id = ""
	var target: Vector2i = area_view.world_to_tile(local_click)
	if not area_view.is_tile_walkable(target):
		_status_label.text = "そこは通れない地面だ。素材をクリックすると採取できる。"
		return
	var start: Vector2i = area_view.world_to_tile(area_view.to_local(settler.global_position))
	var path: Array[Vector2i] = area_view.find_path(start, target)
	if path.is_empty():
		_status_label.text = "そこまでの道が見つからない。"
		return
	settler.follow_path(path, area_view.tile_size)
	_status_label.text = "移動先を指示した。ガルドが自動で歩いている。"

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
		if not _crafting.try_spend(_selected_recipe_id, _inventory):
			_status_label.text = _missing_text(_selected_recipe_id)
			return
		area_view.repair_roof(str(building.get("id", "")))
		_refresh_inventory()
		_status_label.text = "猟師小屋の屋根を修理した。"
		_clear_selected_recipe()
		return
	var anchor: Vector2i = area_view.world_to_tile(local_click)
	if not area_view.can_place_object(recipe, anchor):
		_status_label.text = "そこには置けない。赤い場所を避けて設置先を選ぶ。"
		return
	if not _crafting.can_afford(_selected_recipe_id, _inventory):
		_status_label.text = _missing_text(_selected_recipe_id)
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
	if not _crafting.try_spend(_selected_recipe_id, _inventory):
		_status_label.text = _missing_text(_selected_recipe_id)
		return
	if not area_view.place_object(recipe, anchor):
		_status_label.text = "配置できなかった。材料は消費していない。"
		return
	_refresh_inventory()
	_status_label.text = "%sを設置した。" % recipe.get("name", "建物")
	_clear_selected_recipe()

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
	if recipe.is_empty() or not area_view.can_place_object(recipe, anchor):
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
	if not _crafting.try_spend(recipe_id, _inventory):
		_status_label.text = _missing_text(recipe_id)
		return
	if not area_view.place_object(recipe, anchor):
		_status_label.text = "配置できなかった。材料は消費していない。"
		return
	_refresh_inventory()
	_status_label.text = "%sを設置した。" % recipe.get("name", "建物")

func _order_harvest(resource: Dictionary) -> void:
	var quantity := roundi(_harvest_quantity.value) if is_instance_valid(_harvest_quantity) else 1
	var order_id := enqueue_harvest_order(str(resource.get("id", "")), quantity)
	if order_id < 0:
		_status_label.text = "その素材はもう採れない。"
		return
	_status_label.text = "%sを%d個集める指示を予約した。" % [resource.get("name", "素材"), quantity]

func enqueue_harvest_order(resource_id: String, quantity: int) -> int:
	if quantity <= 0:
		return -1
	var resource: Dictionary = area_view.get_resource_by_id(resource_id)
	if resource.is_empty() or int(resource.get("amount", 0)) <= 0:
		return -1
	var order_id := _next_harvest_order_id
	_next_harvest_order_id += 1
	_harvest_orders.append({
		"id": order_id,
		"item_id": str(resource.get("item_id", "")),
		"name": str(resource.get("name", "素材")),
		"quantity": quantity,
		"collected": 0,
		"resource_id": resource_id
	})
	_harvest_order_notice.text = ""
	_refresh_harvest_order_list()
	if _harvest_orders.size() == 1:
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
		label.text = "%s%s %d/%d個" % [state_prefix, order.get("name", "素材"), int(order.get("collected", 0)), int(order.get("quantity", 0))]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var up_button := Button.new()
		up_button.text = "↑"
		up_button.disabled = index == 0
		up_button.pressed.connect(move_harvest_order.bind(int(order["id"]), -1))
		row.add_child(up_button)
		var down_button := Button.new()
		down_button.text = "↓"
		down_button.disabled = index >= _harvest_orders.size() - 1
		down_button.pressed.connect(move_harvest_order.bind(int(order["id"]), 1))
		row.add_child(down_button)
		var cancel_button := Button.new()
		cancel_button.text = "取消"
		cancel_button.pressed.connect(cancel_harvest_order.bind(int(order["id"])))
		row.add_child(cancel_button)
		_harvest_order_list.add_child(row)

func _find_resource_for_order(order: Dictionary, start: Vector2i) -> String:
	var resource_ids: Array[String] = area_view.get_available_resource_ids(str(order.get("item_id", "")))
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
	while not _harvest_orders.is_empty():
		if _needs.sleeping:
			return
		var order: Dictionary = _harvest_orders[0]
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

func _fail_current_harvest_order(order: Dictionary) -> void:
	var material_name := str(order.get("name", "素材"))
	var message := "%sが尽きた。採れる場所がないため次の指示へ進む。" % material_name
	_harvest_order_notice.text = message
	settler.show_bubble(message)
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
	var amount := int(result.get("amount", 1))
	_inventory[item_id] = int(_inventory.get(item_id, 0)) + amount
	order["collected"] = int(order.get("collected", 0)) + amount
	_refresh_inventory()
	if int(order["collected"]) >= int(order["quantity"]):
		_finish_current_harvest_order()
		return
	if int(result.get("remaining", 0)) <= 0:
		order["resource_id"] = ""
	_dispatch_current_harvest_order()
	_refresh_harvest_order_list()

func _on_settler_arrived() -> void:
	if _clock.paused or _needs.sleeping:
		return
	if not _pending_placement_recipe_id.is_empty():
		_complete_pending_placement()
		return
	if not _harvest_orders.is_empty():
		_harvest_for_current_order()
		return
	if _pending_resource_id.is_empty():
		return
	var result: Dictionary = area_view.harvest_one(_pending_resource_id, _clock.total_day_index)
	_pending_resource_id = ""
	if result.is_empty():
		_status_label.text = "その素材は採り尽くされていた。"
		return
	var item_id := str(result.get("item_id", ""))
	_inventory[item_id] = int(_inventory.get(item_id, 0)) + int(result.get("amount", 1))
	_refresh_inventory()
	_status_label.text = "%sを1個集めた。残り%d個。" % [result.get("name", "素材"), result.get("remaining", 0)]

func _refresh_inventory() -> void:
	_inventory_label.text = "在庫　木材 %d　枝 %d　石 %d\n　　　草 %d　粘土 %d　木の実 %d\n　　　板材 %d" % [
		_inventory["wood"], _inventory["branch"], _inventory["stone"],
		_inventory["grass"], _inventory["clay"], _inventory["berries"], _inventory["plank"]
	]



