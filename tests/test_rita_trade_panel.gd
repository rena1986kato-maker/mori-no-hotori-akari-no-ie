extends SceneTree
## Large-unit controller split (2027-01-02): Rita's trade panel
## moved as one system from main_controller.gd to
## scripts/ui/rita_trade_panel.gd. This drives the panel with a
## fake host context (stored state, inventory, money, presence)
## and the real Rita system, and pins the behaviour that must not
## change: basket clamping to stock / sellable counts, one atomic
## confirm (inventory, money, stock, trade count, autosave), the
## small order's deliver and decline, and the panel staying shut
## while Rita is away.

const RitaScript = preload(
	"res://scripts/simulation/merchant_rita_system.gd")
const RitaTradePanelScript = preload(
	"res://scripts/ui/rita_trade_panel.gd")

var failures: Array[String] = []
var _state: Dictionary = {}
var _inventory: Dictionary = {}
var _money: int = 100
var _present: bool = true
var _notifications: Array = []
var _autosaves: Array = []
var _status: String = ""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _get_state() -> Dictionary:
	return _state


func _get_inventory() -> Dictionary:
	return _inventory


func _get_reserve() -> Dictionary:
	return {}


func _get_money() -> int:
	return _money


func _set_money(amount: int) -> void:
	_money = amount


func _is_present() -> bool:
	return _present


func _notify(kind: String, text: String) -> void:
	_notifications.append([kind, text])


func _autosave(trigger: String) -> void:
	_autosaves.append(trigger)


func _inventory_changed() -> void:
	pass


func _set_status(text: String) -> void:
	_status = text


func _message(_key: String, fallback: String) -> String:
	return fallback


func _reply_pending() -> bool:
	return false


func _entrust_reply() -> bool:
	return true


func _run() -> void:
	var rita = RitaScript.new()
	_check(rita.load_config(), "merchant_rita.json loads")
	_state = {
		"stock_remaining": {"salt": 5},
		"current_order": {"text": "板材がほしい。",
			"item_id": "plank", "count": 2,
			"reward_copper": 30},
		"buyback_total_copper": 0,
		"trade_count": 0,
		"orders_delivered": 0,
	}
	_inventory = {"wood": 10, "plank": 3}
	var panel = RitaTradePanelScript.new()
	panel.setup({
		"rita": rita,
		"state": _get_state,
		"inventory": _get_inventory,
		"reserve": _get_reserve,
		"money": _get_money,
		"set_money": _set_money,
		"is_present": _is_present,
		"notify": _notify,
		"autosave": _autosave,
		"inventory_changed": _inventory_changed,
		"set_status": _set_status,
		"traveler_message": _message,
		"reply_pending": _reply_pending,
		"entrust_reply": _entrust_reply,
	})
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	panel.build(canvas)
	_check(not panel.is_visible(), "panel starts hidden")
	panel.open_panel()
	_check(panel.is_visible(), "panel opens while Rita is present")
	_check(panel.panel_text().contains("リタ"),
		"panel text names Rita")
	_check(panel.current_order().get("item_id", "") == "plank",
		"current order is the stored one")

	# Basket rows clamp to cart stock and sellable counts.
	panel.set_basket_buy("salt", 99)
	_check(int(panel.basket()["buy"].get("salt", 0)) == 5,
		"buy row clamps to remaining stock")
	panel.set_basket_buy("salt", 2)
	panel.set_basket_sell("wood", 99)
	_check(int(panel.basket()["sell"].get("wood", 0)) == 10,
		"sell row clamps to sellable count")
	panel.set_basket_sell("wood", 5)
	var evaluation: Dictionary = panel.basket_evaluation()
	_check(bool(evaluation.get("ok", false))
		and int(evaluation.get("money_after", -1)) == 95,
		"salt x2 against wood x5 leaves 95 copper")

	# Confirm moves everything together and autosaves.
	_check(panel.confirm_trade(), "confirm succeeds")
	_check(int(_inventory.get("salt", 0)) == 2
		and int(_inventory.get("wood", 0)) == 5,
		"inventory reflects the trade")
	_check(_money == 95, "money reflects the trade")
	_check(int(_state["stock_remaining"].get("salt", 0)) == 3,
		"cart stock decreases")
	_check(int(_state.get("trade_count", 0)) == 1,
		"trade count increases")
	_check(panel.basket()["buy"].is_empty()
		and panel.basket()["sell"].is_empty(),
		"basket clears after confirm")
	_check(_autosaves == ["rita_trade"],
		"trade autosaves once")

	# Small order: deliver pays the reward, decline is free.
	_check(panel.deliver_order(), "order delivery succeeds")
	_check(int(_inventory.get("plank", 0)) == 1
		and _money == 125
		and int(_state.get("orders_delivered", 0)) == 1
		and panel.current_order().is_empty(),
		"delivery consumes, pays and clears the order")
	_check(_autosaves == ["rita_trade", "rita_order"],
		"delivery autosaves")
	_state["current_order"] = {"text": "板材がほしい。",
		"item_id": "plank", "count": 9, "reward_copper": 30}
	_check(not panel.deliver_order(),
		"short order cannot be delivered")
	_check(not _status.is_empty(),
		"short order explains itself on the status line")
	_check(panel.decline_order(), "decline succeeds")
	_check(panel.current_order().is_empty() and _money == 125,
		"decline clears the order with no penalty")
	_check(not panel.decline_order(),
		"declining with no order does nothing")

	# Away from the cart the panel stays shut and trades refuse.
	panel.close_panel()
	_present = false
	panel.open_panel()
	_check(not panel.is_visible(),
		"panel does not open while Rita is away")
	panel.set_basket_buy("salt", 1)
	_check(not panel.confirm_trade(),
		"trade refuses while Rita is away")
	panel.clear_basket()
	_check(panel.basket()["buy"].is_empty(),
		"clear_basket empties the basket")

	if failures.is_empty():
		print("Rita trade panel (large-unit split) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
