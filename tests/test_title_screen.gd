extends SceneTree
## Validates the title screen and slot picker (spec appendix M.1 / M.2,
## M.5 step 2): menu order, continue disabled with no save, slot summaries,
## corrupt slots shown as unreadable, settings stored separately, and the
## main scene flow title -> new game (autosave) -> manual save -> load.

const SaveSystem = preload("res://scripts/save/save_system.gd")
const TitleScreen = preload("res://scripts/ui/title_screen.gd")

var _failures := 0
var _dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)

func _world(wood: int) -> Dictionary:
	return {
		"clock": {"year": 1, "season_index": 0, "day_of_season": 3, "minute_of_day": 600},
		"inventory": {"wood": wood},
		"residents": [{"id": "gard", "x": 100.0, "y": 200.0}],
	}

func _cleanup() -> void:
	var dir := DirAccess.open(_dir)
	if dir == null:
		return
	for name in dir.get_files():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_dir))

func _run() -> void:
	_dir = "user://test_title_%d" % Time.get_ticks_msec()
	var saves = SaveSystem.new(_dir)

	# Data definition carries the title menu (appendix M.1).
	var format = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem.FORMAT_PATH))
	_check(format.get("title_menu", []) == ["continue", "new_game", "load", "settings"],
		"title menu is continue/new/load/settings")

	# Slot summaries: empty, saved, corrupt.
	_check(TitleScreen.slot_summary(saves.list_slots()[1]).contains("空き"),
		"empty slot shows 空き")
	saves.save_game("slot1", _world(7), {"play_seconds": 3720})
	var summary := TitleScreen.slot_summary(saves.list_slots()[1])
	_check(summary.contains("1年目 春 3日目 10:00"), "summary shows game date and time: " + summary)
	_check(summary.contains("住人1人"), "summary shows resident count")
	_check(summary.contains("プレイ 1:02"), "summary shows play time")
	_check(summary.contains("形式 v1"), "summary shows schema version")
	var corrupt_file := FileAccess.open(saves.slot_path("slot2"), FileAccess.WRITE)
	corrupt_file.store_string("{not json")
	corrupt_file.close()
	_check(TitleScreen.slot_summary(saves.list_slots()[2]).contains("読み込めません"),
		"corrupt slot shows 読み込めません")

	# Title screen on its own: menu, continue state, slot picker, settings.
	var title = TitleScreen.new()
	root.add_child(title)
	title.setup(saves)
	await process_frame
	var continue_button: Button = title.find_child("ContinueButton", true, false)
	_check(continue_button != null and not continue_button.disabled,
		"continue enabled when a save exists")
	_check(title.find_child("NewGameButton", true, false) != null, "new game button exists")
	_check(title.find_child("LoadButton", true, false) != null, "load button exists")
	_check(title.find_child("SettingsButton", true, false) != null, "settings button exists")
	title.show_slot_picker("load")
	await process_frame
	var slot2_button: Button = title.find_child("SlotButton_slot2", true, false)
	_check(slot2_button != null and slot2_button.disabled, "corrupt slot cannot be loaded")
	var auto_button: Button = title.find_child("SlotButton_auto", true, false)
	_check(auto_button != null and auto_button.disabled, "empty autosave cannot be loaded")
	title.show_slot_picker("save")
	await process_frame
	auto_button = title.find_child("SlotButton_auto", true, false)
	_check(auto_button != null and auto_button.disabled,
		"autosave slot is display-only when saving")
	title.show_settings()
	await process_frame
	var toggle: CheckButton = title.find_child("AutoCraftToggle", true, false)
	_check(toggle != null, "settings has the auto-craft toggle")
	toggle.button_pressed = false
	toggle.toggled.emit(false)
	_check(bool(saves.load_settings().get("auto_craft", true)) == false,
		"settings persist separately from saves")
	title.queue_free()
	await process_frame

	# Continue is disabled when there is no readable save at all.
	var empty_saves = SaveSystem.new(_dir + "_empty")
	var empty_title = TitleScreen.new()
	root.add_child(empty_title)
	empty_title.setup(empty_saves)
	await process_frame
	continue_button = empty_title.find_child("ContinueButton", true, false)
	_check(continue_button != null and continue_button.disabled,
		"continue disabled with no save")
	empty_title.queue_free()
	await process_frame

	# Main scene flow with an isolated save directory.
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = SaveSystem.new(_dir + "_main")
	root.add_child(main)
	await process_frame
	await process_frame
	_check(main.is_title_visible(), "title screen shows at startup")
	_check(main._clock.paused, "game time does not advance on the title screen")
	main.start_new_game()
	await process_frame
	_check(not main.is_title_visible(), "new game hides the title screen")
	_check(not main._clock.paused, "new game starts the clock")
	_check(main._saves.load_game("auto").get("ok", false),
		"new game writes the autosave")
	main._inventory["wood"] = 12
	main._clock.minute_of_day = 720
	_check(main.save_to_slot("slot1"), "manual save succeeds")
	main._inventory["wood"] = 0
	main._clock.minute_of_day = 360
	_check(main.load_from_slot("slot1"), "load succeeds")
	_check(int(main._inventory["wood"]) == 12, "load restores inventory")
	_check(main._clock.minute_of_day == 720, "load restores the clock")
	_check(not main.load_from_slot("slot3"), "loading an empty slot fails cleanly")
	main.queue_free()

	_cleanup()
	if _failures > 0:
		quit(1)
		return
	print("Title screen tests passed")
	quit(0)
