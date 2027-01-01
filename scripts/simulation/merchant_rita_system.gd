extends RefCounted
## Merchant Rita visits and trade logic (spec appendix K / T.1-T.2):
## deterministic 7-day visits, seasonal stock, and the basket that
## offsets buying against selling so barter works without money.
## Numbers and wording live in data/merchant_rita.json; the main
## controller owns UI, timing and applying a confirmed trade.
## Small orders (T.3): one at a time, rotating deterministically
## by presentation count, due by the next visit, paid at 1.5x the
## sell price and outside the buyback cap.

const CONFIG_PATH := "res://data/merchant_rita.json"
const DAYS_PER_SEASON := 28

var config: Dictionary = {}
var merchant: Dictionary = {}
var visit: Dictionary = {}
var rules: Dictionary = {}
var messages: Dictionary = {}
var buy_items: Array = []
var sell_items: Array = []
var order_rows: Array = []


func load_config() -> bool:
	var file := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		push_error("リタの取引データを開けない: " + CONFIG_PATH)
		return false
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("リタの取引データの形式が正しくない")
		return false
	config = data
	merchant = data.get("merchant", {})
	visit = data.get("visit", {})
	rules = data.get("rules", {})
	messages = data.get("messages", {})
	buy_items = data.get("buy", [])
	sell_items = data.get("sell", [])
	order_rows = data.get("orders", [])
	return true


func message(key: String, fallback: String) -> String:
	return str(messages.get(key, fallback))


func starting_copper() -> int:
	return int(config.get("currency", {}).get("starting_copper", 30))


func buyback_cap() -> int:
	return int(rules.get("buyback_cap_copper_per_visit", 200))


func first_day_index() -> int:
	return int(visit.get("first_day_index", 2))


func interval_days() -> int:
	return maxi(int(visit.get("interval_days", 7)), 1)


func arrive_minute() -> int:
	return int(visit.get("arrive_minute", 540))


func leave_minute() -> int:
	return int(visit.get("leave_minute", 1080))


## Beast-trail entrance tile, same as Mira's (T.1). The controller
## shifts Rita one tile aside when Mira is standing there.
func cell() -> Vector2i:
	var tile: Array = visit.get("cell", [39, 75])
	if tile.size() != 2:
		return Vector2i(39, 75)
	return Vector2i(int(tile[0]), int(tile[1]))


## Visits are deterministic (K.5): spring day 3 (index 2), then
## every 7 days. No random missed visits.
func is_visit_day(total_day_index: int) -> bool:
	if total_day_index < first_day_index():
		return false
	return (total_day_index - first_day_index()) % interval_days() == 0


func next_visit_day(total_day_index: int) -> int:
	if total_day_index <= first_day_index():
		return first_day_index()
	var elapsed := total_day_index - first_day_index()
	var steps := int(ceil(float(elapsed) / float(interval_days())))
	return first_day_index() + steps * interval_days()


func is_present(total_day_index: int, minute_of_day: int) -> bool:
	return is_visit_day(total_day_index) \
		and minute_of_day >= arrive_minute() \
		and minute_of_day < leave_minute()


func season_index_of(total_day_index: int) -> int:
	return int(total_day_index / DAYS_PER_SEASON) % 4


## Whether a buy row is on the cart today (K.2 / T.2). Seasonal
## unlocks stay unlocked once reached, except cloth which is a
## winter-only line. Iron ore is autumn onward, or summer onward
## after two delivered orders (T.3). Wheat/beans seeds are year 2
## spring, or the first winter when Yona has moved in (J.4).
func is_available(item: Dictionary, total_day_index: int,
		orders_delivered: int, yona_resident: bool) -> bool:
	match str(item.get("available", "")):
		"", "spring_day_3":
			return total_day_index >= first_day_index()
		"summer_day_1":
			return total_day_index >= DAYS_PER_SEASON
		"autumn_day_1":
			return total_day_index >= DAYS_PER_SEASON * 2
		"winter":
			return season_index_of(total_day_index) == 3
		"autumn_or_after_2_orders":
			if total_day_index >= DAYS_PER_SEASON * 2:
				return true
			return orders_delivered >= 2 \
				and total_day_index >= DAYS_PER_SEASON
		"year2_spring_day_1_or_winter_with_yona":
			if total_day_index >= DAYS_PER_SEASON * 4:
				return true
			return yona_resident \
				and total_day_index >= DAYS_PER_SEASON * 3 \
				and total_day_index < DAYS_PER_SEASON * 4
		_:
			return false


## Stock for one visit, with the seasonal multipliers (autumn
## salt x2, winter wood x2, K.2). Only available rows are stocked.
func visit_stock(total_day_index: int, orders_delivered: int,
		yona_resident: bool) -> Dictionary:
	var seasons := ["spring", "summer", "autumn", "winter"]
	var season: String = seasons[season_index_of(total_day_index)]
	var stock: Dictionary = {}
	for item in buy_items:
		if not is_available(item, total_day_index,
				orders_delivered, yona_resident):
			continue
		var amount := int(item.get("stock", 0))
		var multipliers: Dictionary = item.get(
			"seasonal_stock_multiplier", {})
		amount *= int(multipliers.get(season, 1))
		stock[str(item.get("id", ""))] = amount
	return stock


func buy_row(item_id: String) -> Dictionary:
	for item in buy_items:
		if str(item.get("id", "")) == item_id:
			return item
	return {}


func sell_row(item_id: String) -> Dictionary:
	for item in sell_items:
		if str(item.get("id", "")) == item_id:
			return item
	return {}


## Sellable counts: sell-table items in stock, minus the reserve
## (locked) share, which never appears as a candidate (K.3).
func sellable_counts(inventory: Dictionary,
		reserve: Dictionary) -> Dictionary:
	var counts: Dictionary = {}
	for item in sell_items:
		var item_id := str(item.get("id", ""))
		var available := maxi(int(inventory.get(item_id, 0))
			- int(reserve.get(item_id, 0)), 0)
		if available > 0:
			counts[item_id] = available
	return counts


## Default merchant state. `orders` / `orders_delivered` belong to
## T.3 but are saved from now on (T.6).
func default_state() -> Dictionary:
	return {
		"orders": [],
		"orders_delivered": 0,
		"orders_presented": 0,
		"current_order": {},
		"trade_count": 0,
		"visit_count": 0,
		"current_visit_day": -1,
		"stock_remaining": {},
		"buyback_total_copper": 0,
		"eve_notice_for_day": -1,
		"arrival_notice_for_day": -1,
	}


## Fill missing fields from the default (old saves only carry
## orders/trade_count) and keep unknown fields for later stages.
func normalize_state(saved: Variant) -> Dictionary:
	var result := default_state()
	if saved is Dictionary:
		for key in saved:
			result[key] = saved[key]
	for key in ["orders_delivered", "orders_presented",
			"trade_count", "visit_count",
			"current_visit_day", "buyback_total_copper",
			"eve_notice_for_day", "arrival_notice_for_day"]:
		result[key] = int(result.get(key, default_state()[key]))
	if not result.get("orders") is Array:
		result["orders"] = []
	if not result.get("current_order") is Dictionary:
		result["current_order"] = {}
	if not result.get("stock_remaining") is Dictionary:
		result["stock_remaining"] = {}
	var stock: Dictionary = {}
	for item_id in result["stock_remaining"]:
		stock[str(item_id)] = maxi(
			int(result["stock_remaining"][item_id]), 0)
	result["stock_remaining"] = stock
	return result


## Judge one basket (T.2): buy and sell rows offset each other,
## the difference is settled in copper, and the trade is refused
## only for an empty basket, stock/inventory overruns, a money
## shortage, or the per-visit buyback cap. Pure: mutates nothing.
func evaluate_basket(buy_counts: Dictionary,
		sell_counts: Dictionary, inventory: Dictionary,
		reserve: Dictionary, money_copper: int,
		stock_remaining: Dictionary,
		buyback_total_copper: int) -> Dictionary:
	var buy_total := 0
	var sell_total := 0
	var buy_pieces := 0
	var sell_pieces := 0
	for item_id in buy_counts:
		var count := int(buy_counts[item_id])
		if count <= 0:
			continue
		var row := buy_row(str(item_id))
		if row.is_empty() or count > int(stock_remaining.get(
				str(item_id), 0)):
			return {"ok": false, "reason": "stock",
				"buy_total": 0, "sell_total": 0, "diff": 0,
				"money_after": money_copper, "shortage": 0}
		buy_total += int(row.get("price", 0)) * count
		buy_pieces += count
	var sellable := sellable_counts(inventory, reserve)
	for item_id in sell_counts:
		var count := int(sell_counts[item_id])
		if count <= 0:
			continue
		var row := sell_row(str(item_id))
		if row.is_empty() or count > int(sellable.get(
				str(item_id), 0)):
			return {"ok": false, "reason": "inventory",
				"buy_total": 0, "sell_total": 0, "diff": 0,
				"money_after": money_copper, "shortage": 0}
		sell_total += int(row.get("price", 0)) * count
		sell_pieces += count
	var diff := buy_total - sell_total
	var result := {
		"ok": true,
		"reason": "",
		"buy_total": buy_total,
		"sell_total": sell_total,
		"diff": diff,
		"money_after": money_copper - diff,
		"shortage": maxi(diff - money_copper, 0),
		"buyback_after": buyback_total_copper + sell_total,
	}
	if buy_pieces == 0 and sell_pieces == 0:
		result["ok"] = false
		result["reason"] = "empty"
	elif buyback_total_copper + sell_total > buyback_cap():
		result["ok"] = false
		result["reason"] = "cart_full"
	elif diff > money_copper:
		result["ok"] = false
		result["reason"] = "shortage"
	return result


## The order row presented nth (0-based), rotating through the
## table so reloading cannot redraw it (T.3).
func order_for_presentation(index: int) -> Dictionary:
	if order_rows.is_empty():
		return {}
	return order_rows[absi(index) % order_rows.size()]


## Copper paid for delivering an order: sell price x count x 1.5,
## rounded up (K.4 / T.3). Outside the buyback cap.
func order_reward(item_id: String, count: int) -> int:
	var row := sell_row(item_id)
	if row.is_empty():
		return 0
	var multiplier := float(rules.get("order_price_multiplier", 1.5))
	return int(ceil(float(int(row.get("price", 0)) * count)
		* multiplier))


## Build the active order presented on a visit day, due by the
## next visit (today + interval). Pure: the controller stores it.
func make_order(presentation_index: int, today: int) -> Dictionary:
	var row := order_for_presentation(presentation_index)
	if row.is_empty():
		return {}
	var item_id := str(row.get("item_id", ""))
	var count := int(row.get("count", 0))
	return {
		"item_id": item_id,
		"count": count,
		"text": str(row.get("text", "")),
		"presented_day": today,
		"deadline_day": today + interval_days(),
		"reward_copper": order_reward(item_id, count),
	}
