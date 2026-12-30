extends "res://tests/test_case.gd"
## Динамические дорожки: вход каждой не-стеновой постройки соединяется с
## мощёной площадью, авеню или уже проложенной дорожкой; стены и кашпо —
## препятствия; после переноса постройки маршруты пересчитываются.

const ROAD_SCRIPT: Script = preload("res://scenes/world/road_layer.gd")
const DECOR_SCRIPT: Script = preload("res://scenes/world/decor_layer.gd")
const GRID := Vector2i(70, 70)
const TILE := Vector2i(64, 32)
const VILLAGE := Vector2i(60, 60)

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _rich() -> VillageState:
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 1000000, "badlight": 1000000}
	return state


func _decor_blocked() -> Array:
	var decor = DECOR_SCRIPT.new()
	decor.configure(GRID, TILE, VILLAGE)
	var blocked: Array = decor.get_blocked_cells()
	decor.free()
	return blocked


func _make_roads(state: VillageState, decor_blocked: Array = []) -> Variant:
	var roads = ROAD_SCRIPT.new()
	roads.configure(GRID, TILE, VILLAGE, decor_blocked)
	roads.sync(state)
	return roads


func _check_building(roads, state: VillageState, building: Dictionary, strict_start: bool, message: String) -> void:
	var building_id := int(building["id"])
	var kind := str(building["kind"])
	var footprint := BuildingRules.footprint(data, kind)
	var origin: Vector2i = building["origin"]
	check_true(bool(roads.is_building_connected(building_id)), "%s: постройка подключена к сети" % message)
	var route: Array = roads.connection_for(building_id)
	var expected_start: Vector2i = roads._entrance_cell(origin, footprint, kind)
	if route.is_empty():
		var primary: Dictionary = roads.primary_cells
		check_true(primary.has(expected_start), "%s: вход уже стоит на мощёной площади" % message)
		return
	if strict_start:
		check_eq(route[0], expected_start, "%s: маршрут начинается у двери" % message)
	var last: Vector2i = route[route.size() - 1]
	var primary: Dictionary = roads.primary_cells
	var road_cells: Dictionary = roads.road_cells
	check_true(primary.has(last) or road_cells.has(last), "%s: маршрут упирается в площадь или дорожку" % message)
	var obstacles: Dictionary = roads._obstacles
	for index in range(route.size()):
		var cell: Vector2i = route[index]
		check_true(not obstacles.has(cell), "%s: дорожка не проходит сквозь постройку или кашпо (%s)" % [message, str(cell)])
		if index + 1 < route.size():
			var next: Vector2i = route[index + 1]
			check_eq(absi(next.x - cell.x) + absi(next.y - cell.y), 1, "%s: клетки маршрута соседние" % message)


func _sorted_cells(roads) -> Array:
	var cells: Array = (roads.road_cells as Dictionary).keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	return cells


func test_roads_connect_new_buildings_to_central_network():
	var state := _rich()
	var well := state.place_building("melnik_well", Vector2i(10, 10))
	check_true(bool(well["ok"]), "скважина построена слева от площади")
	var bar := state.place_building("bar", Vector2i(24, 24))
	check_true(bool(bar["ok"]), "бар построен юго-западнее площади")
	var wall := state.place_building("wall", Vector2i(30, 30))
	check_true(bool(wall["ok"]), "стена построена для проверки")
	var roads = _make_roads(state, _decor_blocked())

	check_eq(roads.connection_for(int(well["id"]))[0], Vector2i(11, 12), "скважина 2×2: дорожка выходит из клетки 11:12 под дверью")
	check_eq(roads.connection_for(int(bar["id"]))[0], Vector2i(25, 27), "бар 3×3: дверь смещена вправо на 0,48 клетки")
	check_eq(roads.connection_for(int(state.brewery()["id"])), [], "Пивоварня уже стоит на площади — новых плит не нужно")
	check_true(roads.is_building_connected(int(well["id"])), "скважина подключена")
	check_true(roads.is_building_connected(int(bar["id"])), "бар подключён")
	check_true(roads.is_building_connected(int(state.brewery()["id"])), "Пивоварня подключена")
	check_true(not roads.is_building_connected(int(wall["id"])), "стена — не источник дорожки")
	check_true(roads.road_cells.size() > 0, "для удалённых построек проложены плиты")

	_check_building(roads, state, state.building_by_id(int(well["id"])), true, "скважина")
	_check_building(roads, state, state.building_by_id(int(bar["id"])), true, "бар")
	_check_building(roads, state, state.brewery(), true, "Пивоварня")

	var footprint := BuildingRules.footprint(data, "wall")
	var wall_cell: Vector2i = (state.building_by_id(int(wall["id"]))["origin"] as Vector2i)
	for offset_y in range(footprint.y):
		for offset_x in range(footprint.x):
			check_true(not (roads.road_cells as Dictionary).has(wall_cell + Vector2i(offset_x, offset_y)), "дорожка не проходит сквозь стену")

	var primary: Dictionary = roads.primary_cells
	check_true(primary.has(Vector2i(34, 34)), "центральная клетка площади — часть сети")
	check_true(primary.has(Vector2i(34, 20)), "авеню на север от площади — часть сети")
	check_true(primary.has(Vector2i(20, 34)), "авеню на запад от площади — часть сети")
	check_true(not primary.has(Vector2i(34, 19)), "сеть не выходит за прежнюю границу площади 30×30")
	var inside_zone := true
	for cell in primary.keys():
		if cell.x < 5 or cell.y < 5 or cell.x > 64 or cell.y > 64:
			inside_zone = false
	check_true(inside_zone, "вся мощёная сеть лежит внутри зоны строительства 60×60")
	roads.free()


func test_routes_avoid_blocked_entrance_and_decor_then_recompute_after_move():
	var state := _rich()
	var well := state.place_building("melnik_well", Vector2i(10, 10))
	check_true(bool(well["ok"]), "скважина построена")
	var well_id := int(well["id"])
	var wall := state.place_building("wall", Vector2i(11, 12))
	check_true(bool(wall["ok"]), "стена поставлена прямо перед дверью скважины")
	var decor_blocked := _decor_blocked()
	check_eq(decor_blocked.size(), 4, "декор сообщает о четырёх занятых клетках кашпо")
	var roads = _make_roads(state, decor_blocked)

	check_true(not bool(roads.has_road(Vector2i(11, 12))), "перед дверью, занятой стеной, плиты нет")
	check_true(bool(roads.is_building_connected(well_id)), "скважина всё равно подключена — вход найден рядом")
	var route: Array = roads.connection_for(well_id)
	check_true(not route.is_empty(), "у скважины есть видимый маршрут")
	check_true(route[0] != Vector2i(11, 12), "маршрут начинается не под стеной")
	for cell in decor_blocked:
		check_true(not bool(roads.has_road(cell)), "дорожка не проходит сквозь кашпо в %s" % str(cell))
	_check_building(roads, state, state.building_by_id(well_id), false, "скважина с занятым входом")

	# Повторная синхронизация с той же расстановкой не пересчитывает сеть.
	var recomputes := int(roads.recompute_count)
	roads.sync(state)
	check_eq(int(roads.recompute_count), recomputes, "без изменений расстановки пересчёта нет")

	# Перенос скважины меняет вход и пересчитывает маршрут.
	var moved := state.move_building(well_id, Vector2i(20, 20))
	check_true(bool(moved["ok"]), "скважина перенесена в 20:20")
	roads.sync(state)
	check_true(int(roads.recompute_count) > recomputes, "после переноса маршруты пересчитаны")
	check_true(bool(roads.is_building_connected(well_id)), "перенесённая скважина подключена")
	check_eq(roads.connection_for(well_id)[0], Vector2i(21, 22), "новый маршрут выходит из клетки 21:22")
	check_true(not bool(roads.has_road(Vector2i(21, 22))) or roads.connection_for(well_id)[0] == Vector2i(21, 22), "новая дорожка начинается у нового входа")
	_check_building(roads, state, state.building_by_id(well_id), true, "перенесённая скважина")

	# Детерминизм: второй слой с той же расстановкой строит ту же сеть.
	var second = _make_roads(state, decor_blocked)
	check_eq(_sorted_cells(second), _sorted_cells(roads), "раскладка дорожек детерминирована")
	check_eq(second.connection_for(well_id), roads.connection_for(well_id), "маршрут скважины совпадает")
	second.free()
	roads.free()


func test_dense_layout_connects_every_non_wall_building_and_avoids_walls():
	var state := _rich()
	var upgraded := state.upgrade_building(int(state.brewery()["id"]))
	check_true(bool(upgraded["ok"]), "Пивоварня улучшена до 2-го уровня, чтобы открыть алтарь")
	var placements := [
		["bar", Vector2i(24, 24)],
		["melnik_storage", Vector2i(20, 28)],
		["badlight_storage", Vector2i(28, 28)],
		["melnik_well", Vector2i(10, 10)],
		["badlight_well", Vector2i(15, 10)],
		["cannon", Vector2i(10, 15)],
		["crane", Vector2i(15, 15)],
		["altar", Vector2i(24, 30)],
	]
	for item in placements:
		var placed := state.place_building(str(item[0]), item[1] as Vector2i)
		check_true(bool(placed["ok"]), "%s в %s построен: %s" % [str(item[0]), str(item[1]), str(placed.get("message", ""))])
	# Линия стен между скважинами и площадью: маршруты обязаны её обойти.
	for cell in [Vector2i(12, 12), Vector2i(13, 12), Vector2i(14, 12), Vector2i(17, 12), Vector2i(18, 12)]:
		var placed_wall := state.place_building("wall", cell)
		check_true(bool(placed_wall["ok"]), "стена-препятствие в %s поставлена" % str(cell))
	var roads = _make_roads(state, _decor_blocked())

	for building in state.buildings:
		var kind := str(building["kind"])
		if kind == "wall":
			check_true(not bool(roads.is_building_connected(int(building["id"]))), "стена в %s не подключена как источник" % str(building["origin"]))
			check_true(not (roads.road_cells as Dictionary).has(building["origin"]), "клетка стены в %s свободна от дорожки" % str(building["origin"]))
			continue
		_check_building(roads, state, building, true, "%s в %s" % [kind, str(building["origin"])])

	var connected_non_walls := 0
	for building in state.buildings:
		if str(building["kind"]) != "wall" and bool(roads.is_building_connected(int(building["id"]))):
			connected_non_walls += 1
	var expected_non_walls := state.buildings.size() - state.count_buildings("wall")
	check_eq(connected_non_walls, expected_non_walls, "все не-стеновые постройки подключены к сети")
	check_eq(int(roads.connected_ids.size()), expected_non_walls, "список подключённых содержит все не-стеновые постройки")
	check_true(roads.road_cells.size() > 20, "плотная застройка проложила разветвлённую сеть дорожек")

	var second = _make_roads(state, _decor_blocked())
	check_eq(_sorted_cells(second), _sorted_cells(roads), "сеть при плотной застройке детерминирована")
	second.free()
	roads.free()


func test_circle_toggle_rebuilds_network_and_routes():
	var state := _rich()
	var roads = _make_roads(state, _decor_blocked())
	check_true((roads.primary_cells as Dictionary).has(Vector2i(34, 34)), "при включённом круге его центр входит в сеть")
	check_eq(roads.connection_for(int(state.brewery()["id"])), [], "Пивоварня на круге не нуждается в дорожке")
	var recomputes := int(roads.recompute_count)

	roads.set_circle_enabled(false)
	roads.sync(state)
	check_true(int(roads.recompute_count) > recomputes, "после смены режима круга маршруты пересчитаны")
	check_true(not (roads.primary_cells as Dictionary).has(Vector2i(34, 34)), "без круга его центр больше не часть сети")
	check_true((roads.primary_cells as Dictionary).has(Vector2i(34, 20)), "авеню остаются частью сети и без круга")
	check_true((roads.primary_cells as Dictionary).has(Vector2i(20, 34)), "западная авеню остаётся в сети")
	check_true(bool(roads.is_building_connected(int(state.brewery()["id"]))), "Пивоварня подключена к авеню дорожкой")
	var route: Array = roads.connection_for(int(state.brewery()["id"]))
	check_true(not route.is_empty(), "без круга у Пивоварни появляется маршрут")
	if not route.is_empty():
		check_eq(route[0], Vector2i(35, 37), "маршрут выходит из клетки 35:37 под дверью Пивоварни")
		check_true(bool(roads.has_road(Vector2i(35, 37))), "первая плита маршрута лежит у двери")
	check_true(roads.road_cells.size() > 0, "без круга проложены плиты к авеню")

	roads.set_circle_enabled(true)
	roads.sync(state)
	check_true((roads.primary_cells as Dictionary).has(Vector2i(34, 34)), "круг снова стал частью сети")
	check_eq(roads.connection_for(int(state.brewery()["id"])), [], "на круге Пивоварне снова не нужна отдельная дорожка")
	check_true(not bool(roads.has_road(Vector2i(35, 37))), "лишние плиты после возврата круга убраны")
	roads.free()
