extends SceneTree
## Controller split step 10: the map panel text moved from
## main_controller.gd to scripts/ui/map_panel_text.gd
## unchanged. Expected strings below are the originals from
## before the move; the area message lookup here returns each
## fallback, and the exploration lookup overrides the deferred
## reasons as data/exploration.json does.

const MapPanelTextScript = preload(
	"res://scripts/ui/map_panel_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _area_message(key: String, fallback: String) -> String:
	return fallback


func _exploration_message(key: String,
		fallback: String) -> String:
	var overrides := {
		"deferred_omen":
			"襲撃の予兆があるため、探索は明日に持ち越す。",
		"deferred_storm": "嵐のため、探索は明日に持ち越す。",
	}
	return str(overrides.get(key, fallback))


func _order_row(order: Dictionary) -> String:
	return MapPanelTextScript.order_row_text(_area_message,
		_exploration_message, order, "暗い森", "木材")


func _run() -> void:
	# Node labels: only the selected field gets the mark.
	_check(MapPanelTextScript.node_label("明るい林", false)
		== "明るい林", "map node label unchanged")
	_check(MapPanelTextScript.node_label("明るい林", true)
		== "★明るい林", "map selected node label unchanged")

	# Signpost frontier actions: survey, and anything else is
	# the visit wording, as before.
	_check(MapPanelTextScript.frontier_action_text(
		_area_message, "survey", "拠点", "？")
		== "道標：拠点 → ？：道を調べる",
		"map survey action unchanged")
	_check(MapPanelTextScript.frontier_action_text(
		_area_message, "visit", "明るい林", "草原")
		== "道標：明るい林 → 草原：行ってみる",
		"map visit action unchanged")

	# Far gathering, with and without the danger note.
	_check(MapPanelTextScript.far_gather_text(_area_message,
		"明るい林", "木材", 4, false)
		== "明るい林で木材を採る（残り4）",
		"map far gather unchanged")
	_check(MapPanelTextScript.far_gather_text(_area_message,
		"暗い森", "木材", 2, true)
		== "暗い森で木材を採る（残り2）"
			+ "（危険：灯りがないとゆっくり）",
		"map far gather danger note unchanged")

	# Exploration button, with and without missing preparation.
	_check(MapPanelTextScript.explore_text(
		_exploration_message, "暗い森", 2, [], "")
		== "暗い森を探索する（危険度2）",
		"map explore button unchanged")
	_check(MapPanelTextScript.explore_text(
		_exploration_message, "洞窟", 3, ["light"], "明かり")
		== "洞窟を探索する（危険度3）（足りない備え：明かり）",
		"map explore missing note unchanged")

	# Queued area orders: survey, visit, exploration and far
	# gathering rows.
	_check(_order_row({"kind": "survey"})
		== "指示中：道を調べる", "map survey order row unchanged")
	_check(_order_row({"kind": "visit"})
		== "指示中：行ってみる", "map visit order row unchanged")
	_check(_order_row({"kind": "explore", "danger": 2})
		== "指示中：探索：暗い森（危険度2）",
		"map explore order row unchanged")
	_check(_order_row({"kind": "gather", "quantity": 5})
		== "指示中：遠出採取：暗い森・木材×5",
		"map gather order row unchanged")

	# Deferred orders: the exploration wording wins for its
	# reasons, and an unknown reason falls back to the area
	# evening wording, as before.
	_check(_order_row({"kind": "visit", "deferred": true})
		== "指示中：行ってみる"
			+ "18:00までに戻れないため、明日に持ち越す。",
		"map deferred evening row unchanged")
	_check(_order_row({"kind": "explore", "danger": 1,
			"deferred": true, "deferred_reason": "omen"})
		== "指示中：探索：暗い森（危険度1）"
			+ "襲撃の予兆があるため、探索は明日に持ち越す。",
		"map deferred omen row unchanged")
	_check(_order_row({"kind": "explore", "danger": 1,
			"deferred": true, "deferred_reason": "storm"})
		== "指示中：探索：暗い森（危険度1）"
			+ "嵐のため、探索は明日に持ち越す。",
		"map deferred storm row unchanged")

	if failures.is_empty():
		print("Map panel text (controller split step 10) "
			+ "tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
