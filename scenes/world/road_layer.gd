extends Node2D
## Динамические дорожки от входов построек к мощёной площади, авеню и уже
## проложенным дорожкам. Расчёт полностью детерминированный: по клеточной
## сетке зоны строительства идёт поиск Дейкстрой с небольшим штрафом за
## поворот, поэтому маршруты получаются короткими и с прямыми углами.
##
## Слой ничего не знает о позициях из Blender: вход каждой постройки — её
## передняя (южная, +y) грань, смещённая по X на дверной проём. Стены — это
## всегда препятствия, а не источники дорожек. После каждого изменения
## расстановки (построил / снёс / перенёс) слой пересчитывает маршруты.
## Дорожки рисуются ПОД площадью и постройками, поэтому не перекрывают декор.

const TILE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/decor/road_tile_1.png"),
	preload("res://assets/decor/road_tile_2.png"),
	preload("res://assets/decor/road_tile_3.png"),
	preload("res://assets/decor/road_tile_4.png"),
]

## Смещение двери от середины передней грани в клетках (1 клетка = 1 м).
## Значения повторяют двери обновлённых 3D-моделей (build_map_upgrade.py).
const DOOR_OFFSETS := {
	"brewery": 0.0,
	"bar": 0.48,
	"melnik_storage": -0.30,
	"badlight_storage": -0.30,
	"altar": 0.0,
	"melnik_well": 0.0,
	"badlight_well": 0.0,
	"cannon": 0.0,
	"crane": 0.0,
}
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]
const STEP_COST := 1.0
const TURN_PENALTY := 0.65
const PLAZA_CELLS := 30.0
const PLAZA_RADIUS := 7.6
const AVENUE_REACH := 15.0
const AVENUE_HALF_WIDTH := 0.95

var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO
var village_origin := Vector2i.ZERO
var center_flat := Vector2.ZERO
## Круг площади можно выключить: тогда сеть состоит только из авеню, а
## дорожки прокладываются и через освободившийся центр.
var circle_enabled := true

## Клетки мощёной площади, авеню и кольца, к которым подключаются дорожки.
var primary_cells: Dictionary = {}
## Все проложенные плиты: клетка -> true.
var road_cells: Dictionary = {}
## id постройки -> массив клеток маршрута от входа до сети (может быть пустым,
## если вход уже стоит на мощёной площади).
var connections: Dictionary = {}
## id не-стеновых построек, у которых вход соединён с сетью.
var connected_ids: Array[int] = []
## Число пересчётов (для проверки, что слой не пересчитывает всё зря).
var recompute_count := 0

var _decor_cells: Array[Vector2i] = []
var _obstacles: Dictionary = {}
var _last_signature := ""
var _zone_min := Vector2i.ZERO
var _zone_max := Vector2i.ZERO


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func configure(grid: Vector2i, tile: Vector2i, village: Vector2i, decor_blocked: Array = [], show_circle: bool = true) -> void:
	grid_size = grid
	tile_size = tile
	village_size = village
	circle_enabled = show_circle
	village_origin = GridMath.building_origin(grid, village)
	_zone_min = village_origin
	_zone_max = village_origin + village - Vector2i.ONE
	center_flat = Vector2(
		float(village_origin.x) + float(village.x) * 0.5 - 0.5,
		float(village_origin.y) + float(village.y) * 0.5 - 0.5
	)
	_decor_cells.clear()
	for cell in decor_blocked:
		_decor_cells.append(cell)
	_build_primary_network()
	road_cells.clear()
	connections.clear()
	connected_ids.clear()
	_last_signature = ""
	_obstacles.clear()
	queue_redraw()


func set_circle_enabled(enabled: bool) -> void:
	## Меняет состав сети (круг + авеню или только авеню) и сбрасывает кэш
	## маршрутов; после вызова нужен sync(state), чтобы пересобрать дорожки.
	if circle_enabled == enabled:
		return
	circle_enabled = enabled
	_build_primary_network()
	_last_signature = ""


func _build_primary_network() -> void:
	primary_cells.clear()
	for y in range(_zone_min.y, _zone_max.y + 1):
		for x in range(_zone_min.x, _zone_max.x + 1):
			var dx := float(x) - center_flat.x
			var dy := float(y) - center_flat.y
			var in_circle := dx * dx + dy * dy <= (PLAZA_RADIUS + 0.45) * (PLAZA_RADIUS + 0.45)
			if circle_enabled and in_circle:
				primary_cells[Vector2i(x, y)] = true
			elif not in_circle and absf(dx) <= AVENUE_HALF_WIDTH and absf(dy) <= AVENUE_REACH:
				primary_cells[Vector2i(x, y)] = true
			elif not in_circle and absf(dy) <= AVENUE_HALF_WIDTH and absf(dx) <= AVENUE_REACH:
				primary_cells[Vector2i(x, y)] = true


# ----------------------------------------------------------------------------
# Синхронизация с расстановкой
# ----------------------------------------------------------------------------

func _buildings_signature(buildings: Array) -> String:
	var parts: PackedStringArray = []
	for building in buildings:
		var origin: Vector2i = building["origin"]
		parts.append("%d:%s:%d:%d" % [int(building["id"]), str(building["kind"]), origin.x, origin.y])
	parts.sort()
	return "|".join(parts)


func sync(state) -> void:
	## Пересчитывает дорожки, если расстановка изменилась. Повторный вызов с
	## той же расстановкой ничего не делает (например, после улучшения уровня).
	if state == null:
		return
	sync_snapshot(state.buildings, state.balance)


func sync_snapshot(buildings: Array, balance: Dictionary) -> void:
	## Вариант для боя и матча: BattleState хранит постройки словарём, а
	## погибшие остаются в нём с alive = false. Сцена передаёт список только
	## живых построек, поэтому после разрушения маршруты пересобираются.
	var signature := _buildings_signature(buildings)
	if signature == _last_signature:
		return
	_last_signature = signature
	recompute_count += 1
	road_cells.clear()
	connections.clear()
	connected_ids.clear()
	_obstacles.clear()
	for building in buildings:
		var origin: Vector2i = building["origin"]
		var footprint := BuildingRules.footprint(balance, str(building["kind"]))
		for offset_y in range(footprint.y):
			for offset_x in range(footprint.x):
				_obstacles[origin + Vector2i(offset_x, offset_y)] = true
	for cell in _decor_cells:
		_obstacles[cell] = true

	var ordered: Array = buildings.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["id"]) < int(b["id"])
	)
	for building in ordered:
		var kind := str(building["kind"])
		if kind == "wall":
			continue
		var building_id := int(building["id"])
		var origin: Vector2i = building["origin"]
		var footprint := BuildingRules.footprint(balance, kind)
		var start := _entrance_cell(origin, footprint, kind)
		if not _can_route_through(start):
			start = _nearest_free(start)
		if start == GridMath.INVALID_CELL:
			connections[building_id] = []
			continue
		var route: Array[Vector2i] = []
		if primary_cells.has(start) or road_cells.has(start):
			# Вход уже на мостовой или на ранее проложенной дорожке.
			connected_ids.append(building_id)
			connections[building_id] = route
			continue
		route = _find_route(start)
		connections[building_id] = route
		if route.is_empty():
			continue
		connected_ids.append(building_id)
		for cell in route:
			road_cells[cell] = true
	queue_redraw()


func _entrance_cell(origin: Vector2i, footprint: Vector2i, kind: String) -> Vector2i:
	var center_x := float(origin.x) + (float(footprint.x) - 1.0) * 0.5
	var door_x := float(DOOR_OFFSETS.get(kind, 0.0))
	var cell_x := clampi(roundi(center_x + door_x), origin.x, origin.x + footprint.x - 1)
	return Vector2i(cell_x, origin.y + footprint.y)


func _can_route_through(cell: Vector2i) -> bool:
	if cell.x < _zone_min.x or cell.y < _zone_min.y or cell.x > _zone_max.x or cell.y > _zone_max.y:
		return false
	return not _obstacles.has(cell)


func _nearest_free(start: Vector2i) -> Vector2i:
	## Если передняя клетка занята (постройкой, кашпо) или выходит за зону,
	## ищем ближайшую свободную клетку по спирали. Порядок обхода постоянный,
	## поэтому результат детерминированный.
	var max_radius := maxi(village_size.x, village_size.y)
	for radius in range(0, max_radius + 1):
		for offset_y in range(-radius, radius + 1):
			for offset_x in range(-radius, radius + 1):
				if maxi(absi(offset_x), absi(offset_y)) != radius:
					continue
				var candidate := start + Vector2i(offset_x, offset_y)
				if _can_route_through(candidate):
					return candidate
	return GridMath.INVALID_CELL


# ----------------------------------------------------------------------------
# Поиск маршрута
# ----------------------------------------------------------------------------

func _state_key(cell: Vector2i, direction: int) -> int:
	return ((cell.y * grid_size.x + cell.x) * 5) + direction


func _key_cell(key: int) -> Vector2i:
	var cell_index := key / 5
	return Vector2i(cell_index % grid_size.x, cell_index / grid_size.x)


func _key_direction(key: int) -> int:
	return key % 5


func _heap_push(heap: Array, priority: float, key: int) -> void:
	heap.append([priority, key])
	var index := heap.size() - 1
	while index > 0:
		var parent := (index - 1) >> 1
		if float(heap[parent][0]) <= float(heap[index][0]):
			break
		var swap: Array = heap[parent]
		heap[parent] = heap[index]
		heap[index] = swap
		index = parent


func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var index := 0
		var count := heap.size()
		while true:
			var left := index * 2 + 1
			var right := left + 1
			var smallest := index
			if left < count and float(heap[left][0]) < float(heap[smallest][0]):
				smallest = left
			if right < count and float(heap[right][0]) < float(heap[smallest][0]):
				smallest = right
			if smallest == index:
				break
			var swap: Array = heap[index]
			heap[index] = heap[smallest]
			heap[smallest] = swap
			index = smallest
	return top


func _find_route(start: Vector2i) -> Array[Vector2i]:
	## Дейкстра по состояниям (клетка, направление входа). Цель — любая клетка
	## primary_cells или уже проложенная дорожка. Возвращает клетки от входа
	## до цели включительно; пустой массив, если путь не найден.
	var start_direction := 4
	var start_key := _state_key(start, start_direction)
	var best: Dictionary = {start_key: 0.0}
	var parent: Dictionary = {start_key: -1}
	var heap: Array = []
	_heap_push(heap, 0.0, start_key)
	var goal_key := -1
	while not heap.is_empty():
		var top: Array = _heap_pop(heap)
		var key := int(top[1])
		var cost := float(top[0])
		if cost > float(best.get(key, INF)) + 0.0001:
			continue
		var cell := _key_cell(key)
		if primary_cells.has(cell) or road_cells.has(cell):
			goal_key = key
			break
		var incoming := _key_direction(key)
		for direction in range(DIRECTIONS.size()):
			var next_cell: Vector2i = cell + DIRECTIONS[direction]
			if not _can_route_through(next_cell):
				continue
			var next_cost := cost + STEP_COST
			if incoming != 4 and incoming != direction:
				next_cost += TURN_PENALTY
			var next_key := _state_key(next_cell, direction)
			if next_cost + 0.0001 < float(best.get(next_key, INF)):
				best[next_key] = next_cost
				parent[next_key] = key
				_heap_push(heap, next_cost, next_key)
	var result: Array[Vector2i] = []
	if goal_key == -1:
		return result
	var current := goal_key
	var guard := 0
	while current != -1 and guard < 5000:
		result.append(_key_cell(current))
		current = int(parent.get(current, -1))
		guard += 1
	result.reverse()
	return result


# ----------------------------------------------------------------------------
# Запросы и отрисовка
# ----------------------------------------------------------------------------

func connection_for(building_id: int) -> Array:
	return connections.get(building_id, [])


func is_building_connected(building_id: int) -> bool:
	return building_id in connected_ids


func has_road(cell: Vector2i) -> bool:
	return road_cells.has(cell)


func _variant_for(cell: Vector2i) -> int:
	return (cell.x * 7 + cell.y * 13 + cell.x * cell.y) % TILE_TEXTURES.size()


func _draw() -> void:
	if grid_size == Vector2i.ZERO or road_cells.is_empty():
		return
	var cells: Array = road_cells.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var sum_a := a.x + a.y
		var sum_b := b.x + b.y
		if sum_a != sum_b:
			return sum_a < sum_b
		return a.x < b.x
	)
	var size := Vector2(tile_size)
	for cell in cells:
		var center := IsoMath.cell_to_world(cell, grid_size, tile_size)
		var texture: Texture2D = TILE_TEXTURES[_variant_for(cell)]
		draw_texture_rect(texture, Rect2(center - size * 0.5, size), false)
