extends RefCounted
## The construction system as one unit (appendix Q, with the
## recipe selection of appendix E), moved out of
## main_controller.gd in the large-unit controller split
## (2027-01-02): the recipe buttons and ghost list construction
## in the main panel, recipe selection with its unlock / facility
## gates and material crafting, placement clicks and previews
## (including the escape move when the resident stands in the
## footprint), blueprint ghosts and their shortage notices,
## cancel / "先に作る" priority, the selected finished object's
## move and two-step demolish, furniture carrying, construction
## progress and completion, and walking the resident to the work
## all live here. Line wording still comes from
## ghost_list_text.gd (split step 12) and shortage_text.gd
## (split step 2); the pure ghost logic stays in
## construction_system.gd. Input routing, the clock, the needs
## and the other systems stay in the controller, which passes
## world state in through setup() and is called back through
## Callables for the inventory, notifications, unlock / facility
## / ward-lamp checks, sleeping, the clock, inventory and goal
## refresh, season events and the stove-completed note. The
## ghost list, selection and pending-placement state live here
## and are read / restored by the save code through snapshot()
## / restore(). Nothing on screen or in the save changes.

const ConstructionSystemScript = preload(
	"res://scripts/construction/construction_system.gd")
const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const ShortageTextScript = preload(
	"res://scripts/ui/shortage_text.gd")
const GhostListTextScript = preload(
	"res://scripts/ui/ghost_list_text.gd")

var _ctx: Dictionary = {}
var _area_view: Node
var _settler: Node
var _status_label: Label
var _mini_area: Node
var _crafting = null
var _construction = null
var _seasons = null
var _raids = null
var _autonomy = null
# Blueprint ghosts (appendix Q): placed in order, carried to,
# built, and only then turned into real objects. Materials
# already carried sit in each ghost's "delivered" pile, out of
# the inventory.
var _ghosts: Array[Dictionary] = []
var _next_ghost_sequence: int = 1
var _selected_ghost_id: String = ""
var _selected_recipe_id: String = ""
var _pending_placement_recipe_id: String = ""
var _pending_placement_anchor: Vector2i = Vector2i(-1, -1)
# Q.6 step 2: ghost list UI, selected finished object,
# furniture move mode and the two-step demolish confirmation.
var _ghost_list_box: VBoxContainer
var _selected_object_id: String = ""
var _move_object_id: String = ""
var _demolish_confirm_id: String = ""
var _pending_move: Dictionary = {}
var _recipe_buttons: Dictionary = {}


func setup(context: Dictionary) -> void:
	_ctx = context
	_area_view = context["area_view"]
	_settler = context["settler"]
	_status_label = context["status_label"]
	_mini_area = context["mini_area"]
	_crafting = context["crafting"]
	_construction = context["construction"]
	_seasons = context["seasons"]
	_raids = context["raids"]
	_autonomy = context["autonomy"]


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _notify(kind: String, text: String,
		actions: Array = []) -> void:
	(_ctx["notify"] as Callable).call(kind, text, actions)


func _refresh_inventory_ui() -> void:
	(_ctx["refresh_inventory"] as Callable).call()


func _unlocked(unlock_id: String) -> bool:
	return bool((_ctx["is_unlocked"] as Callable).call(unlock_id))


func _facility_ok(facility_id: String) -> bool:
	return bool((_ctx["facility_present"] as Callable).call(
		facility_id))


func _ward_lamp_ok() -> bool:
	return bool((_ctx["ward_lamp_known"] as Callable).call())


func _minute_of_day() -> int:
	return int((_ctx["minute_of_day"] as Callable).call())


func _sleeping() -> bool:
	return bool((_ctx["sleeping"] as Callable).call())


func _refresh_goal_card_call() -> void:
	(_ctx["refresh_goal_card"] as Callable).call()


func _check_season_events_call() -> void:
	(_ctx["check_season_events"] as Callable).call()


func _note_stove_completed_call() -> void:
	(_ctx["note_stove_completed"] as Callable).call()


func _sync_mini() -> void:
	if is_instance_valid(_mini_area):
		_mini_area.sync_state_from(_area_view)


## Recipe buttons plus the 工事 section (ghost list) in the main
## panel stack, in the order the HUD always had them.
func build_into(stack: VBoxContainer) -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 150)
	stack.add_child(scroll)
	var recipe_list := VBoxContainer.new()
	recipe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(recipe_list)
	for recipe in _crafting.get_all_recipes():
		var button := Button.new()
		button.text = str(recipe.get("name", recipe.get("id", "")))
		button.custom_minimum_size = Vector2(340, 32)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		HudStyleScript.style_button(button)
		button.pressed.connect(
			on_recipe_pressed.bind(str(recipe.get("id", ""))))
		_recipe_buttons[str(recipe.get("id", ""))] = button
		recipe_list.add_child(button)
	var ghost_title := Label.new()
	ghost_title.text = "工事（設計図・完成物の移動と撤去）"
	HudStyleScript.style_label(ghost_title, 13, Color("f5d9a0"))
	stack.add_child(ghost_title)
	var ghost_scroll := ScrollContainer.new()
	ghost_scroll.custom_minimum_size = Vector2(350, 95)
	stack.add_child(ghost_scroll)
	_ghost_list_box = VBoxContainer.new()
	_ghost_list_box.name = "GhostList"
	_ghost_list_box.size_flags_horizontal = \
		Control.SIZE_EXPAND_FILL
	ghost_scroll.add_child(_ghost_list_box)

## Recipe buttons carry the locked reason in their label (V.2).
func refresh_recipe_buttons() -> void:
	for recipe_id in _recipe_buttons:
		var button: Button = _recipe_buttons[recipe_id]
		if not is_instance_valid(button):
			continue
		var recipe: Dictionary = _crafting.get_recipe(str(recipe_id))
		var label := str(recipe.get("name", recipe_id))
		var unlock_id := str(recipe.get("unlock_id", ""))
		if not unlock_id.is_empty() and not _unlocked(unlock_id):
			label += "（%s）" % _seasons.locked_reason(unlock_id)
		button.text = label

func recipe_button_text(recipe_id: String) -> String:
	var button: Button = _recipe_buttons.get(recipe_id)
	return button.text if is_instance_valid(button) else ""

func on_recipe_pressed(recipe_id: String) -> void:
	_selected_recipe_id = ""
	_area_view.hide_placement_preview()
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty():
		return
	# Seasonal unlock gate (V.2): locked recipes show their reason,
	# distinct from a material shortage, and cannot be ordered yet.
	var unlock_id := str(recipe.get("unlock_id", ""))
	if not unlock_id.is_empty() and not _unlocked(unlock_id):
		_status_label.text = _seasons.message("recipe_locked",
			"%sはまだ作れない（%s）。") % [
			str(recipe.get("name", recipe_id)),
			_seasons.locked_reason(unlock_id)]
		_settler.show_bubble(_status_label.text)
		return
	var facility_id := str(recipe.get("requires_facility", ""))
	if not facility_id.is_empty() and not _facility_ok(facility_id):
		_status_label.text = _seasons.message("recipe_needs_facility",
			"%sには%sが必要だ。") % [
			str(recipe.get("name", recipe_id)),
			str(recipe.get("requires_facility_name", facility_id))]
		_settler.show_bubble(_status_label.text)
		return
	if recipe_id == "ward_lamp" and not _ward_lamp_ok():
		_status_label.text = _raids.message("ward_lamp_locked",
			"魔除けの灯りの作り方はまだ知らない。")
		_settler.show_bubble(_status_label.text)
		return
	if str(recipe.get("kind", "")) == "material":
		var result: Dictionary = _crafting.craft_material(recipe_id, _inventory())
		if result.is_empty():
			notify_recipe_shortage(recipe_id)
			return
		_refresh_inventory_ui()
		_status_label.text = "%sを作った。" % recipe.get("name", "中間材")
		return
	_selected_recipe_id = recipe_id
	_selected_ghost_id = ""
	if str(recipe.get("kind", "")) == "repair":
		_status_label.text = "修理する猟師小屋をクリックする。材料が足りなくても設計図は置ける。Escで取り消せる。"
		return
	if not _crafting.can_afford(recipe_id, _inventory()):
		# Shortage notice with gathering buttons (P.3), but the
		# blueprint can still be placed and will wait (Q.1).
		notify_recipe_shortage(recipe_id)
		_status_label.text = "材料が足りなくても設計図を置ける。置きたい場所をクリックする。Escで取り消せる。"
	else:
		_status_label.text = "緑の場所に設計図を置ける。置きたい場所をクリックする。Escで取り消せる。"
	update_placement_preview(_area_view.get_global_mouse_position())

func _missing_text(recipe_id: String) -> String:
	return ShortageTextScript.missing_text(
		_crafting.missing_materials(recipe_id, _inventory()))

## Shortage notice with a "採取指示を出す" button per missing material
## (appendix P.3). Planks are gathered as wood (plank = wood x1).
func notify_recipe_shortage(recipe_id: String) -> void:
	_status_label.text = _missing_text(recipe_id)
	var actions: Array = []
	for item_id in _crafting.missing_materials(recipe_id, _inventory()):
		var harvest_item := ShortageTextScript.harvest_item_for(str(item_id))
		if _area_view.get_available_resource_ids(harvest_item).is_empty():
			continue
		actions.append({
			"item_id": harvest_item,
			"name": ShortageTextScript.item_name(harvest_item),
			"deficit": int(_crafting.missing_materials(recipe_id, _inventory())[item_id]),
		})
	_notify("shortage", _status_label.text, actions)

func handle_recipe_click(local_click: Vector2) -> void:
	var recipe: Dictionary = _crafting.get_recipe(_selected_recipe_id)
	if str(recipe.get("kind", "")) == "repair":
		var building: Dictionary = _area_view.get_building_at(local_click)
		if str(building.get("id", "")) != str(recipe.get("target_id", "")):
			_status_label.text = "修理対象の猟師小屋をクリックする。"
			return
		if bool(building.get("roof_repaired", false)):
			_status_label.text = "屋根はもう修理済みだ。"
			_clear_selected_recipe()
			return
		for ghost in _ghosts:
			if str(ghost.get("kind", "")) == "repair" \
					and str(ghost.get("target_id", "")) == str(recipe.get("target_id", "")):
				_selected_ghost_id = str(ghost.get("id", ""))
				_status_label.text = _construction.message("repair_already_planned",
					"屋根修理はもう設計図がある。材料が揃うのを待とう。")
				_clear_selected_recipe()
				return
		var anchor_data: Array = building.get("anchor", [0, 0])
		var size_data: Array = building.get("footprint", [1, 1])
		_place_ghost(_selected_recipe_id,
			Vector2i(int(anchor_data[0]), int(anchor_data[1])),
			Vector2i(int(size_data[0]), int(size_data[1])))
		return
	var anchor: Vector2i = _area_view.world_to_tile(local_click)
	var reason: String = _area_view.placement_reason(recipe, anchor)
	if not reason.is_empty():
		# One-line reason only; no penalty for trying (Q.1).
		_status_label.text = reason
		return
	var settler_cell: Vector2i = _area_view.world_to_tile(_area_view.to_local(_settler.global_position))
	if _tile_in_placement_footprint(recipe, anchor, settler_cell):
		var escape_path: Array[Vector2i] = _find_placement_escape_path(recipe, anchor, settler_cell)
		if escape_path.is_empty():
			_status_label.text = "主人公が退避できる空きタイルがない。別の場所を選ぶ。"
			return
		_pending_placement_recipe_id = _selected_recipe_id
		_pending_placement_anchor = anchor
		_settler.follow_path(escape_path, _area_view.tile_size)
		_status_label.text = "建築場所を空けるため、ガルドが近くへ移動している。"
		_clear_selected_recipe()
		return
	_place_ghost(_selected_recipe_id, anchor)

## Place a blueprint ghost (Q.1). It stands even when materials are
## short; the shortage notice offers gathering buttons (P.3) and
## carrying starts on its own once stock arrives (Q.2).
func _place_ghost(recipe_id: String, anchor: Vector2i, footprint: Vector2i = Vector2i.ZERO) -> Dictionary:
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty():
		return {}
	if footprint == Vector2i.ZERO:
		var size_data: Array = recipe.get("footprint", [1, 1])
		footprint = Vector2i(int(size_data[0]), int(size_data[1]))
	var ghost: Dictionary = _construction.make_ghost(recipe, anchor, footprint, _next_ghost_sequence)
	_next_ghost_sequence += 1
	_ghosts.append(ghost)
	_selected_ghost_id = str(ghost.get("id", ""))
	_area_view.set_ghosts(_ghosts)
	_sync_mini()
	_clear_selected_recipe()
	var missing := _ghost_missing_materials(ghost)
	if missing.is_empty():
		_status_label.text = _construction.message("ghost_placed",
			"%sの設計図を置いた。材料が揃えば運んで作り始める。") % ghost.get("name", "建物")
		if str(ghost.get("kind", "")) == "repair":
			_status_label.text = _construction.message("repair_ghost_placed",
				"屋根修理の設計図を置いた。材料が揃えば修理を始める。")
	else:
		_status_label.text = _construction.message("ghost_placed_shortage",
			"%sの設計図を置いた。材料が足りない分は、揃うまでそのまま待つ。") % ghost.get("name", "建物")
		_notify_ghost_shortage(ghost, missing)
	refresh_list()
	return ghost

## Materials a ghost still needs beyond delivered + inventory.
func _ghost_missing_materials(ghost: Dictionary) -> Dictionary:
	var missing: Dictionary = {}
	for item_id in ConstructionSystemScript.remaining_materials(ghost):
		var deficit := int(ConstructionSystemScript.remaining_materials(ghost)[item_id]) \
			- int(_inventory().get(item_id, 0))
		if deficit > 0:
			missing[item_id] = deficit
	return missing

func _notify_ghost_shortage(ghost: Dictionary, missing: Dictionary) -> void:
	var parts: PackedStringArray = ShortageTextScript.missing_parts(missing)
	var actions: Array = []
	for item_id in missing:
		var harvest_item := ShortageTextScript.harvest_item_for(str(item_id))
		if _area_view.get_available_resource_ids(harvest_item).is_empty():
			continue
		actions.append({
			"item_id": harvest_item,
			"name": ShortageTextScript.item_name(harvest_item),
			"deficit": int(missing[item_id]),
		})
	_notify("shortage",
		"%sの材料が足りない: %s" % [ghost.get("name", "建物"), "、".join(parts)], actions)

func snapshots() -> Array[Dictionary]:
	return _ghosts.duplicate(true)

## Cancel a blueprint; carried materials return in full (Q.4) and
## the reserved tiles are freed at once.
func cancel_ghost(ghost_id: String) -> bool:
	for index in range(_ghosts.size()):
		if str(_ghosts[index].get("id", "")) != ghost_id:
			continue
		var ghost: Dictionary = _ghosts[index]
		_construction.cancel_refund(ghost, _inventory())
		_ghosts.remove_at(index)
		if _selected_ghost_id == ghost_id:
			_selected_ghost_id = ""
		_area_view.set_ghosts(_ghosts)
		_sync_mini()
		_refresh_inventory_ui()
		_status_label.text = _construction.message("ghost_cancelled",
			"%sの設計図を取り消した。運んだ材料は全量戻った。") % ghost.get("name", "建物")
		refresh_list()
		return true
	return false

## Mark one ghost to build first (Q.2/Q.6 step 2); the mark is
## saved with the ghost and moves when another ghost is marked.
func prioritize_ghost(ghost_id: String) -> bool:
	if not ConstructionSystemScript.set_priority(_ghosts, ghost_id):
		return false
	_selected_ghost_id = ghost_id
	for ghost in _ghosts:
		if str(ghost.get("id", "")) == ghost_id:
			_status_label.text = _construction.message("priority_set",
				"%sを先に作ることにした。") % ghost.get("name", "建物")
	refresh_list()
	return true

## One-line state for the ghost list (Q.6 step 2).
func _ghost_state_text(ghost: Dictionary) -> String:
	return GhostListTextScript.ghost_state_text(ghost,
		ConstructionSystemScript.is_fully_delivered(ghost),
		not _ghost_missing_materials(ghost).is_empty())

## Ghost list rows in work order, for tests and the HUD (Q.6).
func list_rows() -> Array[String]:
	var rows: Array[String] = []
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		rows.append(_ghost_state_text(ghost))
	return rows

## Rebuild the construction panel: ghosts in work order with
## 先に作る/取消, plus 移動/撤去 for the selected finished object.
func refresh_list() -> void:
	if not is_instance_valid(_ghost_list_box):
		return
	for child in _ghost_list_box.get_children():
		_ghost_list_box.remove_child(child)
		child.queue_free()
	if _ghosts.is_empty() and _selected_object_id.is_empty():
		var empty_label := Label.new()
		empty_label.text = GhostListTextScript.empty_text(_construction.message)
		HudStyleScript.style_label(empty_label, 13, Color("b8a888"))
		_ghost_list_box.add_child(empty_label)
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		var row := HBoxContainer.new()
		row.name = "GhostRow_%s" % str(ghost.get("id", ""))
		var label := Label.new()
		label.text = _ghost_state_text(ghost)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		HudStyleScript.style_label(label, 13)
		row.add_child(label)
		var priority_button := Button.new()
		priority_button.text = GhostListTextScript.priority_button_text()
		priority_button.disabled = bool(ghost.get("priority", false))
		priority_button.pressed.connect(prioritize_ghost.bind(str(ghost.get("id", ""))))
		HudStyleScript.style_button(priority_button)
		row.add_child(priority_button)
		var cancel_button := Button.new()
		cancel_button.text = GhostListTextScript.cancel_button_text()
		cancel_button.pressed.connect(cancel_ghost.bind(str(ghost.get("id", ""))))
		HudStyleScript.style_button(cancel_button)
		row.add_child(cancel_button)
		_ghost_list_box.add_child(row)
	if not _selected_object_id.is_empty():
		var object_data := _find_object(_selected_object_id)
		if object_data.is_empty():
			_selected_object_id = ""
			return
		var object_row := HBoxContainer.new()
		object_row.name = "ObjectRow_%s" % _selected_object_id
		var object_label := Label.new()
		object_label.text = GhostListTextScript.selected_object_text(object_data)
		object_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		HudStyleScript.style_label(object_label, 13)
		object_row.add_child(object_label)
		if _construction.is_movable(str(object_data.get("kind", ""))):
			var move_button := Button.new()
			move_button.text = GhostListTextScript.move_button_text()
			move_button.pressed.connect(begin_move_object.bind(_selected_object_id))
			HudStyleScript.style_button(move_button)
			object_row.add_child(move_button)
		var demolish_button := Button.new()
		demolish_button.text = GhostListTextScript.demolish_button_text(
			_demolish_confirm_id == _selected_object_id)
		demolish_button.pressed.connect(request_demolish_object.bind(_selected_object_id))
		HudStyleScript.style_button(demolish_button)
		object_row.add_child(demolish_button)
		_ghost_list_box.add_child(object_row)

func _find_object(object_id: String) -> Dictionary:
	for object_data in _area_view.get_object_snapshot():
		if str(object_data.get("id", "")) == object_id:
			return object_data
	return {}

## Recipe behind a finished object; older saves lack recipe_id,
## so fall back to the kind (ids match for current recipes).
func _object_recipe(object_data: Dictionary) -> Dictionary:
	var recipe_id := str(object_data.get("recipe_id", ""))
	if recipe_id.is_empty():
		recipe_id = str(object_data.get("kind", ""))
	return _crafting.get_recipe(recipe_id)

## Two-step demolition (Q.4/E.5): first press explains the half
## refund, second press executes. Occupied houses never reach
## here; they are buildings, not placed objects.
func request_demolish_object(object_id: String) -> bool:
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		return false
	if _demolish_confirm_id != object_id:
		_demolish_confirm_id = object_id
		_status_label.text = _construction.message("demolish_confirm",
			"%sを撤去する？ 材料の半分（端数切り上げ）が戻る。もう一度「撤去」を押すと実行する。") % object_data.get("name", "家具")
		refresh_list()
		return false
	return demolish_object(object_id)

## Demolish now: half the materials back (rounded up), tiles
## freed at once (Q.4/E.5).
func demolish_object(object_id: String) -> bool:
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		return false
	var recipe := _object_recipe(object_data)
	var removed: Dictionary = _area_view.remove_object(object_id)
	if removed.is_empty():
		return false
	_construction.demolish_refund(recipe.get("costs", {}), _inventory(),
		str(object_data.get("kind", "")))
	if _selected_object_id == object_id:
		_selected_object_id = ""
	if _move_object_id == object_id:
		_move_object_id = ""
		_area_view.hide_placement_preview()
	if str(_pending_move.get("object_id", "")) == object_id:
		_pending_move = {}
	_demolish_confirm_id = ""
	_sync_mini()
	_refresh_inventory_ui()
	_status_label.text = _construction.message("demolished",
		"%sを撤去した。材料の半分が戻った。") % object_data.get("name", "家具")
	refresh_list()
	return true

## Start choosing a destination for a piece of furniture (E.5).
func begin_move_object(object_id: String) -> bool:
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		return false
	if not _construction.is_movable(str(object_data.get("kind", ""))):
		_status_label.text = _construction.message("move_not_movable",
			"%sは運べない。撤去して作り直す形になる。") % object_data.get("name", "家具")
		return false
	_move_object_id = object_id
	_selected_object_id = object_id
	_demolish_confirm_id = ""
	_status_label.text = _construction.message("move_pick",
		"%sの移動先をクリックする。材料は要らない。") % object_data.get("name", "家具")
	refresh_list()
	return true

func update_move_preview(global_position: Vector2) -> void:
	var object_data := _find_object(_move_object_id)
	if object_data.is_empty():
		return
	var recipe := _object_recipe(object_data)
	if recipe.is_empty():
		return
	var local_position: Vector2 = _area_view.to_local(global_position)
	_area_view.show_placement_preview(_area_view.world_to_tile(local_position), recipe)

## Confirm a move destination; carrying takes move_minutes game
## minutes and the piece stays put until it arrives (E.5).
func handle_move_click(local_click: Vector2) -> void:
	var object_id := _move_object_id
	var object_data := _find_object(object_id)
	if object_data.is_empty():
		_move_object_id = ""
		_area_view.hide_placement_preview()
		return
	var recipe := _object_recipe(object_data)
	var anchor: Vector2i = _area_view.world_to_tile(local_click)
	var reason: String = _area_view.placement_reason(recipe, anchor, "", object_id)
	if not reason.is_empty():
		_status_label.text = reason
		return
	_move_object_id = ""
	_area_view.hide_placement_preview()
	_pending_move = {
		"object_id": object_id,
		"anchor": [anchor.x, anchor.y],
		"minutes_left": _construction.move_minutes,
	}
	_status_label.text = _construction.message("move_started",
		"%sを運んでいる。") % object_data.get("name", "家具")

func _advance_pending_move(minutes: int) -> void:
	if _pending_move.is_empty():
		return
	var left := int(_pending_move.get("minutes_left", 0)) - minutes
	if left > 0:
		_pending_move["minutes_left"] = left
		return
	var object_id := str(_pending_move.get("object_id", ""))
	var anchor_data: Array = _pending_move.get("anchor", [0, 0])
	var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
	var object_data := _find_object(object_id)
	_pending_move = {}
	if object_data.is_empty():
		return
	if _area_view.move_object(object_id, anchor):
		_sync_mini()
		_status_label.text = _construction.message("move_done",
			"%sを移した。") % object_data.get("name", "家具")
		refresh_list()

## Advance construction by game minutes (Q.2/Q.3). Ghosts are worked
## in placed order; one waiting for materials does not stop the
## others. Completion is the first moment the object functions.
func advance(minutes: int) -> void:
	if minutes <= 0:
		return
	_advance_pending_move(minutes)
	if _ghosts.is_empty():
		return
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		# R.3: after 18:00 do not start new construction; work
		# already carried to or in progress may finish.
		if _autonomy.evening_blocks_new_work(_minute_of_day()) \
				and int(ghost.get("progress_minutes", 0)) <= 0 \
				and (ghost.get("delivered", {}) as Dictionary).is_empty():
			continue
		var state: String = _construction.advance(ghost, minutes, _inventory())
		if state == "waiting_materials":
			continue
		_refresh_inventory_ui()
		_area_view.refresh_ghosts()
		if state == "complete":
			_finish_ghost(ghost)
		refresh_list()
		return

func _finish_ghost(ghost: Dictionary) -> void:
	var recipe: Dictionary = _crafting.get_recipe(str(ghost.get("recipe_id", "")))
	var anchor_data: Array = ghost.get("anchor", [0, 0])
	var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
	var finished := false
	if str(ghost.get("kind", "")) == "repair":
		finished = _area_view.repair_roof(str(ghost.get("target_id", "")))
		if finished:
			_status_label.text = _construction.message("repair_done", "猟師小屋の屋根を修理した。")
			_notify("info", _status_label.text)
	else:
		finished = _area_view.place_object(recipe, anchor, str(ghost.get("id", "")))
		if finished:
			_status_label.text = _construction.message("construction_done",
				"%sができた。") % ghost.get("name", "建物")
			_notify("info", _status_label.text)
			_settler.show_bubble(_status_label.text)
	if not finished:
		# Should not happen (the tiles were reserved); keep the ghost
		# rather than losing the carried materials.
		_status_label.text = "工事を仕上げられなかった。設計図はそのまま残っている。"
		return
	if finished and str(recipe.get("object_kind", "")) == "stove":
		_note_stove_completed_call()
	_ghosts.erase(ghost)
	if _selected_ghost_id == str(ghost.get("id", "")):
		_selected_ghost_id = ""
	_area_view.set_ghosts(_ghosts)
	_sync_mini()
	_refresh_inventory_ui()
	_refresh_goal_card_call()
	refresh_list()
	# Building-count unlocks judge right away (V.2).
	_check_season_events_call()

## Walk the resident toward the first workable ghost so carrying and
## building are visible; progress itself is timed in
## advance_construction.
func send_settler_to_construction() -> void:
	if _ghosts.is_empty() or _settler.is_moving or _sleeping():
		return
	var start: Vector2i = _area_view.world_to_tile(_area_view.to_local(_settler.global_position))
	for ghost in ConstructionSystemScript.ordered_ghosts(_ghosts):
		if _ghost_missing_materials(ghost).size() > 0 \
				and ConstructionSystemScript.remaining_materials(ghost).size() > 0 \
				and not _construction.is_fully_delivered(ghost):
			# Still short overall; only walk over once something can
			# actually be carried or built.
			var can_carry := false
			for item_id in ConstructionSystemScript.remaining_materials(ghost):
				if int(_inventory().get(item_id, 0)) > 0:
					can_carry = true
			if not can_carry:
				continue
		var target := _construction_work_tile(ghost, start)
		if target.x < 0 or target == start:
			return
		var path: Array[Vector2i] = _area_view.find_path(start, target)
		if not path.is_empty():
			_settler.follow_path(path, _area_view.tile_size)
		return

func _construction_work_tile(ghost: Dictionary, start: Vector2i) -> Vector2i:
	var work_tile: Array = ghost.get("work_tile", [])
	if work_tile.size() == 2:
		var cell := Vector2i(int(work_tile[0]), int(work_tile[1]))
		if _area_view.is_tile_walkable(cell):
			return cell
	# Furniture and repairs: nearest walkable tile beside the footprint.
	var best := Vector2i(-1, -1)
	var best_distance := 2147483647
	for cell in ConstructionSystemScript.footprint_cells(ghost):
		for offset in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var candidate: Vector2i = cell + offset
			if not _area_view.is_tile_walkable(candidate):
				continue
			var distance := candidate.distance_squared_to(start)
			if distance < best_distance:
				best_distance = distance
				best = candidate
	return best

func update_placement_preview(global_position: Vector2) -> void:
	var recipe: Dictionary = _crafting.get_recipe(_selected_recipe_id)
	if str(recipe.get("kind", "")) != "placeable":
		return
	var local_position: Vector2 = _area_view.to_local(global_position)
	_area_view.show_placement_preview(_area_view.world_to_tile(local_position), recipe)

func _clear_selected_recipe() -> void:
	_selected_recipe_id = ""
	_area_view.hide_placement_preview()

func _tile_in_placement_footprint(recipe: Dictionary, anchor: Vector2i, cell: Vector2i) -> bool:
	var size_data: Array = recipe.get("footprint", [])
	if size_data.size() != 2:
		return false
	return cell.x >= anchor.x and cell.y >= anchor.y and cell.x < anchor.x + int(size_data[0]) and cell.y < anchor.y + int(size_data[1])

func _find_placement_escape_path(recipe: Dictionary, anchor: Vector2i, start: Vector2i) -> Array[Vector2i]:
	var size_data: Array = recipe.get("footprint", [])
	if size_data.size() != 2:
		return []
	var size := Vector2i(int(size_data[0]), int(size_data[1]))
	for radius in range(1, 9):
		var candidates: Array[Vector2i] = []
		for y in range(anchor.y - radius, anchor.y + size.y + radius):
			for x in range(anchor.x - radius, anchor.x + size.x + radius):
				var cell := Vector2i(x, y)
				var on_ring := x == anchor.x - radius or x == anchor.x + size.x + radius - 1 or y == anchor.y - radius or y == anchor.y + size.y + radius - 1
				if not on_ring or _tile_in_placement_footprint(recipe, anchor, cell) or not _area_view.is_tile_walkable(cell):
					continue
				var path: Array[Vector2i] = _area_view.find_path(start, cell)
				if not path.is_empty():
					candidates.append(cell)
		if not candidates.is_empty():
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return a.distance_squared_to(start) < b.distance_squared_to(start)
			)
			return _area_view.find_path(start, candidates[0])
	return []

func complete_pending_placement() -> void:
	var recipe_id := _pending_placement_recipe_id
	var anchor := _pending_placement_anchor
	var recipe: Dictionary = _crafting.get_recipe(recipe_id)
	if recipe.is_empty() or not _area_view.placement_reason(recipe, anchor).is_empty():
		_pending_placement_recipe_id = ""
		_pending_placement_anchor = Vector2i(-1, -1)
		_status_label.text = "建築場所を確保できなかった。別の場所を選ぶ。"
		return
	var settler_cell: Vector2i = _area_view.world_to_tile(_area_view.to_local(_settler.global_position))
	if _tile_in_placement_footprint(recipe, anchor, settler_cell):
		var escape_path: Array[Vector2i] = _find_placement_escape_path(recipe, anchor, settler_cell)
		if not escape_path.is_empty():
			_settler.follow_path(escape_path, _area_view.tile_size)
			return
		_pending_placement_recipe_id = ""
		_pending_placement_anchor = Vector2i(-1, -1)
		_status_label.text = "主人公が退避できる空きタイルがない。"
		return
	_pending_placement_recipe_id = ""
	_pending_placement_anchor = Vector2i(-1, -1)
	_place_ghost(recipe_id, anchor)

## --- Selection and state the controller routes input by ---

func selected_recipe_id() -> String:
	return _selected_recipe_id


func set_selected_recipe_id(recipe_id: String) -> void:
	_selected_recipe_id = recipe_id


func pending_placement_recipe_id() -> String:
	return _pending_placement_recipe_id


func selected_ghost_id() -> String:
	return _selected_ghost_id


func selected_object_id() -> String:
	return _selected_object_id


func is_moving_object() -> bool:
	return not _move_object_id.is_empty()


func has_pending_placement() -> bool:
	return not _pending_placement_recipe_id.is_empty()


func has_ghosts() -> bool:
	return not _ghosts.is_empty()


## Esc while choosing a furniture destination (E.5).
func cancel_move_mode() -> void:
	_move_object_id = ""
	_area_view.hide_placement_preview()
	_status_label.text = "移動を取り消した。"


## Esc with nothing else selected: drop the recipe selection
## and any pending placement.
func clear_selection_and_pending() -> void:
	_selected_recipe_id = ""
	_pending_placement_recipe_id = ""
	_pending_placement_anchor = Vector2i(-1, -1)
	_area_view.hide_placement_preview()
	_status_label.text = "指示を取り消した。"


## Clicking a blueprint selects it; Esc then cancels it (Q.4).
func select_ghost(clicked_ghost: Dictionary) -> void:
	_selected_ghost_id = str(clicked_ghost.get("id", ""))
	_status_label.text = _construction.message("ghost_selected",
		"%sの設計図。Escを押すと取り消して、運んだ材料は全量戻る。") % clicked_ghost.get("name", "建物")
	_selected_object_id = ""
	_demolish_confirm_id = ""
	refresh_list()


## Clicking a finished object selects it for the 工事 list;
## vacant houses open the candidate panel instead of the
## move / demolish message (the controller opens that panel).
func select_object(clicked_object: Dictionary,
		announce: bool) -> void:
	_selected_object_id = str(clicked_object.get("id", ""))
	_selected_ghost_id = ""
	_demolish_confirm_id = ""
	if announce:
		var movable: bool = _construction.is_movable(
			str(clicked_object.get("kind", "")))
		_status_label.text = _construction.message(
			"object_selected" if movable \
				else "object_selected_fixed",
			"%s。左の「工事」欄から移動・撤去できる。") % clicked_object.get("name", "家具")
	refresh_list()


## Occupied house clicked: never demolishable (E.5).
func show_demolish_occupied() -> void:
	_status_label.text = _construction.message(
		"demolish_occupied",
		"住んでいる家は撤去できない。先に別の空き家へ引っ越す指示が要る。")


## Whether construction that can proceed claims the resident
## before auto-craft fills the wait (R.2).
func construction_claims_resident() -> bool:
	for ghost in _ghosts:
		if ConstructionSystemScript.is_fully_delivered(ghost):
			return true
		for item_id in \
				ConstructionSystemScript.remaining_materials(ghost):
			if int(_inventory().get(item_id, 0)) > 0:
				return true
	return false


## Remaining materials per ghost, for auto-craft planning (R.2).
func ghost_remaining_materials_list() -> Array:
	var remaining_list: Array = []
	for ghost in _ghosts:
		remaining_list.append(
			ConstructionSystemScript.remaining_materials(ghost))
	return remaining_list


## Resume a pending placement after sleep / loading: walk out
## of the footprint first if still standing in it. Returns
## true when a pending placement claimed the resident.
func resume_pending_placement() -> bool:
	if _pending_placement_recipe_id.is_empty():
		return false
	var recipe: Dictionary = _crafting.get_recipe(
		_pending_placement_recipe_id)
	var anchor := _pending_placement_anchor
	var start: Vector2i = _area_view.world_to_tile(
		_area_view.to_local(_settler.global_position))
	if _tile_in_placement_footprint(recipe, anchor, start):
		var escape_path: Array[Vector2i] = \
			_find_placement_escape_path(recipe, anchor, start)
		if not escape_path.is_empty():
			_settler.follow_path(escape_path, _area_view.tile_size)
	else:
		complete_pending_placement()
	return true


## Save section (Q.5): pending placement, ghosts with delivered
## materials and progress, and the next ghost sequence.
func snapshot() -> Dictionary:
	return {
		"pending_placement_recipe_id":
			_pending_placement_recipe_id,
		"pending_placement_anchor":
			[_pending_placement_anchor.x,
			_pending_placement_anchor.y],
		"ghosts":
			ConstructionSystemScript.serialize_ghosts(_ghosts),
		"next_ghost_sequence": _next_ghost_sequence,
	}


## Restore the save section; older saves without the key read
## as none. Selection and move modes never survive a load.
func restore(construction: Dictionary) -> void:
	_pending_placement_recipe_id = str(
		construction.get("pending_placement_recipe_id", ""))
	var anchor: Array = construction.get(
		"pending_placement_anchor", [-1, -1])
	_pending_placement_anchor = Vector2i(
		int(anchor[0]), int(anchor[1])) \
		if anchor.size() == 2 else Vector2i(-1, -1)
	_selected_recipe_id = ""
	_area_view.hide_placement_preview()
	_ghosts = ConstructionSystemScript.deserialize_ghosts(
		construction.get("ghosts", []))
	_next_ghost_sequence = int(construction.get(
		"next_ghost_sequence", _ghosts.size() + 1))
	_selected_ghost_id = ""
	_selected_object_id = ""
	_move_object_id = ""
	_demolish_confirm_id = ""
	_pending_move = {}
	_area_view.set_ghosts(_ghosts)
	_sync_mini()
	refresh_list()
