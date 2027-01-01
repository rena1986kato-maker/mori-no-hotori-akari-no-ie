extends SceneTree
## Controller split step 12: the construction list text moved
## from main_controller.gd to scripts/ui/ghost_list_text.gd
## unchanged. Expected strings below are the originals from
## before the move; the message lookup here returns each
## fallback.

const GhostListTextScript = preload(
	"res://scripts/ui/ghost_list_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _message(key: String, fallback: String) -> String:
	return fallback


func _run() -> void:
	# Ghost rows: priority mark, name, state.
	_check(GhostListTextScript.ghost_state_text(
		{"name": "空き家", "priority": true,
			"progress_minutes": 15, "build_minutes": 30},
		true, false)
		== "★空き家（工事中 50%）", "ghost priority row unchanged")
	_check(GhostListTextScript.ghost_state_text(
		{"name": "かまど"}, false, true)
		== "　かまど（材料待ち）", "ghost waiting row unchanged")
	_check(GhostListTextScript.ghost_state_text(
		{"name": "柵"}, false, false)
		== "　柵（運搬中）", "ghost carrying row unchanged")
	# Percent is capped at 100 and missing fields keep the
	# old defaults (name 建物, build 30 minutes).
	_check(GhostListTextScript.ghost_state_text(
		{"progress_minutes": 90}, true, false)
		== "　建物（工事中 100%）", "ghost capped row unchanged")
	_check(GhostListTextScript.ghost_state_text(
		{"name": "門", "progress_minutes": 0,
			"build_minutes": 0}, true, false)
		== "　門（工事中 0%）", "ghost zero build row unchanged")

	# Empty list and selected object rows.
	_check(GhostListTextScript.empty_text(_message)
		== "工事中の設計図はない。", "ghost empty text unchanged")
	_check(GhostListTextScript.selected_object_text(
		{"name": "ベッド"}) == "ベッド",
		"ghost selected object unchanged")
	_check(GhostListTextScript.selected_object_text({})
		== "家具", "ghost selected default unchanged")

	# Row buttons.
	_check(GhostListTextScript.priority_button_text()
		== "先に作る", "ghost priority button unchanged")
	_check(GhostListTextScript.cancel_button_text() == "取消",
		"ghost cancel button unchanged")
	_check(GhostListTextScript.move_button_text() == "移動",
		"ghost move button unchanged")
	_check(GhostListTextScript.demolish_button_text(false)
		== "撤去", "ghost demolish button unchanged")
	_check(GhostListTextScript.demolish_button_text(true)
		== "撤去する", "ghost demolish confirm unchanged")

	if failures.is_empty():
		print("Ghost list text (controller split step 12) "
			+ "tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
