extends "res://tests/test_case.gd"
## Артём в атаке: доступность при Алтаре, свободная высадка без расхода
## армии, способность «Удар о землю» по постройкам и герою защиты, а также
## условие поражения, пока герой ещё не высажен.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _village(with_altar: bool, army: Dictionary = {}) -> VillageState:
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 1000000, "badlight": 1000000}
	if with_altar:
		check_true(bool(state.upgrade_building(int(state.brewery()["id"]))["ok"]), "Пивоварня улучшена до 2 для Алтаря")
		check_true(bool(state.place_building("altar", Vector2i(6, 10))["ok"]), "Алтарь построен")
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		state.army[kind] = int(army[kind])
	return state


func _add_building(battle: BattleState, building_id: int, kind: String, origin: Vector2i, level: int = 1) -> void:
	var footprint := BuildingRules.footprint(data, kind)
	var entry := BuildingRules.level_entry(data, kind, level)
	var max_hp := int(entry.get("hp", 1))
	battle.buildings[building_id] = {
		"id": building_id, "kind": kind, "origin": origin, "size": footprint, "level": level,
		"hp": max_hp, "max_hp": max_hp, "alive": true, "is_wall": kind == "wall",
	}
	for dy in range(footprint.y):
		for dx in range(footprint.x):
			battle._occupancy[origin + Vector2i(dx, dy)] = building_id


func _arena(specs: Array) -> BattleState:
	var state := _village(false)
	var battle := BattleState.create_training(data, state, 13)
	battle.buildings.clear()
	battle._occupancy.clear()
	battle.units.clear()
	battle.artem.clear()
	battle.events.clear()
	battle.command_log.clear()
	battle.ticks = 0
	battle.outcome = "ongoing"
	battle.next_unit_id = 1
	# Арена проверяет удар героя вплотную к постройкам.
	battle.deploy_buffer_radius = 0.0
	battle.reserve = {"kirill": 0, "egor": 0, "lev": 0}
	for spec in specs:
		_add_building(battle, int(spec["id"]), str(spec["kind"]), spec["origin"], int(spec.get("level", 1)))
	battle.attacker_artem_available = true
	battle.attacker_artem_deployed = false
	battle.attacker_brewery_level = 2
	battle._ensure_defense_data()
	return battle


func test_attacker_artem_requires_altar_and_deploys_without_using_army_reserve():
	var without := _village(false, {"kirill": 1})
	var no_altar := BattleState.create_training(data, without, 3)
	check_true(not no_altar.attacker_artem_available, "без Алтаря Артём в атаке недоступен")
	check_true(not no_altar.attacker_artem_pending(), "без Алтаря нет ожидающего героя")
	var unavailable := no_altar.can_deploy("artem", Vector2i(3, 20))
	check_true(not bool(unavailable["ok"]), "без Алтаря нельзя выбрать Артёма для высадки")
	check_eq(str(unavailable.get("reason", "")), "artem_unavailable", "понятная причина отказа")
	check_true(str(unavailable.get("message", "")).contains("Алтарь"), "сообщение подсказывает про Алтарь")

	var with := _village(true, {"kirill": 1})
	var battle := BattleState.create_training(data, with, 4)
	check_true(battle.attacker_artem_available, "с Алтарём Артём доступен в атаке")
	check_true(battle.attacker_artem_pending(), "до высадки герой ожидает приказа")
	check_eq(battle.reserve.keys().size(), 3, "Артём не добавлен в обычный резерв")
	check_eq(battle.reserve_total(), 1, "резерв обычных воинов не изменился")
	var before_army := with.army.duplicate(true)
	var cell := Vector2i(3, 20)
	var check_ok := battle.can_deploy("artem", cell)
	check_true(bool(check_ok["ok"]), "Артёма можно высадить на свободную клетку")
	var deployed := battle.deploy_unit("artem", cell)
	check_true(bool(deployed["ok"]), "высадка Артёма прошла")
	var unit: Dictionary = deployed.get("unit", {}) as Dictionary
	check_eq(str(unit.get("kind", "")), "artem", "на поле появился боец вида artem")
	check_vec(unit.get("pos", Vector2.ZERO), Vector2(cell), 0.001, "Артём высажен в выбранную клетку")
	check_eq(int(unit.get("hp", 0)), 1800, "здоровье героя из balance.json")
	check_eq(int(unit.get("max_hp", 0)), 1800, "максимум здоровья героя")
	check_true(battle.attacker_artem_deployed, "герой отмечен как высаженный")
	check_true(not battle.attacker_artem_pending(), "после высадки герой больше не ожидает")
	check_eq(battle.reserve, {"kirill": 1, "egor": 0, "lev": 0}, "обычный резерв не потрачен")
	check_eq(with.army, before_army, "постоянная армия не изменилась от высадки героя")
	check_true(not bool(battle.artem.is_empty()), "защищающийся Артём у алтаря остался отдельным героем")
	check_true(int(battle.artem.get("id", -1)) != int(unit.get("id", -2)), "id атакующего и защищающегося Артёма различаются")
	var second := battle.can_deploy("artem", Vector2i(3, 21))
	check_true(not bool(second["ok"]), "второй раз того же Артёма высадить нельзя")
	check_eq(str(second.get("reason", "")), "artem_deployed", "причина — герой уже на поле")
	var kinds: Array = []
	for event in battle.events:
		if str(event.get("type", "")) == "unit_deployed":
			kinds.append(str(event.get("kind", "")))
	check_true(kinds.has("artem"), "событие unit_deployed сообщает HUD о герое")


func test_attacker_artem_ground_slam_damages_buildings_in_radius_and_cools_down():
	var battle := _arena([
		{"id": 1, "kind": "wall", "origin": Vector2i(6, 10)},
		{"id": 2, "kind": "wall", "origin": Vector2i(12, 10)},
	])
	var deployed := battle.deploy_unit("artem", Vector2i(4, 10))
	check_true(bool(deployed["ok"]), "Артём высажен рядом со стеной")
	var unit_id := int(deployed.get("id", -1))
	var near_before := int(battle.building_by_id(1)["hp"])
	var far_before := int(battle.building_by_id(2)["hp"])
	var result := battle.activate_attack_ability(unit_id)
	check_true(bool(result["ok"]), "«Удар о землю» атакующего Артёма активирован")
	check_eq(str(result.get("ability", "")), "ground_slam", "id способности из balance.json")
	check_eq(int(battle.building_by_id(1)["hp"]), near_before - 150, "постройка в радиусе 2 получила 150 урона")
	check_eq(int(battle.building_by_id(2)["hp"]), far_before, "постройка вне радиуса не задета")
	var slam := {}
	for event in battle.events:
		if str(event.get("type", "")) == "attack_artem_slam":
			slam = event
	check_true(not slam.is_empty(), "сцена получит событие attack_artem_slam для эффекта")
	check_eq(slam.get("unit_id", -1), unit_id, "событие указывает атакующего Артёма")
	check_approx(float(slam.get("radius", 0.0)), 2.0, 0.001, "радиус удара 2 клетки")
	check_true((slam.get("hit_buildings", []) as Array).has(1), "в событии перечислена поражённая постройка")
	check_true(not (slam.get("hit_buildings", []) as Array).has(2), "дальняя постройка не попала в событие")
	var unit := battle.unit_by_id(unit_id)
	check_eq(int(unit.get("ability_cooldown", 0)), 500, "перезарядка 25 секунд = 500 тиков")
	check_eq(str(battle.activate_attack_ability(unit_id).get("reason", "")), "cooldown", "повторный удар на перезарядке отклонён")
	var ability_events := 0
	for event in battle.events:
		if str(event.get("type", "")) == "ability_used" and str(event.get("ability", "")) == "ground_slam":
			ability_events += 1
	check_eq(ability_events, 1, "событие ability_used с ground_slam одно")


func test_attacker_artem_slam_stuns_defending_artem_and_altar_skips_his_turn():
	var state := _village(true)
	var battle := BattleState.create_training(data, state, 17)
	battle.units.clear()
	battle.events.clear()
	battle.ticks = 0
	battle.next_unit_id = 1
	# Проверяется оглушение героя; высадка вплотную к Алтарю служебная.
	battle.deploy_buffer_radius = 0.0
	var deployed := battle.deploy_unit("artem", Vector2i(4, 10))
	check_true(bool(deployed["ok"]), "атакующий Артём высажен")
	var attacker := battle.unit_by_id(int(deployed.get("id", -1)))
	check_true(not battle.artem.is_empty(), "защищающийся Артём создан у алтаря")
	battle.artem["pos"] = Vector2(4.6, 10.3)
	var altar := battle.building_by_id(int(battle.artem["altar_id"]))
	altar["arm_ticks_left"] = 0
	var defender_hp := int(battle.artem["hp"])
	var result := battle.activate_attack_ability(int(attacker["id"]))
	check_true(bool(result["ok"]), "атакующий Артём применил удар по защитнику")
	check_eq(int(battle.artem["hp"]), defender_hp - 150, "защищающийся Артём получил 150 урона")
	check_eq(int(battle.artem.get("stun_ticks", 0)), 20, "защищающийся Артём оглушён на 1 секунду")
	var slam := {}
	for event in battle.events:
		if str(event.get("type", "")) == "attack_artem_slam":
			slam = event
	check_true(bool(slam.get("hit_artem", false)), "событие удара отмечает попадание по герою защиты")
	battle.tick()
	check_eq(int(battle.artem.get("stun_ticks", 0)), 19, "тик уменьшил оглушение защитника")
	check_eq(str(battle.artem.get("state", "")), "stunned", "оглушённый Артём пропускает ход")
	check_eq(int(attacker.get("hp", 0)), 1800, "оглушённый защитник не успел ударить в этом тике")


func test_waiting_attacker_artem_prevents_defeat_until_he_is_deployed_and_falls():
	var battle := _arena([{"id": 1, "kind": "melnik_storage", "origin": Vector2i(20, 20)}])
	check_true(battle.attacker_artem_pending(), "герой ожидает высадки")
	battle.tick()
	check_eq(battle.outcome, "ongoing", "без живых обычных воинов и без резерва бой идёт, пока Артём не высажен")
	check_true(battle.attacker_artem_pending(), "после тика герой всё ещё ожидает")
	var deployed := battle.deploy_unit("artem", Vector2i(3, 20))
	check_true(bool(deployed["ok"]), "герой высажен решающим бойцом")
	var unit := battle.unit_by_id(int(deployed.get("id", -1)))
	battle._damage_unit(unit, 9999.0, battle.building_by_id(1))
	check_true(not bool(unit["alive"]), "герой погиб")
	battle.tick()
	check_eq(battle.outcome, "defeat", "когда обычные воины, резерв и ожидающий Артём исчерпаны — поражение")
	var outcomes: Array = []
	for event in battle.events:
		if str(event.get("type", "")) == "outcome":
			outcomes.append(str(event.get("outcome", "")))
	check_eq(outcomes, ["defeat"], "событие поражения отправлено один раз")


func test_match_deploy_of_attacker_artem_does_not_consume_village_army():
	var player := _village(true, {"kirill": 1})
	var opponent := _village(false)
	var match_state := MatchState.create_match(data, player, opponent, 23)
	check_true(match_state.battle.attacker_artem_available, "в матче при Алтаре герой доступен атакующему")
	check_true(match_state.advance_preparation(31.0), "подготовка матча завершена")
	var cells := match_state.opponent_deploy_cells(1)
	check_eq(cells.size(), 1, "для героя есть внешняя клетка")
	var before_army := player.army.duplicate(true)
	var before_reserve := match_state.battle.reserve.duplicate(true)
	var result := match_state.deploy_attacker_unit("artem", cells[0])
	check_true(bool(result["ok"]), "матч разрешил высадку Артёма")
	check_eq(player.army, before_army, "армия игрока не изменилась")
	check_eq(match_state.battle.reserve, before_reserve, "боевой резерв обычных воинов не изменился")
	check_true(match_state.battle.attacker_artem_deployed, "бой отметил высадку героя")
	check_eq(str(match_state.battle.unit_by_id(int(match_state.battle.units.keys()[0]))["kind"]), "artem", "в бою матча появился Артём")
