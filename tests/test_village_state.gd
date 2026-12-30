extends "res://tests/test_case.gd"
## Модель деревни этапа 2: лимиты, ресурсы, размещение, улучшения, добыча, сохранение.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _fresh() -> VillageState:
	return VillageState.create_new(data)


func _rich(state: VillageState) -> void:
	## Щедрый запас только для проверки правил, не зависящих от накопления.
	state.resources["melnik"] = 1000000
	state.resources["badlight"] = 1000000


func _free_ok_origin(state: VillageState, kind: String) -> Vector2i:
	var footprint_size := BuildingRules.footprint(data, kind)
	for y in range(state.village_origin.y, state.village_origin.y + state.village_size.y - footprint_size.y + 1):
		for x in range(state.village_origin.x, state.village_origin.x + state.village_size.x - footprint_size.x + 1):
			var origin := Vector2i(x, y)
			if bool(state.check_new_build(kind, origin)["ok"]):
				return origin
	return GridMath.INVALID_CELL


func _geometry_free(state: VillageState, kind: String, origin: Vector2i) -> bool:
	var footprint_size := BuildingRules.footprint(data, kind)
	for dy in range(footprint_size.y):
		for dx in range(footprint_size.x):
			if not state.building_at(origin + Vector2i(dx, dy)).is_empty():
				return false
	return true


func _geometric_origin(state: VillageState, kind: String) -> Vector2i:
	var footprint_size := BuildingRules.footprint(data, kind)
	for y in range(state.village_origin.y, state.village_origin.y + state.village_size.y - footprint_size.y + 1):
		for x in range(state.village_origin.x, state.village_origin.x + state.village_size.x - footprint_size.x + 1):
			var origin := Vector2i(x, y)
			if _geometry_free(state, kind, origin):
				return origin
	return GridMath.INVALID_CELL


func _origin_with_reason(state: VillageState, kind: String, reason: String) -> Vector2i:
	var footprint_size := BuildingRules.footprint(data, kind)
	for y in range(state.village_origin.y, state.village_origin.y + state.village_size.y - footprint_size.y + 1):
		for x in range(state.village_origin.x, state.village_origin.x + state.village_size.x - footprint_size.x + 1):
			var origin := Vector2i(x, y)
			if str(state.check_new_build(kind, origin)["reason"]) == reason:
				return origin
	return GridMath.INVALID_CELL


func _first_kind(state: VillageState, kind: String) -> Dictionary:
	for building in state.buildings:
		if str(building["kind"]) == kind:
			return building
	return {}


func test_initial_village():
	var state := _fresh()
	check_eq(state.resources, {"melnik": 500, "badlight": 250}, "стартовые ресурсы 500 и 250")
	check_eq(state.buildings.size(), 1, "в новой деревне одна постройка")
	var main_building := state.brewery()
	check_eq(str(main_building["kind"]), "brewery", "это Пивоварня")
	check_eq(int(main_building["level"]), 1, "стартовый уровень Пивоварни 1")
	check_eq(main_building["origin"], Vector2i(33, 33), "Пивоварня 4×4 по центру зоны 60×60")
	check_eq(state.brewery_level(), 1, "уровень Пивоварни")
	check_eq(int(state.building_at(Vector2i(33, 33)).get("id", -1)), int(main_building["id"]), "клетка 33:33 занята Пивоварней")
	check_eq(int(state.building_at(Vector2i(36, 36)).get("id", -1)), int(main_building["id"]), "клетка 36:36 занята Пивоварней")
	check_true(state.building_at(Vector2i(32, 33)).is_empty(), "слева от Пивоварни пусто")
	check_true(state.building_at(Vector2i(37, 36)).is_empty(), "справа от Пивоварни пусто")
	check_eq(state.capacity_for("melnik"), 1000, "стартовая вместимость Мельника 1000")
	check_eq(state.capacity_for("badlight"), 1000, "стартовая вместимость Бадлайта 1000")
	check_eq(state.next_id, 2, "следующий id постройки")
	check_eq(state.footprint_of(main_building), Vector2i(4, 4), "основание Пивоварни 4×4")
	check_eq(state.footprint_cells(main_building).size(), 16, "16 клеток Пивоварни")


func test_new_game_starter_wells():
	var state := VillageState.create_new_game(data)
	check_eq(state.resources, {"melnik": 500, "badlight": 250}, "новая игра: стартовые ресурсы 500/250")
	check_eq(state.buildings.size(), 3, "новая игра: Пивоварня и две стартовые скважины")
	check_eq(state.count_buildings("brewery"), 1, "новая игра: одна Пивоварня")
	check_eq(state.count_buildings("melnik_well"), 1, "новая игра: одна скважина Мельника")
	check_eq(state.count_buildings("badlight_well"), 1, "новая игра: одна скважина Бадлайта")
	var brewery := state.brewery()
	check_eq(brewery.get("origin"), Vector2i(33, 33), "новая игра: Пивоварня по центру")
	check_eq(int(brewery.get("id", -1)), 1, "новая игра: id Пивоварни 1")
	var melnik_well := state.building_at(VillageState.STARTER_MELNIK_WELL_ORIGIN)
	check_eq(str(melnik_well.get("kind", "")), "melnik_well", "стартовая скважина слева от Пивоварни — Мельника")
	check_eq(int(melnik_well.get("level", 0)), 1, "скважина Мельника на старте 1-го уровня")
	check_eq(int(melnik_well.get("id", -1)), 2, "скважина Мельника получила id 2")
	check_eq(int(state.building_at(Vector2i(27, 37)).get("id", -1)), 2, "скважина Мельника занимает весь след 2×2")
	var badlight_well := state.building_at(VillageState.STARTER_BADLIGHT_WELL_ORIGIN)
	check_eq(str(badlight_well.get("kind", "")), "badlight_well", "стартовая скважина справа от Пивоварни — Бадлайта")
	check_eq(int(badlight_well.get("level", 0)), 1, "скважина Бадлайта на старте 1-го уровня")
	check_eq(int(badlight_well.get("id", -1)), 3, "скважина Бадлайта получила id 3")
	check_eq(int(state.building_at(Vector2i(37, 27)).get("id", -1)), 3, "скважина Бадлайта занимает весь след 2×2")
	check_eq(state.next_id, 4, "новая игра: следующий id постройки 4")
	check_true(state.building_at(Vector2i(32, 33)).is_empty(), "новая игра: между Пивоварней и скважиной остаётся проход")
	check_true(state.building_at(Vector2i(37, 36)).is_empty(), "новая игра: справа от Пивоварни остаётся свободная клетка")
	check_eq(state.capacity_for("melnik"), 1000, "новая игра: стартовая вместимость Мельника 1000")
	check_eq(state.capacity_for("badlight"), 1000, "новая игра: стартовая вместимость Бадлайта 1000")
	check_true(state.advance(6.0), "новая игра: стартовые скважины сразу добывают")
	check_eq(int(state.resources["melnik"]), 510, "за 6 секунд скважина Мельника дала 10 Мельника")
	check_eq(int(state.resources["badlight"]), 255, "за 6 секунд скважина Бадлайта дала 5 Бадлайта")

	var base := VillageState.create_new(data)
	check_eq(base.buildings.size(), 1, "базовая фабрика create_new по-прежнему даёт только Пивоварню")
	check_eq(base.count_buildings("melnik_well"), 0, "базовая фабрика не добавляет скважин")


func test_brewery_upgrade():
	var state := _fresh()
	var brewery_id := int(state.brewery()["id"])
	var before := state.resources.duplicate()
	var blocked := state.check_upgrade(brewery_id)
	check_true(not bool(blocked["ok"]), "Пивоварня 2 недоступна со стартовыми ресурсами")
	check_eq(str(blocked["reason"]), "resources", "причина — нехватка ресурсов")
	check_true(str(blocked["message"]).contains("Мельник"), "сообщение говорит, чего не хватает")
	var failed := state.upgrade_building(brewery_id)
	check_true(not bool(failed["ok"]), "улучшение без ресурсов не проходит")
	check_eq(state.brewery_level(), 1, "уровень не изменился")
	check_eq(state.resources, before, "ресурсы не списаны при неудаче")

	_rich(state)
	var check := state.check_upgrade(brewery_id)
	check_true(bool(check["ok"]), "с деньгами улучшение доступно")
	check_eq(check["cost"], {"melnik": 5000, "badlight": 2000}, "цена Пивоварни 2")
	var upgraded := state.upgrade_building(brewery_id)
	check_true(bool(upgraded["ok"]), "Пивоварня улучшена")
	check_eq(state.brewery_level(), 2, "уровень Пивоварни стал 2")
	check_eq(int(state.resources["melnik"]), 1000000 - 5000, "списано 5000 Мельника")
	check_eq(int(state.resources["badlight"]), 1000000 - 2000, "списано 2000 Бадлайта")
	check_eq(str(state.check_upgrade(brewery_id)["reason"]), "max_level", "выше 2-го уровня Пивоварни нет")
	check_eq(int(state.level_entry(state.brewery())["hp"]), 3500, "здоровье Пивоварни 2")
	check_eq(state.capacity_for("melnik"), 1000, "вместимость Пивоварни не растёт со вторым уровнем")


func test_wall_limit_on_brewery_one_and_two():
	var state := _fresh()
	_rich(state)
	var start_melnik := int(state.resources["melnik"])
	for index in range(30):
		var origin := _free_ok_origin(state, "wall")
		check_true(origin.x >= 0, "есть свободное место для стены №%d" % (index + 1))
		if origin.x < 0:
			return
		var result := state.place_building("wall", origin)
		check_true(bool(result["ok"]), "стена №%d поставлена: %s" % [index + 1, str(result["message"])])
	check_eq(state.count_buildings("wall"), 30, "на Пивоварне 1 стоит 30 стен")
	check_eq(int(state.resources["melnik"]), start_melnik - 30 * 50, "30 жёлтых стен стоили 1500 Мельника")
	var blocked_origin := _origin_with_reason(state, "wall", "limit")
	check_true(blocked_origin.x >= 0, "на свободном месте 31-я стена упирается в лимит")
	var wall_31 := state.place_building("wall", blocked_origin)
	check_true(not bool(wall_31["ok"]), "31-ю стену поставить нельзя")
	check_eq(str(wall_31["reason"]), "limit", "причина отказа — лимит 30")
	check_eq(str(wall_31["message"]), "Достигнут лимит: 30 из 30", "текст отказа")
	check_eq(state.count_buildings("wall"), 30, "стен по-прежнему 30")
	check_eq(int(state.resources["melnik"]), start_melnik - 30 * 50, "неудачная попытка не списала ресурсы")

	var brewery_upgrade := state.upgrade_building(int(state.brewery()["id"]))
	check_true(bool(brewery_upgrade["ok"]), "Пивоварня 2 открывает новые лимиты")
	var game_origin := _free_ok_origin(state, "wall")
	check_true(game_origin.x >= 0, "после Пивоварни 2 31-я стена помещается")
	var wall_31_ok := state.place_building("wall", game_origin)
	check_true(bool(wall_31_ok["ok"]), "после улучшения Пивоварни 31-я стена поставлена")
	check_eq(state.count_buildings("wall"), 31, "стен стало 31")
	while state.count_buildings("wall") < 60:
		var origin := _free_ok_origin(state, "wall")
		if origin.x < 0:
			check_true(false, "на Пивоварне 2 должно хватать места для 60 стен")
			return
		var result := state.place_building("wall", origin)
		if not bool(result["ok"]):
			check_true(false, "ошибка при постройке стены до 60: %s" % str(result["message"]))
			return
	check_eq(state.count_buildings("wall"), 60, "на Пивоварне 2 можно поставить 60 стен")
	var blocked_61 := _origin_with_reason(state, "wall", "limit")
	check_true(blocked_61.x >= 0, "61-я стена упирается в лимит")
	var wall_61 := state.place_building("wall", blocked_61)
	check_true(not bool(wall_61["ok"]), "61-ю стену поставить нельзя")
	check_eq(str(wall_61["message"]), "Достигнут лимит: 60 из 60", "текст отказа на Пивоварне 2")


func test_other_limits_and_unlocks():
	var state := _fresh()
	_rich(state)
	var limits_one := {
		"melnik_well": 2, "badlight_well": 2, "melnik_storage": 2,
		"badlight_storage": 2, "cannon": 2, "crane": 1, "bar": 1,
	}
	for kind in limits_one.keys():
		for index in range(int(limits_one[kind])):
			var origin := _free_ok_origin(state, kind)
			check_true(origin.x >= 0, "есть место для %s №%d" % [kind, index + 1])
			if origin.x < 0:
				return
			var result := state.place_building(kind, origin)
			check_true(bool(result["ok"]), "%s №%d поставлен: %s" % [kind, index + 1, str(result["message"])])
		var blocked_origin := _origin_with_reason(state, kind, "limit")
		check_true(blocked_origin.x >= 0, "%s: лимит достигнут на свободном месте" % kind)
		check_eq(str(state.check_new_build(kind, blocked_origin)["reason"]), "limit", "%s: причина — лимит" % kind)

	var altar_origin := _geometric_origin(state, "altar")
	check_true(altar_origin.x >= 0, "для алтаря есть свободное место")
	var locked_altar := state.check_new_build("altar", altar_origin)
	check_true(not bool(locked_altar["ok"]), "алтарь недоступен на Пивоварне 1")
	check_eq(str(locked_altar["reason"]), "locked", "причина — закрыто")
	check_eq(str(locked_altar["message"]), "Доступно на Пивоварне 2", "подсказка про Пивоварню 2")

	var first_well := _first_kind(state, "melnik_well")
	var well_id := int(first_well["id"])
	var well_upgrade := state.upgrade_building(well_id)
	check_true(bool(well_upgrade["ok"]), "скважина улучшается до 2-го уровня на Пивоварне 1")
	check_eq(int(state.building_by_id(well_id)["level"]), 2, "уровень скважины 2")
	var well_locked := state.check_upgrade(well_id)
	check_true(not bool(well_locked["ok"]), "скважина ур. 3 закрыта на Пивоварне 1")
	check_eq(str(well_locked["reason"]), "locked", "причина — нужен следующий уровень Пивоварни")
	check_true(str(well_locked["message"]).contains("Пивоварне 2"), "подсказка про Пивоварню 2")
	var cannon_id := int(_first_kind(state, "cannon")["id"])
	check_eq(str(state.check_upgrade(cannon_id)["reason"]), "locked", "пушка 2 закрыта на Пивоварне 1")
	var crane_id := int(_first_kind(state, "crane")["id"])
	check_eq(str(state.check_upgrade(crane_id)["reason"]), "locked", "кран 2 закрыт на Пивоварне 1")

	var upgraded := state.upgrade_building(int(state.brewery()["id"]))
	check_true(bool(upgraded["ok"]), "Пивоварня стала 2-й")
	var altar_origin_two := _geometric_origin(state, "altar")
	check_true(altar_origin_two.x >= 0, "на Пивоварне 2 есть место для алтаря")
	var altar_result := state.place_building("altar", altar_origin_two)
	check_true(bool(altar_result["ok"]), "алтарь открылся на Пивоварне 2: %s" % str(altar_result["message"]))
	check_eq(state.count_buildings("altar"), 1, "алтарь построен")

	var third_well_origin := _free_ok_origin(state, "melnik_well")
	check_true(third_well_origin.x >= 0, "на Пивоварне 2 есть место для третьей скважины")
	var third_well := state.place_building("melnik_well", third_well_origin)
	check_true(bool(third_well["ok"]), "третья скважина Мельника разрешена на Пивоварне 2")
	check_eq(state.count_buildings("melnik_well"), 3, "скважин Мельника стало 3")
	var second_crane_origin := _free_ok_origin(state, "crane")
	check_true(second_crane_origin.x >= 0, "есть место для второго крана")
	var second_crane := state.place_building("crane", second_crane_origin)
	check_true(bool(second_crane["ok"]), "второй кран разрешён на Пивоварне 2")
	check_eq(state.count_buildings("crane"), 2, "кранов стало 2")
	var well_third_level := state.upgrade_building(well_id)
	check_true(bool(well_third_level["ok"]), "на Пивоварне 2 скважина улучшается до 3-го уровня")
	check_eq(int(state.building_by_id(well_id)["level"]), 3, "уровень скважины 3")
	var cannon_second_level := state.upgrade_building(cannon_id)
	check_true(bool(cannon_second_level["ok"]), "на Пивоварне 2 пушка улучшается до 2-го уровня")
	check_eq(int(state.building_by_id(cannon_id)["level"]), 2, "уровень пушки 2")


func test_zone_and_overlap_rules():
	var state := _fresh()
	_rich(state)
	check_eq(str(state.check_new_build("wall", Vector2i(34, 34))["reason"]), "occupied", "нельзя строить на Пивоварне")
	check_eq(str(state.check_new_build("wall", Vector2i(4, 5))["reason"]), "outside_zone", "клетка 4:5 вне центральной зоны")
	check_true(bool(state.check_new_build("wall", Vector2i(5, 5))["ok"]), "угол центральной зоны 5:5 доступен")
	check_true(bool(state.check_new_build("wall", Vector2i(64, 64))["ok"]), "дальний угол центральной зоны 64:64 доступен")
	check_eq(str(state.check_new_build("wall", Vector2i(65, 64))["reason"]), "outside_zone", "клетка 65:64 уже внешняя полоса")
	check_eq(str(state.check_new_build("melnik_well", Vector2i(64, 64))["reason"]), "outside_zone", "скважина 2×2 не может вылезти за зону")
	check_true(bool(state.check_new_build("melnik_well", Vector2i(63, 63))["ok"]), "скважина 2×2 помещается в 63:63..64:64")
	check_true(bool(state.check_new_build("bar", Vector2i(62, 62))["ok"]), "Бар 3×3 помещается в углу 62:62..64:64")
	check_eq(str(state.check_new_build("bar", Vector2i(63, 62))["reason"]), "outside_zone", "Бар 3×3 не выходит за зону")
	check_eq(str(state.check_new_build("bar", Vector2i(4, 5))["reason"]), "outside_zone", "Бар нельзя ставить левее зоны")

	var placed := state.place_building("badlight_well", Vector2i(5, 5))
	check_true(bool(placed["ok"]), "скважина Бадлайта поставлена в 5:5")
	var building_id := int(placed.get("id", -1))
	check_eq(int(state.building_at(Vector2i(5, 5)).get("id", -1)), building_id, "5:5 занята скважиной")
	check_eq(int(state.building_at(Vector2i(6, 6)).get("id", -1)), building_id, "6:6 занята скважиной")
	check_true(state.building_at(Vector2i(7, 5)).is_empty(), "7:5 свободна")
	check_eq(str(state.check_new_build("wall", Vector2i(6, 6))["reason"]), "occupied", "на 6:6 нельзя поставить стену")
	check_true(bool(state.check_new_build("wall", Vector2i(7, 7))["ok"]), "7:7 свободна для стены")
	check_eq(state.footprint_cells(state.building_by_id(building_id)).size(), 4, "скважина занимает 4 клетки")


func test_moving_building():
	var state := _fresh()
	_rich(state)
	var placed := state.place_building("melnik_well", Vector2i(5, 5))
	check_true(bool(placed["ok"]), "скважина Мельника поставлена")
	var well_id := int(placed.get("id", -1))
	var before_resources := state.resources.duplicate()
	var moved := state.move_building(well_id, Vector2i(30, 30))
	check_true(bool(moved["ok"]), "скважина перенесена в 30:30: %s" % str(moved["message"]))
	check_eq(state.building_by_id(well_id)["origin"], Vector2i(30, 30), "новая позиция сохранена")
	check_true(state.building_at(Vector2i(5, 5)).is_empty(), "старая клетка 5:5 освобождена")
	check_true(state.building_at(Vector2i(6, 6)).is_empty(), "старая клетка 6:6 освобождена")
	check_eq(int(state.building_at(Vector2i(31, 31)).get("id", -1)), well_id, "новая клетка 31:31 занята")
	check_eq(state.resources, before_resources, "перемещение бесплатное")

	var overlap_self := state.move_building(well_id, Vector2i(30, 31))
	check_true(bool(overlap_self["ok"]), "перемещение с перекрытием собственного старого следа разрешено")
	check_eq(state.building_by_id(well_id)["origin"], Vector2i(30, 31), "скважина сдвинулась на клетку вниз")
	check_true(state.building_at(Vector2i(30, 30)).is_empty(), "верхняя старая клетка освободилась")
	var origin_before: Vector2i = state.building_by_id(well_id)["origin"]
	var into_brewery := state.move_building(well_id, Vector2i(34, 34))
	check_true(not bool(into_brewery["ok"]), "нельзя перенести скважину на Пивоварню")
	check_eq(str(into_brewery["reason"]), "occupied", "причина — место занято")
	check_eq(state.building_by_id(well_id)["origin"], origin_before, "после отказа позиция не изменилась")
	var outside := state.move_building(well_id, Vector2i(64, 64))
	check_true(not bool(outside["ok"]), "нельзя вынести скважину за зону")
	check_eq(str(outside["reason"]), "outside_zone", "причина — вне зоны")
	check_eq(state.building_by_id(well_id)["origin"], origin_before, "позиция после отказа вне зоны не изменилась")
	check_eq(int(state.building_at(Vector2i(33, 33)).get("id", -1)), int(state.brewery()["id"]), "Пивоварня осталась на месте")

	var brewery_id := int(state.brewery()["id"])
	var brewery_moved := state.move_building(brewery_id, Vector2i(34, 33))
	check_true(bool(brewery_moved["ok"]), "Пивоварню тоже можно перенести: %s" % str(brewery_moved["message"]))
	check_eq(state.building_by_id(brewery_id)["origin"], Vector2i(34, 33), "новая позиция Пивоварни")
	check_true(state.building_at(Vector2i(33, 33)).is_empty(), "старая клетка 33:33 освобождена")
	check_eq(int(state.building_at(Vector2i(37, 36)).get("id", -1)), brewery_id, "новая клетка 37:36 занята Пивоварней")
	check_eq(state.capacity_for("melnik"), 1000, "вместимость при перемещении не меняется")


func test_upgrade_paths_and_wall_color():
	var state := _fresh()
	_rich(state)
	var placed_well := state.place_building("melnik_well", Vector2i(5, 5))
	var well_id := int(placed_well.get("id", -1))
	check_eq(int(state.resources["badlight"]), 1000000 - 150, "постройка скважины Мельника списала 150 Бадлайта")
	var well_two := state.upgrade_building(well_id)
	check_true(bool(well_two["ok"]), "скважина улучшена до ур. 2")
	check_eq(int(state.building_by_id(well_id)["level"]), 2, "уровень скважины 2")
	check_eq(int(state.resources["badlight"]), 1000000 - 150 - 300, "улучшение до ур. 2 стоило 300 Бадлайта")
	check_eq(str(state.check_upgrade(well_id)["message"]), "Улучшение доступно на Пивоварне 2", "подсказка об улучшении скважины")

	var placed_wall := state.place_building("wall", Vector2i(10, 10))
	var wall_id := int(placed_wall.get("id", -1))
	check_true(bool(placed_wall["ok"]), "жёлтая стена поставлена")
	check_eq(int(state.resources["melnik"]), 1000000 - 50, "жёлтая стена стоила 50 Мельника")
	var wall_blocked := state.check_upgrade(wall_id)
	check_true(not bool(wall_blocked["ok"]), "синяя стена закрыта на Пивоварне 1")
	check_eq(str(wall_blocked["reason"]), "locked", "причина — уровень Пивоварни")
	check_true(str(wall_blocked["message"]).contains("Пивоварне 2"), "сообщение называет Пивоварню 2")
	var failed_blue := state.upgrade_building(wall_id)
	check_true(not bool(failed_blue["ok"]), "без Пивоварни 2 стена не синеет")
	check_eq(int(state.building_by_id(wall_id)["level"]), 1, "стена осталась жёлтой")

	var brewery_up := state.upgrade_building(int(state.brewery()["id"]))
	check_true(bool(brewery_up["ok"]), "Пивоварня стала 2-й")
	var blue_check := state.check_upgrade(wall_id)
	check_true(bool(blue_check["ok"]), "синяя стена доступна на Пивоварне 2")
	check_eq(blue_check["cost"], {"badlight": 100}, "улучшение стены стоит 100 Бадлайта")
	var melnik_before := int(state.resources["melnik"])
	var badlight_before := int(state.resources["badlight"])
	var blue := state.upgrade_building(wall_id)
	check_true(bool(blue["ok"]), "жёлтая стена стала синей")
	check_eq(int(state.building_by_id(wall_id)["level"]), 2, "уровень стены 2")
	check_eq(str(BuildingRules.display_name(data, "wall", int(state.building_by_id(wall_id)["level"]))), "Синяя стена", "название стены после улучшения")
	check_eq(int(state.resources["melnik"]), melnik_before, "синяя стена не списывает Мельник")
	check_eq(int(state.resources["badlight"]), badlight_before - 100, "синяя стена списала 100 Бадлайта")
	check_eq(state.count_buildings("wall"), 1, "улучшенная стена занимает одну клетку")
	check_eq(str(state.check_upgrade(wall_id)["reason"]), "max_level", "выше синей стены улучшения нет")

	var check_three := state.check_upgrade(well_id)
	check_true(bool(check_three["ok"]), "на Пивоварне 2 открыт ур. 3 скважины")
	check_eq(check_three["cost"], {"badlight": 700}, "цена ур. 3 скважины Мельника")
	var well_three := state.upgrade_building(well_id)
	check_true(bool(well_three["ok"]), "скважина стала уровня 3")
	check_eq(int(state.building_by_id(well_id)["level"]), 3, "уровень скважины 3")
	check_eq(state.check_upgrade(well_id)["cost"], {"badlight": 1400}, "цена ур. 4 скважины Мельника")
	var well_four := state.upgrade_building(well_id)
	check_true(bool(well_four["ok"]), "скважина стала уровня 4")
	check_eq(int(state.building_by_id(well_id)["level"]), 4, "уровень скважины 4")
	check_eq(str(state.check_upgrade(well_id)["reason"]), "max_level", "выше 4-го уровня скважины нет")
	check_eq(BuildingRules.well_capacity(data, "melnik_well", 4), 500, "буфер скважины 4-го уровня — 500")


func test_well_production_and_collection():
	var state := _fresh()
	var placed := state.place_building("melnik_well", Vector2i(5, 5))
	check_true(bool(placed["ok"]), "скважина Мельника построена")
	var well_id := int(placed.get("id", -1))
	check_eq(state.resources, {"melnik": 500, "badlight": 100}, "старт 500/250 минус 150 Бадлайта за скважину")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.0001, "новая скважина пуста")
	state.advance(60.0)
	check_eq(int(state.resources["melnik"]), 600, "добыча сама пополнила запас: 500 → 600")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.001, "целая добыча ушла на склад без клика")
	state.advance(0.3)
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.5, 0.001, "за 0,3 с накапало 0,5")
	var empty := state.collect(well_id)
	check_true(not bool(empty["ok"]), "дробные полклетки не собираются")
	check_eq(str(empty["reason"]), "empty", "причина — пока пусто")
	state.advance(0.3)
	check_eq(int(state.resources["melnik"]), 601, "целая единица сама ушла на склад за 0,6 с")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.001, "дробный остаток не потерян и не превратился в лишнее")

	# Полный склад: производство останавливается в буфере скважины и не теряется.
	state.resources["melnik"] = 1000
	state.advance(60.0)
	check_eq(int(state.resources["melnik"]), 1000, "полный склад не превышен")
	check_approx(float(state.building_by_id(well_id)["stored"]), 100.0, 0.001, "100 Мельника остались в буфере")
	state.advance(60.0)
	check_approx(float(state.building_by_id(well_id)["stored"]), 200.0, 0.001, "буфер скважины заполнен до 200")
	state.advance(60.0)
	check_approx(float(state.building_by_id(well_id)["stored"]), 200.0, 0.001, "свыше 200 скважина не копит")
	var full := state.collect(well_id)
	check_true(not bool(full["ok"]), "в полное хранилище не забрать")
	check_eq(str(full["reason"]), "storage_full", "причина — хранилища полны")
	check_approx(float(state.building_by_id(well_id)["stored"]), 200.0, 0.001, "накопленное в скважине не пропало")
	# Освободили место (например, потратили ресурс) — излишек уходит сам.
	state.resources["melnik"] = 954
	state.building_by_id(well_id)["stored"] = 45.0
	state.advance(0.6)
	check_eq(int(state.resources["melnik"]), 1000, "после освобождения места буфер ушёл на склад без клика")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.001, "буфер разгружен автоматически")

	# Ручной сбор излишка из буфера тоже остаётся доступен.
	state.resources["badlight"] = 300
	var storage := state.place_building("melnik_storage", Vector2i(8, 5))
	check_true(bool(storage["ok"]), "построено хранилище Мельника")
	check_eq(state.capacity_for("melnik"), 2000, "вместимость выросла до 2000")
	state.resources["melnik"] = 1000
	state.building_by_id(well_id)["stored"] = 5.0
	var rest := state.collect(well_id)
	check_true(bool(rest["ok"]), "излишек можно забрать вручную")
	check_eq(int(rest["amount"]), 5, "вручную собран излишек 5")
	check_eq(int(state.resources["melnik"]), 1005, "запас стал 1005")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.001, "буфер после ручного сбора пуст")
	check_eq(str(state.check_collect(int(state.brewery()["id"]))["reason"]), "not_well", "из Пивоварни ресурсы не собирают")


func test_capacity_storage_and_add_resources():
	var state := _fresh()
	check_eq(state.capacity_for("melnik"), 1000, "стартовая вместимость Мельника")
	check_eq(state.capacity_for("badlight"), 1000, "стартовая вместимость Бадлайта")
	_rich(state)
	var melnik_storage := state.place_building("melnik_storage", Vector2i(5, 5))
	check_true(bool(melnik_storage["ok"]), "хранилище Мельника построено")
	check_eq(state.capacity_for("melnik"), 2000, "хранилище Мельника +1000")
	check_eq(state.capacity_for("badlight"), 1000, "вместимость Бадлайта не изменилась")
	check_eq(int(state.resources["badlight"]), 1000000 - 300, "хранилище Мельника стоило 300 Бадлайта")
	var badlight_storage := state.place_building("badlight_storage", Vector2i(8, 5))
	check_true(bool(badlight_storage["ok"]), "хранилище Бадлайта построено")
	check_eq(state.capacity_for("badlight"), 2000, "хранилище Бадлайта +1000")
	check_eq(int(state.resources["melnik"]), 1000000 - 300, "хранилище Бадлайта стоило 300 Мельника")
	var storage_up := state.upgrade_building(int(melnik_storage["id"]))
	check_true(bool(storage_up["ok"]), "хранилище Мельника улучшено до ур. 2")
	check_eq(state.capacity_for("melnik"), 1000 + 1500, "хранилище ур. 2 даёт 1500 вместимости")
	check_eq(int(state.resources["badlight"]), 1000000 - 300 - 500, "улучшение стоило 500 Бадлайта")
	var bad_storage_up := state.upgrade_building(int(badlight_storage["id"]))
	check_true(bool(bad_storage_up["ok"]), "хранилище Бадлайта улучшено")
	check_eq(int(state.resources["melnik"]), 1000000 - 300 - 500, "его улучшение стоило 500 Мельника")

	var capped := _fresh()
	capped.add_resources("melnik", 1000)
	check_eq(int(capped.resources["melnik"]), 1000, "пополнение не превышает вместимость 1000")
	capped.add_resources("melnik", 1000)
	check_eq(int(capped.resources["melnik"]), 1000, "повторное пополнение тоже ограничено")
	var bar_built := capped.place_building("bar", Vector2i(5, 5))
	check_true(bool(bar_built["ok"]), "Бар построен за 400")
	check_eq(int(capped.resources["melnik"]), 600, "осталось 600 Мельника")
	capped.add_resources("melnik", 1000)
	check_eq(int(capped.resources["melnik"]), 1000, "после покупки запас снова не выше 1000")


func test_failed_actions_leave_state_untouched():
	var state := _fresh()
	var wall_origin := _geometric_origin(state, "wall")
	var wall := state.place_building("wall", wall_origin)
	check_true(bool(wall["ok"]), "жёлтая стена поставлена за 50")
	check_eq(int(state.resources["melnik"]), 450, "после стены осталось 450 Мельника")
	var snapshot := state.to_dict()
	var cannon_origin := _geometric_origin(state, "cannon")
	check_true(cannon_origin.x >= 0, "для пушки есть свободное место")
	var cannon_check := state.check_new_build("cannon", cannon_origin)
	check_true(not bool(cannon_check["ok"]), "пушка за 500 недоступна с 450 Мельника")
	check_eq(str(cannon_check["reason"]), "resources", "причина — ресурсы")
	check_true(str(cannon_check["message"]).contains("Мельник 50"), "не хватает ровно 50 Мельника")
	var cannon_fail := state.place_building("cannon", cannon_origin)
	check_true(not bool(cannon_fail["ok"]), "постройка пушки без ресурсов не проходит")
	var storage_origin := _geometric_origin(state, "melnik_storage")
	var storage_check := state.check_new_build("melnik_storage", storage_origin)
	check_true(not bool(storage_check["ok"]), "хранилище за 300 Бадлайта недоступно с 250")
	check_true(str(storage_check["message"]).contains("Бадлайт 50"), "не хватает ровно 50 Бадлайта")
	var storage_fail := state.place_building("melnik_storage", storage_origin)
	check_true(not bool(storage_fail["ok"]), "хранилище без Бадлайта не строится")
	check_eq(state.buildings.size(), 2, "в деревне по-прежнему Пивоварня и стена")
	check_eq(state.count_buildings("cannon"), 0, "пушка не появилась")
	check_eq(state.count_buildings("melnik_storage"), 0, "хранилище не появилось")
	check_eq(state.resources, {"melnik": 450, "badlight": 250}, "отрицательного баланса нет")
	check_eq(state.to_dict(), snapshot, "после неудачных действий состояние не изменилось")


func test_legacy_40x40_save_migrates_to_center():
	# Сохранение до перехода на карту 70 x 70 не содержит поля world.
	var legacy := {
		"version": 2, "next_id": 3,
		"resources": {"melnik": 500, "badlight": 250},
		"army": {"kirill": 0, "egor": 0, "lev": 0},
		"buildings": [
			{"id": 1, "kind": "brewery", "origin": [18, 18], "level": 1, "stored": 0.0},
			{"id": 2, "kind": "wall", "origin": [30, 20], "level": 1, "stored": 0.0},
		],
	}
	var loaded := VillageState.from_dict(data, legacy)
	check_true(loaded != null, "старое сохранение 40×40 читается")
	if loaded != null:
		check_eq(loaded.brewery()["origin"], Vector2i(33, 33), "Пивоварня сдвинута к центру новой площади")
		check_eq(loaded.building_by_id(2)["origin"], Vector2i(45, 35), "остальные постройки сдвинуты на те же 15 клеток")
		check_eq(loaded.building_at(Vector2i(33, 33)).get("id", -1), 1, "поиск по новой клетке находит Пивоварню")
		check_eq(loaded.to_dict()["world"], [70, 70], "новое сохранение помнит размер поля")
	var current := _fresh().to_dict()
	check_true(VillageState.from_dict(data, current) != null, "сохранение 70×70 читается без сдвига")
	var displaced := VillageState.from_dict(data, current)
	if displaced != null:
		check_eq(displaced.brewery()["origin"], Vector2i(33, 33), "новая позиция не сдвигается повторно")
	var foreign := current.duplicate(true)
	foreign["world"] = [60, 60]
	check_true(VillageState.from_dict(data, foreign) == null, "сохранение с чужим размером поля отвергается")


func test_serialization_roundtrip():
	var state := _fresh()
	state.add_resources("melnik", 500)
	state.add_resources("badlight", 500)
	var bad_well := state.place_building("badlight_well", Vector2i(5, 5))
	var mel_well := state.place_building("melnik_well", Vector2i(8, 5))
	check_true(bool(bad_well["ok"]) and bool(mel_well["ok"]), "две скважины построены")
	var bad_well_id := int(bad_well["id"])
	var mel_well_id := int(mel_well["id"])
	var upgraded := state.upgrade_building(mel_well_id)
	check_true(bool(upgraded["ok"]), "скважина Мельника улучшена до ур. 2")
	var wall := state.place_building("wall", Vector2i(12, 8))
	check_true(bool(wall["ok"]), "стена поставлена")
	# Заполняем склады, чтобы добыча осталась в буфере и проверялась сериализация.
	state.resources = {"melnik": 1000, "badlight": 1000}
	state.advance(45.0)
	check_true(float(state.building_by_id(mel_well_id)["stored"]) > 100.0, "скважины успели накопить")
	check_true(float(state.building_by_id(bad_well_id)["stored"]) > 30.0, "скважина Бадлайта тоже накопила")
	var saved := state.to_dict()
	check_eq(int(saved["version"]), 2, "версия сохранения")
	check_eq((saved["buildings"] as Array).size(), 4, "в сохранении четыре постройки")
	var restored := VillageState.from_dict(data, saved)
	check_true(restored != null, "сохранение читается моделью")
	if restored == null:
		return
	check_eq(restored.resources, state.resources, "ресурсы восстановлены")
	check_eq(restored.army, state.army, "армия восстановлена")
	check_eq(restored.buildings.size(), state.buildings.size(), "все постройки восстановлены")
	check_eq(restored.next_id, state.next_id, "следующий id восстановлен")
	check_eq(restored.capacity_for("melnik"), state.capacity_for("melnik"), "вместимость Мельника восстановлена")
	check_eq(restored.capacity_for("badlight"), state.capacity_for("badlight"), "вместимость Бадлайта восстановлена")
	for index in range(state.buildings.size()):
		var original: Dictionary = state.buildings[index]
		var copy: Dictionary = restored.buildings[index]
		check_eq(int(copy["id"]), int(original["id"]), "id постройки %d" % index)
		check_eq(str(copy["kind"]), str(original["kind"]), "вид постройки %d" % index)
		check_eq(copy["origin"], original["origin"], "позиция постройки %d" % index)
		check_eq(int(copy["level"]), int(original["level"]), "уровень постройки %d" % index)
		check_approx(float(copy["stored"]), float(original["stored"]), 0.002, "накопление постройки %d" % index)
	check_eq(restored.building_at(Vector2i(8, 5)).get("id", -1), mel_well_id, "поиск по клетке после загрузки")
	check_eq(restored.building_at(Vector2i(33, 33)).get("kind", ""), "brewery", "Пивоварня на месте после загрузки")

	# Восстановленная деревня живёт отдельно: освобождаем склад и собираем
	# накопленный буфер, не меняя исходное состояние.
	restored.resources["melnik"] = 900
	var collected := restored.collect(mel_well_id)
	check_true(bool(collected["ok"]), "после загрузки излишек собирается: %s" % str(collected["message"]))
	check_eq(int(collected["amount"]), 100, "собрано 100 Мельника до заполнения склада")
	check_eq(int(restored.resources["melnik"]), 1000, "в восстановленной деревне запас вырос")
	check_eq(int(state.resources["melnik"]), 1000, "исходное состояние не изменилось")


func test_corrupt_saves_rejected():
	var state := _fresh()
	var valid := state.to_dict()
	check_true(VillageState.from_dict(data, valid) != null, "исходное сохранение корректно")

	var no_version := valid.duplicate(true)
	no_version["version"] = 0
	check_true(VillageState.from_dict(data, no_version) == null, "неизвестная версия отвергается")
	var no_buildings := valid.duplicate(true)
	no_buildings["buildings"] = []
	check_true(VillageState.from_dict(data, no_buildings) == null, "пустой список построек отвергается")
	var unknown_kind := valid.duplicate(true)
	unknown_kind["buildings"].append({"id": 50, "kind": "castle", "origin": [5, 5], "level": 1, "stored": 0.0})
	check_true(VillageState.from_dict(data, unknown_kind) == null, "неизвестный вид постройки отвергается")
	var bad_level := valid.duplicate(true)
	bad_level["buildings"][0]["level"] = 99
	check_true(VillageState.from_dict(data, bad_level) == null, "несуществующий уровень отвергается")
	var outside := valid.duplicate(true)
	outside["buildings"].append({"id": 50, "kind": "wall", "origin": [0, 0], "level": 1, "stored": 0.0})
	check_true(VillageState.from_dict(data, outside) == null, "постройка вне зоны отвергается")
	var overlapping := valid.duplicate(true)
	overlapping["buildings"].append({"id": 50, "kind": "wall", "origin": [34, 34], "level": 1, "stored": 0.0})
	check_true(VillageState.from_dict(data, overlapping) == null, "наложение построек отвергается")
	var duplicate_id := valid.duplicate(true)
	duplicate_id["buildings"].append({"id": 1, "kind": "wall", "origin": [5, 5], "level": 1, "stored": 0.0})
	check_true(VillageState.from_dict(data, duplicate_id) == null, "повтор id отвергается")
	var negative := valid.duplicate(true)
	negative["resources"]["melnik"] = -100
	check_true(VillageState.from_dict(data, negative) == null, "отрицательный запас отвергается")
	var without_brewery := valid.duplicate(true)
	without_brewery["buildings"] = []
	check_true(VillageState.from_dict(data, without_brewery) == null, "деревня без Пивоварни отвергается")
	check_true(VillageState.from_dict(data, "не объект") == null, "строка вместо сохранения отвергается")
	check_true(VillageState.from_dict(data, {}) == null, "пустой объект отвергается")
	var repaired := valid.duplicate(true)
	repaired["resources"]["melnik"] = 999999
	repaired["next_id"] = 1
	var recovered := VillageState.from_dict(data, repaired)
	check_true(recovered != null, "завышенный запас/старый next_id исправимы")
	if recovered != null:
		check_eq(int(recovered.resources["melnik"]), 1000, "запас ограничен вместимостью при загрузке")
		check_true(recovered.next_id >= 2, "next_id не меньше следующего свободного")
