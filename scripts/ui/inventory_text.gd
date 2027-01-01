extends RefCounted
## Inventory HUD text, extracted from main_controller.gd as step 4
## of the controller split (2027-01-01 review). This is the exact
## text _refresh_inventory used to build inline: the base stock
## lines, the money line, then the trade / request / seasonal
## groups (only items actually held, in the original order), and
## the sharpened-axe line when present. The caller resolves the
## money and axe lines and the request item names from their
## systems and passes them in, so nothing on screen changes.

const REQUEST_ITEM_IDS: Array[String] = ["rope", "mushroom", "herb"]
const SEASONAL_ITEMS: Array = [
	["preserved_food", "保存食"],
	["winter_clothes", "冬服"], ["charcoal", "炭"],
	["iron_ingot", "鉄インゴット"], ["lantern", "ランタン"],
	["monster_material", "魔物の素材"],
	["gem_crystal", "宝石・水晶"],
]


static func inventory_text(inventory: Dictionary, money_line: String,
		trade_entries: Array, request_names: Dictionary,
		axe_line: String) -> String:
	var text := "在庫　木材 %d　枝 %d　石 %d\n　　　草 %d　粘土 %d　木の実 %d\n　　　板材 %d　石材 %d　松明 %d　古い釘 %d" % [
		inventory["wood"], inventory["branch"], inventory["stone"],
		inventory["grass"], inventory["clay"], inventory["berries"],
		inventory["plank"],
		int(inventory.get("stone_material", 0)),
		int(inventory.get("torch", 0)), int(inventory.get("old_nail", 0))
	]
	text += "\n" + money_line
	var trade_parts: Array[String] = []
	for entry in trade_entries:
		var trade_id := str(entry.get("id", ""))
		var held := int(inventory.get(trade_id, 0))
		if held >= 1:
			trade_parts.append("%s %d" % [
				str(entry.get("name", trade_id)), held])
	if not trade_parts.is_empty():
		text += "\n　　　" + "　".join(trade_parts)
	var request_parts: Array[String] = []
	for request_id in REQUEST_ITEM_IDS:
		var held_count := int(inventory.get(request_id, 0))
		if held_count >= 1:
			request_parts.append("%s %d" % [
				str(request_names.get(request_id, request_id)),
				held_count])
	if not request_parts.is_empty():
		text += "\n　　　" + "　".join(request_parts)
	var seasonal_parts: Array[String] = []
	for seasonal in SEASONAL_ITEMS:
		var held_seasonal := int(inventory.get(seasonal[0], 0))
		if held_seasonal >= 1:
			seasonal_parts.append("%s %d" % [seasonal[1], held_seasonal])
	if not seasonal_parts.is_empty():
		text += "\n　　　" + "　".join(seasonal_parts)
	if not axe_line.is_empty():
		text += "\n" + axe_line
	return text
