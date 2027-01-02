extends RefCounted
## The immigrant candidate panel as one system (appendix H.6 /
## U.3), moved out of main_controller.gd in the large-unit
## controller split (2027-01-02): panel construction, display
## refresh (slot states waiting / closed / rumor / active,
## candidate cards, request rows and the state buttons) and the
## button wiring and the receiving side of the panel actions
## (invite / decline / hear a rumor, queue visit / deliver /
## help, cancel, gather for a request, invite from move_wait)
## all live here. Line wording still comes from
## immigrant_panel_text.gd (split step 7). The scenario itself
## (slots, rumors, invite / meeting / request / stay / migration
## processing and walking) stays in the controller, which owns
## the houses, the clock and the resident; the panel only calls
## back into it through the Callables passed to setup().
##
## The controller keeps the world state and passes it in through
## setup(): the immigrant system object, plus Callables for slot
## syncing, the stored candidate state, slot / entry / name
## lookup, known area kinds, the current day, the food warning,
## missing facilities, the inventory, reserve settings, the
## migration check, the status label, notifications, autosave,
## whether immigrants are accepted, presenting a rumor,
## dispatching candidate and harvest orders, stopping the
## resident, and ordering shortage material. Nothing on screen
## or in the save changes.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const PanelWidgetsScript = preload(
	"res://scripts/ui/panel_widgets.gd")
const ImmigrantPanelTextScript = preload(
	"res://scripts/ui/immigrant_panel_text.gd")
const ImmigrantSystemScript = preload(
	"res://scripts/simulation/immigrant_system.gd")

var _ctx: Dictionary = {}
var _immigrants = ImmigrantSystemScript.new()
var _status_label: Label
var _panel: PanelContainer
var _box: VBoxContainer
var _text: String = ""
var _house: String = ""


func setup(context: Dictionary) -> void:
	_ctx = context
	_immigrants = context["immigrants"]
	_status_label = context["status_label"]


func _sync_slots() -> void:
	(_ctx["sync_slots"] as Callable).call()


func _state() -> Dictionary:
	return (_ctx["state"] as Callable).call()


func _entry(candidate_id: String) -> Dictionary:
	return (_ctx["entry"] as Callable).call(candidate_id)


func _name(candidate_id: String) -> String:
	return str((_ctx["name"] as Callable).call(candidate_id))


func _known_area_kinds() -> Array[String]:
	var kinds: Array[String] = []
	kinds.assign((_ctx["known_area_kinds"] as Callable).call())
	return kinds


func _total_day_index() -> int:
	return int((_ctx["total_day_index"] as Callable).call())


func _food_warning() -> bool:
	return bool((_ctx["food_warning"] as Callable).call())


func _missing_facilities(candidate_id: String) -> Array[String]:
	var missing: Array[String] = []
	missing.assign(
		(_ctx["missing_facilities"] as Callable).call(candidate_id))
	return missing


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _reserve() -> Dictionary:
	return (_ctx["reserve"] as Callable).call()


func _migration_check(candidate_id: String) -> Dictionary:
	return (_ctx["migration_check"] as Callable).call(candidate_id)


func _notify(kind: String, text: String) -> void:
	(_ctx["notify"] as Callable).call(kind, text)


func _autosave(trigger: String) -> void:
	(_ctx["autosave"] as Callable).call(trigger)


func _accept_immigrants() -> bool:
	return bool((_ctx["accept_immigrants"] as Callable).call())


func _present_rumor(slot: Dictionary) -> int:
	return int((_ctx["present_rumor"] as Callable).call(slot))


func _dispatch_immigrant_action() -> void:
	(_ctx["dispatch_immigrant_action"] as Callable).call()


func _stop_settler() -> void:
	(_ctx["stop_settler"] as Callable).call()


func _has_harvest_orders() -> bool:
	return bool((_ctx["has_harvest_orders"] as Callable).call())


func _dispatch_current_harvest_order() -> void:
	(_ctx["dispatch_harvest_order"] as Callable).call()


func _order_shortage_material(item_id: String,
		deficit: int) -> int:
	return int((_ctx["order_shortage_material"] as Callable).call(
		item_id, deficit))


## Panel button from move_wait (H.5): they come at 9:00 tomorrow
## and the judgement runs again.
func order_invite(candidate_id: String) -> bool:
	var entry := _entry(candidate_id)
	if str(entry.get("state", "")) != "move_wait":
		return false
	if not bool(_migration_check(candidate_id).get(
			"ready", false)):
		_status_label.text = _immigrants.message(
			"invite_not_ready", "まだ移住条件が揃っていない。")
		refresh()
		return false
	entry["invite_day"] = _total_day_index() + 1
	_status_label.text = _immigrants.message("invite_ordered",
		"明日、%sが来る。") % _name(candidate_id)
	refresh()
	return true


func _slot(house_id: String) -> Dictionary:
	for slot in _state()["slots"]:
		if str(slot.get("house_id", "")) == house_id:
			return slot
	return {}


## Invite one presented candidate (H.1): the other presented
## candidate is not lost, only deprioritized next time.
func invite(candidate_id: String) -> bool:
	var state := _state()
	if _immigrants.active_count(state) >= _immigrants.max_concurrent():
		_status_label.text = _immigrants.message("concurrent_full",
			"同時に進められる招待は2人まで。")
		refresh()
		return false
	for slot in state["slots"]:
		if str(slot.get("state", "")) != "rumor" \
				or not slot.get("presented", []).has(candidate_id):
			continue
		for other_id in slot.get("presented", []):
			if str(other_id) == candidate_id:
				continue
			var other := _entry(str(other_id))
			other["state"] = ""
			other["deprioritized"] = true
		var entry := _entry(candidate_id)
		entry["state"] = "invited"
		entry["house_id"] = str(slot.get("house_id", ""))
		entry["deprioritized"] = false
		slot["state"] = "active"
		slot["candidate_id"] = candidate_id
		slot["presented"] = []
		_status_label.text = _immigrants.message("invited",
			"%sを招待した。") % _name(candidate_id)
		_notify("info", _status_label.text)
		_autosave("immigrant_invited")
		refresh()
		return true
	return false


## "今は迎えない" (H.1): the rumor closes with no penalty and
## can be heard again from the house panel.
func decline(house_id: String) -> bool:
	var slot := _slot(house_id)
	if slot.is_empty() or str(slot.get("state", "")) != "rumor":
		return false
	for presented_id in slot.get("presented", []):
		var entry := _entry(str(presented_id))
		entry["state"] = ""
		entry["deprioritized"] = true
	slot["presented"] = []
	slot["state"] = "closed"
	refresh()
	return true


## "噂を聞く" (H.1): re-present from a closed or waiting slot.
func hear(house_id: String) -> bool:
	_sync_slots()
	var slot := _slot(house_id)
	if slot.is_empty() \
			or not str(slot.get("state", "")) in ["closed", "waiting"]:
		return false
	if not _accept_immigrants():
		return false
	if _immigrants.active_count(_state()) \
			>= _immigrants.max_concurrent():
		_status_label.text = _immigrants.message("concurrent_full",
			"同時に進められる招待は2人まで。")
		refresh()
		return false
	slot["state"] = "waiting"
	return _present_rumor(slot) > 0


## Queue a candidate action as an ordinary order (H.3/H.4):
## visit (meeting), deliver (hand over items; nothing is
## consumed until arrival) or help (half-day field work).
func order_action(candidate_id: String,
		action: String) -> bool:
	var entry := _entry(candidate_id)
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
				_inventory(), _reserve()):
			_status_label.text = _immigrants.message(
				"request_short", "材料がまだ足りない。")
			refresh()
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
		"%sへの指示を予約した。") % _name(candidate_id)
	refresh()
	_dispatch_immigrant_action()
	return true


func cancel_order(candidate_id: String) -> bool:
	var entry := _entry(candidate_id)
	if str(entry.get("pending_action", "")).is_empty():
		return false
	entry["pending_action"] = ""
	entry["pending_phase"] = ""
	entry["remaining"] = 0
	_stop_settler()
	_status_label.text = _immigrants.message("order_cancelled",
		"候補者への指示を取り消した。")
	refresh()
	if _has_harvest_orders():
		_dispatch_current_harvest_order()
	return true


## The panel's per-material gather button (H.4, same wording as
## the shortage notice). Only queues when pressed.
func order_material(candidate_id: String,
		item_id: String) -> int:
	for row in _immigrants.request_rows(candidate_id, _inventory(),
			_reserve()):
		if str(row["item_id"]) != item_id:
			continue
		var order_id := _order_shortage_material(
			item_id, int(row["deficit"]))
		refresh()
		return order_id
	return -1
func build(canvas: CanvasLayer) -> void:
	_panel = PanelContainer.new()
	_panel.name = "ImmigrantPanel"
	_panel.position = Vector2(420, 300)
	_panel.custom_minimum_size = Vector2(440, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	_panel.visible = false
	canvas.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	_panel.add_child(_box)


## Open the panel for one vacant house's slot (H.6). With no
## house given, the first slot is shown.
func open_panel(house_id: String = "") -> void:
	_sync_slots()
	var slots: Array = _state()["slots"]
	if slots.is_empty():
		return
	_house = house_id
	if _slot(house_id).is_empty():
		_house = str(slots[0].get("house_id", ""))
	refresh()
	if is_instance_valid(_panel):
		_panel.visible = true


func close_panel() -> void:
	if is_instance_valid(_panel):
		_panel.visible = false


func is_visible() -> bool:
	return is_instance_valid(_panel) \
		and _panel.visible


func panel_text() -> String:
	return _text


func _label(text: String, size: int = 13,
		color: Color = Color("ece1c8")) -> Label:
	return PanelWidgetsScript.add_label(_box, text, size, color)


func _button(text: String, action: Callable,
		disabled: bool = false) -> Button:
	return PanelWidgetsScript.add_button(_box, text, action, disabled)


## One candidate card: name / job / specialty / meeting place /
## request and migration conditions with what is missing, so
## the choice is by person, not by numbers (H.6).
func _card_lines(candidate_id: String) -> Array[String]:
	return ImmigrantPanelTextScript.card_lines(
		_immigrants.message, candidate_id,
		_immigrants.candidate_data(candidate_id),
		_immigrants.request_rows(candidate_id, _inventory(),
			_reserve()),
		_immigrants.has_field_work(candidate_id),
		_missing_facilities(candidate_id))


func refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var slot := _slot(_house)
	var lines: Array[String] = []
	if slot.is_empty():
		_text = ""
		return
	var slot_state := str(slot.get("state", "waiting"))
	var title: String = _immigrants.message("rumor_panel_title",
		"移民候補の噂") if slot_state == "rumor" \
		else _immigrants.message("candidate_panel_title", "移民候補")
	lines.append(title)
	_label(title, 16, Color("f5d9a0"))
	if _food_warning():
		var food_line: String = _immigrants.message("food_warning",
			"食料の蓄えが少ない。")
		lines.append(food_line)
		_label(food_line, 13, Color("f0c8a0"))
	if slot_state == "waiting":
		var waiting: String = _immigrants.message("slot_waiting",
			"噂はまだ届いていない。")
		if _immigrants.eligible_ids(_state(),
				_known_area_kinds()).is_empty() \
				and _total_day_index() \
				> int(slot.get("ready_day", -1)):
			waiting = _immigrants.message("no_candidates",
				"近くの噂は聞き尽くした。")
			if _immigrants.has_unknown_candidate(
					_state(), _known_area_kinds()):
				waiting += _immigrants.message(
					"unknown_somewhere",
					"まだ見ぬ土地に、暮らしを探す人がいるらしい。")
		lines.append(waiting)
		_label(waiting)
	elif slot_state == "closed":
		var closed: String = _immigrants.message("slot_closed",
			"今は迎えないことにしている。")
		lines.append(closed)
		_label(closed)
		_button(_immigrants.message(
			"hear_rumor_button", "噂を聞く"),
			hear.bind(_house))
	elif slot_state == "rumor":
		for candidate_id in slot.get("presented", []):
			for line in _card_lines(str(candidate_id)):
				lines.append(line)
				_label(line)
			_button(_immigrants.message(
				"invite_button", "%sを招待する")
				% _name(str(candidate_id)),
				invite.bind(str(candidate_id)))
		_button(_immigrants.message(
			"decline_button", "今は迎えない"),
			decline.bind(_house))
	elif slot_state == "active":
		var candidate_id := str(slot.get("candidate_id", ""))
		var entry := _entry(candidate_id)
		var state_id := str(entry.get("state", ""))
		for line in _card_lines(candidate_id):
			lines.append(line)
			_label(line)
		var state_line := "現在の状態：%s" % _immigrants.state_label(
			state_id)
		var next_line := "次の操作：%s" % _immigrants.next_operation(
			state_id)
		lines.append(state_line)
		lines.append(next_line)
		_label(state_line)
		_label(next_line)
		if state_id == "request":
			if bool(entry.get("items_done", false)):
				var done_line: String = _immigrants.message("items_done",
					"渡す物：済み")
				lines.append(done_line)
				_label(done_line, 13,
					Color("b8d9a0"))
			else:
				for row in _immigrants.request_rows(candidate_id,
						_inventory(), _reserve()):
					var row_text := ImmigrantPanelTextScript.request_row_text(row)
					lines.append(row_text)
					_label(row_text, 13,
						Color("b8d9a0") if int(row["deficit"]) <= 0
						else Color("f0c8a0"))
					if int(row["deficit"]) > 0:
						_button(_immigrants.message(
							"gather_button", "%sの採取指示を出す")
							% str(row["name"]),
							order_material.bind(
								candidate_id, str(row["item_id"])))
			if _immigrants.has_field_work(candidate_id):
				var work_line: String = _immigrants.message(
					"field_work_done", "現地作業：済み") \
					if bool(entry.get("field_work_done", false)) \
					else _immigrants.message("field_work_row",
						"現地作業：%s（半日）") % str(_immigrants
						.candidate_data(candidate_id).get(
						"request", {}).get("field_work_note",
						"手伝う"))
				lines.append(work_line)
				_label(work_line)
		if state_id in ["stay_wait", "stay", "move_wait",
				"resident"]:
			var stay_line: String = _immigrants.message("stay_row",
				"一日滞在：済み") if bool(entry.get(
					"stay_done", false)) or state_id == "stay" \
				else _immigrants.message("stay_pending_row",
					"一日滞在：お願い完了の翌朝9:00に来る")
			lines.append(stay_line)
			_label(stay_line, 13,
				Color("b8d9a0"))
		var pending := str(entry.get("pending_action", ""))
		if not pending.is_empty():
			_button(_immigrants.message(
				"cancel_order_button", "指示を取り消す"),
				cancel_order.bind(candidate_id))
		elif state_id == "move_wait":
			_button(_immigrants.message(
				"invite_button_move", "迎えに行く"),
				order_invite.bind(candidate_id),
				not bool(_migration_check(
					candidate_id).get("ready", false))
					or int(entry.get("invite_day", -1)) >= 0)
		elif state_id == "invited":
			_button(_immigrants.message(
				"visit_button", "会いに行く"),
				order_action.bind(candidate_id, "visit"))
		elif state_id == "request":
			if not bool(entry.get("items_done", false)) \
					and not _immigrants.request_items(
						candidate_id).is_empty():
				_button(_immigrants.message(
					"deliver_button", "渡す"),
					order_action.bind(
						candidate_id, "deliver"),
					not _immigrants.request_items_fulfilled(
						candidate_id, _inventory(),
						_reserve()))
			if _immigrants.has_field_work(candidate_id) \
					and not bool(entry.get("field_work_done", false)):
				_button(_immigrants.message(
					"help_button", "手伝いに行く"),
					order_action.bind(
						candidate_id, "help"))
	_button(_immigrants.message("close_button",
		"閉じる"), close_panel)
	_text = "\n".join(lines)
