extends SceneTree
## Controller split step 11: the instruction list text moved
## from main_controller.gd to scripts/ui/order_list_text.gd
## unchanged. Expected strings below are the originals from
## before the move; the message lookups here return each
## fallback.

const OrderListTextScript = preload(
	"res://scripts/ui/order_list_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(key: String, fallback: String) -> String:
	return fallback


func _run() -> void:
	# Harvest rows: current mark, urgent mark, counts.
	_check(OrderListTextScript.harvest_order_text(
		{"kind": "normal", "name": "木材", "collected": 2,
			"quantity": 5}, true, 0)
		== "▶ 木材 2/5個", "order current row unchanged")
	_check(OrderListTextScript.harvest_order_text(
		{"kind": "normal", "name": "石材", "collected": 0,
			"quantity": 3, "urgent": true}, false, 0)
		== "　【緊急】石材 0/3個", "order urgent row unchanged")
	_check(OrderListTextScript.harvest_order_text(
		{"kind": "target", "name": "枝", "quantity": 10},
		false, 4)
		== "　枝 目標10個（在庫4）", "order target row unchanged")
	_check(OrderListTextScript.harvest_order_text(
		{"kind": "target", "name": "草", "quantity": 6,
			"urgent": true}, true, 6)
		== "▶ 【緊急】草 目標6個（在庫6）",
		"order urgent target row unchanged")
	# Missing fields keep the old defaults.
	_check(OrderListTextScript.harvest_order_text({}, false, 0)
		== "　素材 0/0個", "order default row unchanged")

	# Far-gather and exploration rows sharing the list, with
	# and without the deferred note.
	_check(OrderListTextScript.area_order_text(_message,
		_message, {"kind": "gather", "quantity": 5},
		"明るい林", "木材")
		== "遠出採取：明るい林・木材×5",
		"far gather row unchanged")
	_check(OrderListTextScript.area_order_text(_message,
		_message, {"kind": "gather", "quantity": 2,
			"deferred": true}, "草原", "草")
		== "遠出採取：草原・草×2（明日に持ち越し）",
		"far gather deferred row unchanged")
	_check(OrderListTextScript.area_order_text(_message,
		_message, {"kind": "explore", "danger": 2},
		"暗い森", "")
		== "探索：暗い森（危険度2）", "explore row unchanged")
	_check(OrderListTextScript.area_order_text(_message,
		_message, {"kind": "explore", "danger": 3,
			"deferred": true}, "洞窟", "")
		== "探索：洞窟（危険度3）（明日に持ち越し）",
		"explore deferred row unchanged")

	# Row buttons.
	_check(OrderListTextScript.up_button_text() == "↑",
		"order up button unchanged")
	_check(OrderListTextScript.down_button_text() == "↓",
		"order down button unchanged")
	_check(OrderListTextScript.cancel_button_text() == "取消",
		"order cancel button unchanged")

	if failures.is_empty():
		print("Order list text (controller split step 11) "
			+ "tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
