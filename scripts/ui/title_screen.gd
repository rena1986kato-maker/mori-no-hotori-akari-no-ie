extends Control
## Title screen and slot picker (spec v1.13/v1.14, appendix M.1 / M.2,
## M.5 step 2).
##
## The menu is つづきから / はじめから / ロード / 設定. つづきから loads
## the most recently saved readable slot and is disabled when no save
## exists. はじめから asks for confirmation when an autosave would be
## overwritten. The slot picker lists オートセーブ, スロット1-3 with the
## display meta from appendix M.2; empty slots cannot be loaded, the
## autosave slot cannot be chosen for manual saving or deleted, and
## overwriting or deleting a manual slot always asks first. Corrupt slots
## show 読み込めません (or この版では読み込めません for a newer format)
## and are left in place (M.4); a readable ".bak" offers 前の保存に戻す,
## and data migrated from an older format says so in the summary.
##
## This screen only emits requests; the main controller owns the world
## state and performs the actual new game / load / save.

signal new_game_requested
signal load_requested(slot_id: String)
signal save_requested(slot_id: String)
signal closed

const SLOT_NAMES := {
	"auto": "オートセーブ",
	"slot1": "スロット1",
	"slot2": "スロット2",
	"slot3": "スロット3",
}
const SEASON_NAMES := ["春", "夏", "秋", "冬"]

var _saves = null
var _view: String = "title"  # title / load / save / settings
var _message_label: Label
var _content: VBoxContainer
var _confirm: ConfirmationDialog
var _pending_action: Callable

func setup(save_system) -> void:
	_saves = save_system
	_build()
	show_title()

func show_title() -> void:
	_view = "title"
	_refresh()

func show_slot_picker(purpose: String) -> void:
	_view = purpose  # "load" or "save"
	_refresh()

func show_settings() -> void:
	_view = "settings"
	_refresh()

func set_message(text: String) -> void:
	if is_instance_valid(_message_label):
		_message_label.text = text

func current_view() -> String:
	return _view

## One-line summary of a slot for the picker (appendix M.2 display items).
static func slot_summary(slot: Dictionary) -> String:
	var name := str(SLOT_NAMES.get(str(slot.get("slot_id", "")), slot.get("slot_id", "")))
	if not bool(slot.get("exists", false)):
		return "%s：空き" % name
	if not bool(slot.get("ok", false)):
		# Corrupt / unmigratable data is shown, never deleted (M.4). A
		# readable ".bak" offers the 前の保存に戻す choice in the picker.
		var reason := "読み込めません"
		if str(slot.get("error", "")) == "unsupported_version":
			reason = "この版では読み込めません（形式 v%d）" % int(slot.get("schema_version", 0))
		if bool(slot.get("backup_available", false)):
			reason += "／前の保存に戻せます"
		return "%s：%s" % [name, reason]
	var meta: Dictionary = slot.get("meta", {})
	var season: String = SEASON_NAMES[clampi(int(meta.get("season_index", 0)), 0, 3)]
	var minute := int(meta.get("minute_of_day", 0))
	var play_seconds := int(meta.get("play_seconds", 0))
	var migrated := ""
	if int(slot.get("migrated_from", -1)) >= 0:
		migrated = "（旧形式 v%d から移行）" % int(slot.get("migrated_from", 0))
	return ("%s：%d年目 %s %d日目 %02d:%02d｜住人%d人｜プレイ %d:%02d｜保存 %s｜形式 v%d" + migrated) % [
		name,
		int(meta.get("year", 1)), season, int(meta.get("day_of_season", 1)),
		minute / 60, minute % 60,
		int(meta.get("resident_count", 0)),
		play_seconds / 3600, (play_seconds % 3600) / 60,
		str(slot.get("saved_at", "")).replace("T", " "),
		int(slot.get("schema_version", 0)),
	]

func _build() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.05, 0.04, 0.03, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "TitlePanel"
	panel.custom_minimum_size = Vector2(620, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.13, 0.09, 0.94)
	style.border_color = Color("8a6c48")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	panel.add_child(stack)
	var title := Label.new()
	title.name = "GameTitle"
	title.text = "森のほとり、灯りの家"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title, 34, Color("f5d9a0"))
	stack.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "森で暮らす、小さな開拓の物語"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(subtitle, 14, Color("b8a888"))
	stack.add_child(subtitle)
	_message_label = Label.new()
	_message_label.name = "TitleMessage"
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_message_label, 14, Color("e8b4a0"))
	stack.add_child(_message_label)
	_content = VBoxContainer.new()
	_content.name = "TitleContent"
	_content.add_theme_constant_override("separation", 10)
	stack.add_child(_content)
	_confirm = ConfirmationDialog.new()
	_confirm.name = "ConfirmDialog"
	_confirm.ok_button_text = "はい"
	_confirm.cancel_button_text = "やめる"
	_confirm.confirmed.connect(_on_confirmed)
	add_child(_confirm)

func _refresh() -> void:
	if _saves == null or not is_instance_valid(_content):
		return
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	match _view:
		"load", "save":
			_build_slot_picker(_view)
		"settings":
			_build_settings()
		_:
			_build_menu()

func _build_menu() -> void:
	var latest: String = _saves.latest_slot_id()
	var continue_button := _menu_button("ContinueButton", "つづきから")
	continue_button.disabled = latest.is_empty()
	continue_button.pressed.connect(func() -> void: load_requested.emit(latest))
	_content.add_child(continue_button)
	var new_button := _menu_button("NewGameButton", "はじめから")
	new_button.pressed.connect(_on_new_game_pressed)
	_content.add_child(new_button)
	var load_button := _menu_button("LoadButton", "ロード")
	load_button.pressed.connect(func() -> void: show_slot_picker("load"))
	_content.add_child(load_button)
	var settings_button := _menu_button("SettingsButton", "設定")
	settings_button.pressed.connect(show_settings)
	_content.add_child(settings_button)

func _build_slot_picker(purpose: String) -> void:
	var heading := Label.new()
	heading.text = "ロードするスロットを選んでください" if purpose == "load" else "セーブするスロットを選んでください"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(heading, 16, Color("f5d9a0"))
	_content.add_child(heading)
	for slot in _saves.list_slots():
		var slot_id := str(slot["slot_id"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var button := _menu_button("SlotButton_" + slot_id, slot_summary(slot))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if purpose == "load":
			button.disabled = not bool(slot.get("ok", false))
			button.pressed.connect(func() -> void: load_requested.emit(slot_id))
		else:
			# The autosave slot is display-only when saving (M.2).
			button.disabled = slot_id == "auto"
			button.pressed.connect(_on_save_slot_pressed.bind(slot))
		row.add_child(button)
		if purpose == "load" and not bool(slot.get("ok", false)) \
				and bool(slot.get("backup_available", false)):
			var restore_button := _menu_button("RestoreButton_" + slot_id, "前の保存に戻す")
			restore_button.custom_minimum_size = Vector2(150, 44)
			restore_button.pressed.connect(_on_restore_pressed.bind(slot_id))
			row.add_child(restore_button)
		if slot_id != "auto" and bool(slot.get("exists", false)):
			var delete_button := _menu_button("DeleteButton_" + slot_id, "削除")
			delete_button.custom_minimum_size = Vector2(76, 44)
			delete_button.pressed.connect(_on_delete_pressed.bind(slot_id))
			row.add_child(delete_button)
		_content.add_child(row)
	var back := _menu_button("BackButton", "もどる")
	back.pressed.connect(_on_back_pressed)
	_content.add_child(back)

func _build_settings() -> void:
	var heading := Label.new()
	heading.text = "設定"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(heading, 16, Color("f5d9a0"))
	_content.add_child(heading)
	# Settings live apart from saves (M.4), so loading never rolls them back.
	var settings: Dictionary = _saves.load_settings()
	var auto_craft := CheckButton.new()
	auto_craft.name = "AutoCraftToggle"
	auto_craft.text = "自動作成（手の空いた住人が消耗品と小物を作る）"
	auto_craft.button_pressed = bool(settings.get("auto_craft", true))
	auto_craft.add_theme_color_override("font_color", Color("ece1c8"))
	auto_craft.add_theme_font_size_override("font_size", 15)
	auto_craft.toggled.connect(_on_auto_craft_toggled)
	_content.add_child(auto_craft)
	var note := Label.new()
	note.text = "設定はセーブとは別に保存され、ロードしても巻き戻りません。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(note, 13, Color("b8a888"))
	_content.add_child(note)
	var back := _menu_button("BackButton", "もどる")
	back.pressed.connect(_on_back_pressed)
	_content.add_child(back)

func _on_new_game_pressed() -> void:
	var has_autosave := false
	for slot in _saves.list_slots():
		if str(slot["slot_id"]) == "auto" and bool(slot.get("exists", false)):
			has_autosave = true
	if has_autosave:
		_ask("はじめから始めると、開始直後のオートセーブで今のオートセーブが上書きされます。手動スロットはそのまま残ります。始めますか？",
			func() -> void: new_game_requested.emit())
	else:
		new_game_requested.emit()

func _on_save_slot_pressed(slot: Dictionary) -> void:
	var slot_id := str(slot["slot_id"])
	if bool(slot.get("exists", false)):
		_ask("%s のデータを上書きしますか？" % str(SLOT_NAMES.get(slot_id, slot_id)),
			func() -> void: save_requested.emit(slot_id))
	else:
		save_requested.emit(slot_id)

func _on_restore_pressed(slot_id: String) -> void:
	_ask("%s を前の保存（バックアップ）に戻しますか？今の壊れたデータは置き換わります。" % str(SLOT_NAMES.get(slot_id, slot_id)),
		func() -> void:
			var result: Dictionary = _saves.restore_backup(slot_id)
			set_message("前の保存に戻しました。" if bool(result.get("ok", false))
				else "前の保存に戻せませんでした。データはそのまま残しています。")
			_refresh())

func _on_delete_pressed(slot_id: String) -> void:
	_ask("%s のデータを削除しますか？元には戻せません。" % str(SLOT_NAMES.get(slot_id, slot_id)),
		func() -> void:
			_saves.delete_slot(slot_id)
			_refresh())

func _on_auto_craft_toggled(enabled: bool) -> void:
	var settings: Dictionary = _saves.load_settings()
	settings["auto_craft"] = enabled
	_saves.save_settings(settings)

func _on_back_pressed() -> void:
	if _view == "save":
		closed.emit()
	else:
		show_title()

func _ask(text: String, action: Callable) -> void:
	_pending_action = action
	_confirm.dialog_text = text
	_confirm.popup_centered()

func _on_confirmed() -> void:
	if _pending_action.is_valid():
		_pending_action.call()
	_pending_action = Callable()

func _menu_button(button_name: String, text: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = Vector2(0, 44)
	button.add_theme_stylebox_override("normal", _button_style(Color(0.30, 0.24, 0.16, 0.95), Color("8a6c48")))
	button.add_theme_stylebox_override("hover", _button_style(Color(0.42, 0.33, 0.20, 0.98), Color("c9a86a")))
	button.add_theme_stylebox_override("pressed", _button_style(Color(0.24, 0.19, 0.12, 0.98), Color("c9a86a")))
	button.add_theme_stylebox_override("disabled", _button_style(Color(0.20, 0.18, 0.15, 0.7), Color("5a5148")))
	button.add_theme_color_override("font_color", Color("f0e6cf"))
	button.add_theme_color_override("font_hover_color", Color("fff6dd"))
	button.add_theme_color_override("font_disabled_color", Color("9a9184"))
	button.add_theme_font_size_override("font_size", 16)
	return button

func _button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.set_content_margin_all(8)
	return style

func _style_label(label: Label, size: int, color: Color) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
