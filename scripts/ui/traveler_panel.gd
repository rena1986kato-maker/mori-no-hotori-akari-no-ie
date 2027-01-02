extends RefCounted
## Travelers as one system (appendix L / T.4-T.5), moved out of
## main_controller.gd in the large-unit controller split
## (2027-01-02): arrival and presence in both views, the panel's
## construction, refresh and buttons, welcome / meal / see-off,
## dinners, final-evening thanks and teachings, the departure
## bento, letters riding Rita's cart and the reply, and the
## records (gallery) section those land in all live here. Line
## wording still comes from traveler_panel_text.gd (split step
## 8); the pure visit logic stays in traveler_system.gd. The
## clock, inventory, notifications and the other systems stay in
## the controller, which passes world state in through setup()
## and is called back through Callables. Traveler and record
## state itself stays in the save's travelers / records
## sections, reached through the world_extras Callable.
## Nothing on screen or in the save changes.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const PanelWidgetsScript = preload(
	"res://scripts/ui/panel_widgets.gd")
const TravelerPanelTextScript = preload(
	"res://scripts/ui/traveler_panel_text.gd")

var _ctx: Dictionary = {}
var _area_view: Node
var _status_label: Label
var _travelers = null
var _traveler_node: Node2D
var _mini_traveler_node: Node2D
var _clock = null
var _traveler_panel: PanelContainer
var _traveler_panel_box: VBoxContainer
var _traveler_panel_text: String = ""
var traveler_cell_value: Vector2i = Vector2i(39, 75)


func setup(context: Dictionary) -> void:
	_ctx = context
	_area_view = context["area_view"]
	_status_label = context["status_label"]
	_travelers = context["travelers"]
	_traveler_node = context["traveler_node"]
	_mini_traveler_node = context["mini_traveler_node"]
	_clock = context["clock"]


func _world_extras_ref() -> Dictionary:
	return (_ctx["world_extras"] as Callable).call()


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _notify(kind: String, text: String,
		actions: Array = []) -> void:
	(_ctx["notify"] as Callable).call(kind, text, actions)


func _refresh_inventory_ui() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _autosave_call(trigger: String) -> void:
	(_ctx["autosave"] as Callable).call(trigger)


func _cell_beside_kinds_call(kinds: Array,
		start: Vector2i) -> Vector2i:
	return (_ctx["cell_beside_kinds"] as Callable).call(kinds, start)


func _settler_cell_call() -> Vector2i:
	return (_ctx["settler_cell"] as Callable).call()


func _mira_present_call() -> bool:
	return bool((_ctx["mira_present"] as Callable).call())


func _mira_cell_call() -> Vector2i:
	return (_ctx["mira_cell"] as Callable).call()


func _rita_present_call() -> bool:
	return bool((_ctx["rita_present"] as Callable).call())


func _rita_cell_call() -> Vector2i:
	return (_ctx["rita_cell"] as Callable).call()


func _refresh_rita_panel_call() -> void:
	(_ctx["refresh_rita_panel"] as Callable).call()


## Whether a letter reply is waiting to ride with Rita (L.4).
func reply_pending() -> bool:
	return not str(_traveler_state().get(
		"reply_pending_group_id", "")).is_empty()


## --- Travelers: visits, stays, thanks and letters (appendix L / T.4-T.5) ---

## Traveler state, stored in the save's travelers section (T.6).
## The returned dictionary is the stored one; mutate in place.
func _traveler_state() -> Dictionary:
	if _travelers.config.is_empty():
		_travelers.load_config()
	var saved = _world_extras_ref().get("travelers", {})
	if not saved is Dictionary:
		saved = {}
	# Merge in place: callers hold this dictionary (and its nested
	# current visit) across helper calls, so replacing it would
	# silently drop their writes.
	saved.merge(_travelers.normalize_state(saved), true)
	_world_extras_ref()["travelers"] = saved
	return saved


func get_traveler_state() -> Dictionary:
	return _traveler_state().duplicate(true)


## Records (gallery) section: thanks, teachings and letters land
## here (T.5). The returned dictionary is the stored one.
func _records() -> Dictionary:
	var records = _world_extras_ref().get("records", {})
	if not records is Dictionary:
		records = {}
	if not records.get("gallery") is Array:
		records["gallery"] = []
	if not records.get("today") is Array:
		records["today"] = []
	_world_extras_ref()["records"] = records
	return records


func get_records() -> Dictionary:
	return _records().duplicate(true)


func _add_record(record_id: String, title: String, text: String) -> void:
	var gallery: Array = _records()["gallery"]
	for entry in gallery:
		if entry is Dictionary \
				and str(entry.get("id", "")) == record_id:
			return
	gallery.append({
		"id": record_id,
		"title": title,
		"text": text,
		"day": _clock.total_day_index,
	})


func _traveler_current() -> Dictionary:
	var current = _traveler_state().get("current", {})
	return current if current is Dictionary else {}


func traveler_group_id() -> String:
	return str(_traveler_current().get("group_id", ""))


func is_traveler_present() -> bool:
	var current := _traveler_current()
	if current.is_empty():
		return false
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	match str(current.get("phase", "")):
		"waiting", "meal":
			return today == int(current.get("arrival_day", -1)) \
				and minute >= _travelers.arrive_minute() \
				and minute < _travelers.choose_deadline_minute()
		"staying":
			return today >= int(current.get("arrival_day", -1)) \
				and today < int(current.get("depart_day", -1))
		"departing":
			return today == int(current.get("depart_day", -1)) \
				and minute >= _travelers.bento_start_minute() \
				and minute < _travelers.depart_minute()
	return false


func traveler_cell() -> Vector2i:
	return traveler_cell_value


## Beside the fire or stove while staying (L.2), else the
## beast-trail entrance, shifted aside when Mira or Rita is there.
func _refresh_traveler_presence() -> void:
	var current := _traveler_current()
	var group_id := str(current.get("group_id", ""))
	var row: Dictionary = _travelers.group_row(group_id)
	if str(current.get("phase", "")) == "staying":
		var cell := _cell_beside_kinds_call(
			["campfire", "stove", "storage_box"], _settler_cell_call())
		traveler_cell_value = cell if cell.x >= 0 else _settler_cell_call()
	else:
		traveler_cell_value = _travelers.cell()
		if _mira_present_call() and _mira_cell_call() == traveler_cell_value:
			traveler_cell_value += Vector2i(1, 0)
		if _rita_present_call() and _rita_cell_call() == traveler_cell_value:
			traveler_cell_value += Vector2i(1, 0)
	var center: Vector2 = _area_view.tile_center(traveler_cell_value)
	var staying := str(current.get("phase", "")) == "staying"
	for node in [_traveler_node, _mini_traveler_node]:
		if not is_instance_valid(node):
			continue
		node.position = center
		node.call("set_present", is_traveler_present(),
			str(row.get("name", "")), int(row.get("members", 1)),
			Color(str(row.get("color", "5e7a4a"))),
			str(row.get("bubble", "")) if staying else "",
			not staying)


func _traveler_at(local_position: Vector2) -> bool:
	if not is_traveler_present():
		return false
	var center: Vector2 = _area_view.tile_center(traveler_cell_value)
	return center.distance_to(local_position) <= 40.0


## Time-driven traveler events (T.4-T.6): arrival at 10:00 with
## the next visit scheduled and stored at once, the 18:00 choice
## deadline, dinners, final-evening thanks, departure at 9:00
## after the last night, and letters arriving with Rita.
func check_traveler_events() -> void:
	var state := _traveler_state()
	var today: int = _clock.total_day_index
	var minute: int = _clock.minute_of_day
	var current := _traveler_current()
	if current.is_empty() \
			and today >= int(state.get("next_visit_day", 6)) \
			and minute >= _travelers.arrive_minute():
		_traveler_arrive(today)
		current = _traveler_current()
	if not current.is_empty():
		var phase := str(current.get("phase", ""))
		var arrival_day := int(current.get("arrival_day", today))
		if phase in ["waiting", "meal"] \
				and (today > arrival_day or minute \
					>= _travelers.choose_deadline_minute()):
			# No choice by 18:00 counts as seeing them off (L.2);
			# a meal-only visit ends the same way. No penalty.
			if phase == "waiting":
				_traveler_seen_off()
			else:
				state["current"] = {}
				close_traveler_panel()
			current = _traveler_current()
	if not current.is_empty():
		_traveler_dinner_and_thanks(today, minute)
		current = _traveler_current()
	if not current.is_empty() \
			and str(current.get("phase", "")) == "staying" \
			and today >= int(current.get("depart_day", today + 1)):
		current["phase"] = "departing"
		state["current"] = current
	if not current.is_empty() \
			and str(current.get("phase", "")) == "departing" \
			and (today > int(current.get("depart_day", today)) \
				or minute >= _travelers.depart_minute()):
		_traveler_depart()
	_deliver_pending_letters()
	_refresh_traveler_presence()
	if is_traveler_panel_visible():
		_refresh_traveler_panel()


func _traveler_arrive(today: int) -> void:
	var state := _traveler_state()
	var group_id := str(state.get("next_group_id", "finn"))
	if _travelers.group_row(group_id).is_empty():
		group_id = "finn"
	state["visit_total"] = int(state.get("visit_total", 0)) + 1
	state["current"] = {
		"group_id": group_id,
		"phase": "waiting",
		"arrival_day": today,
		"depart_day": -1,
		"dinner_days": [],
		"thanks_done": false,
		"bento": false,
	}
	# Schedule the next visit now and store it (L.1): spacing and
	# group cannot be redrawn by reloading. The current group is
	# held out of the next draw so nobody comes twice in a row.
	var next_day: int = _travelers.next_arrival_day(
		today, int(state["visit_total"]))
	var cycle: Array = (state.get("cycle_done", []) as Array).duplicate()
	if not cycle.has(group_id):
		cycle.append(group_id)
	var welcomed: Dictionary = (state.get(
		"welcomed_counts", {}) as Dictionary).duplicate()
	welcomed[group_id] = int(welcomed.get(group_id, 0)) + 1
	state["next_visit_day"] = next_day
	state["next_group_id"] = _travelers.choose_group(
		next_day, cycle, welcomed, int(state["visit_total"]))
	var row: Dictionary = _travelers.group_row(group_id)
	_notify("important", _travelers.message("arrival_notice",
		"%sが獣道の入口で待っている。") % str(row.get("name", "")))
	_refresh_traveler_presence()
	_autosave_call("traveler_arrival")


func _traveler_seen_off() -> void:
	var state := _traveler_state()
	var row: Dictionary = _travelers.group_row(traveler_group_id())
	state["current"] = {}
	close_traveler_panel()
	_notify("info", _travelers.message("declined",
		"%sを見送った。") % str(row.get("name", "")))
	_refresh_traveler_presence()


## Welcome / meal only / see off (L.2). None of them carries a
## penalty; thanks and teachings wait for a welcomed stay.
func choose_traveler(choice: String) -> bool:
	var state := _traveler_state()
	var current := _traveler_current()
	if current.is_empty() \
			or str(current.get("phase", "")) != "waiting":
		return false
	var group_id := str(current.get("group_id", ""))
	var row: Dictionary = _travelers.group_row(group_id)
	match choice:
		"welcome":
			current["phase"] = "staying"
			current["depart_day"] = int(current["arrival_day"]) \
				+ _travelers.stay_nights(group_id)
			var welcomed: Dictionary = state.get("welcomed_counts", {})
			welcomed[group_id] = int(welcomed.get(group_id, 0)) + 1
			state["welcomed_counts"] = welcomed
			var cycle: Array = state.get("cycle_done", [])
			if not cycle.has(group_id):
				cycle.append(group_id)
			if cycle.size() >= _travelers.group_ids().size():
				cycle = []
			state["cycle_done"] = cycle
			_notify("info", _travelers.message("welcomed",
				"%sを迎えた。") % str(row.get("name", "")))
		"meal":
			current["phase"] = "meal"
			_notify("info", _travelers.message(
				"meal_chosen", "%sと夕食を共にすることにした。")
				% str(row.get("name", "")))
		"decline":
			state["current"] = {}
			close_traveler_panel()
			_notify("info", _travelers.message("declined",
				"%sを見送った。") % str(row.get("name", "")))
			_refresh_traveler_presence()
			return true
		_:
			return false
	state["current"] = current
	# Choosing after the dinner hour still shares that dinner.
	_traveler_dinner_and_thanks(
		_clock.total_day_index, _clock.minute_of_day)
	_refresh_traveler_presence()
	_refresh_traveler_panel()
	return true


func _traveler_dinner_and_thanks(today: int, minute: int) -> void:
	var state := _traveler_state()
	var current := _traveler_current()
	if current.is_empty():
		return
	var phase := str(current.get("phase", ""))
	if phase not in ["meal", "staying"]:
		return
	var arrival_day := int(current.get("arrival_day", today))
	var final_day := arrival_day if phase == "meal" \
		else int(current.get("depart_day", arrival_day + 1)) - 1
	var dinner_days: Array = current.get("dinner_days", [])
	# Dinner: one serving per group per day from stock, or their
	# own food when there is none (L.2). Reserve is never touched
	# because the dinner item is not a reserve material.
	if today >= arrival_day and today <= final_day \
			and minute >= _travelers.dinner_minute() \
			and not dinner_days.has(today):
		dinner_days.append(today)
		current["dinner_days"] = dinner_days
		var food_item := str(_travelers.rules.get(
			"dinner_food_item", "berries"))
		var food_count := int(_travelers.rules.get(
			"dinner_food_count", 1))
		var row: Dictionary = _travelers.group_row(
			str(current.get("group_id", "")))
		if int(_inventory().get(food_item, 0)) >= food_count:
			_inventory()[food_item] = int(
				_inventory().get(food_item, 0)) - food_count
			_notify("info", _travelers.message(
				"dinner_ate", "%sと夕食を囲んだ。")
				% str(row.get("name", "")))
			_refresh_inventory_ui()
		else:
			_notify("info", _travelers.message(
				"dinner_own_food", "%sは携帯食で済ませた。")
				% str(row.get("name", "")))
	# Thanks on the final evening, once (L.3 / T.5).
	if phase == "staying" and today >= final_day \
			and minute >= _travelers.thanks_minute() \
			and not bool(current.get("thanks_done", false)):
		current["thanks_done"] = true
		state["current"] = current
		_apply_traveler_thanks(str(current.get("group_id", "")))
	state["current"] = current


## Apply one group's thanks to inventory / records / learned
## flags (T.5). Map marks, the dog and Sana's seed sales connect
## later from the same flags.
func _apply_traveler_thanks(group_id: String) -> void:
	var state := _traveler_state()
	var row: Dictionary = _travelers.group_row(group_id)
	var stage := int((state.get("welcomed_counts", {}) as Dictionary)
		.get(group_id, 1))
	var repeat := stage >= 2
	var text := str(row.get("thanks_repeat_text", "")) if repeat \
		else str(row.get("thanks_text", ""))
	var learned: Dictionary = state.get("learned", {})
	match str(row.get("thanks_kind", "")):
		"song":
			_add_record("finn_song_2" if repeat else "finn_song",
				"フィンの歌", text)
			if repeat:
				learned["humming"] = true
		"past_fragment":
			if stage <= 3:
				_add_record("gawain_fragment_%d" % stage,
					"ガウェンの昔話", text)
			else:
				_add_record("gawain_tale_%d" % _clock.total_day_index,
					"ガウェンの昔話", text)
		"medicinal_herb", "flower_seed":
			var item_id := str(row.get("thanks_item", ""))
			_inventory()[item_id] = int(_inventory().get(item_id, 0)) \
				+ int(row.get("thanks_count", 1))
			_add_record(group_id + "_thanks_%d" % stage,
				str(row.get("name", "")) + "のお礼", text)
			_refresh_inventory_ui()
		"ward_lamp":
			learned["ward_lamp"] = true
			_add_record("elma_ward_lamp", "魔除けの灯りの作り方",
				text)
		"jin_story":
			if repeat:
				learned["dog_pending"] = true
				_add_record("jin_fragment", "ジンの話", text)
			else:
				_add_record("jin_wary", "ジンとの夕食", text)
	state["learned"] = learned
	_notify("info", _travelers.message("thanks_notice",
		"%sからお礼があった：%s") % [str(row.get("name", "")), text])
	_autosave_call("traveler_thanks")


## Bento on the departure morning, 6:00-9:00 (L.4 / T.5).
func give_traveler_bento() -> bool:
	var state := _traveler_state()
	var current := _traveler_current()
	if current.is_empty() \
			or str(current.get("phase", "")) != "departing" \
			or bool(current.get("bento", false)):
		return false
	var food_item := str(_travelers.rules.get(
		"bento_food_item", "berries"))
	var food_count := int(_travelers.rules.get("bento_food_count", 1))
	if int(_inventory().get(food_item, 0)) < food_count:
		_status_label.text = _travelers.message(
			"bento_none", "弁当になる食料がない。")
		return false
	_inventory()[food_item] = int(_inventory().get(food_item, 0)) \
		- food_count
	current["bento"] = true
	state["current"] = current
	var row: Dictionary = _travelers.group_row(str(current.get("group_id", "")))
	_notify("info", _travelers.message("bento_done",
		"%sに弁当を持たせた。") % str(row.get("name", "")))
	_refresh_inventory_ui()
	_refresh_traveler_panel()
	return true


func _traveler_depart() -> void:
	var state := _traveler_state()
	var current := _traveler_current()
	var group_id := str(current.get("group_id", ""))
	var row: Dictionary = _travelers.group_row(group_id)
	var letters: Array = state.get("pending_letters", [])
	letters.append({
		"group_id": group_id,
		"bento": bool(current.get("bento", false)),
		"depart_day": int(current.get("depart_day",
			_clock.total_day_index)),
	})
	state["pending_letters"] = letters
	state["current"] = {}
	close_traveler_panel()
	_notify("info", _travelers.message("departed",
		"%sが出発した。") % str(row.get("name", "")))
	_refresh_traveler_presence()
	_autosave_call("traveler_departure")


## Letters ride Rita's cart (L.4): delivered on her next visit
## day, with a small gift when a bento was given.
func _deliver_pending_letters() -> void:
	var state := _traveler_state()
	var letters: Array = state.get("pending_letters", [])
	if letters.is_empty() or not _rita_present_call():
		return
	var today: int = _clock.total_day_index
	var remaining: Array = []
	for letter in letters:
		if int(letter.get("depart_day", today)) >= today:
			remaining.append(letter)
			continue
		var group_id := str(letter.get("group_id", ""))
		var row: Dictionary = _travelers.group_row(group_id)
		state["letters_received"] = int(
			state.get("letters_received", 0)) + 1
		_add_record("letter_%s_%d" % [group_id,
			int(state["letters_received"])],
			str(row.get("name", "")) + "からの手紙",
			str(row.get("letter_text", "")))
		_notify("info", _travelers.message("letter_notice",
			"リタが%sからの手紙を届けてくれた。")
			% str(row.get("name", "")))
		if bool(letter.get("bento", false)):
			var gift_id := "medicinal_herb" \
				if int(state["letters_received"]) % 2 == 1 \
				else "flower_seed"
			var gift_name := "薬草" if gift_id == "medicinal_herb" \
				else "花の種"
			_inventory()[gift_id] = int(_inventory().get(gift_id, 0)) + 1
			_notify("info", _travelers.message(
				"letter_gift", "手紙に%sが添えられていた。")
				% gift_name)
			_refresh_inventory_ui()
		state["reply_pending_group_id"] = group_id
	state["pending_letters"] = remaining


## A reply is free and rides with Rita (L.4).
func entrust_letter_reply() -> bool:
	var state := _traveler_state()
	var group_id := str(state.get("reply_pending_group_id", ""))
	if group_id.is_empty() or not _rita_present_call():
		return false
	state["reply_pending_group_id"] = ""
	_add_record("letter_reply_%s_%d" % [group_id,
		_clock.total_day_index], "手紙の返事",
		_travelers.message("reply_done", "返事をリタに預けた。"))
	_notify("info", _travelers.message("reply_done",
		"返事をリタに預けた。"))
	_refresh_rita_panel_call()
	return true


func _build_traveler_panel(canvas: CanvasLayer) -> void:
	_traveler_panel = PanelContainer.new()
	_traveler_panel.name = "TravelerPanel"
	_traveler_panel.position = Vector2(420, 60)
	_traveler_panel.custom_minimum_size = Vector2(440, 0)
	_traveler_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_traveler_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	_traveler_panel.visible = false
	canvas.add_child(_traveler_panel)
	_traveler_panel_box = VBoxContainer.new()
	_traveler_panel_box.add_theme_constant_override("separation", 6)
	_traveler_panel.add_child(_traveler_panel_box)


func open_traveler_panel() -> void:
	if not is_traveler_present():
		return
	_refresh_traveler_panel()
	if is_instance_valid(_traveler_panel):
		_traveler_panel.visible = true


func close_traveler_panel() -> void:
	if is_instance_valid(_traveler_panel):
		_traveler_panel.visible = false


func is_traveler_panel_visible() -> bool:
	return is_instance_valid(_traveler_panel) \
		and _traveler_panel.visible


func traveler_panel_text() -> String:
	return _traveler_panel_text


func _traveler_panel_label(text: String, size: int = 13,
		color: Color = Color("ece1c8")) -> void:
	PanelWidgetsScript.add_label(_traveler_panel_box, text, size, color)


func _traveler_panel_button(text: String, action: Callable,
		disabled: bool = false) -> void:
	PanelWidgetsScript.add_button(_traveler_panel_box, text, action, disabled)


func _refresh_traveler_panel() -> void:
	if not is_instance_valid(_traveler_panel_box):
		return
	for child in _traveler_panel_box.get_children():
		_traveler_panel_box.remove_child(child)
		child.queue_free()
	var current := _traveler_current()
	if current.is_empty():
		_traveler_panel_text = ""
		return
	var group_id := str(current.get("group_id", ""))
	var night: int = _clock.total_day_index \
		- int(current.get("arrival_day", 0)) + 1
	var content := TravelerPanelTextScript.panel_content(
		_travelers.message, _travelers.group_row(group_id),
		str(current.get("phase", "")), night,
		_travelers.stay_nights(group_id),
		bool(current.get("bento", false)))
	var lines: Array[String] = []
	lines.assign(content["lines"])
	_traveler_panel_label(lines[0], 16, Color("f5d9a0"))
	_traveler_panel_label(lines[1], 12, Color("b8a888"))
	if lines.size() > 2:
		_traveler_panel_label(lines[2], 12)
	for button in content["buttons"]:
		var action := str(button["action"])
		var callable: Callable
		if action == "bento":
			callable = give_traveler_bento
		elif action == "close":
			callable = close_traveler_panel
		else:
			callable = choose_traveler.bind(action)
		_traveler_panel_button(str(button["label"]), callable,
			bool(button["disabled"]))
	_traveler_panel_text = "\n".join(lines)
