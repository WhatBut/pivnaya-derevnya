class_name VillageState
extends RefCounted
## Чистая модель деревни этапа 2: ресурсы, постройки, лимиты, мгновенное
## строительство/улучшение/перемещение, накопление скважин. Без узлов и отрисовки.
## Любое успешное изменение испускает сигнал mutated — на него подписан сервис сохранения.

signal mutated

const SAVE_VERSION := 2
const RESOURCE_IDS: Array[String] = ["melnik", "badlight"]
const TRAINABLE_KINDS: Array[String] = ["kirill", "egor", "lev"]
## Стартовые скважины новой игры. Стоят по разные стороны от Пивоварни,
## не перекрывают её и оставляют место для первой стройки.
const STARTER_MELNIK_WELL_ORIGIN := Vector2i(26, 36)
const STARTER_BADLIGHT_WELL_ORIGIN := Vector2i(36, 26)
## Размер поля в сохранениях до перехода на карту 70 x 70. Такие записи
## сдвигаются к новому центру при загрузке, чтобы старая деревня осталась
## на площади, а не уехала в угол.
const LEGACY_GRID_SIZE := Vector2i(40, 40)

var balance: Dictionary = {}
var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO
var village_origin := Vector2i.ZERO

var resources: Dictionary = {}
var army: Dictionary = {}
var buildings: Array[Dictionary] = []
var next_id := 1

var _by_id: Dictionary = {}
var _occupancy: Dictionary = {}


# ---------------------------------------------------------------------------
# Создание и загрузка
# ---------------------------------------------------------------------------

static func create_new(balance_data: Dictionary) -> VillageState:
	var state := VillageState.new()
	state.balance = balance_data
	state._setup_geometry()
	state.resources = {}
	for resource_id in RESOURCE_IDS:
		state.resources[resource_id] = int(balance_data["resources"][resource_id]["start"])
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	state.next_id = 1
	# Стартовая деревня: только Пивоварня 1 по центру зоны строительства.
	var footprint_size := BuildingRules.footprint(balance_data, "brewery")
	var origin := GridMath.centered_origin(state.village_origin, state.village_size, footprint_size)
	state._append_building({
		"id": state.next_id,
		"kind": "brewery",
		"origin": origin,
		"level": 1,
		"stored": 0.0,
	})
	state.next_id += 1
	return state


static func create_new_game(balance_data: Dictionary) -> VillageState:
	## Деревня новой игры: Пивоварня 1 и по одной стартовой скважине каждого
	## вида. Отдельный конструктор нужен, чтобы базовые фикстуры, эталонные
	## деревни и инструменты могли получить чистый холст через create_new().
	var state := create_new(balance_data)
	for kind in ["melnik_well", "badlight_well"]:
		var origin: Vector2i = STARTER_MELNIK_WELL_ORIGIN if kind == "melnik_well" else STARTER_BADLIGHT_WELL_ORIGIN
		state._append_building({
			"id": state.next_id,
			"kind": kind,
			"origin": origin,
			"level": 1,
			"stored": 0.0,
		})
		state.next_id += 1
	return state


static func from_dict(balance_data: Dictionary, data: Variant) -> VillageState:
	## Возвращает null, если сохранение повреждено или несовместимо.
	if not (data is Dictionary):
		return null
	var save := data as Dictionary
	var file_version := int(save.get("version", 0))
	if file_version not in [1, 2]:
		return null
	if not (save.get("resources") is Dictionary) or not (save.get("buildings") is Array):
		return null
	var state := VillageState.new()
	state.balance = balance_data
	state._setup_geometry()
	var legacy_shift := Vector2i.ZERO
	var saved_world: Variant = save.get("world")
	if saved_world is Array and (saved_world as Array).size() == 2:
		var saved_grid := Vector2i(int((saved_world as Array)[0]), int((saved_world as Array)[1]))
		if saved_grid != state.grid_size:
			if saved_grid != LEGACY_GRID_SIZE or state.grid_size != Vector2i(70, 70):
				return null
			legacy_shift = (state.grid_size - saved_grid) / 2
	elif save.has("world"):
		return null
	else:
		# Сохранения версий 1–2 до карты 70 x 70 поля мира не содержали.
		if state.grid_size != Vector2i(70, 70):
			return null
		legacy_shift = (state.grid_size - LEGACY_GRID_SIZE) / 2
	state.resources = {}
	for resource_id in RESOURCE_IDS:
		var amount_value: Variant = (save["resources"] as Dictionary).get(resource_id)
		if not _is_number(amount_value) or float(amount_value) < 0.0:
			return null
		state.resources[resource_id] = int(amount_value)
	# Версия 1 (до этапа 3) не содержала армию — считаем её пустой.
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	if save.has("army"):
		if not (save["army"] is Dictionary):
			return null
		for kind in TRAINABLE_KINDS:
			var count_value: Variant = (save["army"] as Dictionary).get(kind, 0)
			if not _is_number(count_value) or float(count_value) < 0.0:
				return null
			state.army[kind] = int(count_value)
	var raw_buildings: Array = save["buildings"]
	if raw_buildings.is_empty():
		return null
	var max_seen_id := 0
	for raw in raw_buildings:
		if not (raw is Dictionary):
			return null
		var item := raw as Dictionary
		var kind := str(item.get("kind", ""))
		if kind != "brewery" and not BuildingRules.is_buildable(kind):
			return null
		var id_value: Variant = item.get("id")
		if not _is_number(id_value):
			return null
		var building_id := int(id_value)
		if building_id < 1 or state._by_id.has(building_id):
			return null
		var origin_array: Variant = item.get("origin")
		if not (origin_array is Array) or (origin_array as Array).size() != 2:
			return null
		if not _is_number((origin_array as Array)[0]) or not _is_number((origin_array as Array)[1]):
			return null
		var origin := Vector2i(int((origin_array as Array)[0]), int((origin_array as Array)[1])) + legacy_shift
		var level := int(item.get("level", 0))
		if level < 1 or level > BuildingRules.max_level(balance_data, kind):
			return null
		var footprint_size := BuildingRules.footprint(balance_data, kind)
		if not state._footprint_inside_zone(origin, footprint_size):
			return null
		for cell in state._footprint_cells(origin, footprint_size):
			if state._occupancy.has(cell):
				return null
		var stored_value: Variant = item.get("stored", 0.0)
		if not _is_number(stored_value) or float(stored_value) < 0.0:
			return null
		var stored := 0.0
		if BuildingRules.is_well(kind):
			stored = minf(float(stored_value), float(BuildingRules.well_capacity(balance_data, kind, level)))
		state._append_building({
			"id": building_id,
			"kind": kind,
			"origin": origin,
			"level": level,
			"stored": stored,
		})
		max_seen_id = maxi(max_seen_id, building_id)
	if state.brewery().is_empty():
		return null
	var saved_next := int(save.get("next_id", 1))
	state.next_id = maxi(maxi(saved_next, 1), max_seen_id + 1)
	# Запас не может превышать вместимость и быть отрицательным.
	for resource_id in RESOURCE_IDS:
		state.resources[resource_id] = clampi(
			int(state.resources[resource_id]), 0, state.capacity_for(resource_id)
		)
	return state


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func _setup_geometry() -> void:
	var world: Dictionary = balance["world"]
	grid_size = Vector2i(int(world["width"]), int(world["height"]))
	tile_size = Vector2i(int(world["tile_width"]), int(world["tile_height"]))
	var zone: Dictionary = world["building_zone"]
	village_size = Vector2i(int(zone["width"]), int(zone["height"]))
	village_origin = GridMath.building_origin(grid_size, village_size)


func _append_building(building: Dictionary) -> void:
	buildings.append(building)
	_by_id[int(building["id"])] = building
	var origin: Vector2i = building["origin"]
	for cell in _footprint_cells(origin, BuildingRules.footprint(balance, str(building["kind"]))):
		_occupancy[cell] = int(building["id"])


# ---------------------------------------------------------------------------
# Запросы к состоянию
# ---------------------------------------------------------------------------

func building_by_id(building_id: int) -> Dictionary:
	return _by_id.get(building_id, {}) as Dictionary


func building_at(cell: Vector2i) -> Dictionary:
	if not _occupancy.has(cell):
		return {}
	return building_by_id(int(_occupancy[cell]))


func brewery() -> Dictionary:
	for building in buildings:
		if str(building["kind"]) == "brewery":
			return building
	return {}


func brewery_level() -> int:
	var main_building := brewery()
	if main_building.is_empty():
		return 0
	return int(main_building["level"])


func count_buildings(kind: String) -> int:
	var count := 0
	for building in buildings:
		if str(building["kind"]) == kind:
			count += 1
	return count


func level_entry(building: Dictionary) -> Dictionary:
	return BuildingRules.level_entry(balance, str(building["kind"]), int(building["level"]))


func capacity_for(resource_id: String) -> int:
	var capacity := int(balance["brewery"]["capacity_per_resource"].get(resource_id, 0))
	for building in buildings:
		var kind := str(building["kind"])
		if not BuildingRules.is_storage(kind):
			continue
		if BuildingRules.storage_resource(balance, kind) != resource_id:
			continue
		var entry := level_entry(building)
		capacity += int(entry.get("capacity", 0))
	return capacity


func resource_label(resource_id: String) -> String:
	return str(balance["resources"].get(resource_id, {}).get("label", resource_id))


func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource_id in RESOURCE_IDS:
		if int(cost.get(resource_id, 0)) > 0:
			parts.append("%s %s" % [format_int(int(cost[resource_id])), resource_label(resource_id)])
	return ", ".join(parts) if not parts.is_empty() else "бесплатно"


static func format_int(value: int) -> String:
	var digits := str(absi(value))
	var result := ""
	for index in range(digits.length()):
		if index > 0 and (digits.length() - index) % 3 == 0:
			result += " "
		result += digits[index]
	return ("-" if value < 0 else "") + result


func can_afford(cost: Dictionary) -> bool:
	for resource_id in cost.keys():
		if int(resources.get(resource_id, 0)) < int(cost[resource_id]):
			return false
	return true


func missing_cost_message(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource_id in RESOURCE_IDS:
		var lack := int(cost.get(resource_id, 0)) - int(resources.get(resource_id, 0))
		if lack > 0:
			parts.append("%s %s" % [resource_label(resource_id), format_int(lack)])
	if parts.is_empty():
		return ""
	return "Не хватает: %s" % ", ".join(parts)


func cursor_origin(kind: String, cursor_cell: Vector2i) -> Vector2i:
	## Постройка снапится к курсору серединой своего основания.
	var footprint_size := BuildingRules.footprint(balance, kind)
	return cursor_cell - Vector2i(footprint_size.x / 2, footprint_size.y / 2)


func footprint_of(building: Dictionary) -> Vector2i:
	return BuildingRules.footprint(balance, str(building["kind"]))


func footprint_cells(building: Dictionary) -> Array[Vector2i]:
	return _footprint_cells(building["origin"], footprint_of(building))


func _footprint_cells(origin: Vector2i, footprint_size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dy in range(footprint_size.y):
		for dx in range(footprint_size.x):
			cells.append(origin + Vector2i(dx, dy))
	return cells


# ---------------------------------------------------------------------------
# Проверки и действия
# ---------------------------------------------------------------------------

func _ok(extra: Dictionary = {}) -> Dictionary:
	var result := {"ok": true, "reason": "ok", "message": ""}
	result.merge(extra, true)
	return result


func _fail(reason_code: String, message: String) -> Dictionary:
	return {"ok": false, "reason": reason_code, "message": message}


func _footprint_inside_zone(origin: Vector2i, footprint_size: Vector2i) -> bool:
	return (
		origin.x >= village_origin.x
		and origin.y >= village_origin.y
		and origin.x + footprint_size.x <= village_origin.x + village_size.x
		and origin.y + footprint_size.y <= village_origin.y + village_size.y
	)


func _check_footprint(origin: Vector2i, footprint_size: Vector2i, ignore_id: int = -1) -> Dictionary:
	if not _footprint_inside_zone(origin, footprint_size):
		return _fail("outside_zone", "Строить можно только в центральной зоне %d × %d" % [village_size.x, village_size.y])
	for cell in _footprint_cells(origin, footprint_size):
		if _occupancy.has(cell) and int(_occupancy[cell]) != ignore_id:
			return _fail("occupied", "Место уже занято другой постройкой")
	return _ok()


func check_new_build(kind: String, origin: Vector2i) -> Dictionary:
	if not BuildingRules.is_buildable(kind):
		return _fail("unknown", "Эту постройку нельзя возвести")
	var footprint_size := BuildingRules.footprint(balance, kind)
	var geometry := _check_footprint(origin, footprint_size)
	if not bool(geometry["ok"]):
		return geometry

	var brewery_lvl := brewery_level()
	var avail := BuildingRules.availability_for(balance, kind, brewery_lvl)
	if avail.is_empty() or int(avail.get("limit", 0)) <= 0:
		var required := BuildingRules.required_brewery_level(balance, kind, 1)
		if required > brewery_lvl:
			return _fail("locked", "Доступно на Пивоварне %d" % required)
		return _fail("locked", "Постройка пока недоступна")
	if int(avail.get("max_level", 0)) < 1:
		var required_lvl := BuildingRules.required_brewery_level(balance, kind, 1)
		return _fail("locked", "Доступно на Пивоварне %d" % required_lvl)
	if kind == "wall":
		var yellow_type := BuildingRules.wall_type_for_level(balance, 1)
		if not yellow_type in (avail.get("allowed", []) as Array):
			return _fail("locked", "Этот тип стены пока недоступен")
	var limit := int(avail.get("limit", 0))
	var already := count_buildings(kind)
	if already >= limit:
		return _fail("limit", "Достигнут лимит: %d из %d" % [already, limit])

	var cost := BuildingRules.build_cost(balance, kind)
	if not can_afford(cost):
		return _fail("resources", missing_cost_message(cost))
	return _ok({"cost": cost, "size": footprint_size})


func place_building(kind: String, origin: Vector2i) -> Dictionary:
	var check := check_new_build(kind, origin)
	if not bool(check["ok"]):
		return check
	var cost: Dictionary = check["cost"]
	_spend(cost)
	var building := {
		"id": next_id,
		"kind": kind,
		"origin": origin,
		"level": 1,
		"stored": 0.0,
	}
	next_id += 1
	_append_building(building)
	mutated.emit()
	return _ok({"id": int(building["id"]), "building": building, "cost": cost})


func check_move(building_id: int, new_origin: Vector2i) -> Dictionary:
	var building := building_by_id(building_id)
	if building.is_empty():
		return _fail("missing", "Постройка не найдена")
	return _check_footprint(new_origin, footprint_of(building), building_id)


func move_building(building_id: int, new_origin: Vector2i) -> Dictionary:
	var building := building_by_id(building_id)
	if building.is_empty():
		return _fail("missing", "Постройка не найдена")
	var check := check_move(building_id, new_origin)
	if not bool(check["ok"]):
		return check
	for cell in footprint_cells(building):
		if _occupancy.get(cell, -1) == building_id:
			_occupancy.erase(cell)
	building["origin"] = new_origin
	for cell in footprint_cells(building):
		_occupancy[cell] = building_id
	mutated.emit()
	return _ok({"id": building_id, "origin": new_origin})


func layout_check_placement(building: Dictionary, origin: Vector2i) -> Dictionary:
	## Layout Manager переставляет только уже принадлежащие игроку объекты:
	## ресурсы, лимиты и цены не проверяются, но геометрия зоны и занятость
	## клеток обязательны.
	if building.is_empty() or not building.has("id") or not building.has("kind"):
		return _fail("missing", "Некорректная постройка для размещения")
	if _by_id.has(int(building["id"])):
		return _fail("duplicate", "Эта постройка уже стоит на поле")
	return _check_footprint(origin, footprint_of(building))


func layout_place_building(building: Dictionary, origin: Vector2i) -> Dictionary:
	var check := layout_check_placement(building, origin)
	if not bool(check["ok"]):
		return check
	var placed: Dictionary = building.duplicate(true)
	placed["origin"] = origin
	_append_building(placed)
	next_id = maxi(next_id, int(placed["id"]) + 1)
	mutated.emit()
	return _ok({"id": int(placed["id"]), "building": placed})


func layout_remove_building(building_id: int) -> Dictionary:
	## Временно снимает постройку в палитру Layout Manager, сохраняя id,
	## уровень и накопления. Обычное удаление с возвратом ресурсов не делается.
	var building := building_by_id(building_id)
	if building.is_empty():
		return _fail("missing", "Постройка не найдена")
	var snapshot: Dictionary = building.duplicate(true)
	var index := -1
	for cursor in range(buildings.size()):
		if int(buildings[cursor]["id"]) == building_id:
			index = cursor
			break
	if index == -1:
		return _fail("missing", "Постройка не найдена")
	for cell in footprint_cells(building):
		if int(_occupancy.get(cell, -1)) == building_id:
			_occupancy.erase(cell)
	buildings.remove_at(index)
	_by_id.erase(building_id)
	mutated.emit()
	return _ok({"id": building_id, "building": snapshot})


func layout_translate_all(shift: Vector2i) -> Dictionary:
	## Сдвиг всей базы целиком. Взаимное расположение построек сохраняется,
	## поэтому проверяется только выход общего габарита за зону строительства.
	if buildings.is_empty():
		return _fail("empty", "На поле нет построек")
	var min_cell := Vector2i(1 << 20, 1 << 20)
	var max_cell := Vector2i(-(1 << 20), -(1 << 20))
	for building in buildings:
		var origin: Vector2i = building["origin"]
		var size := footprint_of(building)
		min_cell.x = mini(min_cell.x, origin.x)
		min_cell.y = mini(min_cell.y, origin.y)
		max_cell.x = maxi(max_cell.x, origin.x + size.x - 1)
		max_cell.y = maxi(max_cell.y, origin.y + size.y - 1)
	var new_min := min_cell + shift
	var new_max := max_cell + shift
	if (
		new_min.x < village_origin.x or new_min.y < village_origin.y
		or new_max.x >= village_origin.x + village_size.x
		or new_max.y >= village_origin.y + village_size.y
	):
		return _fail("outside_zone", "Весь layout не помещается в зону строительства здесь")
	for building in buildings:
		var origin: Vector2i = building["origin"]
		building["origin"] = origin + shift
	_occupancy.clear()
	_by_id.clear()
	for building in buildings:
		_by_id[int(building["id"])] = building
		for cell in footprint_cells(building):
			_occupancy[cell] = int(building["id"])
	mutated.emit()
	return _ok({"shift": shift, "buildings": buildings.size()})


func check_upgrade(building_id: int) -> Dictionary:
	var building := building_by_id(building_id)
	if building.is_empty():
		return _fail("missing", "Постройка не найдена")
	var kind := str(building["kind"])
	var current_level := int(building["level"])
	if current_level >= BuildingRules.max_level(balance, kind):
		return _fail("max_level", "Достигнут максимальный уровень")
	var next_level := current_level + 1
	if kind != "brewery":
		var brewery_lvl := brewery_level()
		var avail := BuildingRules.availability_for(balance, kind, brewery_lvl)
		var allowed_max := int(avail.get("max_level", 0))
		if next_level > allowed_max:
			var required := BuildingRules.required_brewery_level(balance, kind, next_level)
			if required > 0:
				return _fail("locked", "Улучшение доступно на Пивоварне %d" % required)
			return _fail("locked", "Улучшение пока недоступно")
		if kind == "wall":
			var next_type := BuildingRules.wall_type_for_level(balance, next_level)
			if not next_type in (avail.get("allowed", []) as Array):
				return _fail("locked", "Этот тип стены пока недоступен")
	var cost := BuildingRules.upgrade_cost(balance, kind, current_level)
	if cost.is_empty():
		return _fail("max_level", "Достигнут максимальный уровень")
	if not can_afford(cost):
		return _fail("resources", missing_cost_message(cost))
	return _ok({"cost": cost, "next_level": next_level})


func upgrade_building(building_id: int) -> Dictionary:
	var check := check_upgrade(building_id)
	if not bool(check["ok"]):
		return check
	var building := building_by_id(building_id)
	var cost: Dictionary = check["cost"]
	_spend(cost)
	building["level"] = int(check["next_level"])
	mutated.emit()
	return _ok({"id": building_id, "level": int(building["level"]), "cost": cost})


func check_collect(building_id: int) -> Dictionary:
	var building := building_by_id(building_id)
	if building.is_empty():
		return _fail("missing", "Постройка не найдена")
	var kind := str(building["kind"])
	if not BuildingRules.is_well(kind):
		return _fail("not_well", "Здесь нечего собирать")
	var resource_id := BuildingRules.well_resource(balance, kind)
	var free_space := capacity_for(resource_id) - int(resources.get(resource_id, 0))
	if free_space <= 0:
		return _fail("storage_full", "Хранилища полны: ресурс «%s» не помещается" % resource_label(resource_id))
	var stored := float(building.get("stored", 0.0))
	var amount := mini(int(floor(stored)), free_space)
	if amount <= 0:
		return _fail("empty", "Скважина ещё не накопила ресурс")
	return _ok({"amount": amount, "resource": resource_id})


func collect(building_id: int) -> Dictionary:
	var check := check_collect(building_id)
	if not bool(check["ok"]):
		return check
	var building := building_by_id(building_id)
	var amount := int(check["amount"])
	var resource_id := str(check["resource"])
	building["stored"] = maxf(0.0, float(building.get("stored", 0.0)) - float(amount))
	resources[resource_id] = int(resources.get(resource_id, 0)) + amount
	mutated.emit()
	return _ok({"amount": amount, "resource": resource_id})


func _spend(cost: Dictionary) -> void:
	for resource_id in cost.keys():
		resources[resource_id] = int(resources.get(resource_id, 0)) - int(cost[resource_id])


func add_resources(resource_id: String, amount: int) -> void:
	## Для тестов и будущих наград. Не позволяет превысить вместимость.
	if not resources.has(resource_id) or amount <= 0:
		return
	var capacity := capacity_for(resource_id)
	var before := int(resources[resource_id])
	resources[resource_id] = clampi(before + amount, 0, capacity)
	if int(resources[resource_id]) != before:
		mutated.emit()


func remove_resources(resource_id: String, amount: int) -> int:
	## Списание потерь защитника в матче. Возвращает фактически списанное.
	if not resources.has(resource_id) or amount <= 0:
		return 0
	var before := int(resources[resource_id])
	resources[resource_id] = maxi(0, before - amount)
	var removed := before - int(resources[resource_id])
	if removed > 0:
		mutated.emit()
	return removed


func grant_army_units(kind: String, count: int) -> int:
	## Бесплатная выдача воинов по правилу нехватки перед матчем (этап 6).
	## Не проверяет места Бара: это именно страховочная выдача.
	if kind not in TRAINABLE_KINDS or count <= 0:
		return 0
	army[kind] = int(army.get(kind, 0)) + count
	mutated.emit()
	return count


# ---------------------------------------------------------------------------
# Армия: найм воинов в Бар и расход при высадке
# ---------------------------------------------------------------------------

func army_slots_total() -> int:
	for building in buildings:
		if str(building["kind"]) == "bar":
			return int(level_entry(building).get("army_slots", 0))
	return 0


func army_slots_used() -> int:
	var used := 0
	for kind in TRAINABLE_KINDS:
		used += int(army.get(kind, 0)) * int(balance["fighters"][kind]["army_slots"])
	return used


func army_total() -> int:
	var total := 0
	for kind in TRAINABLE_KINDS:
		total += int(army.get(kind, 0))
	return total


func check_train(kind: String) -> Dictionary:
	if kind not in TRAINABLE_KINDS:
		return _fail("unknown", "Этого воина нельзя нанять")
	var fighter: Dictionary = balance["fighters"][kind]
	var required_level := int(fighter.get("unlock_brewery_level", 1))
	if required_level > brewery_level():
		return _fail("locked", "Нужна Пивоварня %d" % required_level)
	if count_buildings("bar") <= 0:
		return _fail("no_bar", "Сначала постройте Бар")
	var slots := int(fighter.get("army_slots", 0))
	if army_slots_used() + slots > army_slots_total():
		return _fail("no_slots", "Нет свободных мест в армии")
	var cost: Dictionary = fighter.get("cost", {}) as Dictionary
	if not can_afford(cost):
		return _fail("resources", missing_cost_message(cost))
	return _ok({"cost": cost, "slots": slots})


func train_unit(kind: String) -> Dictionary:
	var check := check_train(kind)
	if not bool(check["ok"]):
		return check
	var cost: Dictionary = check["cost"]
	_spend(cost)
	army[kind] = int(army.get(kind, 0)) + 1
	mutated.emit()
	return _ok({"kind": kind, "count": int(army[kind]), "cost": cost})


func consume_army_unit(kind: String) -> bool:
	## Высадка воина в бою расходует его из армии. Возвращает true при успехе.
	if int(army.get(kind, 0)) <= 0:
		return false
	army[kind] = int(army[kind]) - 1
	mutated.emit()
	return true


func advance(delta_seconds: float) -> bool:
	## Скважины добывают ресурс постоянно и сами перечисляют целые единицы в
	## запас деревни. Если склад полон, добыча остаётся в буфере скважины (не
	## выше её вместимости) и автоматически уйдёт в запас, как только появится
	## место. Дробный остаток производства тоже сохраняется в буфере.
	if delta_seconds <= 0.0 or not is_finite(delta_seconds):
		return false
	var multiplier := float(balance["wells"].get("test_production_multiplier", 1))
	var changed := false
	for building in buildings:
		var kind := str(building["kind"])
		if not BuildingRules.is_well(kind):
			continue
		var level := int(building["level"])
		var capacity := float(BuildingRules.well_capacity(balance, kind, level))
		var stored := float(building.get("stored", 0.0))
		var well_changed := false
		if stored < capacity:
			var rate := BuildingRules.well_rate_per_minute(balance, kind, level)
			var added := rate * multiplier * delta_seconds / 60.0
			var new_stored := minf(capacity, stored + added)
			if new_stored > stored:
				stored = new_stored
				well_changed = true
		var resource_id := BuildingRules.well_resource(balance, kind)
		var free_space := capacity_for(resource_id) - int(resources.get(resource_id, 0))
		if free_space > 0 and stored >= 1.0:
			var amount := mini(int(floor(stored)), free_space)
			if amount > 0:
				stored -= float(amount)
				resources[resource_id] = int(resources.get(resource_id, 0)) + amount
				well_changed = true
		if well_changed:
			building["stored"] = stored
			changed = true
	return changed


# ---------------------------------------------------------------------------
# Сохранение
# ---------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var saved_buildings: Array = []
	for building in buildings:
		var origin: Vector2i = building["origin"]
		saved_buildings.append({
			"id": int(building["id"]),
			"kind": str(building["kind"]),
			"origin": [origin.x, origin.y],
			"level": int(building["level"]),
			"stored": snappedf(float(building.get("stored", 0.0)), 0.001),
		})
	var saved_resources := {}
	for resource_id in RESOURCE_IDS:
		saved_resources[resource_id] = int(resources.get(resource_id, 0))
	var saved_army := {}
	for kind in TRAINABLE_KINDS:
		saved_army[kind] = int(army.get(kind, 0))
	return {
		"version": SAVE_VERSION,
		"next_id": next_id,
		"resources": saved_resources,
		"army": saved_army,
		"buildings": saved_buildings,
		"world": [grid_size.x, grid_size.y],
	}
