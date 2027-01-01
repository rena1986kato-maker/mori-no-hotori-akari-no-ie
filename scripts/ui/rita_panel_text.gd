extends RefCounted
## Rita trade panel text, extracted from main_controller.gd as
## step 9 of the controller split (2027-01-01 review). These are
## the exact lines, basket rows and button labels
## _refresh_rita_panel used to build inline: title, greeting,
## money, the small order section, buy and sell rows with
## remaining stock / owned counts, basket totals, money after
## and the reason line. The caller resolves the message
## lookups, order, stock, sellable counts, basket counts and
## basket evaluation from the Rita system and passes them in,
## and maps each button and basket row back to its Callable,
## so nothing on screen changes. The "lines" entry keeps the
## original panel text order (buy / sell headings and buttons
## were never part of it).


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func _basket_rows(message: Callable, items: Array,
		available: Dictionary, basket: Dictionary,
		count_key: String, count_fallback: String) -> Array:
	var rows: Array = []
	for item in items:
		var item_id := str(item.get("id", ""))
		if not available.has(item_id):
			continue
		var count := int(basket.get(item_id, 0))
		var row_text := "%s　%d枚（%s）" % [
			str(item.get("name", item_id)),
			int(item.get("price", 0)),
			_line(message, count_key, count_fallback)
				% int(available[item_id])]
		rows.append({"item_id": item_id, "text": row_text,
			"count": count,
			"plus_disabled": count >= int(available[item_id])})
	return rows


static func panel_content(message: Callable,
		reply_message: Callable, money_copper: int,
		order: Dictionary, order_item_name: String,
		order_owned: int, reply_pending: bool,
		buy_items: Array, stock: Dictionary,
		basket_buy: Dictionary, sell_items: Array,
		sellable: Dictionary, basket_sell: Dictionary,
		evaluation: Dictionary) -> Dictionary:
	var lines: Array[String] = []
	var title := _line(message, "panel_title", "行商人リタとの取引")
	lines.append(title)
	var greeting := _line(message, "greeting", "")
	lines.append(greeting)
	var money_line := _line(message, "money", "所持金：銅貨%d枚") \
		% money_copper
	lines.append(money_line)
	# Small order (T.3) and letter reply (L.4) sections.
	var order_title := _line(message, "order_title", "小さな注文")
	lines.append(order_title)
	var order_lines: Array[String] = []
	var order_buttons: Array = []
	if order.is_empty():
		var none_order := _line(message, "order_none",
			"今の注文はない。")
		lines.append(none_order)
		order_lines.append(none_order)
	else:
		var order_text := str(order.get("text", ""))
		lines.append(order_text)
		order_lines.append(order_text)
		var order_line := _line(message, "order_line",
			"%s（所持%d／必要%d、納品で銅貨%d枚）") % [
			order_item_name, order_owned,
			int(order.get("count", 0)),
			int(order.get("reward_copper", 0))]
		lines.append(order_line)
		order_lines.append(order_line)
		order_buttons.append({"action": "deliver",
			"label": _line(message, "order_deliver_button",
				"注文を納品する"),
			"disabled": order_owned
				< int(order.get("count", 0))})
		order_buttons.append({"action": "decline",
			"label": _line(message, "order_decline_button",
				"注文を断る"),
			"disabled": false})
	var reply_label := ""
	if reply_pending:
		reply_label = _line(reply_message, "reply_button",
			"手紙の返事をリタに預ける")
	var buy_title := _line(message, "buy_title", "買う品")
	var buy_rows := _basket_rows(message, buy_items, stock,
		basket_buy, "stock", "在庫%d")
	for row in buy_rows:
		lines.append(str(row["text"]))
	var sell_title := _line(message, "sell_title", "売る品")
	var sell_none_line := ""
	if sellable.is_empty():
		sell_none_line = _line(message, "sell_none",
			"売れる品がない。")
		lines.append(sell_none_line)
	var sell_rows := _basket_rows(message, sell_items, sellable,
		basket_sell, "owned", "所持%d")
	for row in sell_rows:
		lines.append(str(row["text"]))
	var basket_line := _line(message, "basket",
		"籠：買う合計 %d枚 − 売る合計 %d枚 ＝ 差額 %d枚") % [
		int(evaluation.get("buy_total", 0)),
		int(evaluation.get("sell_total", 0)),
		int(evaluation.get("diff", 0))]
	lines.append(basket_line)
	var after_line := _line(message, "money_after",
		"確定後の所持金：銅貨%d枚") % int(
		evaluation.get("money_after", money_copper))
	lines.append(after_line)
	var reason_line := ""
	match str(evaluation.get("reason", "")):
		"empty":
			reason_line = _line(message, "empty_basket",
				"籠が空だ。")
		"shortage":
			reason_line = _line(message, "shortage",
				"銅貨が%d枚足りない。") % int(
				evaluation.get("shortage", 0))
		"cart_full":
			reason_line = _line(message, "cart_full",
				"荷車がいっぱい。")
	if not reason_line.is_empty():
		lines.append(reason_line)
	return {
		"lines": lines,
		"title": title,
		"greeting": greeting,
		"money_line": money_line,
		"order_title": order_title,
		"order_lines": order_lines,
		"order_buttons": order_buttons,
		"reply_label": reply_label,
		"buy_title": buy_title,
		"buy_rows": buy_rows,
		"sell_title": sell_title,
		"sell_none_line": sell_none_line,
		"sell_rows": sell_rows,
		"basket_line": basket_line,
		"after_line": after_line,
		"reason_line": reason_line,
		"confirm_label": _line(message, "confirm_button",
			"取引を確定する"),
		"confirm_disabled": not bool(
			evaluation.get("ok", false)),
		"close_label": _line(message, "close_button", "閉じる"),
	}
