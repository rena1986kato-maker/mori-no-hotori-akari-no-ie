extends SceneTree
## Validates HUD visibility and the notification list (spec appendix N):
## panel toggles + keyboard, Tab hides all, visibility persists in the
## global settings (not in a save slot), notifications dedupe per day,
## cap at 5 visible / 20 stored, and important ones are never evicted
## first. Resolution stretch settings are checked in project settings.

const SaveSystem = preload("res://scripts/save/save_system.gd")
const NotificationList = preload("res://scripts/ui/notification_list.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)


func _run() -> void:
	# Data definition carries the panels and limits (appendix N).
	var config: Dictionary = NotificationList.load_config()
	_check(int(config.get("base_resolution", {}).get("width", 0)) == 1280,
		"base resolution is 1280x720")
	var panel_ids: Array = []
	for panel_def in config.get("panels", []):
		panel_ids.append(str(panel_def.get("id", "")))
	_check(panel_ids == ["main", "clock", "mini", "notifications"],
		"panels are main/clock/mini/notifications: " + str(panel_ids))
	_check(ProjectSettings.get_setting("display/window/stretch/mode") == "canvas_items",
		"stretch mode is canvas_items")
	_check(ProjectSettings.get_setting("display/window/stretch/aspect") == "keep",
		"stretch aspect is keep")

	# Notification logic: dedupe per day, important exempt, caps.
	var notes = NotificationList.new()
	_check(notes.add("shortage", "材料が足りない: 木材 2", 0, 600) >= 0,
		"first shortage is recorded")
	_check(notes.add("shortage", "材料が足りない: 木材 2", 0, 700) == -1,
		"same shortage is deduped on the same day")
	_check(notes.add("shortage", "材料が足りない: 木材 2", 1, 600) >= 0,
		"same shortage is reported again the next day")
	_check(notes.add("important", "移民が着いた", 1, 600) >= 0, "important recorded")
	_check(notes.add("important", "移民が着いた", 1, 610) >= 0,
		"important is never deduped")
	_check(NotificationList.time_text({"minute_of_day": 605}) == "10:05",
		"time text formats as H:MM")
	for i in 30:
		notes.add("info", "知らせ%d" % i, 2, 600 + i)
	_check(notes.count() == notes.max_stored, "stored notifications cap at max")
	_check(notes.visible_entries().size() == notes.max_visible,
		"visible notifications cap at max_visible")
	var kept_important := 0
	for entry in notes._entries:
		if entry["kind"] == "important":
			kept_important += 1
	_check(kept_important == 2, "important entries survive eviction")
	var first_id: int = int(notes.visible_entries()[0]["id"])
	_check(notes.dismiss(first_id), "dismiss removes an entry")
	_check(not notes.dismiss(first_id), "dismissing twice fails cleanly")

	# Main scene: toggles, keyboard, persistence in global settings.
	var dir := "user://test_hud_%d_%d" % [Time.get_ticks_msec(), randi()]
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = SaveSystem.new(dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	await process_frame
	for panel_id in ["main", "clock", "mini", "notifications"]:
		_check(main.is_panel_visible(panel_id), panel_id + " panel starts visible")
		_check(main.find_child("HudToggle_" + panel_id, true, false) != null,
			"toolbar has a toggle for " + panel_id)
	main.set_panel_visible("mini", false)
	_check(not main.is_panel_visible("mini"), "mini window can be hidden")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_3
	main._unhandled_input(key)
	_check(main.is_panel_visible("mini"), "key 3 shows the mini window again")
	key.keycode = KEY_TAB
	main._unhandled_input(key)
	_check(not main.is_panel_visible("main") and not main.is_panel_visible("clock"),
		"Tab hides every panel")
	main._unhandled_input(key)
	_check(main.is_panel_visible("main"), "Tab again restores panels")
	main.set_panel_visible("notifications", false)
	_check(bool(main._saves.load_settings().get("hud_visibility", {})
		.get("notifications", true)) == false,
		"panel visibility persists in global settings")

	# Notifications render and dedupe through the HUD.
	var before: int = main._notifications.count()
	main.add_notification("shortage", "材料が足りない: 石 1")
	main.add_notification("shortage", "材料が足りない: 石 1")
	_check(main._notifications.count() == before + 1,
		"HUD shortage notification dedupes per day")
	await process_frame
	var list_box: Node = main.find_child("NotificationList", true, false)
	_check(list_box != null and list_box.get_child_count() >= 1,
		"notification rows are rendered")
	main.queue_free()
	await process_frame

	# A fresh main scene restores the saved visibility.
	var main2: Node = packed.instantiate()
	main2._saves = SaveSystem.new(dir)
	root.add_child(main2)
	await process_frame
	await process_frame
	_check(not main2.is_panel_visible("notifications"),
		"saved panel visibility is restored on startup")
	_check(main2.is_panel_visible("main"), "other panels stay visible")
	main2.queue_free()

	if _failures > 0:
		quit(1)
		return
	print("HUD visibility tests passed")
	quit(0)
