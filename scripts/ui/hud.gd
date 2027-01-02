extends RefCounted
## The HUD as one system (appendix N/O), moved out of
## main_controller.gd in the large-unit controller split
## (2027-01-02): building the main / clock / mini panels and
## the saving indicator, the notification panel and list, the
## toolbar, panel visibility (global settings), and the
## tutorial goal card and help panel all live here. The order
## in which the other systems are set up inside the main panel
## stack is unchanged.
##
## The controller keeps the world state and passes it in
## through setup(): itself as host, both views' nodes, the
## clock, the save system, the shared inventory and the order
## messages, plus Callables for the other systems' setup and
## panel builders, the clock buttons, the map / defence panels,
## shortage orders and the list refreshes. The labels, panels,
## notification list and goal state live here; the controller
## keeps compatibility properties onto them, so call sites and
## tests are unchanged. Nothing on screen or in the save
## changes.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const NotificationListScript = preload(
	"res://scripts/ui/notification_list.gd")
const GoalTrackerScript = preload("res://scripts/ui/goal_tracker.gd")
const GoalHelpTextScript = preload(
	"res://scripts/ui/goal_help_text.gd")

var _ctx: Dictionary = {}
var _host: Node
var _area_view: Node
var _settler: Node
var _clock = null
var _saves = null
var _inventory: Dictionary = {}
var _order_messages: Dictionary = {}
var _mini_container: SubViewportContainer
var _mini_camera: Camera2D
var _mini_area: Node2D
var _status_label: Label
var _inventory_label: Label
var _needs_label: Label
var _clock_label: Label
var _mini_title_label: Label
var _sleep_skip_button: Button
var _saving_label: Label
var _hud_panels: Dictionary = {}
var _hud_toggle_buttons: Dictionary = {}
var _hud_all_hidden: bool = false
var _notifications = NotificationListScript.new()
var _notification_list_box: VBoxContainer
var _notification_empty_label: Label
var _goals = GoalTrackerScript.new()
var _goal_card: PanelContainer
var _goal_label: Label
var _goal_index: int = -1
var _goal_bubble_day: Dictionary = {}
var _help_panel: PanelContainer
var _help_goal_toggle: CheckBox


func setup(context: Dictionary) -> void:
	_ctx = context
	_host = context["host"]
	_area_view = context["area_view"]
	_settler = context["settler"]
	_clock = context["clock"]
	_saves = context["saves"]
	_inventory = context["inventory"]
	_order_messages = context["order_messages"]
	_mini_container = context["mini_container"]
	_mini_camera = context["mini_camera"]
	_mini_area = context["mini_area"]


func build() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	_host.add_child(canvas)
	var panel := PanelContainer.new()
	panel.name = "MainPanel"
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(390, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	canvas.add_child(panel)
	_hud_panels["main"] = panel
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 7)
	panel.add_child(stack)
	var title := Label.new()
	title.text = "森のほとり、灯りの家"
	HudStyleScript.style_label(title, 19, Color("f5d9a0"))
	stack.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "M4｜暮らしの試作"
	HudStyleScript.style_label(subtitle, 12, Color("b8a888"))
	stack.add_child(subtitle)
	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.text = "素材をクリックして採取。レシピを選ぶと作成または設置を指示できる。"
	HudStyleScript.style_label(_status_label)
	stack.add_child(_status_label)
	(_ctx["setup_resident_autonomy"] as Callable).call()
	(_ctx["setup_area_orders"] as Callable).call()
	(_ctx["setup_immigrant_flow"] as Callable).call()
	_inventory_label = Label.new()
	_inventory_label.name = "Inventory"
	HudStyleScript.style_label(_inventory_label)
	stack.add_child(_inventory_label)
	_needs_label = Label.new()
	_needs_label.name = "Needs"
	HudStyleScript.style_label(_needs_label)
	stack.add_child(_needs_label)
	(_ctx["setup_order_panel"] as Callable).call(stack)
	(_ctx["setup_construction_panel"] as Callable).call(stack)
	(_ctx["build_autonomy_toggles"] as Callable).call(stack)
	(_ctx["setup_mira_panel"] as Callable).call()
	(_ctx["build_mira_toggle"] as Callable).call(stack)
	(_ctx["setup_defense_panel"] as Callable).call()
	(_ctx["build_defense_toggle"] as Callable).call(stack)
	(_ctx["build_reserve_controls"] as Callable).call(stack)
	var clock_panel := PanelContainer.new()
	clock_panel.name = "ClockPanel"
	clock_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock_panel.position = Vector2(-375, 16)
	clock_panel.custom_minimum_size = Vector2(355, 0)
	clock_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	clock_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	canvas.add_child(clock_panel)
	_hud_panels["clock"] = clock_panel
	var clock_stack := VBoxContainer.new()
	clock_panel.add_child(clock_stack)
	_clock_label = Label.new()
	_clock_label.name = "Clock"
	HudStyleScript.style_label(_clock_label, 15, Color("f5d9a0"))
	clock_stack.add_child(_clock_label)
	var controls := HBoxContainer.new()
	clock_stack.add_child(controls)
	var pause_button := Button.new()
	pause_button.text = "一時停止"
	pause_button.pressed.connect(_ctx["on_pause_pressed"] as Callable)
	HudStyleScript.style_button(pause_button)
	controls.add_child(pause_button)
	var speed_button := Button.new()
	speed_button.text = "早送り ×3"
	speed_button.pressed.connect(_ctx["on_speed_pressed"] as Callable)
	HudStyleScript.style_button(speed_button)
	controls.add_child(speed_button)
	_sleep_skip_button = Button.new()
	_sleep_skip_button.text = "朝まで進める"
	_sleep_skip_button.visible = false
	_sleep_skip_button.pressed.connect(_ctx["on_sleep_skip_pressed"] as Callable)
	HudStyleScript.style_button(_sleep_skip_button)
	controls.add_child(_sleep_skip_button)
	var save_button := Button.new()
	save_button.name = "SaveButton"
	save_button.text = "セーブ"
	save_button.pressed.connect(_ctx["on_save_pressed"] as Callable)
	HudStyleScript.style_button(save_button)
	controls.add_child(save_button)
	var mini_panel := PanelContainer.new()
	mini_panel.name = "MiniPanel"
	mini_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mini_panel.position = Vector2(-352, -235)
	mini_panel.custom_minimum_size = Vector2(336, 208)
	mini_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	mini_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	canvas.add_child(mini_panel)
	_hud_panels["mini"] = mini_panel
	var mini_stack := VBoxContainer.new()
	mini_stack.name = "MiniStack"
	mini_panel.add_child(mini_stack)
	_mini_title_label = Label.new()
	HudStyleScript.style_label(_mini_title_label, 13, Color("f5d9a0"))
	mini_stack.add_child(_mini_title_label)
	mini_stack.add_child(_mini_container)
	_build_notification_panel(canvas)
	(_ctx["build_mira_panel"] as Callable).call(canvas)
	(_ctx["setup_rita_trade_panel"] as Callable).call(canvas)
	(_ctx["setup_traveler_panel"] as Callable).call(canvas)
	(_ctx["setup_map_panel"] as Callable).call(canvas)
	(_ctx["setup_immigrant_panel"] as Callable).call(canvas)
	(_ctx["build_defense_panel"] as Callable).call(canvas)
	_build_hud_toolbar(canvas)
	_build_goal_card(canvas)
	_build_help_panel(canvas)
	_apply_saved_hud_visibility()
	_saving_label = Label.new()
	_saving_label.name = "SavingLabel"
	_saving_label.text = "保存中…"
	_saving_label.position = Vector2(1180, 682)
	_saving_label.visible = false
	HudStyleScript.style_label(_saving_label, 13, Color("f5d9a0"))
	canvas.add_child(_saving_label)
	_mini_camera.make_current()
	_mini_area.sync_state_from(_area_view)
	(_ctx["update_mini_title"] as Callable).call()
	(_ctx["refresh_order_list"] as Callable).call()
	(_ctx["refresh_construction_list"] as Callable).call()
	(_ctx["refresh_recipe_buttons"] as Callable).call()

# --- HUD visibility and notifications (appendix N) ---

func _build_notification_panel(canvas: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	panel.name = "NotificationPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-352, 150)
	panel.custom_minimum_size = Vector2(336, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	canvas.add_child(panel)
	_hud_panels["notifications"] = panel
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 5)
	panel.add_child(stack)
	var heading := Label.new()
	heading.text = "お知らせ"
	HudStyleScript.style_label(heading, 13, Color("f5d9a0"))
	stack.add_child(heading)
	_notification_empty_label = Label.new()
	_notification_empty_label.name = "NotificationEmpty"
	_notification_empty_label.text = "まだ何もない。静かな朝だ。"
	HudStyleScript.style_label(_notification_empty_label, 12, Color("b8a888"))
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
		HudStyleScript.style_button(button)
		button.toggled.connect(_on_hud_toggle.bind(panel_id))
		bar.add_child(button)
		_hud_toggle_buttons[panel_id] = button
	# Help button at the right end of the row (appendix O.3).
	var help_button := Button.new()
	help_button.name = "HelpButton"
	help_button.text = "？ H"
	help_button.tooltip_text = "ヘルプ（キー H）"
	HudStyleScript.style_button(help_button)
	help_button.pressed.connect(toggle_help)
	bar.add_child(help_button)
	var map_button := Button.new()
	map_button.name = "MapButton"
	map_button.text = "地図 M"
	map_button.tooltip_text = "地図（キー M）"
	HudStyleScript.style_button(map_button)
	map_button.pressed.connect(_ctx["toggle_map_panel"] as Callable)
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
	(_ctx["refresh_order_list"] as Callable).call()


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
		HudStyleScript.style_label(label, 12,
			Color("f5d9a0") if entry["kind"] == "important" else Color("ece1c8"))
		row.add_child(label)
		var close := Button.new()
		close.text = "×"
		close.tooltip_text = "このお知らせを消す"
		HudStyleScript.style_button(close)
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
				defense_action.text = str(
					(_ctx["defense_action_text"] as Callable).call())
				HudStyleScript.style_button(defense_action)
				defense_action.pressed.connect(
					_ctx["open_defense_panel"] as Callable)
				entry_box.add_child(defense_action)
				continue
			var action_button := Button.new()
			action_button.name = "ShortageOrderButton_" + str(action.get("item_id", ""))
			action_button.text = str(_order_messages.get(
				"shortage_order_button", "%sの採取指示を出す")) % action.get("name", "素材")
			action_button.tooltip_text = "不足分を目標数として採取指示を出す"
			HudStyleScript.style_button(action_button)
			action_button.pressed.connect(
				(_ctx["order_shortage_material"] as Callable).bind(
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
	_goal_card.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	canvas.add_child(_goal_card)
	_goal_label = Label.new()
	_goal_label.name = "GoalLabel"
	_goal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	HudStyleScript.style_label(_goal_label, 13, Color("f5d9a0"))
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
	_help_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	_help_panel.visible = false
	canvas.add_child(_help_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	_help_panel.add_child(stack)
	var heading := Label.new()
	heading.text = GoalHelpTextScript.help_heading()
	HudStyleScript.style_label(heading, 15, Color("f5d9a0"))
	stack.add_child(heading)
	for section in _goals.help_sections:
		var title := Label.new()
		title.text = GoalHelpTextScript.help_section_title(
			str(section.get("title", "")))
		HudStyleScript.style_label(title, 13, Color("f5d9a0"))
		stack.add_child(title)
		for line in section.get("lines", []):
			var label := Label.new()
			label.text = GoalHelpTextScript.help_line(str(line))
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			HudStyleScript.style_label(label, 12)
			stack.add_child(label)
	_help_goal_toggle = CheckBox.new()
	_help_goal_toggle.name = "GoalCardToggle"
	_help_goal_toggle.text = GoalHelpTextScript.goal_toggle_text()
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
		_area_view.get_building_snapshot(), _area_view.get_object_snapshot())
	if announce and _goal_index >= 0 and index > _goal_index:
		for i in range(_goal_index, index):
			add_notification("info", str(_goals.goals[i].get("done_text", "")))
	var switched := index != _goal_index
	_goal_index = index
	if index >= _goals.goals.size():
		_goal_label.text = GoalHelpTextScript.goal_done_text(
			_goals.all_done_text)
	else:
		var goal: Dictionary = _goals.goals[index]
		var rows: Array = []
		var costs: Dictionary = _goals.costs_for(goal)
		for item_id in costs:
			rows.append({"name": _goals.item_name(str(item_id)),
				"have": int(_inventory.get(str(item_id), 0)),
				"need": int(costs[item_id])})
		_goal_label.text = GoalHelpTextScript.goal_text(
			str(goal.get("name", "")), rows)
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
	_settler.show_bubble(str(goal.get("bubble", "")))


# --- Seasons, weather and unlocks (appendix V.5 step 1) ---

## Weather state, normalized in place. Old saves without a seed
