extends RefCounted

const RECIPE_PATH := "res://data/recipes.json"
var _recipes: Dictionary = {}
var _recipe_order: Array[String] = []

func load_catalog() -> bool:
	var file := FileAccess.open(RECIPE_PATH, FileAccess.READ)
	if file == null:
		push_error("レシピデータを開けない: " + RECIPE_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("レシピデータの形式が正しくない")
		return false
	_recipes.clear()
	_recipe_order.clear()
	for recipe in data.get("recipes", []):
		var recipe_id := str(recipe.get("id", ""))
		_recipes[recipe_id] = recipe
		_recipe_order.append(recipe_id)
	return true

func get_recipe(recipe_id: String) -> Dictionary:
	return _recipes.get(recipe_id, {})

func get_all_recipes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for recipe_id in _recipe_order:
		result.append(_recipes[recipe_id])
	return result

func can_afford(recipe_id: String, inventory: Dictionary) -> bool:
	var recipe := get_recipe(recipe_id)
	if recipe.is_empty():
		return false
	var costs: Dictionary = recipe.get("costs", {})
	for item_id in costs:
		if int(inventory.get(item_id, 0)) < int(costs[item_id]):
			return false
	return true

func missing_materials(recipe_id: String, inventory: Dictionary) -> Dictionary:
	var missing: Dictionary = {}
	var recipe := get_recipe(recipe_id)
	for item_id in recipe.get("costs", {}):
		var deficit := int(recipe["costs"][item_id]) - int(inventory.get(item_id, 0))
		if deficit > 0:
			missing[item_id] = deficit
	return missing

func try_spend(recipe_id: String, inventory: Dictionary) -> bool:
	if not can_afford(recipe_id, inventory):
		return false
	var costs: Dictionary = get_recipe(recipe_id).get("costs", {})
	for item_id in costs:
		inventory[item_id] = int(inventory.get(item_id, 0)) - int(costs[item_id])
	return true

func craft_material(recipe_id: String, inventory: Dictionary) -> Dictionary:
	var recipe := get_recipe(recipe_id)
	if recipe.is_empty() or str(recipe.get("kind", "")) != "material":
		return {}
	if not try_spend(recipe_id, inventory):
		return {}
	var output_id := str(recipe.get("output_item", ""))
	var output_amount := int(recipe.get("output_amount", 1))
	inventory[output_id] = int(inventory.get(output_id, 0)) + output_amount
	return {"item_id": output_id, "amount": output_amount}
