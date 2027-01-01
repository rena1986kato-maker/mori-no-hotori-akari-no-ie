extends SceneTree
## Controller split step 4: the inventory HUD text moved from
## main_controller.gd to scripts/ui/inventory_text.gd unchanged.
## Expected strings below are the originals from before the move.

const InventoryTextScript = preload("res://scripts/ui/inventory_text.gd")

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _base_inventory() -> Dictionary:
	return {
		"wood": 12, "branch": 3, "stone": 5, "grass": 7,
		"clay": 2, "berries": 4, "plank": 1,
	}


func _run() -> void:
	# Base stock only: optional counts default to 0, no extra lines.
	var plain: String = InventoryTextScript.inventory_text(
		_base_inventory(), "所持金：銅貨30枚", [], {}, "")
	_check(plain == "在庫　木材 12　枝 3　石 5\n"
		+ "　　　草 7　粘土 2　木の実 4\n"
		+ "　　　板材 1　石材 0　松明 0　古い釘 0\n"
		+ "所持金：銅貨30枚", "base inventory text unchanged")

	# Held extras appear in the original group order; zero-held
	# trade, request and seasonal items stay hidden.
	var inventory := _base_inventory()
	inventory.merge({
		"stone_material": 6, "torch": 2, "old_nail": 3,
		"honey": 2, "salt": 0, "rope": 1, "herb": 5,
		"charcoal": 4, "lantern": 1, "gem_crystal": 0,
	})
	var trade_entries: Array = [
		{"id": "honey", "name": "はちみつ"},
		{"id": "salt", "name": "塩"},
	]
	var request_names := {
		"rope": "縄", "mushroom": "きのこ", "herb": "薬草",
	}
	var full: String = InventoryTextScript.inventory_text(
		inventory, "所持金：銅貨41枚", trade_entries, request_names,
		"ガルドの斧（研いだ）　伐採速度×1.2")
	_check(full == "在庫　木材 12　枝 3　石 5\n"
		+ "　　　草 7　粘土 2　木の実 4\n"
		+ "　　　板材 1　石材 6　松明 2　古い釘 3\n"
		+ "所持金：銅貨41枚\n"
		+ "　　　はちみつ 2\n"
		+ "　　　縄 1　薬草 5\n"
		+ "　　　炭 4　ランタン 1\n"
		+ "ガルドの斧（研いだ）　伐採速度×1.2",
		"full inventory text unchanged")

	if failures.is_empty():
		print("Inventory text (controller split step 4) tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error("Test failed: " + failure)
		quit(1)
