extends RefCounted
## Instruction list text, extracted from main_controller.gd as
## step 11 of the controller split (2027-01-01 review). These
## are the exact row labels _refresh_harvest_order_list used to
## build inline: harvest order rows (current-order mark, urgent
## mark, target and collected counts), far-gather and
## exploration rows sharing the list, and the row button
## labels. The caller resolves the message lookups, display
## names, item names and stock counts and keeps building the
## rows and buttons, so nothing on screen changes.


static func _line(message: Callable, key: String,
		fallback: String) -> String:
	return str(message.call(key, fallback))


static func harvest_order_text(order: Dictionary,
		is_current: bool, stock: int) -> String:
	var state_prefix := "▶ " if is_current else "　"
	var urgent_prefix := "【緊急】" if bool(
		order.get("urgent", false)) else ""
	if str(order.get("kind", "normal")) == "target":
		return "%s%s%s 目標%d個（在庫%d）" % [state_prefix,
			urgent_prefix, order.get("name", "素材"),
			int(order.get("quantity", 0)), stock]
	return "%s%s%s %d/%d個" % [state_prefix, urgent_prefix,
		order.get("name", "素材"),
		int(order.get("collected", 0)),
		int(order.get("quantity", 0))]


static func area_order_text(area_message: Callable,
		exploration_message: Callable, order: Dictionary,
		display_name: String, item_name: String) -> String:
	var text := ""
	if str(order.get("kind", "")) == "explore":
		text = _line(exploration_message, "order_row",
			"探索：%s（危険度%d）") % [display_name,
			int(order.get("danger", 0))]
	else:
		text = _line(area_message, "far_gather_order_row",
			"遠出採取：%s・%s×%d") % [display_name, item_name,
			int(order.get("quantity", 0))]
	if bool(order.get("deferred", false)):
		text += "（明日に持ち越し）"
	return text


static func up_button_text() -> String:
	return "↑"


static func down_button_text() -> String:
	return "↓"


static func cancel_button_text() -> String:
	return "取消"
