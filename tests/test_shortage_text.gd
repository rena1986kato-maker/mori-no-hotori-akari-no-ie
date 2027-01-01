extends SceneTree
## Controller split step 2: material-shortage text moved from
## main_controller.gd to scripts/ui/shortage_text.gd unchanged.
## Strings below are the originals from before the move.

const ShortageTextScript = preload("res://scripts/ui/shortage_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _run() -> void:
	_check(ShortageTextScript.item_name("wood") == "木材", "wood name unchanged")
	_check(ShortageTextScript.item_name("plank") == "板材", "plank name unchanged")
	_check(ShortageTextScript.item_name("old_nail") == "古い釘", "old nail name unchanged")
	_check(ShortageTextScript.item_name("unknown_item") == "unknown_item",
		"unknown item shows its id as before")

	_check(ShortageTextScript.harvest_item_for("plank") == "wood",
		"plank shortage gathers wood as before")
	_check(ShortageTextScript.harvest_item_for("stone") == "stone",
		"other shortages gather themselves as before")

	var missing := {"wood": 3, "stone": 1}
	_check(ShortageTextScript.missing_parts(missing) == PackedStringArray(["木材 3", "石 1"]),
		"missing parts unchanged and in order")
	_check(ShortageTextScript.missing_text(missing) == "材料が足りない: 木材 3、石 1",
		"missing text unchanged")
	_check(ShortageTextScript.missing_text({}) == "材料が足りない: ",
		"empty missing text unchanged")

	if failures.is_empty():
		print("Shortage text (controller split step 2) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
