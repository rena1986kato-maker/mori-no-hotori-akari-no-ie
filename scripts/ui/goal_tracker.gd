extends RefCounted
## Tutorial goals (spec appendix O): the six early goals are guidance
## only. Completion is judged from the world state (a placed object /
## repaired roof / building exists), never from a separate progress
## flag, so building ahead counts as done when the goal is reached.
## Wording lives in data/tutorial.json; material costs are resolved
## from recipes.json / buildings_furniture.json (the master table).

const TUTORIAL_PATH := "res://data/tutorial.json"
const RECIPES_PATH := "res://data/recipes.json"
const BUILDINGS_PATH := "res://data/buildings_furniture.json"

var goals: Array = []
var all_done_text: String = ""
var item_names: Dictionary = {}
var help_sections: Array = []
var _recipe_costs: Dictionary = {}
var _building_costs: Dictionary = {}


static func load_config() -> Dictionary:
	return _read_json(TUTORIAL_PATH)


static func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var data = JSON.parse_string(file.get_as_text())
	return data if data is Dictionary else {}


func _init() -> void:
	var config := load_config()
	goals = config.get("goals", [])
	all_done_text = str(config.get("all_done_text", ""))
	item_names = config.get("item_names", {})
	help_sections = config.get("help", [])
	for recipe in _read_json(RECIPES_PATH).get("recipes", []):
		_recipe_costs[str(recipe.get("id", ""))] = recipe.get("costs", {})
	for item in _read_json(BUILDINGS_PATH).get("items", []):
		_building_costs[str(item.get("id", ""))] = item.get("costs", {})


## One bool per goal, from the world state alone (appendix O.1).
func evaluate(buildings: Array, objects: Array) -> Array[bool]:
	var result: Array[bool] = []
	for goal in goals:
		var check: Dictionary = goal.get("check", {})
		var key := str(check.get("key", ""))
		var done := false
		match str(check.get("type", "")):
			"object_kind":
				for object_data in objects:
					if str(object_data.get("kind", "")) == key:
						done = true
						break
			"building_kind":
				for building in buildings:
					if str(building.get("kind", "")) == key \
							or str(building.get("id", "")) == key:
						done = true
						break
				if not done:
					for object_data in objects:
						if str(object_data.get("kind", "")) == key:
							done = true
							break
			"roof_repaired":
				for building in buildings:
					if str(building.get("id", "")) == key \
							and bool(building.get("roof_repaired", false)):
						done = true
						break
		result.append(done)
	return result


## Index of the first unfinished goal, or goals.size() when all done.
func current_index(buildings: Array, objects: Array) -> int:
	var states := evaluate(buildings, objects)
	for i in states.size():
		if not states[i]:
			return i
	return goals.size()


func costs_for(goal: Dictionary) -> Dictionary:
	if goal.has("recipe_id"):
		return _recipe_costs.get(str(goal["recipe_id"]), {})
	return _building_costs.get(str(goal.get("id", "")), {})


func item_name(item_id: String) -> String:
	return str(item_names.get(item_id, item_id))
