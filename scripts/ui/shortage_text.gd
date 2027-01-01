extends RefCounted
## Material-shortage text helpers, extracted from main_controller.gd
## as step 2 of the controller split (2027-01-01 review: one system
## at a time, no behaviour change). The item-name table used to be
## copied into three places (recipe shortage, ghost shortage); it now
## lives here only. Pure functions with no state; every string is
## unchanged from the originals.

const ITEM_NAMES := {
	"wood": "木材", "branch": "枝", "stone": "石", "grass": "草",
	"clay": "粘土", "plank": "板材", "berries": "木の実", "old_nail": "古い釘"
}


## Display name for an item id; unknown ids show as-is (as before).
static func item_name(item_id: String) -> String:
	return str(ITEM_NAMES.get(item_id, item_id))


## Item to order gathering for when this item is short. Planks are
## gathered as wood (plank = wood x1, appendix P.3).
static func harvest_item_for(item_id: String) -> String:
	return "wood" if item_id == "plank" else item_id


## "木材 3"-style parts for a missing-materials dictionary, in the
## dictionary's own order (as before).
static func missing_parts(missing: Dictionary) -> PackedStringArray:
	var parts: PackedStringArray = []
	for item_id in missing:
		parts.append("%s %d" % [item_name(str(item_id)), int(missing[item_id])])
	return parts


static func missing_text(missing: Dictionary) -> String:
	return "材料が足りない: " + "、".join(missing_parts(missing))
