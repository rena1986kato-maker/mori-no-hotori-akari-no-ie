extends SceneTree
## Controller split step 9: the Rita trade panel text moved from
## main_controller.gd to scripts/ui/rita_panel_text.gd
## unchanged. Expected strings below are the originals from
## before the move; the message lookups here return each
## fallback, as the Rita and traveler systems do when their
## data files have no override.

const RitaPanelTextScript = preload(
	"res://scripts/ui/rita_panel_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(key: String, fallback: String) -> String:
	return fallback


func _content(order: Dictionary, order_owned: int,
		reply_pending: bool, sellable: Dictionary,
		evaluation: Dictionary) -> Dictionary:
	return RitaPanelTextScript.panel_content(
		_message, _message, 120, order, "板材", order_owned,
		reply_pending,
		[{"id": "salt", "name": "塩", "price": 30},
			{"id": "rope", "name": "縄", "price": 45}],
		{"salt": 2}, {"salt": 2},
		[{"id": "wood", "name": "木材", "price": 5},
			{"id": "herb", "name": "薬草", "price": 12}],
		sellable, {"wood": 3}, evaluation)


func _run() -> void:
	# Order present, reply pending, shortage: full panel.
	var order := {"text": "板材がほしい。", "item_id": "plank",
		"count": 4, "reward_copper": 90}
	var full := _content(order, 3, true,
		{"wood": 5, "herb": 1},
		{"buy_total": 60, "sell_total": 15, "diff": 45,
			"money_after": 75, "ok": false,
			"reason": "shortage", "shortage": 7})
	var full_lines: Array[String] = [
		"行商人リタとの取引", "", "所持金：銅貨120枚",
		"小さな注文", "板材がほしい。",
		"板材（所持3／必要4、納品で銅貨90枚）",
		"塩　30枚（在庫2）",
		"木材　5枚（所持5）", "薬草　12枚（所持1）",
		"籠：買う合計 60枚 − 売る合計 15枚 ＝ 差額 45枚",
		"確定後の所持金：銅貨75枚", "銅貨が7枚足りない。"]
	_check(full["lines"] == full_lines,
		"Rita full panel lines unchanged")
	_check(str(full["buy_title"]) == "買う品",
		"Rita buy title unchanged")
	_check(str(full["sell_title"]) == "売る品",
		"Rita sell title unchanged")
	_check(str(full["reply_label"])
		== "手紙の返事をリタに預ける",
		"Rita reply button unchanged")
	_check(full["buy_rows"].size() == 1,
		"Rita buy rows skip items without stock")
	_check(bool(full["buy_rows"][0]["plus_disabled"]),
		"Rita buy plus disabled at stock limit")
	_check(not bool(full["sell_rows"][0]["plus_disabled"]),
		"Rita sell plus enabled below owned count")
	_check(str(full["order_buttons"][0]["label"])
		== "注文を納品する", "Rita deliver button unchanged")
	_check(bool(full["order_buttons"][0]["disabled"]),
		"Rita deliver disabled while short")
	_check(str(full["order_buttons"][1]["label"])
		== "注文を断る", "Rita decline button unchanged")
	_check(str(full["confirm_label"]) == "取引を確定する",
		"Rita confirm button unchanged")
	_check(bool(full["confirm_disabled"]),
		"Rita confirm disabled when evaluation not ok")
	_check(str(full["close_label"]) == "閉じる",
		"Rita close button unchanged")

	# No order, nothing sellable, empty basket.
	var empty := _content({}, 0, false, {},
		{"buy_total": 0, "sell_total": 0, "diff": 0,
			"ok": false, "reason": "empty"})
	var empty_lines: Array[String] = [
		"行商人リタとの取引", "", "所持金：銅貨120枚",
		"小さな注文", "今の注文はない。",
		"塩　30枚（在庫2）", "売れる品がない。",
		"籠：買う合計 0枚 − 売る合計 0枚 ＝ 差額 0枚",
		"確定後の所持金：銅貨120枚", "籠が空だ。"]
	_check(empty["lines"] == empty_lines,
		"Rita empty panel lines unchanged")
	_check(str(empty["reply_label"]).is_empty(),
		"Rita reply button hidden without pending reply")
	_check(empty["order_buttons"].is_empty(),
		"Rita order buttons hidden without order")

	# Cart full reason and an enabled confirm.
	var cart := _content(order, 4, false, {"wood": 5},
		{"buy_total": 30, "sell_total": 0, "diff": 30,
			"money_after": 90, "ok": true,
			"reason": "cart_full"})
	_check(str(cart["reason_line"]) == "荷車がいっぱい。",
		"Rita cart full line unchanged")
	_check(not bool(cart["order_buttons"][0]["disabled"]),
		"Rita deliver enabled when owned covers order")
	_check(not bool(cart["confirm_disabled"]),
		"Rita confirm enabled when evaluation ok")

	if failures.is_empty():
		print("Rita panel text (controller split step 9) "
			+ "tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
