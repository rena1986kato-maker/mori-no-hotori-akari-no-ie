extends RefCounted
## Rita's trade panel as one system (appendix K/T.1-T.3), moved
## out of main_controller.gd in the large-unit controller split
## (2027-01-02): panel construction, display refresh, the basket
## rows and their +/- buttons, the small order's deliver/decline
## buttons, the letter-reply button, and the confirm/deliver/
## decline processing all live here. Line and button wording
## still comes from rita_panel_text.gd (split step 9).
##
## The controller keeps the world state and passes it in through
## setup(): the Rita system object plus Callables for the stored
## Rita state, the inventory, reserve settings, money, presence,
## notifications, autosave, the inventory display, the status
## line, and the traveler letter reply. Nothing on screen or in
## the save changes; the basket is panel-local and discarded at
## 18:00 or on load, exactly as before.

const HudStyleScript = preload("res://scripts/ui/hud_style.gd")
const PanelWidgetsScript = preload(
	"res://scripts/ui/panel_widgets.gd")
const RitaPanelTextScript = preload(
	"res://scripts/ui/rita_panel_text.gd")

var _ctx: Dictionary = {}
var _panel: PanelContainer
var _box: VBoxContainer
var _text: String = ""
var _basket_buy: Dictionary = {}
var _basket_sell: Dictionary = {}


func setup(context: Dictionary) -> void:
	_ctx = context


func clear_basket() -> void:
	_basket_buy = {}
	_basket_sell = {}


func _rita_system():
	return _ctx["rita"]


func _state() -> Dictionary:
	if _ctx.is_empty():
		return {}
	return (_ctx["state"] as Callable).call()


func _inventory() -> Dictionary:
	return (_ctx["inventory"] as Callable).call()


func _reserve() -> Dictionary:
	return (_ctx["reserve"] as Callable).call()


func _money() -> int:
	return int((_ctx["money"] as Callable).call())


func _set_money(amount: int) -> void:
	(_ctx["set_money"] as Callable).call(amount)


func _is_present() -> bool:
	if _ctx.is_empty():
		return false
	return bool((_ctx["is_present"] as Callable).call())


func _notify(kind: String, text: String) -> void:
	(_ctx["notify"] as Callable).call(kind, text)


func _autosave(trigger: String) -> void:
	(_ctx["autosave"] as Callable).call(trigger)


func _inventory_changed() -> void:
	(_ctx["inventory_changed"] as Callable).call()


func _set_status(text: String) -> void:
	(_ctx["set_status"] as Callable).call(text)


func _traveler_message() -> Callable:
	return _ctx["traveler_message"]


func _reply_pending() -> bool:
	return bool((_ctx["reply_pending"] as Callable).call())


func build(canvas: CanvasLayer) -> void:
	_panel = PanelContainer.new()
	_panel.name = "RitaTradePanel"
	_panel.position = Vector2(420, 60)
	_panel.custom_minimum_size = Vector2(440, 600)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", HudStyleScript.panel_style())
	_panel.visible = false
	canvas.add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(412, 572)
	_panel.add_child(scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_box)


func open_panel() -> void:
	if not _is_present():
		return
	refresh()
	if is_instance_valid(_panel):
		_panel.visible = true


func close_panel() -> void:
	if is_instance_valid(_panel):
		_panel.visible = false


func is_visible() -> bool:
	return is_instance_valid(_panel) and _panel.visible


func panel_text() -> String:
	return _text


func basket() -> Dictionary:
	return {
		"buy": _basket_buy.duplicate(true),
		"sell": _basket_sell.duplicate(true),
	}


## Set one basket row, clamped to the cart stock / sellable count
## (reserve excluded). Zero removes the row.
func set_basket_buy(item_id: String, count: int) -> void:
	var stock: Dictionary = _state().get("stock_remaining", {})
	var clamped := clampi(count, 0, int(stock.get(item_id, 0)))
	if clamped <= 0:
		_basket_buy.erase(item_id)
	else:
		_basket_buy[item_id] = clamped
	refresh()


func set_basket_sell(item_id: String, count: int) -> void:
	var sellable: Dictionary = _rita_system().sellable_counts(_inventory(),
		_reserve())
	var clamped := clampi(count, 0, int(sellable.get(item_id, 0)))
	if clamped <= 0:
		_basket_sell.erase(item_id)
	else:
		_basket_sell[item_id] = clamped
	refresh()


func basket_evaluation() -> Dictionary:
	var state := _state()
	return _rita_system().evaluate_basket(_basket_buy, _basket_sell,
		_inventory(), _reserve(), _money(),
		state.get("stock_remaining", {}),
		int(state.get("buyback_total_copper", 0)))


## Confirm the basket as one atomic trade (T.2): inventory, money,
## remaining stock, buyback total and trade count move together,
## then autosave. Refused baskets change nothing.
func confirm_trade() -> bool:
	if not _is_present():
		return false
	var evaluation := basket_evaluation()
	if not bool(evaluation.get("ok", false)):
		refresh()
		return false
	var state := _state()
	var stock: Dictionary = state.get("stock_remaining", {})
	for item_id in _basket_buy:
		var count := int(_basket_buy[item_id])
		_inventory()[str(item_id)] = int(
			_inventory().get(str(item_id), 0)) + count
		stock[str(item_id)] = maxi(
			int(stock.get(str(item_id), 0)) - count, 0)
	for item_id in _basket_sell:
		var count := int(_basket_sell[item_id])
		_inventory()[str(item_id)] = maxi(
			int(_inventory().get(str(item_id), 0)) - count, 0)
	state["stock_remaining"] = stock
	state["buyback_total_copper"] = int(
		evaluation.get("buyback_after", 0))
	state["trade_count"] = int(state.get("trade_count", 0)) + 1
	_set_money(int(evaluation.get("money_after", 0)))
	_basket_buy = {}
	_basket_sell = {}
	_notify("info", _rita_system().message("trade_done",
		"リタと取引した。差額%d枚、所持金は銅貨%d枚。") % [
		int(evaluation.get("diff", 0)), _money()])
	_inventory_changed()
	refresh()
	_autosave("rita_trade")
	return true


func current_order() -> Dictionary:
	return (_state().get("current_order", {}) as Dictionary) \
		.duplicate(true)


## Deliver the small order (T.3): paid at 1.5x the sell price,
## outside the buyback cap; two deliveries bring iron ore from
## summer (K.4). Reserve stock is never taken.
func deliver_order() -> bool:
	if not _is_present():
		return false
	var state := _state()
	var order: Dictionary = state.get("current_order", {})
	if order.is_empty():
		return false
	var item_id := str(order.get("item_id", ""))
	var count := int(order.get("count", 0))
	var sellable: Dictionary = _rita_system().sellable_counts(_inventory(),
		_reserve())
	if int(sellable.get(item_id, 0)) < count:
		_set_status(_rita_system().message("order_short",
			"注文の品がまだ足りない。"))
		refresh()
		return false
	_inventory()[item_id] = maxi(
		int(_inventory().get(item_id, 0)) - count, 0)
	_set_money(_money()
		+ int(order.get("reward_copper", 0)))
	state["orders_delivered"] = int(
		state.get("orders_delivered", 0)) + 1
	state["current_order"] = {}
	_notify("info", _rita_system().message("order_delivered",
		"注文を納品した。銅貨%d枚を受け取った。")
		% int(order.get("reward_copper", 0)))
	_inventory_changed()
	refresh()
	_autosave("rita_order")
	return true


## Declining an order has no penalty; the same order may be
## presented again on a later visit (T.3).
func decline_order() -> bool:
	if not _is_present():
		return false
	var state := _state()
	if (state.get("current_order", {}) as Dictionary).is_empty():
		return false
	state["current_order"] = {}
	_notify("info", _rita_system().message("order_declined",
		"注文を断った。不利益はない。"))
	refresh()
	return true


func _add_label(text: String, size: int = 13,
		color: Color = Color("ece1c8")) -> Label:
	return PanelWidgetsScript.add_label(_box, text, size, color)


func _add_basket_row(label_text: String, count: int,
		on_minus: Callable, on_plus: Callable,
		plus_disabled: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = label_text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	HudStyleScript.style_label(label, 13)
	row.add_child(label)
	var minus := Button.new()
	minus.text = "−"
	minus.disabled = count <= 0
	HudStyleScript.style_button(minus)
	minus.pressed.connect(on_minus)
	row.add_child(minus)
	var count_label := Label.new()
	count_label.text = str(count)
	count_label.custom_minimum_size = Vector2(28, 0)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	HudStyleScript.style_label(count_label, 14, Color("f5d9a0"))
	row.add_child(count_label)
	var plus := Button.new()
	plus.text = "＋"
	plus.disabled = plus_disabled
	HudStyleScript.style_button(plus)
	plus.pressed.connect(on_plus)
	row.add_child(plus)
	_box.add_child(row)


## Trade panel (T.2): buy rows with remaining stock, sell rows
## (reserve excluded), basket totals and money after, in one view.
## Lines, rows and button labels come from rita_panel_text.gd
## (controller split step 9); this resolves the Rita system
## state and maps rows and buttons back to their Callables.
func refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var state := _state()
	var stock: Dictionary = state.get("stock_remaining", {})
	var order: Dictionary = state.get("current_order", {})
	var order_item := str(order.get("item_id", ""))
	var order_item_name := ""
	var order_owned := 0
	if not order.is_empty():
		order_item_name = str(
			_rita_system().sell_row(order_item).get("name", order_item))
		order_owned = int(_rita_system().sellable_counts(_inventory(),
			_reserve()).get(order_item, 0))
	var content := RitaPanelTextScript.panel_content(
		_rita_system().message, _traveler_message(), _money(),
		order, order_item_name, order_owned,
		_reply_pending(),
		_rita_system().buy_items, stock, _basket_buy,
		_rita_system().sell_items,
		_rita_system().sellable_counts(_inventory(),
			_reserve()),
		_basket_sell, basket_evaluation())
	_add_label(str(content["title"]), 16, Color("f5d9a0"))
	_add_label(str(content["greeting"]), 12,
		Color("b8a888"))
	_add_label(str(content["money_line"]), 14,
		Color("f5d9a0"))
	_add_label(str(content["order_title"]), 14,
		Color("b8d9a0"))
	var order_lines: Array = content["order_lines"]
	for index in order_lines.size():
		if order.is_empty():
			_add_label(str(order_lines[index]), 12,
				Color("b8a888"))
		elif index == 0:
			_add_label(str(order_lines[index]), 12)
		else:
			_add_label(str(order_lines[index]), 12,
				Color("f5d9a0"))
	for button in content["order_buttons"]:
		var order_button := Button.new()
		order_button.text = str(button["label"])
		order_button.disabled = bool(button["disabled"])
		HudStyleScript.style_button(order_button)
		if str(button["action"]) == "deliver":
			order_button.pressed.connect(deliver_order)
		else:
			order_button.pressed.connect(decline_order)
		_box.add_child(order_button)
	if not str(content["reply_label"]).is_empty():
		var reply := Button.new()
		reply.text = str(content["reply_label"])
		HudStyleScript.style_button(reply)
		reply.pressed.connect(_ctx["entrust_reply"])
		_box.add_child(reply)
	_add_label(str(content["buy_title"]), 14,
		Color("b8d9a0"))
	for row in content["buy_rows"]:
		var item_id := str(row["item_id"])
		var count := int(row["count"])
		_add_basket_row(str(row["text"]), count,
			set_basket_buy.bind(item_id, count - 1),
			set_basket_buy.bind(item_id, count + 1),
			bool(row["plus_disabled"]))
	_add_label(str(content["sell_title"]), 14,
		Color("b8d9a0"))
	if not str(content["sell_none_line"]).is_empty():
		_add_label(str(content["sell_none_line"]), 12,
			Color("b8a888"))
	for row in content["sell_rows"]:
		var item_id := str(row["item_id"])
		var count := int(row["count"])
		_add_basket_row(str(row["text"]), count,
			set_basket_sell.bind(item_id, count - 1),
			set_basket_sell.bind(item_id, count + 1),
			bool(row["plus_disabled"]))
	_add_label(str(content["basket_line"]), 14,
		Color("f5d9a0"))
	_add_label(str(content["after_line"]), 13)
	if not str(content["reason_line"]).is_empty():
		_add_label(str(content["reason_line"]), 12,
			Color("f0c8a0"))
	var confirm := Button.new()
	confirm.text = str(content["confirm_label"])
	confirm.disabled = bool(content["confirm_disabled"])
	HudStyleScript.style_button(confirm)
	confirm.pressed.connect(confirm_trade)
	_box.add_child(confirm)
	var close := Button.new()
	close.text = str(content["close_label"])
	HudStyleScript.style_button(close)
	close.pressed.connect(close_panel)
	_box.add_child(close)
	var lines: Array[String] = []
	lines.assign(content["lines"])
	_text = "\n".join(lines)
