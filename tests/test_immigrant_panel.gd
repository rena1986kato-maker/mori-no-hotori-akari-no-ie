extends SceneTree
## Large-unit controller split (2027-01-02): the immigrant
## candidate panel moved as one system from main_controller.gd
## to scripts/ui/immigrant_panel.gd. This drives the panel with
## a fake host context (stored candidate state, inventory,
## status label) and the real immigrant system, and pins the
## behaviour that must not change: the rumor panel text, invite
## deprioritizing the other candidate, queueing and cancelling
## candidate actions, the request material button, declining
## and re-hearing a rumor, and inviting from move_wait.

const ImmigrantScript = preload(
	"res://scripts/simulation/immigrant_system.gd")
const ImmigrantPanelScript = preload(
	"res://scripts/ui/immigrant_panel.gd")

var failures: Array[String] = []
var _immigrants = ImmigrantScript.new()
var _state: Dictionary = {"slots": [], "candidates": {}}
var _inventory: Dictionary = {"mushroom": 1, "berries": 5}
var _status_label: Label
var _notifications: Array = []
var _autosaves: Array = []
var _dispatch_count: int = 0
var _stop_count: int = 0
var _shortage_orders: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _get_state() -> Dictionary:
	return _state


func _entry(candidate_id: String) -> Dictionary:
	var candidates: Dictionary = _state["candidates"]
	if not candidates.has(candidate_id):
		candidates[candidate_id] = \
			_immigrants.default_candidate_state()
	return candidates[candidate_id]


func _name(candidate_id: String) -> String:
	return str(_immigrants.candidate_data(candidate_id).get(
		"name", candidate_id))


func _known_kinds() -> Array[String]:
	return ["base", "bright_forest"]


func _day() -> int:
	return 10


func _no_food_warning() -> bool:
	return false


func _no_missing(_candidate_id: String) -> Array[String]:
	return []


func _get_inventory() -> Dictionary:
	return _inventory


func _no_reserve() -> Dictionary:
	return {}


func _migration_ready(_candidate_id: String) -> Dictionary:
	return {"ready": true}


func _notify(kind: String, text: String) -> void:
	_notifications.append([kind, text])


func _autosave(trigger: String) -> void:
	_autosaves.append(trigger)


func _accept() -> bool:
	return true


func _present(slot: Dictionary) -> int:
	slot["state"] = "rumor"
	slot["presented"] = ["guren"]
	return 1


func _dispatch() -> void:
	_dispatch_count += 1


func _stop() -> void:
	_stop_count += 1


func _no_harvest() -> bool:
	return false


func _order_shortage(item_id: String, deficit: int) -> int:
	_shortage_orders.append([item_id, deficit])
	return 7


func _run() -> void:
	_immigrants.load_config()
	_status_label = Label.new()
	var slot := {
		"house_id": "house_1",
		"state": "rumor",
		"presented": ["sedo", "toruba"],
		"candidate_id": "",
		"ready_day": 9,
	}
	_state["slots"] = [slot]
	var panel = ImmigrantPanelScript.new()
	panel.setup({
		"immigrants": _immigrants,
		"status_label": _status_label,
		"sync_slots": func() -> void: pass,
		"state": _get_state,
		"entry": _entry,
		"name": _name,
		"known_area_kinds": _known_kinds,
		"total_day_index": _day,
		"food_warning": _no_food_warning,
		"missing_facilities": _no_missing,
		"inventory": _get_inventory,
		"reserve": _no_reserve,
		"migration_check": _migration_ready,
		"notify": _notify,
		"autosave": _autosave,
		"accept_immigrants": _accept,
		"present_rumor": _present,
		"dispatch_immigrant_action": _dispatch,
		"stop_settler": _stop,
		"has_harvest_orders": _no_harvest,
		"dispatch_harvest_order": func() -> void: pass,
		"order_shortage_material": _order_shortage,
	})
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	panel.build(canvas)
	panel.open_panel("house_1")
	_check(panel.is_visible(), "rumor panel opens")
	_check(panel.panel_text().contains("移民候補の噂")
		and panel.panel_text().contains("セド")
		and panel.panel_text().contains("トルバ"),
		"rumor panel shows both candidates")

	_check(panel.invite("sedo"), "invite succeeds")
	_check(str(_entry("sedo").get("state", "")) == "invited"
		and str(slot.get("state", "")) == "active"
		and bool(_entry("toruba").get("deprioritized", false)),
		"invite activates the slot and deprioritizes the other")
	_check(not _notifications.is_empty()
		and _autosaves == ["immigrant_invited"],
		"invite notifies and autosaves")
	_check(panel.panel_text().contains("移民候補"),
		"active panel shows the candidate")

	_check(panel.order_action("sedo", "visit"),
		"visit queues")
	_check(not panel.order_action("sedo", "visit"),
		"duplicate action refused")
	_check(_dispatch_count == 1, "queued action dispatches")
	_check(panel.cancel_order("sedo"), "cancel succeeds")
	_check(_stop_count == 1
		and str(_entry("sedo").get("pending_action", "x")) == "",
		"cancel stops the resident and clears the order")

	_entry("sedo")["state"] = "request"
	panel.refresh()
	_check(panel.order_material("sedo", "mushroom") == 7
		and _shortage_orders == [["mushroom", 2]],
		"material button orders the deficit")
	_check(not panel.order_action("sedo", "deliver"),
		"deliver refused while the request is short")
	_inventory["mushroom"] = 3
	_check(panel.order_action("sedo", "deliver"),
		"deliver queues once the request is fulfilled")
	panel.cancel_order("sedo")

	_entry("sedo")["state"] = "move_wait"
	_check(panel.order_invite("sedo"), "move_wait invite succeeds")
	_check(int(_entry("sedo").get("invite_day", -1)) == 11,
		"invite is for tomorrow")

	slot["state"] = "rumor"
	slot["presented"] = ["guren"]
	_check(panel.decline("house_1"), "decline succeeds")
	_check(str(slot.get("state", "")) == "closed"
		and bool(_entry("guren").get("deprioritized", false)),
		"decline closes the rumor without losing the candidate")
	_check(panel.hear("house_1"), "hear again succeeds")
	_check(str(slot.get("state", "")) == "rumor",
		"hearing presents a rumor again")

	panel.close_panel()
	_check(not panel.is_visible(), "panel closes")

	if failures.is_empty():
		print("Immigrant panel (large-unit split) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
