extends SceneTree
## Validates the specification data (spec v1.11 appendices F-K) and its
## consistency with the existing M1-M4 recipe data / master table.

const SpecData = preload("res://scripts/data/spec_data.gd")
const CraftingSystem = preload("res://scripts/crafting/crafting_system.gd")

var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("Test failed: " + message)

func _costs(entry: Dictionary) -> Dictionary:
	return entry.get("costs", {})

func _run() -> void:
	var spec = SpecData.new()
	if not spec.load_all():
		quit(1)
		return

	# Appendix F: 15 tools, shared inventory, speed multipliers.
	var tools: Array = spec.get_section("tools").get("tools", [])
	_check(tools.size() == 15, "there should be 15 tools")
	var iron_axe := spec.get_tool("iron_axe")
	_check(int(_costs(iron_axe).get("iron_ingot", 0)) == 2, "iron axe costs 2 iron ingots")
	_check(is_equal_approx(float(iron_axe.get("speed_multiplier", 0.0)), 1.4), "iron tools are x1.4")
	_check(bool(spec.get_tool("torch").get("consumable", false)), "torch is consumable")
	var tool_rules := spec.get_rules("tools")
	_check(not bool(tool_rules.get("auto_craft", true)), "tools are not auto-crafted")
	_check(int(tool_rules.get("torch_auto_craft_stock_target", 0)) == 3, "torch auto-craft target is 3")

	# Appendix I / master table: building & furniture costs.
	var house := spec.get_building_or_furniture("vacant_house")
	_check(int(_costs(house).get("plank", 0)) == 20, "vacant house costs 20 planks")
	_check(int(_costs(house).get("stone_material", 0)) == 8, "vacant house costs 8 stone material")
	_check(int(_costs(spec.get_building_or_furniture("instrument")).get("quality_wood", 0)) == 2,
		"instrument needs 2 quality wood")
	_check(_costs(spec.get_building_or_furniture("field_plot")).is_empty(), "field plot has no material cost")

	# Consistency with existing recipes.json (same master table values).
	var crafting = CraftingSystem.new()
	_check(crafting.load_catalog(), "existing recipes should still load")
	for recipe_id in ["campfire", "grass_bed", "roof_repair", "storage_box", "stove", "bed"]:
		var recipe_costs: Dictionary = crafting.get_recipe(recipe_id).get("costs", {})
		var spec_costs := _costs(spec.get_building_or_furniture(recipe_id))
		_check(recipe_costs == spec_costs, "recipe %s matches the master table" % recipe_id)
	var plank_costs: Dictionary = crafting.get_recipe("plank").get("costs", {})
	_check(int(plank_costs.get("wood", 0)) == 1, "one wood crafts one plank")

	# Appendix J: 6 crops, days and yields.
	var crops: Array = spec.get_section("crops").get("crops", [])
	_check(crops.size() == 6, "there should be 6 crops")
	_check(int(spec.get_crop("soil_potato").get("growth_days", 0)) == 10, "soil potato takes 10 days")
	_check(int(spec.get_crop("soil_potato").get("yield", 0)) == 8, "soil potato yields 8")
	_check(int(spec.get_crop("wheat").get("growth_days", 0)) == 28, "wheat takes 28 days")
	_check(int(spec.get_crop("wheat").get("yield", 0)) == 16, "wheat yields 16")
	_check(int(spec.get_rules("crops").get("seed_bag_returned_on_harvest", 0)) == 1,
		"one seed bag returns on harvest")

	# Appendix K: Rita's prices and rules.
	var merchant := spec.get_section("merchant_rita")
	_check(int(merchant.get("currency", {}).get("starting_copper", 0)) == 30, "starting money is 30 copper")
	_check(int(spec.find_by_id("merchant_rita", "buy", "soil_potato_seed").get("price", 0)) == 10,
		"soil potato seed costs 10 copper")
	_check(int(spec.find_by_id("merchant_rita", "buy", "wheat_seed").get("price", 0)) == 30,
		"wheat seed costs 30 copper")
	_check(int(spec.find_by_id("merchant_rita", "sell", "preserved_food").get("price", 0)) == 8,
		"preserved food sells for 8 copper")
	_check(not bool(spec.get_rules("merchant_rita").get("sells_finished_tools", true)),
		"Rita does not sell finished tools")
	_check(int(spec.get_rules("merchant_rita").get("buyback_cap_copper_per_visit", 0)) == 200,
		"buyback cap is 200 copper per visit")

	# Appendix H: 8 immigrants and request amounts.
	var immigrants: Array = spec.get_section("immigrants").get("immigrants", [])
	_check(immigrants.size() == 8, "there should be 8 immigrants")
	var mira_request: Dictionary = spec.get_immigrant("mira").get("request", {}).get("items", {})
	_check(int(mira_request.get("wood", 0)) == 3 and int(mira_request.get("old_nail", 0)) == 3,
		"Mira asks for 3 wood and 3 old nails")
	_check(int(spec.get_immigrant("guren").get("request", {}).get("items", {}).get("herb", 0)) == 5,
		"Guren asks for 5 herbs")
	_check(not bool(spec.get_rules("immigrants").get("residents_leave", true)), "residents never leave")
	_check(int(spec.get_rules("immigrants").get("max_concurrent_scenarios", 0)) == 2,
		"at most 2 concurrent immigration scenarios")

	# Appendix G: travel times, snow, shortcut, return cutoff.
	_check(spec.travel_minutes(1) == 45, "distance 1 is 45 minutes one way")
	_check(spec.travel_minutes(2) == 90, "distance 2 is 90 minutes one way")
	_check(spec.travel_minutes(3) == 135, "distance 3 is 135 minutes one way")
	_check(spec.travel_minutes(2, true) == 113, "snow makes travel 1.25x")
	_check(spec.travel_minutes(2, false, true) == 60, "shortcut saves 30 minutes at distance 2")
	_check(spec.travel_minutes(1, false, true) == 45, "shortcut does not apply at distance 1")
	_check(int(spec.get_rules("areas").get("return_by_minute", 0)) == 1080, "return by 18:00")

	if _failures > 0:
		push_error("Spec data tests failed: %d" % _failures)
		quit(1)
		return
	print("Spec data (v1.11 appendices F-K) tests passed")
	quit(0)
