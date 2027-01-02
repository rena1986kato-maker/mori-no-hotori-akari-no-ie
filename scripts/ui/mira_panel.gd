extends RefCounted
## The first immigrant Mira as one system (appendix S), moved
## out of main_controller.gd in the large-unit controller split
## (2027-01-02): her appearance and presence in both views, the
## candidate panel's construction, refresh and buttons, the
## visit / delivery orders and their walking, old-nail
## replenishment, the one-day stay with axe sharpening, the
## migration judgement and resident life, and the "accept
## immigrants" (alone path) switch with its toggle all live
## here. Line wording still comes from mira_panel_text.gd
## (split step 6); the pure scenario logic stays in
## mira_system.gd. The clock, needs, inventory, notifications,
## harvest orders, construction and the other systems stay in
## the controller, which passes world state in through setup()
## and is called back through Callables. Scenario state itself
## stays in the save's immigrants section, reached through the
## world_extras Callable. Nothing on screen or in the save
## changes.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const PanelWidgetsScript = preload(
	"res://scripts/ui/panel_widgets.gd")
const MiraPanelTextScript = preload(
	"res://scripts/ui/mira_panel_text.gd")

var _ctx: Dictionary = {}
var _area_view: Node
var _settler: Node
var _status_label: Label
var _mira = null
var _mira_node: Node2D
var _mini_mira_node: Node2D
var _clock = null
var _autonomy = null
var _immigrants = null
var _saves = null
var _harvest_orders: Array = []
var _resident_auto_craft: Dictionary = {}
var _messages: Dictionary = {}
var _mira_panel: PanelContainer
var _mira_panel_box: VBoxContainer
var _mira_panel_text: String = ""
var accept_immigrants: bool = true
var _accept_immigrants_toggle: CheckBox
var mira_cell: Vector2i = Vector2i(39, 75)


func setup(context: Dictionary) -> void:
	_ctx = context
	_area_view = context["area_view"]
	_settler = context["settler"]
	_status_label = context["status_label"]
	_mira = context["mira"]
	_mira_node = context["mira_node"]
	_mini_mira_node = context["mini_mira_node"]
	_clock = context["clock"]
	_autonomy = context["autonomy"]
	_immigrants = context["immigrants"]
	_saves = context["saves"]
	_harvest_orders = context["harvest_orders"]
	_resident_auto_craft = context["resident_auto_craft"]
	_messages = context["messages"]


## The "新しい移民を受け入れる" toggle in the main panel stack,
## in the place the HUD always had it (S.4 alone path).
func build_toggle(stack: VBoxContainer) -> void:
	_accept_immigrants_toggle = CheckBox.new()
	_accept_immigrants_toggle.name = "AcceptImmigrantsToggle"
	_accept_immigrants_toggle.text = _mira.message(
		"accept_immigrants_label", "新しい移民を受け入れる")
	_accept_immigrants_toggle.tooltip_text = "外すと一人の道：移民の登場通知を出さず、進行中のシナリオはその段階で止まる"
	_accept_immigrants_toggle.button_pressed = accept_immigrants
	_accept_immigrants_toggle.toggled.connect(set_accept_immigrants)
	stack.add_child(_accept_immigrants_toggle)


func _world_extras_ref() -> Dictionary:
	return (_ctx["world_extras"] as Callable).call()


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _notify(kind: String, text: String,
		actions: Array = []) -> void:
	(_ctx["notify"] as Callable).call(kind, text, actions)


func _refresh_inventory_ui() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _reserve_settings() -> Dictionary:
	return (_ctx["reserve"] as Callable).call()


func _order_shortage_material_call(item_id: String,
		deficit: int) -> int:
	return int((_ctx["order_shortage_material"] as Callable).call(
		item_id, deficit))


func _autosave_call(trigger: String) -> void:
	(_ctx["autosave"] as Callable).call(trigger)


func _check_season_events_call() -> void:
	(_ctx["check_season_events"] as Callable).call()


func _check_immigrant_events_call() -> void:
	(_ctx["check_immigrant_events"] as Callable).call()


func _try_conversation_call(partner_name: String,
		partner_cell: Vector2i) -> void:
	(_ctx["try_conversation"] as Callable).call(
		partner_name, partner_cell)


func _present_kinds_call() -> Array:
	return (_ctx["present_object_kinds"] as Callable).call()


func _immigrant_entry_call(candidate_id: String) -> Dictionary:
	return (_ctx["immigrant_entry"] as Callable).call(candidate_id)


func _cell_beside_kinds_call(kinds: Array,
		start: Vector2i) -> Vector2i:
	return (_ctx["cell_beside_kinds"] as Callable).call(kinds, start)


func _indoor_cell_call(start: Vector2i) -> Vector2i:
	return (_ctx["indoor_cell"] as Callable).call(start)


func _settler_cell_call() -> Vector2i:
	return (_ctx["settler_cell"] as Callable).call()


func _sleeping() -> bool:
	return bool((_ctx["sleeping"] as Callable).call())


func _life_action_empty() -> bool:
	return bool((_ctx["life_action_empty"] as Callable).call())


func _has_pending_placement() -> bool:
	return bool((_ctx["has_pending_placement"] as Callable).call())


func _dispatch_orders_call() -> void:
	(_ctx["dispatch_orders"] as Callable).call()


func _clear_leisure_and_auto_craft() -> void:
	(_ctx["clear_leisure_and_auto_craft"] as Callable).call()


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
	var immigrants = _world_extras_ref().get("immigrants", {})
	if not immigrants is Dictionary:
		immigrants = {}
		_world_extras_ref()["immigrants"] = immigrants
	var normalized: Dictionary = _mira.normalize_state(immigrants.get("mira", {}))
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
	return _present_kinds_call().has("stove")


func _note_stove_completed() -> void:
	var state := _mira_state()
	if int(state.get("stove_completed_day", -1)) < 0:
		state["stove_completed_day"] = _clock.total_day_index


## Mirror Mira (and her cart / marker) into both views (S.1).
func _refresh_mira_presence() -> void:
	var state := _mira_state()
	var present: bool = _mira.is_present(state)
	var cart_fixed := str(state.get("state", "")) in [
		"awaiting_one_day_stay", "one_day_stay",
		"awaiting_migration", "resident"]
	var state_id := str(state.get("state", ""))
	if state_id in ["one_day_stay", "resident"]:
		mira_cell = _mira_base_cell()
	else:
		mira_cell = _mira.appearance_tile()
	var center: Vector2 = _area_view.tile_center(mira_cell)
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
	var center: Vector2 = _area_view.tile_center(mira_cell)
	return center.distance_to(local_position) <= 34.0


## Time-driven scenario events: stove completion polling (covers
## stoves placed before this state existed), appearance at 9:00
## with a one-time notification, and the morning old-nail check.
func set_accept_immigrants(enabled: bool) -> void:
	accept_immigrants = enabled
	if is_instance_valid(_accept_immigrants_toggle):
		_accept_immigrants_toggle.set_pressed_no_signal(enabled)
	var settings: Dictionary = _saves.load_settings()
	settings["accept_immigrants"] = enabled
	_saves.save_settings(settings)
	if enabled:
		check_mira_events()
		_check_immigrant_events_call()


## Move-in-ready vacant house (S.4): a finished vacant_house with
## a bed inside its footprint or directly beside it (indoor bed
## placement inside a placed house arrives with the stage-4
## interior work; beside the house counts until then). Returns
## the house object id, or "" when none is ready. The house Mira
## already lives in counts as hers.
func ready_vacant_house_id() -> String:
	var beds: Array = []
	for object_data in _area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) == "bed":
			beds.append(object_data)
	for object_data in _area_view.get_object_snapshot():
		if str(object_data.get("kind", "")) != "vacant_house":
			continue
		# A house a migrated candidate lives in is not Mira's (H.3).
		var taken := false
		for candidate_id in _immigrants.candidate_ids():
			var entry := _immigrant_entry_call(candidate_id)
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
		int(_inventory().get("berries", 0)), residents)


## Where Mira spends the stay / resident life: beside the fire,
## stove or storage box, else beside the hut (S.3, appendix R.3).
func _mira_base_cell() -> Vector2i:
	var kinds: Array = _mira.stay.get("leisure_place_kinds",
		["campfire", "stove", "storage_box"])
	var cell := _cell_beside_kinds_call(kinds, _settler_cell_call())
	if cell.x >= 0:
		return cell
	return _indoor_cell_call(_settler_cell_call()) \
		if _indoor_cell_call(_settler_cell_call()).x >= 0 else _settler_cell_call()


func check_mira_events() -> void:
	if _stove_present():
		_note_stove_completed()
	if not accept_immigrants and mira_state_id() != "resident":
		return
	var state := _mira_state()
	if _mira.appearance_due(state, _clock.total_day_index,
			_clock.minute_of_day):
		state["state"] = "awaiting_meeting"
		state["appeared_day"] = _clock.total_day_index
		if not bool(state.get("appearance_notified", false)):
			state["appearance_notified"] = true
			_notify(
				str(_mira.appearance.get("notification_kind", "info")),
				str(_mira.appearance.get("notification_text",
					"獣道の方で、誰かが荷車を直しているようだ")))
		_refresh_mira_presence()
		_refresh_mira_panel()
	_check_mira_nail_replenishment()
	_check_mira_stay_and_migration()
	if mira_state_id() == "resident":
		_try_conversation_call(str(_mira.candidate.get("name", "ミラ")),
			mira_cell)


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
		_notify("info", _mira.message("stay_arrived",
			"ミラが拠点へ来た。"))
		if is_instance_valid(_mira_node):
			_mira_node.call("show_bubble",
				_mira.message("stay_bubble", "いい場所だね"))
		if sharpen_now:
			_notify("info", _mira.message("axe_sharpened",
				"ミラが斧を研いでくれた。"))
			_refresh_inventory_ui()
		_refresh_mira_panel()
		return
	if state_id == "one_day_stay":
		if not bool(state.get("stay_ate", false)) \
				and minute >= int(_mira.stay.get("meal_minute", 720)):
			state["stay_ate"] = true
			if int(_inventory().get("berries", 0)) > 0:
				_inventory()["berries"] = int(_inventory()["berries"]) - 1
				_refresh_inventory_ui()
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
			_notify("info", _mira.message(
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
		_notify(
			str(_mira.migration.get("notification_kind", "important")),
			str(_mira.migration.get("notification_text",
				"ミラが移り住んだ")))
		if bool(check.get("food_warning", false)):
			_notify("info", _mira.message(
				"migration_food_warning", "食料が少し心配だ。"))
		_settler.show_bubble(_mira.message("welcome_bubble",
			"今夜は歓迎の夕食だ"))
		if is_instance_valid(_mira_node):
			_mira_node.call("show_bubble",
				_mira.message("resident_bubble", "ここが私の家か"))
		_refresh_mira_panel()
		_autosave_call("mira_resident")
		_check_season_events_call()
		return
	state["state"] = "awaiting_migration"
	var missing: Array = check.get("missing", [])
	var line: String = _mira.message("migration_missing_house",
		"住む家がまだないみたい。") if missing.has("house") \
		else _mira.message("migration_missing_stove",
			"かまどがあれば暮らせる。")
	_notify("info", line)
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
	var deficit: int = _mira.nail_replenishment(
		int(_inventory().get("old_nail", 0)),
		_area_view.total_resource_amount("old_nail"))
	if deficit <= 0:
		return
	if _area_view.add_resource_amount("old_nail", deficit) > 0:
		_notify("info", _mira.message("nails_replenished",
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
	if not _mira.request_fulfilled(_inventory(), _reserve_settings()):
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
	_settler.stop_moving()
	_status_label.text = _mira.message("order_cancelled",
		"ミラへの指示を取り消した。")
	_refresh_mira_panel()
	if not _harvest_orders.is_empty():
		_dispatch_orders_call()
	return true


## The panel's per-material gather button (S.2, same wording as
## the shortage notice in P.3). Only queues when pressed.
func order_mira_material(item_id: String) -> int:
	for row in _mira.request_rows(_inventory(), _reserve_settings()):
		if str(row["item_id"]) != item_id:
			continue
		var order_id := _order_shortage_material_call(
			item_id, int(row["deficit"]))
		_refresh_mira_panel()
		return order_id
	return -1


## Walkable tile beside Mira with the shortest path from Gard,
## or his own tile when he is already next to her.
func _mira_visit_cell() -> Vector2i:
	var mira_tile: Vector2i = _mira.appearance_tile()
	var start := _settler_cell_call()
	if start.distance_to(mira_tile) <= 1.5 \
			and _area_view.is_tile_walkable(start):
		return start
	var best := Vector2i(-1, -1)
	var best_length := 2147483647
	for offset in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0),
			Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, -1),
			Vector2i(-1, 1), Vector2i(1, 1), Vector2i.ZERO]:
		var candidate: Vector2i = mira_tile + offset
		if not _area_view.is_tile_walkable(candidate):
			continue
		var path: Array[Vector2i] = _area_view.find_path(start, candidate)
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
	if _sleeping() or not _life_action_empty() \
			or not _harvest_orders.is_empty() \
			or _has_pending_placement():
		return false
	if _autonomy.evening_blocks_new_work(_clock.minute_of_day):
		return false
	var target := _mira_visit_cell()
	if target.x < 0:
		state["pending_action"] = ""
		state["pending_phase"] = ""
		_status_label.text = str(_messages.get("no_path",
			"そこまでの道が見つからない。"))
		_settler.show_bubble(str(_messages.get(
			"no_path_bubble", "道が分からない…")))
		_notify("info", _status_label.text)
		_refresh_mira_panel()
		return false
	_clear_leisure_and_auto_craft()
	state["pending_phase"] = "walking"
	_refresh_mira_panel()
	if target == _settler_cell_call():
		_complete_mira_action()
		return true
	var path: Array[Vector2i] = _area_view.find_path(
		_settler_cell_call(), target)
	_settler.follow_path(path, _area_view.tile_size)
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
		_settler.show_bubble(_mira.message("meeting_gard",
			"荷車、直すのを手伝おうか"))
		if is_instance_valid(_mira_node):
			_mira_node.call("show_bubble",
				_mira.message("meeting_mira", "私はミラ。職人をしてる")
				+ "。" + _mira.message("meeting_request",
					"木材と古い釘がいるんだ"))
		_status_label.text = _mira.message("meeting_done",
			"ミラと出会った。")
		_notify("info", _status_label.text)
		_refresh_mira_presence()
		open_mira_panel()
		_autosave_call("mira_meeting")
	elif action == "deliver" \
			and str(state.get("state", "")) == "request":
		if _mira.request_fulfilled(_inventory(), _reserve_settings()):
			for item_id in _mira.request_items():
				_inventory()[str(item_id)] = int(_inventory().get(
					str(item_id), 0)) - int(
					_mira.request_items()[item_id])
			state["state"] = "awaiting_one_day_stay"
			state["request_done_day"] = _clock.total_day_index
			_settler.show_bubble(_mira.message("deliver_gard",
				"材料を持ってきたよ"))
			if is_instance_valid(_mira_node):
				_mira_node.call("show_bubble",
					_mira.message("deliver_mira", "ありがとう。これで直る。"))
			_status_label.text = _mira.message("deliver_done",
				"ミラに材料を渡した。")
			_notify("info", _status_label.text)
			_refresh_inventory_ui()
			_refresh_mira_presence()
			_refresh_mira_panel()
			_autosave_call("mira_request_done")
		else:
			# Materials went to other uses on the way (S.2): the
			# request stays open, the panel shows the shortage.
			_status_label.text = _mira.message("deliver_short",
				"材料が足りなくなっていた。")
			_settler.show_bubble(_status_label.text)
			open_mira_panel()
	_refresh_mira_panel()
	if not _harvest_orders.is_empty():
		_dispatch_orders_call()


# --- Candidate panel (S.1/S.2) ---

func _build_mira_panel(canvas: CanvasLayer) -> void:
	_mira_panel = PanelContainer.new()
	_mira_panel.name = "MiraPanel"
	_mira_panel.position = Vector2(460, 420)
	_mira_panel.custom_minimum_size = Vector2(360, 0)
	_mira_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_mira_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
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
	return PanelWidgetsScript.add_label(_mira_panel_box, text, size, color)


func _mira_panel_button(text: String, action: Callable,
		disabled: bool = false) -> Button:
	return PanelWidgetsScript.add_button(_mira_panel_box, text, action, disabled)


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
	var lines: Array[String] = MiraPanelTextScript.header_lines(
		_mira.message, _mira.candidate, _mira.appearance,
		_mira.state_label(state_id), _mira.next_operation(state_id))
	_mira_panel_label(lines[0], 16, Color("f5d9a0"))
	for line in lines.slice(1):
		_mira_panel_label(line, 13)
	if state_id in ["request", "awaiting_one_day_stay"]:
		for row in _mira.request_rows(_inventory(),
				_reserve_settings()):
			var row_text := MiraPanelTextScript.request_row_text(row)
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
		for line in MiraPanelTextScript.migration_lines(
				_mira.message,
				not ready_vacant_house_id().is_empty(),
				_stove_present()):
			lines.append(line)
			_mira_panel_label(line, 13)
		if bool(check.get("food_warning", false)) and state_id != "resident":
			var food_line := MiraPanelTextScript.food_warning_line(
				_mira.message)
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
			not _mira.request_fulfilled(_inventory(),
				_reserve_settings()))
	_mira_panel_button(_mira.message("close_button", "閉じる"),
		close_mira_panel)
	_mira_panel_text = "\n".join(lines)
