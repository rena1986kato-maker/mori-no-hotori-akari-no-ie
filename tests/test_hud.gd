extends SceneTree
## Large-unit controller split (2027-01-02): the HUD (building
## the main / clock / mini panels, the notification panel and
## list, the toolbar, panel visibility in global settings, and
## the tutorial goal card and help panel) moved as one unit
## from main_controller.gd to scripts/ui/hud.gd. This pins the
## behaviour that must not change through the real scene: the
## panels and labels exist and the controller's compatibility
## properties point at the module's nodes, notifications dedupe
## and dismiss, shortage / defence action buttons render,
## panel toggles persist, and the goal card and help work.

const SaveSystem = preload("res://scripts/save/save_system.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)


func _run() -> void:
	var dir := "user://test_hud_module_%d" % Time.get_ticks_msec()
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main: Node = packed.instantiate()
	main._saves = SaveSystem.new(dir)
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new_game()
	await process_frame

	# Panels, toolbar and labels are built; the controller's
	# compatibility properties are the module's own nodes.
	for panel_id in ["main", "clock", "mini", "notifications"]:
		_check(main.is_panel_visible(panel_id),
			panel_id + " panel starts visible")
		_check(main.find_child("HudToggle_" + panel_id, true, false) != null,
			"toolbar has a toggle for " + panel_id)
	_check(main.find_child("MainPanel", true, false) != null,
		"main panel exists")
	_check(main.find_child("ClockPanel", true, false) != null,
		"clock panel exists")
	_check(main.find_child("MiniPanel", true, false) != null,
		"mini panel exists")
	_check(main.find_child("SavingLabel", true, false) != null,
		"saving indicator exists")
	_check(main._status_label == main._hud._status_label,
		"status label is the module's label")
	_check(main._inventory_label == main._hud._inventory_label,
		"inventory label is the module's label")
	_check(main._clock_label == main._hud._clock_label,
		"clock label is the module's label")
	_check(main._notifications == main._hud._notifications,
		"notification list is the module's list")
	_check(main._goals == main._hud._goals,
		"goal tracker is the module's tracker")
	_check(main._status_label.text != "", "status label has text")

	# Panel visibility toggles and persists in global settings.
	main.set_panel_visible("clock", false)
	_check(not main.is_panel_visible("clock"), "clock panel hides")
	_check(bool(main._saves.load_settings().get("hud_visibility", {})
		.get("clock", true)) == false,
		"clock visibility persists in global settings")
	main.toggle_all_hud()
	_check(not main.is_panel_visible("main"), "Tab-equivalent hides all")
	main.toggle_all_hud()
	_check(main.is_panel_visible("main"), "toggling again restores panels")

	# Notifications dedupe per day, render action buttons, dismiss.
	var before: int = main._notifications.count()
	var entry_id: int = main.add_notification(
		"shortage", "材料が足りない: 木材 2",
		[{"kind": "shortage", "item_id": "wood",
			"name": "木材", "deficit": 2}])
	_check(entry_id >= 0, "shortage notification recorded")
	_check(main.add_notification("shortage", "材料が足りない: 木材 2") == -1,
		"same shortage dedupes on the same day")
	_check(main._notifications.count() == before + 1,
		"only one shortage entry stored")
	await process_frame
	_check(main.find_child("ShortageOrderButton_wood", true, false) != null,
		"shortage order button renders")
	main.add_notification("important", "襲撃の予兆がある",
		[{"kind": "defense_panel"}])
	await process_frame
	_check(main.find_child("DefensePanelActionButton", true, false) != null,
		"defence action button renders")
	main.dismiss_notification(entry_id)
	_check(main._notifications.count() == before + 1,
		"dismiss removes the shortage entry")

	# Goal card and help through the module.
	_check(main.current_goal_index() == 0, "new game shows first goal")
	_check("焚き火" in main.goal_card_text(), "goal card names campfire")
	_check(not main.is_help_visible(), "help starts hidden")
	main.toggle_help()
	_check(main.is_help_visible(), "help opens")
	main.toggle_help()
	_check(not main.is_help_visible(), "help closes")
	main.set_goal_card_visible(false)
	_check(bool(main._saves.load_settings().get(
		"goal_card_visible", true)) == false,
		"goal card visibility persists")
	main.queue_free()
	await process_frame

	if _failures > 0:
		quit(1)
		return
	print("HUD module tests passed")
	quit(0)
