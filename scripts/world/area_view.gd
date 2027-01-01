extends Node2D

signal state_changed

const LAYOUT_PATH := "res://data/initial_area.json"
const RESOURCE_PATH := "res://data/initial_resources.json"
const BUILDING_PATH := "res://data/initial_buildings.json"
const RESOURCE_MARKER_SCRIPT := preload("res://scripts/world/resource_marker.gd")
const PLACEABLE_MARKER_SCRIPT := preload("res://scripts/world/placeable_marker.gd")
const PREVIEW_SCRIPT := preload("res://scripts/world/placement_preview.gd")
const GHOST_MARKER_SCRIPT := preload("res://scripts/world/ghost_marker.gd")
const ConstructionSystem = preload("res://scripts/construction/construction_system.gd")
const AMBIENT_SCRIPT := preload("res://scripts/world/ambient_overlay.gd")

var tile_size: int = 32
var map_width: int = 0
var map_height: int = 0
var _tile_types: Array[String] = []
var _astar := AStarGrid2D.new()
var _resources: Array[Dictionary] = []
var _resources_by_id: Dictionary = {}
var _blocked_resource_cells: Dictionary = {}
var _resource_cells: Dictionary = {}
var _buildings: Array[Dictionary] = []
var _objects: Array[Dictionary] = []
var _markers: Dictionary = {}
var _object_layer: Node2D
var _preview: Node2D
# Blueprint ghosts (appendix Q): mirrored from the main controller
# for drawing, reserved tiles and walkability.
var _ghosts: Array[Dictionary] = []
var _ghost_layer: Node2D
var _construction = ConstructionSystem.new()

# 地面テクスチャの色調（暗い色 → 明るい色）。タイルごとに手続き生成する。
const TILE_PALETTES := {
	"meadow": [Color("64824c"), Color("7a9557")],
	"forest": [Color("46643f"), Color("58764b")],
	"dark_forest": [Color("2c4631"), Color("3c5a3d")],
	"rock": [Color("63645c"), Color("8b8c80")],
	"river": [Color("38657c"), Color("54879c")],
	"shallow": [Color("6d97a3"), Color("93b8b4")],
	"path": [Color("8a7150"), Color("a98d63")],
}
const TILE_VARIANTS := 6

func _ready() -> void:
	_load_layout()
	_load_resources()
	_load_buildings()
	_build_tile_map()
	_build_navigation()
	_build_resource_markers()
	_build_object_markers()
	_build_ghost_layer()
	_build_placement_preview()
	_construction.load_config()

func _load_layout() -> void:
	var file := FileAccess.open(LAYOUT_PATH, FileAccess.READ)
	if file == null:
		push_error("初期エリアデータを開けない: " + LAYOUT_PATH)
		return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("初期エリアデータの形式が正しくない")
		return
	tile_size = int(data.get("tile_size", 32))
	map_width = int(data.get("width", 80))
	map_height = int(data.get("height", 80))
	_tile_types.resize(map_width * map_height)
	_tile_types.fill("meadow")
	for zone in data.get("zones", []):
		var rect: Array = zone.get("rect", [])
		if rect.size() != 4:
			continue
		var zone_type := str(zone.get("type", "meadow"))
		for y in range(int(rect[1]), int(rect[1]) + int(rect[3])):
			for x in range(int(rect[0]), int(rect[0]) + int(rect[2])):
				if is_tile_in_bounds(Vector2i(x, y)):
					_tile_types[y * map_width + x] = zone_type

func _load_resources() -> void:
	var file := FileAccess.open(RESOURCE_PATH, FileAccess.READ)
	if file == null:
		push_error("初期資源データを開けない: " + RESOURCE_PATH)
		return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("初期資源データの形式が正しくない")
		return
	for source_data in data.get("resources", []):
		var resource: Dictionary = source_data.duplicate(true)
		var tile: Array = resource.get("tile", [])
		if tile.size() != 2:
			continue
		resource["amount"] = int(resource.get("amount", 0))
		_resources.append(resource)
		_resources_by_id[str(resource.get("id", ""))] = resource
		var cell := Vector2i(int(tile[0]), int(tile[1]))
		if resource["amount"] > 0:
			_resource_cells[cell] = str(resource.get("id", ""))
		if bool(resource.get("blocks_movement", false)) and resource["amount"] > 0:
			_blocked_resource_cells[cell] = true

func _load_buildings() -> void:
	var file := FileAccess.open(BUILDING_PATH, FileAccess.READ)
	if file == null:
		push_error("初期建物データを開けない: " + BUILDING_PATH)
		return
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("初期建物データの形式が正しくない")
		return
	for building_data in data.get("buildings", []):
		var building: Dictionary = building_data.duplicate(true)
		_buildings.append(building)

func _visual_tile_type(cell: Vector2i) -> String:
	# 小屋前から川へ、川の南から獣道へ続く踏み固められた土の小道（見た目のみ）
	if cell.x >= 37 and cell.x <= 41 and cell.y >= 32 and cell.y <= 33:
		return "path"
	if cell.x == 39 and cell.y >= 34 and cell.y <= 38:
		return "path"
	if cell.y >= 43:
		var trail_x := 40 + int(round(sin(float(cell.y) * 0.32) * 1.6))
		if cell.x == trail_x:
			return "path"
	return _tile_types[cell.y * map_width + cell.x]

func _build_tile_map() -> void:
	var tile_set := TileSet.new()
	tile_set.tile_size = Vector2i(tile_size, tile_size)
	var source_ids: Dictionary = {}
	var next_source_id := 0
	for tile_type in TILE_PALETTES:
		var image := _make_tile_atlas(tile_type)
		var source := TileSetAtlasSource.new()
		source.texture = ImageTexture.create_from_image(image)
		source.texture_region_size = Vector2i(tile_size, tile_size)
		for variant in range(TILE_VARIANTS):
			source.create_tile(Vector2i(variant, 0))
		tile_set.add_source(source, next_source_id)
		source_ids[tile_type] = next_source_id
		next_source_id += 1
	var layer := TileMapLayer.new()
	layer.name = "GroundLayer"
	layer.tile_set = tile_set
	layer.z_index = -10
	add_child(layer)
	for y in range(map_height):
		for x in range(map_width):
			var tile_type := _visual_tile_type(Vector2i(x, y))
			var variant := absi((x * 73856093) ^ (y * 19349663)) % TILE_VARIANTS
			layer.set_cell(Vector2i(x, y), int(source_ids.get(tile_type, source_ids["meadow"])), Vector2i(variant, 0))
	var ambient := Node2D.new()
	ambient.name = "AmbientOverlay"
	ambient.set_script(AMBIENT_SCRIPT)
	ambient.z_index = -5
	add_child(ambient)
	ambient.setup(_tile_types, map_width, map_height, tile_size)

func _make_tile_atlas(tile_type: String) -> Image:
	# 1タイル分の質感をピクセル単位で手続き生成し、バリエーションを横に並べる
	var palette: Array = TILE_PALETTES[tile_type]
	var dark: Color = palette[0]
	var light: Color = palette[1]
	var image := Image.create(tile_size * TILE_VARIANTS, tile_size, false, Image.FORMAT_RGBA8)
	for variant in range(TILE_VARIANTS):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(tile_type) + variant * 7919
		var ox := variant * tile_size
		for py in range(tile_size):
			for px in range(tile_size):
				# なめらかな色ムラ＋細かい粒子感
				var wave := 0.5 + 0.5 * sin(float(px) * 0.35 + float(variant) * 2.1) * cos(float(py) * 0.3 - float(variant))
				var grain := rng.randf_range(-0.045, 0.045)
				var c := dark.lerp(light, clampf(wave * 0.55 + grain + 0.22, 0.0, 1.0))
				image.set_pixel(ox + px, py, c)
		_decorate_tile(image, ox, tile_type, rng)
	return image

func _px(image: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
		image.set_pixel(x, y, color)

func _decorate_tile(image: Image, ox: int, tile_type: String, rng: RandomNumberGenerator) -> void:
	match tile_type:
		"meadow", "forest", "dark_forest":
			var blade_count := 15 if tile_type == "meadow" else 11
			for i in range(blade_count):
				var bx := ox + rng.randi_range(1, tile_size - 2)
				var by := rng.randi_range(6, tile_size - 1)
				var h := rng.randi_range(3, 6)
				var lean := rng.randi_range(-1, 1)
				var col: Color = Color("86a95c") if tile_type == "meadow" else Color("4c7048")
				if rng.randf() < 0.4:
					col = col.darkened(0.25)
				for j in range(h):
					_px(image, bx + (lean * j) / maxi(h, 1), by - j, col)
			# 落ち葉と小石
			for i in range(5):
				var lx := ox + rng.randi_range(2, tile_size - 3)
				var ly := rng.randi_range(2, tile_size - 3)
				var leaf: Color = [Color("a8843f"), Color("96703a"), Color("7d8a4a")][rng.randi_range(0, 2)]
				_px(image, lx, ly, leaf)
				_px(image, lx + 1, ly, leaf.darkened(0.15))
			for i in range(3):
				var sx := ox + rng.randi_range(2, tile_size - 3)
				var sy := rng.randi_range(2, tile_size - 3)
				_px(image, sx, sy, Color("9a9a8e"))
				_px(image, sx + 1, sy, Color("7e7e72"))
		"rock":
			# 岩肌のひびと苔
			for i in range(4):
				var cx := ox + rng.randi_range(2, tile_size - 8)
				var cy := rng.randi_range(2, tile_size - 3)
				for j in range(rng.randi_range(4, 8)):
					_px(image, cx + j, cy + (j / 3), Color("4e4f47"))
			for i in range(6):
				_px(image, ox + rng.randi_range(1, tile_size - 2), rng.randi_range(1, tile_size - 2), Color("5f7350"))
		"river", "shallow":
			# 水面の筋と反射
			for i in range(4):
				var wy := rng.randi_range(2, tile_size - 3)
				var wx := ox + rng.randi_range(0, tile_size - 10)
				var len := rng.randi_range(4, 9)
				var col: Color = Color(0.82, 0.92, 0.95, 0.45) if tile_type == "river" else Color(0.9, 0.96, 0.94, 0.5)
				for j in range(len):
					_px(image, wx + j, wy, col)
			if tile_type == "shallow":
				for i in range(10):
					_px(image, ox + rng.randi_range(1, tile_size - 2), rng.randi_range(1, tile_size - 2), Color("b3a37e"))
		"path":
			# 踏み固められた土：小石と轍のような暗い筋
			for i in range(14):
				var sx := ox + rng.randi_range(1, tile_size - 3)
				var sy := rng.randi_range(1, tile_size - 2)
				_px(image, sx, sy, Color("b7a583"))
				_px(image, sx + 1, sy, Color("8f7a58"))
			for i in range(5):
				var gx := ox + rng.randi_range(1, tile_size - 2)
				_px(image, gx, rng.randi_range(1, tile_size - 2), Color("6f8a4e"))

func _build_navigation() -> void:
	_astar.region = Rect2i(Vector2i.ZERO, Vector2i(map_width, map_height))
	_astar.cell_size = Vector2(tile_size, tile_size)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	_astar.update()
	for y in range(map_height):
		for x in range(map_width):
			var cell := Vector2i(x, y)
			_astar.set_point_solid(cell, not is_tile_walkable(cell))

func _build_resource_markers() -> void:
	var marker_layer := Node2D.new()
	marker_layer.name = "ResourceMarkers"
	marker_layer.z_index = 1
	add_child(marker_layer)
	for resource in _resources:
		var marker := Node2D.new()
		marker.set_script(RESOURCE_MARKER_SCRIPT)
		var tile: Array = resource["tile"]
		marker.position = tile_center(Vector2i(int(tile[0]), int(tile[1])))
		marker.set("tile_type", _tile_types[int(tile[1]) * map_width + int(tile[0])])
		marker.configure(resource, tile_size)
		marker_layer.add_child(marker)
		_markers[str(resource["id"])] = marker

func _build_object_markers() -> void:
	var marker_layer := Node2D.new()
	marker_layer.name = "ObjectMarkers"
	marker_layer.z_index = 2
	add_child(marker_layer)
	_object_layer = marker_layer
	for building in _buildings:
		_add_object_marker(marker_layer, building)
	for object_data in _objects:
		_add_object_marker(marker_layer, object_data)

func _add_object_marker(marker_layer: Node2D, data: Dictionary) -> void:
	var marker := Node2D.new()
	marker.name = str(data.get("id", "Object"))
	marker.set_script(PLACEABLE_MARKER_SCRIPT)
	var anchor: Array = data.get("anchor", [0, 0])
	marker.position = Vector2(int(anchor[0]), int(anchor[1])) * tile_size
	marker.configure(data, tile_size)
	marker_layer.add_child(marker)
	_markers[str(data.get("id", ""))] = marker

func _build_placement_preview() -> void:
	_preview = Node2D.new()
	_preview.name = "PlacementPreview"
	_preview.set_script(PREVIEW_SCRIPT)
	_preview.tile_size = tile_size
	_preview.z_index = 3
	add_child(_preview)

func is_tile_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map_width and cell.y < map_height

func _base_tile_walkable(cell: Vector2i) -> bool:
	if not is_tile_in_bounds(cell):
		return false
	var tile_type: String = _tile_types[cell.y * map_width + cell.x]
	return tile_type != "river" and tile_type != "rock"

func _room_wall_blocks(building: Dictionary, cell: Vector2i) -> bool:
	var anchor_data: Array = building.get("anchor", [])
	var size_data: Array = building.get("footprint", [])
	if anchor_data.size() != 2 or size_data.size() != 2:
		return false
	var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
	var size := Vector2i(int(size_data[0]), int(size_data[1]))
	if cell.x < anchor.x or cell.y < anchor.y or cell.x >= anchor.x + size.x or cell.y >= anchor.y + size.y:
		return false
	if not bool(building.get("is_room", false)):
		return true
	var door := Vector2i(anchor.x + floori(float(size.x) / 2.0), anchor.y + size.y - 1)
	if cell == door:
		return false
	return cell.x == anchor.x or cell.y == anchor.y or cell.x == anchor.x + size.x - 1 or cell.y == anchor.y + size.y - 1

func _building_blocks(cell: Vector2i, ignore_object_id: String = "") -> bool:
	for building in _buildings:
		if _room_wall_blocks(building, cell):
			return true
	for object_data in _objects:
		if str(object_data.get("id", "")) == ignore_object_id:
			continue
		if str(object_data.get("kind", "")) == "gate":
			continue
		var anchor_data: Array = object_data.get("anchor", [])
		var size_data: Array = object_data.get("footprint", [])
		if anchor_data.size() != 2 or size_data.size() != 2:
			continue
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		if cell.x >= anchor.x and cell.y >= anchor.y and cell.x < anchor.x + size.x and cell.y < anchor.y + size.y:
			return true
	return false


## Whether a cell lies inside one placed object's footprint; used
## when moving that object so its own tiles do not block it (Q.6).
func _cell_in_object(cell: Vector2i, object_id: String) -> bool:
	if object_id.is_empty():
		return false
	for object_data in _objects:
		if str(object_data.get("id", "")) != object_id:
			continue
		var anchor_data: Array = object_data.get("anchor", [])
		var size_data: Array = object_data.get("footprint", [])
		if anchor_data.size() != 2 or size_data.size() != 2:
			return false
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		return cell.x >= anchor.x and cell.y >= anchor.y \
			and cell.x < anchor.x + size.x and cell.y < anchor.y + size.y
	return false

func is_tile_walkable(cell: Vector2i) -> bool:
	if not _base_tile_walkable(cell):
		return false
	if _blocked_resource_cells.has(cell) or _building_blocks(cell):
		return false
	if _ghost_blocks(cell):
		return false
	return true


func _ghost_blocks(cell: Vector2i) -> bool:
	for ghost in _ghosts:
		if str(ghost.get("kind", "")) == "repair":
			continue
		if cell in ConstructionSystem.footprint_cells(ghost):
			return true
	return false

func is_indoor(cell: Vector2i) -> bool:
	for building in _buildings:
		if not bool(building.get("is_room", false)):
			continue
		var anchor_data: Array = building.get("anchor", [])
		var size_data: Array = building.get("footprint", [])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		if cell.x > anchor.x and cell.y > anchor.y and cell.x < anchor.x + size.x - 1 and cell.y < anchor.y + size.y - 1:
			return true
	return false

func is_sheltered(cell: Vector2i) -> bool:
	for building in _buildings:
		if not bool(building.get("is_room", false)) or not bool(building.get("roof_repaired", false)):
			continue
		var anchor_data: Array = building.get("anchor", [])
		var size_data: Array = building.get("footprint", [])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		if cell.x > anchor.x and cell.y > anchor.y and cell.x < anchor.x + size.x - 1 and cell.y < anchor.y + size.y - 1:
			return true
	return false

func world_to_tile(world_position: Vector2) -> Vector2i:
	return Vector2i(floori(world_position.x / tile_size), floori(world_position.y / tile_size))

func tile_center(cell: Vector2i) -> Vector2:
	return Vector2(cell) * tile_size + Vector2.ONE * (tile_size * 0.5)

func find_path(start: Vector2i, target: Vector2i) -> Array[Vector2i]:
	if not is_tile_walkable(start) or not is_tile_walkable(target):
		return []
	var result: Array[Vector2i] = []
	for cell in _astar.get_id_path(start, target):
		result.append(cell)
	return result

func get_resource_at(local_position: Vector2) -> Dictionary:
	var closest: Dictionary = {}
	var closest_distance := 23.0
	for resource in _resources:
		if int(resource.get("amount", 0)) <= 0:
			continue
		var tile: Array = resource["tile"]
		var center := tile_center(Vector2i(int(tile[0]), int(tile[1])))
		var distance := center.distance_to(local_position)
		if distance <= closest_distance:
			closest = resource
			closest_distance = distance
	return closest

## Resources whose centre lies in `rect` (local coordinates), with
## amount left. Used by range-drag orders (appendix P.2).
func get_resources_in_rect(rect: Rect2) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for resource in _resources:
		if int(resource.get("amount", 0)) <= 0:
			continue
		var tile: Array = resource["tile"]
		var center := tile_center(Vector2i(int(tile[0]), int(tile[1])))
		if rect.has_point(center):
			result.append(resource.duplicate(true))
	return result

func get_resource_work_tile(resource_id: String, start: Vector2i) -> Vector2i:
	if not _resources_by_id.has(resource_id):
		return Vector2i(-1, -1)
	var resource: Dictionary = _resources_by_id[resource_id]
	var tile: Array = resource["tile"]
	var resource_cell := Vector2i(int(tile[0]), int(tile[1]))
	if is_tile_walkable(resource_cell):
		return resource_cell
	for radius in range(1, maxi(map_width, map_height)):
		var candidates: Array[Vector2i] = []
		for y in range(maxi(0, resource_cell.y - radius), mini(map_height, resource_cell.y + radius + 1)):
			for x in range(maxi(0, resource_cell.x - radius), mini(map_width, resource_cell.x + radius + 1)):
				if maxi(absi(x - resource_cell.x), absi(y - resource_cell.y)) != radius:
					continue
				var candidate := Vector2i(x, y)
				if is_tile_walkable(candidate) and not find_path(start, candidate).is_empty():
					candidates.append(candidate)
		if not candidates.is_empty():
			candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return a.distance_squared_to(start) < b.distance_squared_to(start)
			)
			return candidates[0]
	return Vector2i(-1, -1)

func get_resource_remaining(resource_id: String) -> int:
	if not _resources_by_id.has(resource_id):
		return 0
	return int(_resources_by_id[resource_id].get("amount", 0))

func get_resource_by_id(resource_id: String) -> Dictionary:
	if not _resources_by_id.has(resource_id):
		return {}
	return _resources_by_id[resource_id].duplicate(true)

func get_available_resource_ids(item_id: String) -> Array[String]:
	var result: Array[String] = []
	for resource in _resources:
		if str(resource.get("item_id", "")) == item_id and int(resource.get("amount", 0)) > 0:
			result.append(str(resource.get("id", "")))
	return result

func harvest_one(resource_id: String, day_index: int = 0) -> Dictionary:
	if not _resources_by_id.has(resource_id):
		return {}
	var resource: Dictionary = _resources_by_id[resource_id]
	var remaining := int(resource.get("amount", 0))
	if remaining <= 0:
		return {}
	remaining -= 1
	resource["amount"] = remaining
	var marker: Node2D = _markers.get(resource_id)
	if is_instance_valid(marker):
		marker.update_amount(remaining)
	if remaining == 0:
		var tile: Array = resource["tile"]
		var cell := Vector2i(int(tile[0]), int(tile[1]))
		# One-off pickups (old nails, appendix S.2) never respawn on
		# their own; the scenario replenishes them when needed.
		resource["respawn_at_day"] = -1 if bool(resource.get("no_respawn", false)) \
			else day_index + int(resource.get("respawn_days", 0))
		_resource_cells.erase(cell)
		_blocked_resource_cells.erase(cell)
		_astar.set_point_solid(cell, _building_blocks(cell))
	state_changed.emit()
	return {"item_id": str(resource.get("item_id", "")), "name": str(resource.get("name", "")), "amount": 1, "remaining": remaining}

## Total unharvested amount of one item across all its spots.
func total_resource_amount(item_id: String) -> int:
	var total := 0
	for resource in _resources:
		if str(resource.get("item_id", "")) == item_id:
			total += int(resource.get("amount", 0))
	return total


## Put `count` of an item back onto its (depleted) spots, up to each
## spot's max_amount. Used for the old-nail replenishment (S.2).
## Returns how many were actually added.
func add_resource_amount(item_id: String, count: int) -> int:
	var added := 0
	for resource in _resources:
		if added >= count:
			break
		if str(resource.get("item_id", "")) != item_id:
			continue
		var amount := int(resource.get("amount", 0))
		var room := int(resource.get("max_amount", amount)) - amount
		if room <= 0:
			continue
		var put := mini(room, count - added)
		resource["amount"] = amount + put
		resource["respawn_at_day"] = -1
		var tile: Array = resource["tile"]
		_resource_cells[Vector2i(int(tile[0]), int(tile[1]))] = \
			str(resource.get("id", ""))
		var marker: Node2D = _markers.get(str(resource.get("id", "")))
		if is_instance_valid(marker):
			marker.update_amount(amount + put)
		added += put
	if added > 0:
		state_changed.emit()
	return added


func get_building_at(local_position: Vector2) -> Dictionary:
	var cell := world_to_tile(local_position)
	for building in _buildings:
		var anchor_data: Array = building.get("anchor", [])
		var size_data: Array = building.get("footprint", [])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		if cell.x >= anchor.x and cell.y >= anchor.y and cell.x < anchor.x + size.x and cell.y < anchor.y + size.y:
			return building
	return {}

func repair_roof(building_id: String) -> bool:
	for building in _buildings:
		if str(building.get("id", "")) == building_id and not bool(building.get("roof_repaired", false)):
			building["roof_repaired"] = true
			var marker: Node2D = _markers.get(building_id)
			if is_instance_valid(marker):
				marker.update_data("roof_repaired", true)
			state_changed.emit()
			return true
	return false

## Why a blueprint cannot go here, as one short line (Q.1), or ""
## when it can. Reserved tiles of existing ghosts (footprint plus
## work tile) reject overlaps; `ignore_ghost_id` lets a finishing
## ghost complete on its own reserved tiles.
func placement_reason(recipe: Dictionary, anchor: Vector2i, ignore_ghost_id: String = "", ignore_object_id: String = "") -> String:
	var size_data: Array = recipe.get("footprint", [])
	if size_data.size() != 2:
		return _construction.message("reason_occupied", "そこにはもう何かある。")
	var size := Vector2i(int(size_data[0]), int(size_data[1]))
	if size.x <= 0 or size.y <= 0:
		return _construction.message("reason_occupied", "そこにはもう何かある。")
	var kind := str(recipe.get("object_kind", ""))
	var work_tile := Vector2i(-1, -1)
	if kind in _construction.work_tile_kinds:
		work_tile = Vector2i(anchor.x + floori(float(size.x) / 2.0), anchor.y + size.y)
	for y in range(anchor.y, anchor.y + size.y):
		for x in range(anchor.x, anchor.x + size.x):
			var cell := Vector2i(x, y)
			if not is_tile_in_bounds(cell):
				return _construction.message("reason_out_of_bounds", "そこは世界の外だ。")
			var tile_type: String = _tile_types[cell.y * map_width + cell.x]
			if tile_type == "river":
				return _construction.message("reason_water", "水の上には置けない。")
			if tile_type == "rock":
				return _construction.message("reason_rock", "岩の上には置けない。")
			if _reserved_by_ghost(cell, ignore_ghost_id):
				return _construction.message("reason_reserved", "予約タイルと重なる。別の場所を選ぶ。")
			if _resource_cells.has(cell):
				return _construction.message("reason_resource", "素材のある場所には置けない。")
			if _building_blocks(cell, ignore_object_id):
				return _construction.message("reason_occupied", "そこにはもう何かある。")
			if bool(recipe.get("requires_indoors", false)) and not is_indoor(cell):
				return _construction.message("reason_indoors", "それは室内に置くものだ。")
	if work_tile.x >= 0:
		if _reserved_by_ghost(work_tile, ignore_ghost_id):
			return _construction.message("reason_reserved", "予約タイルと重なる。別の場所を選ぶ。")
		if not is_tile_walkable(work_tile) and not _cell_in_object(work_tile, ignore_object_id):
			return _construction.message("reason_entrance_blocked", "入口がふさがる。南側に立つ場所を空ける。")
	return ""


func _reserved_by_ghost(cell: Vector2i, ignore_ghost_id: String) -> bool:
	for ghost in _ghosts:
		if str(ghost.get("id", "")) == ignore_ghost_id:
			continue
		if cell in ConstructionSystem.reserved_cells(ghost):
			return true
	return false


func can_place_object(recipe: Dictionary, anchor: Vector2i, ignore_ghost_id: String = "", ignore_object_id: String = "") -> bool:
	return placement_reason(recipe, anchor, ignore_ghost_id, ignore_object_id).is_empty()


func place_object(recipe: Dictionary, anchor: Vector2i, ignore_ghost_id: String = "") -> bool:
	if not can_place_object(recipe, anchor, ignore_ghost_id):
		return false
	var size_data: Array = recipe["footprint"]
	var next_number := 1
	for object_data in _objects:
		var existing_id := str(object_data.get("id", ""))
		if existing_id.begins_with("placed_"):
			next_number = maxi(next_number, int(existing_id.trim_prefix("placed_")) + 1)
	var object_data := {
		"id": "placed_%d" % next_number,
		"kind": str(recipe.get("object_kind", "")),
		"recipe_id": str(recipe.get("id", "")),
		"name": str(recipe.get("name", "")),
		"anchor": [anchor.x, anchor.y],
		"footprint": [int(size_data[0]), int(size_data[1])],
		"is_room": false
	}
	_objects.append(object_data)
	var layer: Node2D = get_node("ObjectMarkers")
	_add_object_marker(layer, object_data)
	for y in range(anchor.y, anchor.y + int(size_data[1])):
		for x in range(anchor.x, anchor.x + int(size_data[0])):
			var cell := Vector2i(x, y)
			_astar.set_point_solid(cell, not is_tile_walkable(cell))
	state_changed.emit()
	return true


## The finished object whose footprint covers a local position,
## for click-to-select move/demolish (Q.6 step 2).
func get_object_at(local_position: Vector2) -> Dictionary:
	var cell := world_to_tile(local_position)
	for object_data in _objects:
		if _cell_in_object(cell, str(object_data.get("id", ""))):
			return object_data
	return {}


## Remove a finished object (demolition, Q.4/E.5); tiles free at
## once. Returns the removed data, or {} for unknown ids.
func remove_object(object_id: String) -> Dictionary:
	for index in range(_objects.size()):
		if str(_objects[index].get("id", "")) != object_id:
			continue
		var removed: Dictionary = _objects[index]
		_objects.remove_at(index)
		var marker: Node2D = _markers.get(object_id)
		if is_instance_valid(marker):
			_markers.erase(object_id)
			marker.get_parent().remove_child(marker)
			marker.free()
		_build_navigation()
		state_changed.emit()
		return removed
	return {}


## Move a finished piece of furniture (E.5); the caller validates
## the destination first, ignoring the object's own tiles.
func move_object(object_id: String, anchor: Vector2i) -> bool:
	for object_data in _objects:
		if str(object_data.get("id", "")) != object_id:
			continue
		object_data["anchor"] = [anchor.x, anchor.y]
		var marker: Node2D = _markers.get(object_id)
		if is_instance_valid(marker):
			marker.position = Vector2(anchor) * tile_size
		_build_navigation()
		state_changed.emit()
		return true
	return false


# --- Blueprint ghosts (appendix Q) ---

func _build_ghost_layer() -> void:
	var layer := Node2D.new()
	layer.name = "GhostMarkers"
	layer.z_index = 2
	add_child(layer)
	_ghost_layer = layer


## Mirror the controller's ghosts for drawing and walkability.
func set_ghosts(ghosts: Array) -> void:
	_ghosts.clear()
	for ghost in ghosts:
		if ghost is Dictionary:
			_ghosts.append(ghost)
	if is_instance_valid(_ghost_layer):
		for child in _ghost_layer.get_children():
			_ghost_layer.remove_child(child)
			child.free()
		for ghost in _ghosts:
			var marker := Node2D.new()
			marker.name = str(ghost.get("id", "Ghost"))
			marker.set_script(GHOST_MARKER_SCRIPT)
			var anchor: Array = ghost.get("anchor", [0, 0])
			marker.position = Vector2(int(anchor[0]), int(anchor[1])) * tile_size
			marker.configure(ghost, tile_size)
			_ghost_layer.add_child(marker)
	_build_navigation()


## Redraw ghost progress without rebuilding markers or navigation.
func refresh_ghosts() -> void:
	if not is_instance_valid(_ghost_layer):
		return
	for child in _ghost_layer.get_children():
		child.refresh()


func get_ghost_snapshot() -> Array[Dictionary]:
	return _ghosts.duplicate(true)


## The placeable ghost whose footprint covers a local position, for
## click-to-select (Q.4). Repair ghosts are selected when placed.
func get_ghost_at(local_position: Vector2) -> Dictionary:
	var cell := world_to_tile(local_position)
	for ghost in _ghosts:
		if str(ghost.get("kind", "")) == "repair":
			continue
		if cell in ConstructionSystem.footprint_cells(ghost):
			return ghost
	return {}


func show_placement_preview(anchor: Vector2i, recipe: Dictionary) -> void:
	if _preview == null or recipe.get("footprint", []).size() != 2:
		return
	var size_data: Array = recipe["footprint"]
	_preview.show_preview(anchor, Vector2i(int(size_data[0]), int(size_data[1])), can_place_object(recipe, anchor))

func hide_placement_preview() -> void:
	if is_instance_valid(_preview):
		_preview.hide_preview()

func is_near_fire(cell: Vector2i, radius: int) -> bool:
	for object_data in _objects:
		if str(object_data.get("kind", "")) != "campfire":
			continue
		var anchor_data: Array = object_data.get("anchor", [])
		var size_data: Array = object_data.get("footprint", [])
		var anchor := Vector2i(int(anchor_data[0]), int(anchor_data[1]))
		var size := Vector2i(int(size_data[0]), int(size_data[1]))
		var nearest_x := clampi(cell.x, anchor.x, anchor.x + size.x - 1)
		var nearest_y := clampi(cell.y, anchor.y, anchor.y + size.y - 1)
		if absi(cell.x - nearest_x) + absi(cell.y - nearest_y) <= radius:
			return true
	return false

## Fence enclosure (appendix E / V.3): true when barrier cells
## (fences and gates) together with water and rock close the
## target in, so a flood fill from the map edge cannot reach
## it. Gates count as closed here even though residents pass.
func fence_encloses(barrier: Dictionary, target: Vector2i) -> bool:
	if barrier.is_empty() or not is_tile_in_bounds(target):
		return false
	var visited: Dictionary = {}
	var queue: Array[Vector2i] = []
	for x in range(map_width):
		for cell in [Vector2i(x, 0), Vector2i(x, map_height - 1)]:
			if not visited.has(cell):
				visited[cell] = true
				queue.append(cell)
	for y in range(map_height):
		for cell in [Vector2i(0, y), Vector2i(map_width - 1, y)]:
			if not visited.has(cell):
				visited[cell] = true
				queue.append(cell)
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		if cell == target:
			return false
		if barrier.has(cell):
			continue
		var tile_type: String = _tile_types[cell.y * map_width + cell.x]
		if tile_type == "river" or tile_type == "rock":
			continue
		for offset in [Vector2i(1, 0), Vector2i(-1, 0),
				Vector2i(0, 1), Vector2i(0, -1)]:
			var next: Vector2i = cell + offset
			if is_tile_in_bounds(next) and not visited.has(next):
				visited[next] = true
				queue.append(next)
	return not visited.has(target)


func get_building_snapshot() -> Array[Dictionary]:
	return _buildings.duplicate(true)

func get_object_snapshot() -> Array[Dictionary]:
	return _objects.duplicate(true)

## Resource amounts for saves (spec appendix M.4 "areas"): only the
## changing parts are stored; static layout comes from the data files.
func get_resource_snapshot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for resource in _resources:
		result.append({
			"id": str(resource.get("id", "")),
			"amount": int(resource.get("amount", 0)),
			"respawn_at_day": int(resource.get("respawn_at_day", -1)),
		})
	return result

## Restore buildings, placed objects and resource amounts from a save
## (appendix M.5 step 3). Unknown ids are ignored so older saves and
## future data changes do not break loading.
func apply_state_snapshot(buildings: Array, objects: Array, resources: Array) -> void:
	for entry in resources:
		if not entry is Dictionary:
			continue
		var resource_id := str(entry.get("id", ""))
		if not _resources_by_id.has(resource_id):
			continue
		var resource: Dictionary = _resources_by_id[resource_id]
		var amount := int(entry.get("amount", 0))
		resource["amount"] = amount
		resource["respawn_at_day"] = int(entry.get("respawn_at_day", -1))
		var tile: Array = resource["tile"]
		var cell := Vector2i(int(tile[0]), int(tile[1]))
		if amount > 0:
			_resource_cells[cell] = resource_id
			if bool(resource.get("blocks_movement", false)):
				_blocked_resource_cells[cell] = true
		else:
			_resource_cells.erase(cell)
			_blocked_resource_cells.erase(cell)
		var resource_marker: Node2D = _markers.get(resource_id)
		if is_instance_valid(resource_marker):
			resource_marker.update_amount(amount)
	for entry in buildings:
		if not entry is Dictionary:
			continue
		for building in _buildings:
			if str(building.get("id", "")) == str(entry.get("id", "")):
				building["roof_repaired"] = bool(entry.get("roof_repaired", false))
				var building_marker: Node2D = _markers.get(str(building.get("id", "")))
				if is_instance_valid(building_marker):
					building_marker.update_data("roof_repaired", building["roof_repaired"])
	for child in _object_layer.get_children():
		if child.name.begins_with("placed_"):
			_markers.erase(child.name)
			_object_layer.remove_child(child)
			child.free()
	_objects.clear()
	for entry in objects:
		if not entry is Dictionary:
			continue
		var object_data: Dictionary = entry.duplicate(true)
		# JSON numbers come back as floats; anchors/footprints are tiles.
		for key in ["anchor", "footprint"]:
			var pair: Array = object_data.get(key, [])
			if pair.size() == 2:
				object_data[key] = [int(pair[0]), int(pair[1])]
		_objects.append(object_data)
		_add_object_marker(_object_layer, object_data)
	_build_navigation()
	state_changed.emit()

func sync_state_from(source: Node2D) -> void:
	for resource_id in _resources_by_id:
		var amount: int = source.get_resource_remaining(str(resource_id))
		var resource: Dictionary = _resources_by_id[resource_id]
		resource["amount"] = amount
		var tile: Array = resource["tile"]
		var cell := Vector2i(int(tile[0]), int(tile[1]))
		if amount > 0:
			_resource_cells[cell] = str(resource_id)
			if bool(resource.get("blocks_movement", false)):
				_blocked_resource_cells[cell] = true
		else:
			_resource_cells.erase(cell)
			_blocked_resource_cells.erase(cell)
		var resource_marker: Node2D = _markers.get(str(resource_id))
		if is_instance_valid(resource_marker):
			resource_marker.update_amount(amount)
	_buildings = source.get_building_snapshot()
	for building in _buildings:
		var building_id := str(building.get("id", ""))
		var building_marker: Node2D = _markers.get(building_id)
		if is_instance_valid(building_marker):
			building_marker.update_data("roof_repaired", bool(building.get("roof_repaired", false)))
	for child in _object_layer.get_children():
		if child.name.begins_with("placed_"):
			_markers.erase(child.name)
			child.queue_free()
	_objects = source.get_object_snapshot()
	for object_data in _objects:
		_add_object_marker(_object_layer, object_data)
	set_ghosts(source.get_ghost_snapshot())

func advance_day(day_index: int) -> void:
	var did_respawn := false
	for resource_id in _resources_by_id:
		var resource: Dictionary = _resources_by_id[resource_id]
		var respawn_day := int(resource.get("respawn_at_day", -1))
		if int(resource.get("amount", 0)) > 0 or respawn_day < 0 or day_index < respawn_day:
			continue
		var amount := int(resource.get("max_amount", 1))
		resource["amount"] = amount
		resource["respawn_at_day"] = -1
		var tile: Array = resource["tile"]
		var cell := Vector2i(int(tile[0]), int(tile[1]))
		_resource_cells[cell] = str(resource_id)
		if bool(resource.get("blocks_movement", false)):
			_blocked_resource_cells[cell] = true
		var marker: Node2D = _markers.get(str(resource_id))
		if is_instance_valid(marker):
			marker.update_amount(amount)
		did_respawn = true
	if did_respawn:
		_build_navigation()
		state_changed.emit()
