extends SceneTree
## Controller split step 14: the goal card and help panel
## text moved from main_controller.gd to
## scripts/ui/goal_help_text.gd unchanged. Expected strings
## below are the originals from before the move.

const GoalHelpTextScript = preload(
	"res://scripts/ui/goal_help_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	# Goal label: material counts joined, empty costs.
	_check(GoalHelpTextScript.goal_text("焚き火を作る", [
		{"name": "枝", "have": 2, "need": 5},
		{"name": "草", "have": 0, "need": 3}])
		== "目標：焚き火を作る\n枝 2/5　草 0/3",
		"goal text unchanged")
	_check(GoalHelpTextScript.goal_text("小屋を建てる", [])
		== "目標：小屋を建てる\n", "goal text empty unchanged")
	_check(GoalHelpTextScript.goal_done_text("暮らしを続けよう")
		== "目標：暮らしを続けよう", "goal done unchanged")

	# Help panel wording.
	_check(GoalHelpTextScript.help_heading()
		== "暮らしの手引き（H／Escで閉じる。時間は止まりません）",
		"help heading unchanged")
	_check(GoalHelpTextScript.help_section_title("指示の出し方")
		== "■ 指示の出し方", "help section unchanged")
	_check(GoalHelpTextScript.help_line("素材をクリックする")
		== "　素材をクリックする", "help line unchanged")
	_check(GoalHelpTextScript.goal_toggle_text()
		== "目標札を表示する", "goal toggle unchanged")

	if failures.is_empty():
		print("Goal help text (controller split step 14) "
			+ "tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
