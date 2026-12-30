extends "res://tests/test_case.gd"
## Боевая симуляция: снимок деревни, высадка вне 4-клеточной зоны у зданий, непрерывные
## маршруты, автоцель, обход и ломание стен, приказы атаки/движения, ответная
## атака и помощь союзникам, распределение вокруг построек, урон и детерминизм.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _make(
	army: Dictionary, specs: Array, seed_value: int = 7, enforce_deploy_buffer: bool = false
) -> BattleState:
	## Контролируемая арена: берём заготовку create_training и заменяем постройки
	## на точный набор из теста (это позволяет ставить стены где угодно).
	var state := VillageState.create_new(data)
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		state.army[kind] = int(army[kind])
	var battle := BattleState.create_training(data, state, seed_value)
	battle.buildings.clear()
	battle._occupancy.clear()
	battle.units.clear()
	battle.events.clear()
	battle.command_log.clear()
	battle.ticks = 0
	battle.outcome = "ongoing"
	battle.next_unit_id = 1
	# Большинство тестов — контролируемые арены для совсем других механик.
	# Правило 4-клеточной зоны высадки включается только там, где оно проверяется.
	battle.deploy_buffer_radius = BattleState.DEPLOY_BUFFER_RADIUS if enforce_deploy_buffer else 0.0
	battle.reserve = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		battle.reserve[kind] = int(army[kind])
	for spec in specs:
		_add_building(battle, spec)
	return battle


func _add_building(battle: BattleState, spec: Dictionary) -> void:
	var kind := str(spec["kind"])
	var building_id := int(spec["id"])
	var origin: Vector2i = spec["origin"]
	var level := int(spec.get("level", 1))
	var fp := BuildingRules.footprint(data, kind)
	var entry := BuildingRules.level_entry(data, kind, level)
	var max_hp := int(spec.get("hp", int(entry.get("hp", 1))))
	var building := {
		"id": building_id,
		"kind": kind,
		"origin": origin,
		"size": fp,
		"level": level,
		"hp": max_hp,
		"max_hp": max_hp,
		"alive": true,
		"is_wall": kind == "wall",
	}
	battle.buildings[building_id] = building
	for dy in range(fp.y):
		for dx in range(fp.x):
			battle._occupancy[origin + Vector2i(dx, dy)] = building_id


func _deploy(battle: BattleState, kind: String, cell: Vector2i) -> Dictionary:
	var result := battle.deploy_unit(kind, cell)
	check_true(bool(result["ok"]), "высадка %s в %s: %s" % [kind, str(cell), str(result.get("message", ""))])
	return result


func _unit(battle: BattleState, unit_id: int) -> Dictionary:
	return battle.unit_by_id(unit_id)


func _position(battle: BattleState, unit_id: int) -> Vector2:
	return _unit(battle, unit_id)["pos"]


func _has_event(battle: BattleState, event_type: String, target_id: int) -> bool:
	for event in battle.events:
		if str(event.get("type", "")) == event_type:
			if target_id == -1:
				return true
			if int(event.get("id", -1)) == target_id:
				return true
	return false


# ---------------------------------------------------------------------------
# Снимок деревни
# ---------------------------------------------------------------------------

func test_create_training_snapshots_village():
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 100000, "badlight": 100000}
	var bar := state.place_building("bar", Vector2i(5, 5))
	check_true(bool(bar["ok"]), "Бар построен в деревне")
	var wall := state.place_building("wall", Vector2i(10, 10))
	check_true(bool(wall["ok"]), "стена построена в деревне")
	state.army = {"kirill": 2, "egor": 1, "lev": 0}
	var battle := BattleState.create_training(data, state, 11)
	check_eq(battle.grid_size, Vector2i(70, 70), "поле боя 70 × 70")
	check_eq(battle.tile_size, Vector2i(64, 32), "размер плитки из JSON")
	check_eq(battle.village_size, Vector2i(60, 60), "центральная зона 60 × 60")
	check_eq(battle.tick_rate, 20, "20 тиков в секунду")
	check_approx(battle.tick_seconds, 0.05, 0.00001, "тик равен 0,05 секунды")
	check_eq(battle.balance, data, "бой использует переданный баланс")
	check_eq(battle.reserve, {"kirill": 2, "egor": 1, "lev": 0}, "резерв боя — копия армии")
	check_eq(battle.buildings.size(), state.buildings.size(), "в бою все постройки деревни")
	check_true(battle.units.is_empty(), "на старте воинов нет")
	check_eq(battle.ticks, 0, "тиков ещё не было")
	check_eq(battle.outcome, "ongoing", "бой не завершён")
	check_true(battle.events.is_empty(), "событий нет")
	for source in state.buildings:
		var copy := battle.building_by_id(int(source["id"]))
		check_true(not copy.is_empty(), "постройка %d попала в бой" % int(source["id"]))
		check_eq(copy.get("kind", ""), str(source["kind"]), "вид постройки %d" % int(source["id"]))
		check_eq(copy.get("origin", Vector2i.ZERO), source["origin"], "место постройки %d" % int(source["id"]))
		check_eq(int(copy.get("level", 0)), int(source["level"]), "уровень постройки %d" % int(source["id"]))
		var entry := BuildingRules.level_entry(data, str(source["kind"]), int(source["level"]))
		check_eq(int(copy.get("hp", 0)), int(entry["hp"]), "здоровье постройки %d по уровню" % int(source["id"]))
		check_eq(bool(copy.get("is_wall", false)), str(source["kind"]) == "wall", "признак стены %d" % int(source["id"]))
	check_eq(int(battle.building_at(Vector2i(34, 34)).get("id", -1)), int(state.brewery()["id"]), "Пивоварня занимает клетки в бою")
	check_eq(int(battle.building_at(Vector2i(10, 10)).get("id", -1)), int(wall["id"]), "стена занимает свою клетку")
	check_true(battle.building_at(Vector2i(0, 0)).is_empty(), "внешняя полоса свободна")

	# Бой работает со снимком и не меняет деревню.
	var bar_id := int(bar["id"])
	battle.buildings[bar_id]["alive"] = false
	battle.buildings[bar_id]["hp"] = 0
	battle.reserve["kirill"] = 0
	check_true(not battle.building_by_id(bar_id)["alive"], "в бою Бар разрушен")
	check_eq(str(state.building_by_id(bar_id)["kind"]), "bar", "в деревне Бар по-прежнему есть")
	check_eq(state.army, {"kirill": 2, "egor": 1, "lev": 0}, "резерв боя не меняет армию деревни")
	check_eq(int(state.building_by_id(bar_id)["level"]), 1, "уровень постройки в деревне не изменился")

	# Дробная клеточная координата переводится в мировые пиксели.
	check_vec(
		IsoMath.flat_to_world(Vector2(10.0, 20.0), battle.grid_size, battle.tile_size),
		IsoMath.cell_to_world(Vector2i(10, 20), battle.grid_size, battle.tile_size),
		0.001, "центр клетки в flat_to_world совпадает с cell_to_world"
	)
	check_vec(
		IsoMath.flat_to_world(Vector2(0.0, 0.0), battle.grid_size, battle.tile_size),
		IsoMath.cell_to_world(Vector2i.ZERO, battle.grid_size, battle.tile_size),
		0.001, "нулевая клетка переводится верно"
	)


# ---------------------------------------------------------------------------
# Высадка
# ---------------------------------------------------------------------------

func test_deploy_outside_building_buffer_and_consumes_reserve():
	var battle := _make(
		{"kirill": 1, "egor": 2, "lev": 1},
		[{"id": 1, "kind": "brewery", "origin": Vector2i(18, 18)}],
		7, true
	)
	var result := battle.deploy_unit("kirill", Vector2i(2, 20))
	check_true(bool(result["ok"]), "Кирилл высажен на свободной клетке вдали от зданий")
	check_eq(str(result["reason"]), "ok", "успешная высадка")
	var unit_id := int(result["id"])
	check_eq(unit_id, 1, "первый воин получает id 1")
	var unit := battle.unit_by_id(unit_id)
	check_eq(str(unit["kind"]), "kirill", "вид высаженного воина")
	check_eq(unit["pos"], Vector2(2, 20), "воин стоит в центре выбранной клетки")
	check_eq(int(unit["hp"]), 900, "здоровье Кирилла из JSON")
	check_eq(int(unit["max_hp"]), 900, "максимум здоровья Кирилла")
	check_eq(int(unit["target_id"]), -1, "цели пока нет")
	check_eq(int(unit["blocking_wall_id"]), -1, "мешающей стены нет")
	check_true(not bool(unit["explicit"]), "автоцель, а не приказ")
	check_true(bool(unit["alive"]), "воин жив")
	check_eq(int(battle.reserve["kirill"]), 0, "высадка списала Кирилла из резерва")
	check_eq(battle.reserve_total(), 3, "в резерве осталось три воина")
	check_eq(battle.next_unit_id, 2, "следующий id увеличен")
	check_true(_has_event(battle, "unit_deployed", unit_id), "событие о высадке")
	check_eq(battle.command_log.size(), 1, "высадка записана в журнал команд")
	if battle.command_log.size() == 1:
		check_eq(str(battle.command_log[0]["type"]), "deploy", "тип команды — deploy")
		check_eq(str(battle.command_log[0]["kind"]), "kirill", "в журнале указан вид воина")
		check_eq(battle.command_log[0]["cell"], [2, 20], "в журнале указана клетка высадки")
	check_true(battle.building_at(Vector2i(2, 20)).is_empty(), "клетка высадки свободна от построек")

	# Повторная высадка того же типа — нет резерва.
	var no_reserve := battle.deploy_unit("kirill", Vector2i(1, 2))
	check_true(not bool(no_reserve["ok"]), "второго Кирилла без резерва не высадить")
	check_eq(str(no_reserve["reason"]), "no_reserve", "причина — пустой резерв")
	# Несколько воинов можно высадить в одну клетку: после первого тика они
	# расходятся, а не остаются в одной точке.
	var same_cell := battle.deploy_unit("egor", Vector2i(2, 20))
	check_true(bool(same_cell["ok"]), "второго воина можно высадить в клетку с первым")
	check_eq(str(same_cell["reason"]), "ok", "высадка на занятую воином клетку успешна")
	var stacked_id := int(same_cell["id"])
	check_eq(battle.unit_by_id(stacked_id)["pos"], Vector2(2, 20), "второй воин появился в той же клетке")
	check_eq(battle.units.size(), 2, "в одной клетке теперь два воина")
	check_eq(int(battle.reserve["egor"]), 1, "высадка второго Егора списала один резерв")
	battle.tick()
	check_true(
		_position(battle, unit_id).distance_to(_position(battle, stacked_id)) >= 0.7,
		"после высадки в одну клетку воины расходятся"
	)
	# Внешняя полоса больше не ограничивает высадку: внутри зоны деревни можно
	# стоять везде, где до следа каждого живого здания больше 4 клеток.
	var far_inside := Vector2i(19, 13)
	check_eq(
		GridMath.zone_of(far_inside, battle.grid_size, battle.village_size),
		GridMath.Zone.VILLAGE, "выбранная клетка действительно внутри зоны деревни"
	)
	var inside_check := battle.can_deploy("egor", far_inside)
	check_true(bool(inside_check["ok"]), "внутри зоны деревни вдали от Пивоварни высадка разрешена")
	check_eq(
		str(battle.deploy_unit("egor", Vector2i(19, 19))["reason"]), "occupied",
		"клетка самой Пивоварни по-прежнему занята"
	)

	# Пивоварня занимает клетки 18…21. На расстоянии 4 клетки от её границы
	# высадка запрещена, на расстоянии 5 — снова разрешена.
	for near_cell in [
		Vector2i(14, 20), Vector2i(25, 20), Vector2i(20, 14), Vector2i(20, 25),
		Vector2i(17, 20), Vector2i(22, 20),
	]:
		var near := battle.deploy_unit("egor", near_cell)
		check_true(not bool(near["ok"]), "в радиусе 4 клеток от Пивоварни нельзя высадить в %s" % str(near_cell))
		check_eq(str(near["reason"]), "deploy_buffer", "причина для %s — запретная зона у здания" % str(near_cell))
	check_eq(
		str(battle.deploy_unit("egor", Vector2i(25, 20))["message"]),
		"Нельзя высаживать воинов в пределах 4 клеток от зданий и стен",
		"понятное сообщение о запретной зоне"
	)
	check_eq(int(battle.reserve["egor"]), 1, "отказы в запретной зоне не тратят резерв")
	var just_outside := Vector2i(26, 20)
	check_eq(
		GridMath.zone_of(just_outside, battle.grid_size, battle.village_size),
		GridMath.Zone.VILLAGE, "разрешённая клетка тоже находится в зоне деревни"
	)
	check_true(bool(battle.can_deploy("egor", just_outside)["ok"]), "на расстоянии 5 клеток от границы высадка разрешена")
	check_eq(battle.deploy_unit("egor", Vector2i(-1, 0)).get("reason", ""), "outside_map", "клетка вне поля отклоняется")
	check_eq(battle.deploy_unit("egor", Vector2i(100, 100)).get("reason", ""), "outside_map", "далёкая клетка вне поля отклоняется")
	check_eq(
		str(battle.deploy_unit("artem", Vector2i(0, 0))["reason"]), "artem_unavailable",
		"Артём без Алтаря в атакующей деревне не может быть высажен"
	)
	check_eq(str(battle.deploy_unit("pushkin", Vector2i(0, 0))["reason"]), "unknown", "неизвестный тип воина отклоняется")
	var egor_ok := battle.deploy_unit("egor", Vector2i(4, 20))
	check_true(bool(egor_ok["ok"]), "внешняя клетка 4:20 подходит для высадки")
	check_eq(int(battle.reserve["egor"]), 0, "оба Егора из резерва израсходованы")
	check_eq(battle.units.size(), 3, "в бою три воина")

	# Клетка, занятая постройкой, закрыта независимо от расстояния до её границ.
	battle._occupancy[Vector2i(0, 0)] = 1
	var occupied_building := battle.deploy_unit("lev", Vector2i(0, 0))
	check_true(not bool(occupied_building["ok"]), "на клетку с постройкой не высадить")
	check_eq(str(occupied_building["reason"]), "occupied", "причина — клетка занята постройкой")
	check_eq(int(battle.reserve["lev"]), 1, "неудачная высадка не тратит резерв")
	var free_check := battle.can_deploy("lev", Vector2i(0, 2))
	check_true(bool(free_check["ok"]), "can_deploy разрешает свободную клетку")
	check_eq(int(battle.reserve["lev"]), 1, "проверка can_deploy не тратит резерв")

	battle.outcome = "victory"
	var finished := battle.deploy_unit("lev", Vector2i(0, 2))
	check_true(not bool(finished["ok"]), "после победы высадка невозможна")
	check_eq(str(finished["reason"]), "finished", "причина — бой окончен")


func test_deploy_buffer_applies_to_walls_and_disappears_when_building_is_destroyed():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "wall", "origin": Vector2i(30, 30)}],
		7, true
	)
	# Стена — тоже здание: четыре клетки от её единственной клетки закрыты.
	var near_wall := battle.check_deploy_cell(Vector2i(30, 26))
	check_true(not bool(near_wall["ok"]), "в четырёх клетках от стены высадка запрещена")
	check_eq(str(near_wall["reason"]), "deploy_buffer", "причина — запретная зона стены")
	check_true(bool(battle.check_deploy_cell(Vector2i(30, 25))["ok"]), "в пяти клетках от стены высадка разрешена")
	check_true(not bool(battle.can_deploy("kirill", Vector2i(30, 29))["ok"]), "вплотную к стене высадка тоже запрещена")

	# У разрушенной стены больше нет ни занятых клеток, ни запретного радиуса.
	var wall := battle.building_by_id(1)
	battle._damage_building(wall, 9999.0, {"blocking_wall_id": -1})
	check_true(not bool(wall["alive"]), "стена разрушена")
	check_true(bool(battle.check_deploy_cell(Vector2i(30, 30))["ok"]), "клетка разрушенной стены свободна для высадки")
	check_true(bool(battle.check_deploy_cell(Vector2i(30, 26))["ok"]), "разрушенная стена больше не создаёт запретную зону")
	check_true(bool(battle.deploy_unit("kirill", Vector2i(30, 28))["ok"]), "воина можно высадить рядом с местом разрушенной стены")


# ---------------------------------------------------------------------------
# Автоцель и движение
# ---------------------------------------------------------------------------

func test_auto_target_nearest_non_wall_and_moves_by_astar():
	var battle := _make(
		{"kirill": 1},
		[
			{"id": 1, "kind": "brewery", "origin": Vector2i(18, 18)},
			{"id": 2, "kind": "bar", "origin": Vector2i(24, 18)},
		]
	)
	var deployed := _deploy(battle, "kirill", Vector2i(2, 20))
	var unit_id := int(deployed["id"])
	battle.tick()
	var unit := _unit(battle, unit_id)
	check_eq(battle.ticks, 1, "прошёл один тик")
	check_eq(int(unit["target_id"]), 1, "автоцель — ближайшая не-стена Пивоварня")
	check_true(not bool(unit["explicit"]), "автоцель не считается приказом")
	check_eq(int(unit["path_target_id"]), 1, "путь построен к Пивоварне")
	check_true(not (unit["path"] as Array).is_empty(), "путь A* не пуст")
	check_approx(
		_position(battle, unit_id).distance_to(Vector2(2.0, 20.0)), 0.1, 0.001,
		"за тик воин прошёл 0,1 клетки (2 клетки/с × 0,05 с)"
	)
	check_eq(str(unit["state"]), "moving", "воин идёт")
	check_approx(
		(unit["facing"] as Vector2).dot((_position(battle, unit_id) - Vector2(2.0, 20.0)).normalized()),
		1.0, 0.001, "воин повёрнут по направлению движения к цели"
	)
	battle.advance_ticks(19)
	unit = _unit(battle, unit_id)
	check_approx(
		_position(battle, unit_id).distance_to(Vector2(2.0, 20.0)), 2.0, 0.001,
		"за секунду по непрерывному маршруту пройдено ровно 2 клетки"
	)
	check_eq(int(unit["target_id"]), 1, "цель не изменилась")
	check_eq(int(unit["blocking_wall_id"]), -1, "на открытом пути стен нет")
	check_true((unit["path"] as Array).size() < 15, "путь укорачивается по мере движения")
	check_eq(int(battle.building_by_id(2)["hp"]), int(battle.building_by_id(2)["max_hp"]), "дальний Бар не тронут")


func test_walls_are_never_auto_targets():
	var battle := _make(
		{"kirill": 1},
		[
			{"id": 1, "kind": "brewery", "origin": Vector2i(18, 18)},
			{"id": 2, "kind": "wall", "origin": Vector2i(3, 20)},
		]
	)
	# Стена стоит вплотную к Кириллу и ближе всех, но автоцель — не стена.
	var deployed := _deploy(battle, "kirill", Vector2i(2, 20))
	var unit_id := int(deployed["id"])
	battle.tick()
	var unit := _unit(battle, unit_id)
	check_eq(int(unit["target_id"]), 1, "автоцель — Пивоварня, а не соседняя стена")
	check_true(not bool(unit["explicit"]), "автоцель не приказ")
	battle.advance_ticks(60)
	unit = _unit(battle, unit_id)
	check_eq(int(battle.building_by_id(2)["hp"]), 400, "одиночную стену выгоднее обойти, чем ломать")
	check_true(bool(battle.building_by_id(2)["alive"]), "стена цела при открытом обходе")
	check_eq(int(unit["blocking_wall_id"]), -1, "воин не начал ломать стену ради обхода")
	check_eq(int(unit["target_id"]), 1, "цель по-прежнему Пивоварня")
	check_true(_position(battle, unit_id).x > 2.5, "воин продвинулся к цели в обход стены")
	check_true(absf(_position(battle, unit_id).y - 20.0) > 0.5, "обход увел воина с прямой линии")


# ---------------------------------------------------------------------------
# Атака и разрушение
# ---------------------------------------------------------------------------

func test_attack_cadence_and_building_destruction():
	# Бар 3×3 вплотную к внешней клетке 4:3; 170 здоровья — это пять ударов Кирилла по 40.
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "bar", "origin": Vector2i(1, 1), "hp": 170}]
	)
	var deployed := _deploy(battle, "kirill", Vector2i(4, 3))
	var unit_id := int(deployed["id"])
	var bar := battle.building_by_id(1)
	battle.tick()
	var unit := _unit(battle, unit_id)
	check_eq(int(bar["hp"]), 130, "первый удар в тот же тик: 170 − 40")
	check_eq(int(unit["cooldown"]), 20, "после удара перезарядка 20 тиков")
	check_eq(str(unit["state"]), "attacking", "воин атакует")
	check_eq(int(unit["target_id"]), 1, "цель — Бар")
	check_vec(_position(battle, unit_id), Vector2(4.0, 3.0), 0.001, "воин не двигается, пока цель в радиусе")
	battle.advance_ticks(19)
	check_eq(int(bar["hp"]), 130, "до следующего удара здоровье не меняется")
	check_eq(int(_unit(battle, unit_id)["cooldown"]), 1, "перезарядка идёт")
	battle.tick()
	check_eq(int(bar["hp"]), 90, "второй удар ровно через 20 тиков")
	check_eq(int(_unit(battle, unit_id)["cooldown"]), 20, "перезарядка сброшена")
	battle.advance_ticks(60)
	check_eq(int(bar["hp"]), 0, "пятый удар Кирилла разрушил Бар")
	check_true(not bool(bar["alive"]), "Бар разрушен")
	check_eq(battle.ticks, 81, "на разрушение ушло 81 тик")
	check_true(battle.building_at(Vector2i(1, 1)).is_empty(), "клетка разрушенного Бара освободилась")
	check_true(battle.building_at(Vector2i(3, 3)).is_empty(), "последняя клетка Бара освободилась")
	check_true(_has_event(battle, "building_destroyed", 1), "событие о разрушении Бара")
	check_true(_has_event(battle, "outcome", -1), "событие об исходе")
	check_eq(battle.outcome, "victory", "последняя не-стена разрушена — победа")
	var last_event: Dictionary = battle.events[battle.events.size() - 1]
	check_eq(str(last_event["type"]), "outcome", "последним пришло событие исхода")
	check_eq(str(last_event["outcome"]), "victory", "исход — победа")


func test_egor_stops_at_range_four_and_attacks():
	var battle := _make(
		{"egor": 1},
		[{"id": 1, "kind": "bar", "origin": Vector2i(12, 0)}]
	)
	var deployed := _deploy(battle, "egor", Vector2i(0, 0))
	var unit_id := int(deployed["id"])
	var bar := battle.building_by_id(1)
	battle.advance_ticks(64)
	var unit := _unit(battle, unit_id)
	var parked := _position(battle, unit_id)
	check_true(
		battle._distance_to_building(parked, bar) <= 4.0001,
		"Егор дошёл до своей позиции в пределах дальности 4 клетки"
	)
	check_eq(int(bar["hp"]), int(bar["max_hp"]), "на 64-м тике он только занял позицию")
	battle.tick()
	unit = _unit(battle, unit_id)
	check_eq(int(unit["target_id"]), 1, "цель — Бар")
	check_eq(int(bar["hp"]), int(bar["max_hp"]) - 35, "с дистанции 4 Егор попал: 35 урона")
	check_eq(int(unit["cooldown"]), 20, "перезарядка Егора 20 тиков")
	check_eq(str(unit["state"]), "attacking", "Егор стреляет с места")
	battle.advance_ticks(19)
	check_eq(int(bar["hp"]), int(bar["max_hp"]) - 35, "второго выстрела до перезарядки нет")
	battle.tick()
	check_eq(int(bar["hp"]), int(bar["max_hp"]) - 70, "второй выстрел через 20 тиков")
	check_vec(_position(battle, unit_id), parked, 0.001, "Егор не подходит ближе к цели")


# ---------------------------------------------------------------------------
# Стены на пути
# ---------------------------------------------------------------------------

func test_closed_wall_is_broken_before_target():
	# Сплошная линия стен x=15 от края до края поля: обхода нет.
	var specs: Array = [{"id": 1, "kind": "brewery", "origin": Vector2i(18, 18), "hp": 40}]
	var wall_ids := {}
	for y in range(70):
		var wall_id := 2 + y
		specs.append({"id": wall_id, "kind": "wall", "origin": Vector2i(15, y), "hp": 120})
		wall_ids[y] = wall_id
	var battle := _make({"kirill": 1}, specs)
	var deployed := _deploy(battle, "kirill", Vector2i(2, 20))
	var unit_id := int(deployed["id"])
	var target := battle.building_by_id(1)
	var blocking_wall_id := int(wall_ids[20])
	var blocking_wall := battle.building_by_id(blocking_wall_id)

	battle.advance_ticks(120)
	var unit := _unit(battle, unit_id)
	check_vec(_position(battle, unit_id), Vector2(14.0, 20.0), 0.001, "воин дошёл до стены, не пройдя сквозь неё")
	check_eq(int(unit["target_id"]), 1, "цель остаётся Пивоварня")
	check_eq(int(target["hp"]), 40, "до стены цель не повреждена")
	check_eq(int(blocking_wall["hp"]), 120, "стена ещё цела перед ударом")

	battle.tick()
	unit = _unit(battle, unit_id)
	check_eq(int(blocking_wall["hp"]), 80, "первый удар пришёлся по мешающей стене (120 − 40)")
	check_eq(int(unit["blocking_wall_id"]), blocking_wall_id, "воин запомнил мешающую стену")
	check_eq(int(unit["target_id"]), 1, "основная цель не потеряна")
	check_eq(str(unit["state"]), "attacking", "воин атакует стену")
	check_eq(int(target["hp"]), 40, "Пивоварня всё ещё не тронута")
	check_true(not _has_event(battle, "building_destroyed", -1), "разрушений пока нет")

	battle.advance_ticks(4)
	check_eq(int(blocking_wall["hp"]), 80, "между ударами стена восстанавливаться не должна")
	check_eq(int(_unit(battle, unit_id)["blocking_wall_id"]), blocking_wall_id, "мешающая стена всё ещё выбрана")
	battle.advance_ticks(36)
	check_true(not bool(blocking_wall["alive"]), "тремя ударами стена разрушена (тик 161)")
	check_eq(int(blocking_wall["hp"]), 0, "у стены 0 здоровья")
	check_eq(battle.ticks, 161, "стена сломана на 161-м тике")
	check_true(battle.building_at(Vector2i(15, 20)).is_empty(), "клетка разрушенной стены проходима")
	check_eq(int(_unit(battle, unit_id)["blocking_wall_id"]), -1, "после разрушения стены блок снят")
	check_eq(battle.outcome, "ongoing", "бой продолжается — Пивоварня ещё стоит")
	check_eq(int(target["hp"]), 40, "Пивоварня по-прежнему цела")
	check_true(_has_event(battle, "building_destroyed", blocking_wall_id), "событие о разрушении стены")
	check_true(not _has_event(battle, "building_destroyed", 1), "события о разрушении цели ещё нет")

	battle.advance_ticks(39)
	check_true(not bool(target["alive"]), "после прохода воин разрушил Пивоварню")
	check_eq(battle.outcome, "victory", "цель разрушена — победа")
	check_true(_has_event(battle, "building_destroyed", 1), "событие о разрушении цели")
	check_true(
		battle._distance_to_building(_position(battle, unit_id), target) <= 1.0001,
		"воин остановился в пределах дальности атаки у цели"
	)
	check_eq(int(battle.building_by_id(int(wall_ids[0]))["hp"]), 120, "остальные стены не тронуты")


func test_open_path_detours_around_wall():
	var specs: Array = [{"id": 1, "kind": "brewery", "origin": Vector2i(18, 18), "hp": 40}]
	var wall_ids: Array[int] = []
	for y in range(70):
		if y == 10:
			continue   # проём в стене
		var wall_id := 2 + wall_ids.size()
		wall_ids.append(wall_id)
		specs.append({"id": wall_id, "kind": "wall", "origin": Vector2i(15, y), "hp": 120})
	var battle := _make({"kirill": 1}, specs)
	var deployed := _deploy(battle, "kirill", Vector2i(2, 20))
	var unit_id := int(deployed["id"])
	battle.advance_ticks(230)
	check_true(_position(battle, unit_id).x > 15.5, "воин прошёл сквозь линию стен через проём, а не застрял на клетке")
	check_eq(int(_unit(battle, unit_id)["target_id"]), 1, "цель — Пивоварня")
	for wall_id in wall_ids:
		var wall := battle.building_by_id(int(wall_id))
		check_true(bool(wall["alive"]), "стена %d цела" % int(wall_id))
		check_eq(int(wall["hp"]), 120, "стена %d не повреждена" % int(wall_id))
	check_true(not _has_event(battle, "building_destroyed", -1), "ни одна стена не разрушена")
	battle.advance_ticks(130)
	for wall_id in wall_ids:
		check_eq(int(battle.building_by_id(int(wall_id))["hp"]), 120, "после боя стена %d невредима" % int(wall_id))
	check_eq(battle.outcome, "victory", "воин обошёл стену и разрушил цель")
	check_true(not bool(battle.building_by_id(1)["alive"]), "Пивоварня разрушена")
	check_true(_has_event(battle, "building_destroyed", 1), "событие о разрушении цели")
	var destroyed_events := 0
	for event in battle.events:
		if str(event.get("type", "")) == "building_destroyed":
			destroyed_events += 1
			check_eq(int(event.get("id", -1)), 1, "разрушена только цель, не стена")
	check_eq(destroyed_events, 1, "разрушена только цель — стен не ломали")


func test_sealed_wall_ring_around_brewery_is_attacked():
	# Регрессия: Пивоварня полностью окружена кольцом стен без свободной клетки
	# внутри. Раньше A* не находил цель и воин простаивал; теперь путь может
	# закончиться на стене кольца — воин подходит и ломает её.
	var footprint := BuildingRules.footprint(data, "brewery")
	var origin := Vector2i(18, 18)
	var specs: Array = [{"id": 1, "kind": "brewery", "origin": origin, "hp": 100000}]
	var ring_cells: Array[Vector2i] = []
	var next_id := 2
	for y in range(origin.y - 1, origin.y + footprint.y + 1):
		for x in range(origin.x - 1, origin.x + footprint.x + 1):
			var on_ring := (
				x == origin.x - 1 or x == origin.x + footprint.x
				or y == origin.y - 1 or y == origin.y + footprint.y
			)
			if on_ring:
				ring_cells.append(Vector2i(x, y))
				specs.append({"id": next_id, "kind": "wall", "origin": Vector2i(x, y), "hp": 400})
				next_id += 1
	check_true(ring_cells.size() >= 20, "кольцо стен без проёма подготовлено")
	var battle := _make({"kirill": 1}, specs)
	var deployed := _deploy(battle, "kirill", Vector2i(2, 20))
	var unit_id := int(deployed["id"])
	var target := battle.building_by_id(1)
	var blocking_cell := Vector2i(origin.x - 1, 20)
	check_true(ring_cells.has(blocking_cell), "стена на пути к Пивоварне входит в кольцо")
	var blocking_wall := battle.building_at(blocking_cell)
	check_true(not blocking_wall.is_empty() and bool(blocking_wall.get("is_wall", false)), "на пути стоит стена кольца")
	var blocking_wall_id := int(blocking_wall.get("id", -1))
	battle.advance_ticks(140)
	var unit := _unit(battle, unit_id)
	check_vec(_position(battle, unit_id), Vector2(origin.x - 2, 20.0), 0.001, "воин дошёл до кольца и не прошёл сквозь стену")
	check_eq(int(unit["target_id"]), 1, "цель остаётся Пивоварня")
	check_eq(int(target["hp"]), 100000, "Пивоварня за кольцом пока цела")
	battle.advance_ticks(60)
	blocking_wall = battle.building_by_id(blocking_wall_id)
	check_true(int(blocking_wall["hp"]) < 400, "воин сам атакует стену кольца, а не простаивает")
	check_true(bool(blocking_wall["alive"]), "стена кольца ещё держится")
	check_eq(battle.outcome, "ongoing", "бой продолжается — Пивоварня стоит")
	check_true(battle.wall_ids_on_path(unit_id, 1).has(blocking_wall_id), "стена кольца — на A*-пути к Пивоварне")


# ---------------------------------------------------------------------------
# Приказы
# ---------------------------------------------------------------------------

func test_order_attack_overrides_auto_target():
	var battle := _make(
		{"kirill": 2},
		[
			{"id": 1, "kind": "melnik_well", "origin": Vector2i(1, 1)},
			{"id": 2, "kind": "bar", "origin": Vector2i(1, 8)},
			{"id": 3, "kind": "wall", "origin": Vector2i(6, 9)},
		]
	)
	var first := _deploy(battle, "kirill", Vector2i(0, 0))
	var second := _deploy(battle, "kirill", Vector2i(0, 4))
	var first_id := int(first["id"])
	var second_id := int(second["id"])
	battle.tick()
	check_eq(int(_unit(battle, first_id)["target_id"]), 1, "Кирилл 1 сам выбрал ближайшую скважину")
	check_eq(int(_unit(battle, second_id)["target_id"]), 1, "Кирилл 2 тоже нацелен на скважину")

	var order := battle.order_attack([first_id, second_id], 2)
	check_true(bool(order["ok"]), "приказ атаковать Бар принят")
	check_eq(int(order["count"]), 2, "приказ получили два воина")
	check_eq(int(order["target"]), 2, "цель приказа — Бар id 2")
	for unit_id in [first_id, second_id]:
		var unit := _unit(battle, unit_id)
		check_eq(int(unit["target_id"]), 2, "воин %d перенацелен на Бар" % unit_id)
		check_true(bool(unit["explicit"]), "у воина %d явный приказ" % unit_id)
		check_true((unit["path"] as Array).is_empty(), "старый путь воина %d сброшен" % unit_id)
		check_eq(int(unit["path_target_id"]), -1, "кэш пути воина %d сброшен" % unit_id)
	check_eq(battle.command_log.size(), 3, "две высадки и один приказ в журнале")
	if battle.command_log.size() == 3:
		var command: Dictionary = battle.command_log[2]
		check_eq(str(command["type"]), "order", "тип команды — order")
		check_eq(int(command["tick"]), 1, "приказ записан с номером тика")
		check_eq(command["target"], 2, "в журнале цель приказа")
		check_eq(command["units"], [first_id, second_id], "в журнале список воинов приказа")
	battle.tick()
	check_eq(int(_unit(battle, first_id)["target_id"]), 2, "после тика приказ сохраняется")
	check_true(bool(_unit(battle, first_id)["explicit"]), "признак приказа сохраняется")
	check_eq(int(battle.building_by_id(1)["hp"]), int(battle.building_by_id(1)["max_hp"]), "цель приказа не важнее скважины: её пока не атакуют")

	# Приказ атаковать стену тоже допустим.
	var wall_order := battle.order_attack([first_id], 3)
	check_true(bool(wall_order["ok"]), "стену можно выбрать целью приказа")
	check_eq(int(_unit(battle, first_id)["target_id"]), 3, "воин 1 нацелен на стену")
	check_eq(int(_unit(battle, second_id)["target_id"]), 2, "воин 2 сохранил прежнюю цель")
	check_eq(str(battle.command_log[battle.command_log.size() - 1]["type"]), "order", "приказ по стене записан")

	# Неудачные приказы не меняют цели.
	var empty_units := battle.order_attack([], 2)
	check_true(not bool(empty_units["ok"]), "приказ без воинов отклонён")
	check_eq(str(empty_units["reason"]), "no_units", "причина — нет воинов")
	var unknown_target := battle.order_attack([first_id], 999)
	check_eq(str(unknown_target["reason"]), "no_target", "несуществующая цель отклонена")
	var dead_units := battle.order_attack([999], 2)
	check_eq(str(dead_units["reason"]), "no_units", "несуществующий воин не получает приказ")
	check_eq(int(_unit(battle, first_id)["target_id"]), 3, "после неудачных приказов цель не изменилась")
	battle.buildings[2]["alive"] = false
	var destroyed_target := battle.order_attack([second_id], 2)
	check_eq(str(destroyed_target["reason"]), "no_target", "разрушенную цель нельзя выбрать")
	check_eq(int(_unit(battle, second_id)["target_id"]), 2, "неудачный приказ не сбрасывает старую цель")


# ---------------------------------------------------------------------------
# Лев и стены, детерминизм
# ---------------------------------------------------------------------------

func test_lev_deals_quadruple_damage_to_walls():
	var battle := _make(
		{"lev": 1, "kirill": 1},
		[
			{"id": 1, "kind": "melnik_well", "origin": Vector2i(1, 1)},
			{"id": 2, "kind": "wall", "origin": Vector2i(3, 20)},
			{"id": 3, "kind": "wall", "origin": Vector2i(3, 19)},
		]
	)
	var lev := _deploy(battle, "lev", Vector2i(4, 20))
	var kirill := _deploy(battle, "kirill", Vector2i(4, 19))
	var lev_id := int(lev["id"])
	var kirill_id := int(kirill["id"])
	check_eq(int(_unit(battle, lev_id)["hp"]), 650, "здоровье Льва из JSON")
	check_eq(int(battle.order_attack([lev_id], 2)["count"]), 1, "Льву приказано ломать стену 2")
	check_eq(int(battle.order_attack([kirill_id], 3)["count"]), 1, "Кириллу приказано ломать стену 3")
	battle.tick()
	check_eq(int(battle.building_by_id(2)["hp"]), 160, "Лев бьёт стену на 4×60 = 240 урона")
	check_eq(int(battle.building_by_id(3)["hp"]), 360, "Кирилл бьёт стену на 40 урона")
	check_eq(int(_unit(battle, lev_id)["cooldown"]), 30, "перезарядка Льва 30 тиков")
	check_eq(int(_unit(battle, kirill_id)["cooldown"]), 20, "перезарядка Кирилла 20 тиков")
	battle.advance_ticks(29)
	check_eq(int(battle.building_by_id(3)["hp"]), 320, "Кирилл ударил второй раз на 21-м тике")
	check_eq(int(battle.building_by_id(2)["hp"]), 160, "Лев ещё не ударил второй раз")
	battle.tick()
	check_true(not bool(battle.building_by_id(2)["alive"]), "второй удар Льва (тик 31) разрушил стену 2")
	check_eq(int(battle.building_by_id(3)["hp"]), 320, "стена 3 ещё стоит")
	check_eq(int(battle.building_by_id(1)["hp"]), int(battle.building_by_id(1)["max_hp"]), "скважина не тронута")
	check_eq(battle.outcome, "ongoing", "скважина цела — бой продолжается")

	battle.advance_ticks(10)
	check_eq(int(battle.building_by_id(3)["hp"]), 280, "на 41-м тике Кирилл нанёс третий удар")
	check_eq(int(_unit(battle, lev_id)["target_id"]), 1, "оставшись без стены, Лев сам выбрал скважину")
	check_true(not bool(_unit(battle, lev_id)["explicit"]), "новая автоцель Льва — не приказ")


func test_determinism_and_no_ticks_after_victory():
	var specs: Array = [
		{"id": 1, "kind": "brewery", "origin": Vector2i(18, 18)},
		{"id": 2, "kind": "wall", "origin": Vector2i(12, 20)},
		{"id": 3, "kind": "wall", "origin": Vector2i(12, 21)},
		{"id": 4, "kind": "bar", "origin": Vector2i(24, 18)},
	]
	var first := _make({"kirill": 2, "egor": 1}, specs, 3)
	var second := _make({"kirill": 2, "egor": 1}, specs, 3)
	var first_ids: Array[int] = []
	var second_ids: Array[int] = []
	for side in [[first, first_ids], [second, second_ids]]:
		var battle: BattleState = side[0]
		var ids: Array[int] = side[1]
		ids.append(int(_deploy(battle, "kirill", Vector2i(2, 20))["id"]))
		ids.append(int(_deploy(battle, "kirill", Vector2i(3, 3))["id"]))
		ids.append(int(_deploy(battle, "egor", Vector2i(0, 10))["id"]))
		battle.advance_ticks(120)
	first.order_attack([first_ids[0], first_ids[1]], 4)
	second.order_attack([second_ids[0], second_ids[1]], 4)
	first.advance_ticks(150)
	second.advance_ticks(150)
	check_eq(first.ticks, 270, "первый бой прошёл 270 тиков")
	check_eq(second.ticks, first.ticks, "второй бой прошёл столько же тиков")
	check_eq(first.outcome, second.outcome, "исходы совпадают")
	check_eq(first.command_log, second.command_log, "журналы команд совпадают")
	check_eq(first.events, second.events, "события совпадают")
	check_eq(first.units.size(), second.units.size(), "число воинов совпадает")
	for unit_id in first_ids:
		var left := first.unit_by_id(unit_id)
		var right := second.unit_by_id(unit_id)
		check_eq(left["pos"], right["pos"], "позиция воина %d совпадает" % unit_id)
		check_eq(int(left["target_id"]), int(right["target_id"]), "цель воина %d совпадает" % unit_id)
		check_eq(int(left["hp"]), int(right["hp"]), "здоровье воина %d совпадает" % unit_id)
		check_eq(int(left["cooldown"]), int(right["cooldown"]), "перезарядка воина %d совпадает" % unit_id)
		check_eq(left["path"], right["path"], "путь воина %d совпадает" % unit_id)
		check_eq(str(left["state"]), str(right["state"]), "состояние воина %d совпадает" % unit_id)
	for building_id in first.buildings.keys():
		var left_building: Dictionary = first.buildings[building_id]
		var right_building: Dictionary = second.buildings[building_id]
		check_eq(int(left_building["hp"]), int(right_building["hp"]), "здоровье постройки %d совпадает" % int(building_id))
		check_eq(bool(left_building["alive"]), bool(right_building["alive"]), "состояние постройки %d совпадает" % int(building_id))

	# После победы тики не идут и состояние не меняется.
	var quick := _make({"kirill": 1}, [{"id": 1, "kind": "bar", "origin": Vector2i(1, 1), "hp": 40}])
	var unit := _deploy(quick, "kirill", Vector2i(4, 3))
	quick.advance_ticks(1)
	check_eq(quick.outcome, "victory", "одним ударом Кирилл разрушил единственное здание — победа")
	check_eq(quick.ticks, 1, "победа на первом тике")
	var events_after_victory := quick.events.size()
	var position_after_victory: Vector2 = _unit(quick, int(unit["id"]))["pos"]
	quick.advance_ticks(50)
	check_eq(quick.ticks, 1, "после победы тики не считаются")
	check_eq(quick.events.size(), events_after_victory, "после победы события не добавляются")
	check_vec(_unit(quick, int(unit["id"]))["pos"], position_after_victory, 0.001, "воин стоит на месте после победы")
	check_eq(str(_unit(quick, int(unit["id"]))["state"]), "attacking", "состояние воина зафиксировано")


# ---------------------------------------------------------------------------
# Свободное движение, приказы идти и распределение отряда
# ---------------------------------------------------------------------------

func test_move_order_uses_continuous_route_and_holds_position():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "bar", "origin": Vector2i(50, 50), "hp": 100000}]
	)
	var unit_id := int(_deploy(battle, "kirill", Vector2i(2, 20))["id"])
	var occupied := battle.order_move([unit_id], Vector2i(50, 50))
	check_true(not bool(occupied["ok"]), "нельзя идти в клетку, занятую постройкой")
	check_eq(str(occupied.get("reason", "")), "occupied", "причина — клетка занята")
	var outside := battle.order_move([unit_id], Vector2i(-1, 0))
	check_eq(str(outside.get("reason", "")), "outside_map", "клетка вне поля отклонена")
	var order := battle.order_move([unit_id], Vector2i(30, 24))
	check_true(bool(order["ok"]), "приказ идти в свободную клетку принят")
	var unit := _unit(battle, unit_id)
	check_eq(str(unit["target_kind"]), "move", "воин получил приказ движения")
	check_eq(int(unit["target_id"]), -1, "у приказа движения нет цели-постройки")
	check_eq(unit["move_target"], Vector2(30, 24), "цель одного воина — центр выбранной клетки")
	check_true(not bool(unit["hold_position"]), "во время движения воин ещё не удерживает позицию")
	battle.tick()
	unit = _unit(battle, unit_id)
	check_true(not (unit["path"] as Array).is_empty(), "маршрут движения построен")
	check_eq(typeof((unit["path"] as Array)[0]), TYPE_VECTOR2, "точки маршрута — непрерывные координаты, а не клетки")
	check_true((unit["path"] as Array).size() <= 2, "открытый маршрут сглажен почти до прямой линии")
	battle.advance_ticks(9)
	var moving_position := _position(battle, unit_id)
	check_true(
		absf(moving_position.x - roundf(moving_position.x)) > 0.02
		or absf(moving_position.y - roundf(moving_position.y)) > 0.02,
		"воин идёт по поверхности поля между центрами клеток"
	)
	check_true(not bool(_unit(battle, unit_id)["hold_position"]), "до прибытия позиция не удерживается")
	battle.advance_ticks(300)
	unit = _unit(battle, unit_id)
	check_vec(unit["pos"], Vector2(30, 24), 0.08, "воин дошёл до выбранной клетки")
	check_true(bool(unit["hold_position"]), "после прибытия воин удерживает позицию")
	check_eq(str(unit["target_kind"]), "building", "приказ движения завершён")
	check_eq(int(unit["target_id"]), -1, "сам воин цель не выбирает")
	check_eq(str(unit["state"]), "idle", "на месте воин останавливается")
	check_true((unit["path"] as Array).is_empty(), "маршрут после прибытия очищен")
	check_true(_has_event(battle, "unit_move_finished", unit_id), "событие прибытия отправлено")
	var held_position: Vector2 = unit["pos"]
	var held_ticks := int(unit["cooldown"])
	battle.advance_ticks(200)
	unit = _unit(battle, unit_id)
	check_vec(unit["pos"], held_position, 0.001, "без нового приказа воин не уходит с места")
	check_eq(int(unit["target_id"]), -1, "воин не начинает сам атаковать дальнюю постройку")
	check_eq(int(battle.building_by_id(1)["hp"]), 100000, "дальний Бар не получил урона")
	check_eq(int(unit["cooldown"]), held_ticks, "на удержании перезарядка атаки не тратится")
	var attack_order := battle.order_attack([unit_id], 1)
	check_true(bool(attack_order["ok"]), "новый приказ атаки снимает удержание")
	unit = _unit(battle, unit_id)
	check_true(not bool(unit["hold_position"]), "после приказа атаки позиция больше не удерживается")
	check_eq(int(unit["target_id"]), 1, "воин снова получил цель игрока")


func test_group_move_order_forms_up_without_sharing_a_cell():
	var battle := _make(
		{"kirill": 4},
		[{"id": 1, "kind": "bar", "origin": Vector2i(50, 50), "hp": 100000}]
	)
	var ids: Array[int] = []
	for cell in [Vector2i(2, 10), Vector2i(2, 12), Vector2i(2, 14), Vector2i(2, 16)]:
		ids.append(int(_deploy(battle, "kirill", cell)["id"]))
	var order := battle.order_move(ids, Vector2i(20, 20))
	check_true(bool(order["ok"]), "общий приказ идти в клетку принят")
	check_eq(int(order["count"]), 4, "приказ получили четыре воина")
	var goals: Array[Vector2] = []
	for unit_id in ids:
		goals.append(_unit(battle, unit_id)["move_target"] as Vector2)
	check_eq(goals[0], Vector2(20, 20), "первый воин идёт в центр выбранной клетки")
	for first_index in range(goals.size()):
		for second_index in range(first_index + 1, goals.size()):
			check_true(goals[first_index] != goals[second_index], "у воинов %d и %d разные точки прибытия" % [first_index, second_index])
	battle.advance_ticks(400)
	var cells: Array[Vector2i] = []
	var positions: Array[Vector2] = []
	for unit_id in ids:
		var unit := _unit(battle, unit_id)
		check_true(bool(unit["hold_position"]), "воин %d дошёл и остановился" % unit_id)
		check_eq(int(unit["target_id"]), -1, "воин %d остался без автоцели" % unit_id)
		positions.append(unit["pos"] as Vector2)
		cells.append(Vector2i(roundi((unit["pos"] as Vector2).x), roundi((unit["pos"] as Vector2).y)))
	for first_index in range(positions.size()):
		for second_index in range(first_index + 1, positions.size()):
			check_true(
				positions[first_index].distance_to(positions[second_index]) >= 0.7,
				"воины %d и %d расходятся, а не стоят вместе" % [first_index, second_index]
			)
	for first_index in range(cells.size()):
		for second_index in range(first_index + 1, cells.size()):
			check_true(cells[first_index] != cells[second_index], "воины %d и %d не делят одну клетку" % [first_index, second_index])


func test_independent_move_orders_to_one_cell_still_separate_allies():
	var battle := _make(
		{"kirill": 2},
		[{"id": 1, "kind": "bar", "origin": Vector2i(50, 50), "hp": 100000}]
	)
	var first_id := int(_deploy(battle, "kirill", Vector2i(2, 10))["id"])
	var second_id := int(_deploy(battle, "kirill", Vector2i(2, 14))["id"])
	check_true(bool(battle.order_move([first_id], Vector2i(20, 20))["ok"]), "первый воин получил отдельный приказ в клетку")
	check_true(bool(battle.order_move([second_id], Vector2i(20, 20))["ok"]), "второй воин получил отдельный приказ в ту же клетку")
	battle.advance_ticks(400)
	var first_position := _position(battle, first_id)
	var second_position := _position(battle, second_id)
	check_true(bool(_unit(battle, first_id)["hold_position"]), "первый воин остановился")
	check_true(bool(_unit(battle, second_id)["hold_position"]), "второй воин остановился")
	check_true(
		first_position.distance_to(second_position) >= 0.7,
		"два самостоятельно пришедших в одну точку воина всё равно расходятся"
	)


func test_attackers_approach_from_their_side_without_surrounding_the_building():
	var battle := _make(
		{"kirill": 4},
		[
			{"id": 1, "kind": "bar", "origin": Vector2i(30, 30), "hp": 100000},
			{"id": 2, "kind": "melnik_well", "origin": Vector2i(55, 55), "hp": 100000},
		]
	)
	var ids: Array[int] = []
	for index in range(4):
		ids.append(int(_deploy(battle, "kirill", Vector2i(2, 10 + index * 2))["id"]))
	# Все четверо подходят с западной стороны к одному и тому же участку.
	var approach_y: Array[float] = [28.5, 30.0, 31.5, 33.0]
	for index in range(ids.size()):
		battle.unit_by_id(ids[index])["pos"] = Vector2(25, approach_y[index])
	var order := battle.order_attack(ids, 1)
	check_true(bool(order["ok"]), "отряд получил приказ атаковать Бар")
	battle.advance_ticks(420)
	var bar := battle.building_by_id(1)
	var center := battle._building_center(bar)
	var positions: Array[Vector2] = []
	for unit_id in ids:
		var unit := _unit(battle, unit_id)
		check_eq(int(unit["target_id"]), 1, "воин %d атакует общий Бар" % unit_id)
		check_eq(str(unit["state"]), "attacking", "воин %d атакует, а не ходит вокруг" % unit_id)
		var position: Vector2 = unit["pos"]
		check_true(battle._distance_to_building(position, bar) <= 1.0001, "воин %d стоит в дальности удара" % unit_id)
		check_true(position.x < center.x - 0.5, "воин %d остался на своей западной стороне" % unit_id)
		positions.append(position)
		for other_id in ids:
			if other_id <= unit_id:
				continue
			check_true(
				position.distance_to(_position(battle, other_id)) >= 0.7,
				"воины %d и %d не стоят в одной точке" % [unit_id, other_id]
			)
	check_true(int(bar["hp"]) < int(bar["max_hp"]), "группа сразу наносит урон, а не ждёт мест вокруг")
	var min_y := INF
	var max_y := -INF
	for position in positions:
		min_y = minf(min_y, position.y)
		max_y = maxf(max_y, position.y)
	check_true(max_y - min_y >= 1.5, "на подходе бойцы расходятся вдоль доступной стороны")


func test_in_range_group_attacks_on_first_tick_without_waiting_for_slots():
	var battle := _make(
		{"kirill": 2, "egor": 2},
		[{"id": 1, "kind": "bar", "origin": Vector2i(30, 30), "hp": 100000}]
	)
	var ids: Array[int] = []
	ids.append(int(_deploy(battle, "kirill", Vector2i(2, 10))["id"]))
	ids.append(int(_deploy(battle, "kirill", Vector2i(2, 12))["id"]))
	ids.append(int(_deploy(battle, "egor", Vector2i(2, 14))["id"]))
	ids.append(int(_deploy(battle, "egor", Vector2i(2, 16))["id"]))
	battle.unit_by_id(ids[0])["pos"] = Vector2(29.2, 30.5)
	battle.unit_by_id(ids[1])["pos"] = Vector2(29.2, 31.5)
	battle.unit_by_id(ids[2])["pos"] = Vector2(26.0, 30.5)
	battle.unit_by_id(ids[3])["pos"] = Vector2(26.0, 31.5)
	check_true(bool(battle.order_attack(ids, 1)["ok"]), "отряд из ближних и дальних бойцов получил цель")
	var bar := battle.building_by_id(1)
	var hp_before := int(bar["hp"])
	battle.tick()
	check_eq(int(bar["hp"]), hp_before - 150, "два Кирилла и два Егора ударили в первом же тике")
	for unit_id in ids:
		var unit := _unit(battle, unit_id)
		check_eq(str(unit["state"]), "attacking", "воин %d начал атаку сразу в своей дальности" % unit_id)
		check_true((unit["path"] as Array).is_empty(), "воин %d не пошёл к назначенному месту вместо атаки" % unit_id)


func test_attacker_reaches_a_corner_slot_of_a_large_storage():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "badlight_storage", "origin": Vector2i(11, 17), "hp": 40}]
	)
	var unit_id := int(_deploy(battle, "kirill", Vector2i(2, 10))["id"])
	battle.unit_by_id(unit_id)["pos"] = Vector2(9, 15)
	battle.advance_ticks(200)
	check_true(not bool(battle.building_by_id(1)["alive"]), "воин обошёл угол большого склада и разрушил его")
	check_eq(battle.outcome, "victory", "единственная постройка разрушена")
	check_true(
		battle._distance_to_building(_position(battle, unit_id), battle.building_by_id(1)) <= 1.0001,
		"атака шла с допустимой дистанции, а не из-за угла вне радиуса"
	)


func test_retaliation_and_allies_within_two_cells_choose_aggressor():
	var battle := _make(
		{"kirill": 3},
		[
			{"id": 1, "kind": "cannon", "origin": Vector2i(30, 30), "hp": 100000},
			{"id": 2, "kind": "bar", "origin": Vector2i(50, 50), "hp": 100000},
		]
	)
	var victim_id := int(_deploy(battle, "kirill", Vector2i(2, 10))["id"])
	var near_id := int(_deploy(battle, "kirill", Vector2i(2, 12))["id"])
	var far_id := int(_deploy(battle, "kirill", Vector2i(2, 14))["id"])
	var victim := _unit(battle, victim_id)
	var near := _unit(battle, near_id)
	var far := _unit(battle, far_id)
	victim["pos"] = Vector2(20, 20)
	near["pos"] = Vector2(22, 20)
	far["pos"] = Vector2(23, 20)
	check_true(bool(battle.order_move([victim_id], Vector2i(30, 35))["ok"]), "атакуемый воин сначала получил приказ движения")
	for ally in [near, far]:
		ally["target_kind"] = "building"
		ally["target_id"] = -1
		ally["hold_position"] = true
		ally["path"] = []
	var cannon := battle.building_by_id(1)
	battle._damage_unit(victim, 10.0, cannon)
	check_eq(int(victim["hp"]), 890, "воин получил урон")
	check_eq(int(victim["target_id"]), 1, "атакованный воин выбрал агрессора-пушку")
	check_eq(str(victim["target_kind"]), "building", "ответная цель — постройка-агрессор")
	check_true(not bool(victim["hold_position"]), "ответная атака снимает удержание")
	check_eq(victim["move_target"], Vector2.ZERO, "прежний приказ движения отменён")
	check_eq(int(near["target_id"]), 1, "союзник ровно в двух клетках тоже атакует агрессора")
	check_true(not bool(near["hold_position"]), "помощь союзника снимает его удержание")
	check_eq(int(far["target_id"]), -1, "союзник дальше двух клеток остаётся на своём приказе")
	check_true(bool(far["hold_position"]), "дальний союзник продолжает удерживать позицию")
	# Даже смерть пострадавшего не отменяет помощь соседей.
	near["assisting"] = false
	near["assist_return"] = {}
	near["target_id"] = -1
	near["hold_position"] = true
	victim["target_id"] = -1
	victim["hold_position"] = true
	victim["hp"] = 5
	battle._damage_unit(victim, 50.0, cannon)
	check_true(not bool(victim["alive"]), "пострадавший воин погиб")
	check_eq(int(near["target_id"]), 1, "сосед в двух клетках отвечает на смертельный удар по союзнику")
	check_eq(int(far["target_id"]), -1, "сосед дальше двух клеток не получает ложной тревоги")


func test_target_lock_sticky_help_and_player_override():
	var battle := _make(
		{"kirill": 2},
		[
			{"id": 1, "kind": "bar", "origin": Vector2i(30, 30), "hp": 100000},
			{"id": 2, "kind": "cannon", "origin": Vector2i(40, 30), "hp": 100000},
			{"id": 3, "kind": "crane", "origin": Vector2i(50, 30), "hp": 100000},
		]
	)
	var helper_id := int(_deploy(battle, "kirill", Vector2i(2, 10))["id"])
	var victim_id := int(_deploy(battle, "kirill", Vector2i(2, 12))["id"])
	var helper := _unit(battle, helper_id)
	var victim := _unit(battle, victim_id)
	helper["pos"] = Vector2(20, 20)
	victim["pos"] = Vector2(21, 20)
	victim["hold_position"] = true
	victim["target_id"] = -1
	check_true(bool(battle.order_attack([helper_id], 1)["ok"]), "помощник сначала получил цель игрока — Бар")
	var cannon := battle.building_by_id(2)
	var crane := battle.building_by_id(3)
	battle._damage_unit(victim, 10.0, cannon)
	check_eq(int(victim["target_id"]), 2, "воин без прежней цели отвечает на удар")
	check_eq(str(victim["target_kind"]), "building", "ответ воина направлен на постройку-агрессор")
	check_true(not bool(victim["assisting"]), "личная ответная атака не является помощью")
	check_eq(int(helper["target_id"]), 2, "союзник в двух клетках переключился на помощь")
	check_true(bool(helper["assisting"]), "помощь помечена как обязательство")
	check_eq(int((helper["assist_return"] as Dictionary).get("target_id", -1)), 1, "помощник запомнил прежнюю цель — Бар")
	# Пока агрессор жив, помощника не отвлекает даже удар по нему самому.
	battle._damage_unit(helper, 10.0, crane)
	check_eq(int(helper["target_id"]), 2, "удар по помощнику не отвлекает его от помощи")
	check_true(bool(helper["assisting"]), "обязательство помощи сохраняется")
	check_eq(str(helper["target_kind"]), "building", "помощь продолжает бить прежнего агрессора")
	# Агрессор уничтожен — помощь заканчивается, возвращается цель игрока.
	battle._damage_building(cannon, 1000000.0, helper)
	battle.tick()
	check_true(not bool(helper["assisting"]), "после уничтожения агрессора помощь завершена")
	check_eq(int(helper["target_id"]), 1, "после помощи восстановлена прежняя цель — Бар")
	check_true(bool(helper["explicit"]), "прежний приказ игрока восстановлен")
	# Новый сигнал помощи снова зовёт союзника, но приказ игрока сильнее.
	battle._damage_unit(victim, 10.0, crane)
	check_eq(int(helper["target_id"]), 3, "новый сигнал помощи переключает союзника на кран")
	check_true(bool(helper["assisting"]), "новая помощь снова зафиксирована")
	var leave_order := battle.order_move([helper_id], Vector2i(22, 22))
	check_true(bool(leave_order["ok"]), "игрок может увести воина из помощи")
	check_eq(str(helper["target_kind"]), "move", "приказ уйти отменяет помощь и ставит движение")
	check_true(not bool(helper["assisting"]), "помощь снята приказом игрока")
	check_eq(helper["assist_return"], {}, "после приказа игрока возврат к старой цели не хранится")
	check_eq(helper["move_target"], Vector2(22, 22), "воин идёт в клетку, указанную игроком")


func test_target_lock_keeps_building_under_fire_from_another_building():
	var battle := _make(
		{"kirill": 1},
		[
			{"id": 1, "kind": "bar", "origin": Vector2i(30, 30), "hp": 100000},
			{"id": 2, "kind": "cannon", "origin": Vector2i(40, 30), "hp": 100000},
		]
	)
	var unit_id := int(_deploy(battle, "kirill", Vector2i(2, 10))["id"])
	check_true(bool(battle.order_attack([unit_id], 1)["ok"]), "игрок выбрал целью Бар")
	var unit := _unit(battle, unit_id)
	battle._damage_unit(unit, 10.0, battle.building_by_id(2))
	check_eq(int(unit["hp"]), 890, "воин получил урон от пушки")
	check_eq(int(unit["target_id"]), 1, "воин с живой целью не переключается на стреляющую пушку")
	check_true(not bool(unit["assisting"]), "полученный урон не включает режим помощи")
	check_true(bool(unit["explicit"]), "цель игрока остаётся явным приказом")


func test_player_attack_order_breaks_sticky_help_and_cancels_return():
	var battle := _make(
		{"kirill": 2},
		[
			{"id": 1, "kind": "bar", "origin": Vector2i(30, 30), "hp": 100000},
			{"id": 2, "kind": "cannon", "origin": Vector2i(40, 30), "hp": 100000},
			{"id": 3, "kind": "crane", "origin": Vector2i(50, 30), "hp": 100000},
		]
	)
	var helper_id := int(_deploy(battle, "kirill", Vector2i(2, 10))["id"])
	var victim_id := int(_deploy(battle, "kirill", Vector2i(2, 12))["id"])
	var helper := _unit(battle, helper_id)
	var victim := _unit(battle, victim_id)
	helper["pos"] = Vector2(20, 20)
	victim["pos"] = Vector2(21, 20)
	victim["hold_position"] = true
	victim["target_id"] = -1
	check_true(bool(battle.order_attack([helper_id], 1)["ok"]), "помощник сначала атакует Бар")
	battle._damage_unit(victim, 10.0, battle.building_by_id(2))
	check_true(bool(helper["assisting"]), "союзник пошёл помогать против пушки")
	check_eq(int(helper["target_id"]), 2, "цель помощи — пушка")
	check_true(bool(battle.order_attack([helper_id], 3)["ok"]), "игрок переназначил помощника на кран")
	check_eq(int(helper["target_id"]), 3, "приказ игрока важнее текущей помощи")
	check_eq(str(helper["target_kind"]), "building", "помощь снята, осталась цель-постройка")
	check_true(not bool(helper["assisting"]), "помощь отменена приказом игрока")
	check_eq(helper["assist_return"], {}, "старая цель для возврата больше не хранится")
	check_true(bool(helper["explicit"]), "новая цель — явный приказ игрока")
	battle._damage_building(battle.building_by_id(2), 1000000.0, helper)
	battle.tick()
	check_eq(int(helper["target_id"]), 3, "после уничтожения агрессора воин остаётся на цели игрока")
	check_true(not bool(helper["assisting"]), "отменённая помощь не возобновляется")


func test_finished_help_restores_previous_move_and_hold_orders():
	var battle := _make(
		{"kirill": 3},
		[
			{"id": 1, "kind": "bar", "origin": Vector2i(30, 30), "hp": 100000},
			{"id": 2, "kind": "cannon", "origin": Vector2i(40, 30), "hp": 100000},
		]
	)
	var move_id := int(_deploy(battle, "kirill", Vector2i(2, 10))["id"])
	var hold_id := int(_deploy(battle, "kirill", Vector2i(2, 12))["id"])
	var victim_id := int(_deploy(battle, "kirill", Vector2i(2, 14))["id"])
	var move_unit := _unit(battle, move_id)
	var hold_unit := _unit(battle, hold_id)
	var victim := _unit(battle, victim_id)
	move_unit["pos"] = Vector2(20, 20)
	hold_unit["pos"] = Vector2(21, 20)
	victim["pos"] = Vector2(22, 20)
	victim["hold_position"] = true
	victim["target_id"] = -1
	check_true(bool(battle.order_move([move_id], Vector2i(25, 25))["ok"]), "первый помощник получил приказ движения")
	check_true(bool(battle.order_move([hold_id], Vector2i(21, 20))["ok"]), "второй помощник остановлен на месте")
	check_true(bool(hold_unit["hold_position"]), "второй помощник удерживает позицию до помощи")
	battle._damage_unit(victim, 10.0, battle.building_by_id(2))
	check_true(bool(move_unit["assisting"]) and bool(hold_unit["assisting"]), "оба союзника в радиусе 2 клеток пошли помогать")
	check_eq(move_unit["assist_return"].get("target_kind", ""), "move", "первый помощник запомнил приказ движения")
	check_true(bool((hold_unit["assist_return"] as Dictionary).get("hold_position", false)), "второй помощник запомнил удержание")
	battle._damage_building(battle.building_by_id(2), 1000000.0, move_unit)
	battle.tick()
	check_true(not bool(move_unit["assisting"]), "помощь первого помощника завершена")
	check_eq(str(move_unit["target_kind"]), "move", "после помощи восстановлен приказ движения")
	check_eq(move_unit["move_target"], Vector2(25, 25), "цель движения помощника восстановлена")
	check_true(not bool(move_unit["hold_position"]), "восстановленный приказ движения не удерживает позицию")
	check_true(not bool(hold_unit["assisting"]), "помощь второго помощника завершена")
	check_true(bool(hold_unit["hold_position"]), "после помощи восстановлено удержание позиции")
	check_eq(int(hold_unit["target_id"]), -1, "удерживающий помощник снова без цели-постройки")
