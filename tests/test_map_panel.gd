extends SceneTree
## Large-unit controller split (2027-01-02): the map panel moved
## as one system from main_controller.gd to
## scripts/ui/map_panel.gd. This drives the panel with a fake
## host context (stored area state, inventory, status label)
## and the real area / exploration systems, and pins the
## behaviour that must not change: the node diagram text,
## field selection rules, survey / visit / far-gather /
## exploration queueing with duplicate refusal, and cancelling
## a queued or walking order.

const AreaScript = preload("res://scripts/simulation/area_system.gd")
const ExplorationScript = preload(
	"res://scripts/simulation/exploration_system.gd")
const MapPanelScript = preload("res://scripts/ui/map_panel.gd")

var failures: Array[String] = []
var _state: Dictionary = {}
var _inventory: Dictionary = {"torch": 1}
var _status_label: Label
var _notifications: Array = []
var _main_focus: String = "field"
var _swap_count: int = 0
var _dispatch_area_count: int = 0
var _dispatch_harvest_count: int = 0
var _stop_count: int = 0
var _refresh_list_count: int = 0
var _mini_title_count: int = 0
var _clock_count: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _get_state() -> Dictionary:
	return _state


func _get_orders() -> Array:
	return _state["orders"]


func _get_selected_field() -> String:
	return str(_state.get("selected_field", ""))


func _get_main_focus() -> String:
	return _main_focus


func _swap_views() -> void:
	_swap_count += 1
	_main_focus = "base"


func _notify(kind: String, text: String) -> void:
	_notifications.append([kind, text])


func _get_inventory() -> Dictionary:
	return _inventory


func _preparation(_kind_id: String) -> Dictionary:
	return {"missing": []}


func _dispatch_area() -> void:
	_dispatch_area_count += 1


func _dispatch_harvest() -> void:
	_dispatch_harvest_count += 1


func _has_harvest() -> bool:
	return false


func _refresh_list() -> void:
	_refresh_list_count += 1


func _update_mini_title() -> void:
	_mini_title_count += 1


func _update_clock() -> void:
	_clock_count += 1


func _stop_settler() -> void:
	_stop_count += 1


func _run() -> void:
	var areas = AreaScript.new()
	_check(areas.load_config(), "areas.json loads")
	var exploration = ExplorationScript.new()
	_check(exploration.load_config(), "exploration.json loads")
	_state = areas.generate(12345)
	var bright_id := str(_state["selected_field"])
	_status_label = Label.new()
	root.add_child(_status_label)
	var panel = MapPanelScript.new()
	panel.setup({
		"areas": areas,
		"exploration": exploration,
		"state": _get_state,
		"orders": _get_orders,
		"selected_field": _get_selected_field,
		"main_focus": _get_main_focus,
		"swap_views": _swap_views,
		"status_label": _status_label,
		"notify": _notify,
		"inventory": _get_inventory,
		"exploration_preparation": _preparation,
		"dispatch_area_order": _dispatch_area,
		"dispatch_harvest_order": _dispatch_harvest,
		"has_harvest_orders": _has_harvest,
		"refresh_order_list": _refresh_list,
		"update_mini_title": _update_mini_title,
		"update_clock": _update_clock,
		"stop_settler": _stop_settler,
	})
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	panel.build(canvas)
	_check(not panel.is_visible(), "panel starts hidden")
	panel.open_panel()
	_check(panel.is_visible(), "panel opens")
	_check(panel.panel_text().contains("明るい林")
		and panel.panel_text().contains("？")
		and panel.panel_text().contains("行ってみる"),
		"map shows nodes, unknowns and signpost actions")

	# A known area cannot be selected before visiting; the visit
	# order queues once and a duplicate is refused.
	_check(not panel.select_field_area(bright_id),
		"known area cannot be selected before visiting")
	_check(panel.order_visit("base", bright_id),
		"visit order queued")
	_check(not panel.order_visit("base", bright_id),
		"duplicate visit order refused")
	_check(_state["orders"].size() == 1
		and _dispatch_area_count >= 1,
		"one queued order, dispatch asked")
	_check(panel.panel_text().contains("指示中"),
		"queued order row shown")
	_check(panel.cancel_area_order(0), "queued order cancels")
	_check(_state["orders"].is_empty() and _stop_count == 0,
		"queue empties, resident not stopped")
	_check(not panel.cancel_area_order(0),
		"cancelling nothing does nothing")

	# Once visited, the area can be selected; selecting base
	# while the field is main swaps the views back.
	areas.advance_state(_state, bright_id, "visited")
	_check(panel.select_field_area(bright_id),
		"visited area can be selected")
	_check(str(_state["selected_field"]) == bright_id
		and _mini_title_count >= 1 and _clock_count >= 1,
		"selection updates mini title and clock")
	_check(panel.select_field_area("base") and _swap_count == 1,
		"base selection swaps views back")

	# Far gathering from the visited field queues once, notifies,
	# and cancels like the other area orders.
	_state["selected_field"] = bright_id
	var spot_item := ""
	for spot in areas.node_by_id(_state, bright_id).get("spots", []):
		if int(spot.get("remaining", 0)) > 0:
			spot_item = str(spot.get("item", ""))
			break
	_check(not spot_item.is_empty(), "bright forest has a spot")
	_check(panel.order_far_gather(bright_id, spot_item),
		"far gather queued")
	_check(not panel.order_far_gather(bright_id, spot_item),
		"duplicate far gather refused")
	_check(not _notifications.is_empty()
		and _refresh_list_count >= 1,
		"far gather notifies and refreshes the list")
	_check(panel.cancel_area_order(0), "far gather cancels")

	# Exploration of a visited danger area queues once; cancelling
	# it while walking stops the resident.
	var dark_id := ""
	for node in _state["nodes"]:
		if str(node.get("kind", "")) == "dark_forest":
			dark_id = str(node.get("id", ""))
			break
	_check(not dark_id.is_empty(), "dark forest exists")
	areas.advance_state(_state, dark_id, "known")
	areas.advance_state(_state, dark_id, "visited")
	_state["selected_field"] = dark_id
	panel.refresh()
	_check(panel.order_exploration(dark_id),
		"exploration queued")
	_check(not panel.order_exploration(dark_id),
		"duplicate exploration refused")
	_state["orders"][0]["phase"] = "walking"
	_check(panel.cancel_area_order(0) and _stop_count == 1,
		"cancelling a walking order stops the resident")
	_check(_dispatch_harvest_count == 0,
		"no harvest dispatch without harvest orders")

	panel.toggle_panel()
	_check(not panel.is_visible(), "toggle closes the map")
	panel.toggle_panel()
	_check(panel.is_visible(), "toggle reopens the map")
	panel.close_panel()
	_check(not panel.is_visible(), "map closes")

	if failures.is_empty():
		print("Map panel (large-unit split) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
