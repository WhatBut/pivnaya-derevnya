extends "res://tests/test_case.gd"
## Этап 6: матч из двух раундов, звёзды и процент разрушения, тай-брейки,
## подготовка и лимит боя, награды и потери, страховочная армия.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _village(army: Dictionary = {}, resources: Dictionary = {}) -> VillageState:
	var state := VillageState.create_new(data)
	state.resources = {
		"melnik": int(resources.get("melnik", 500)),
		"badlight": int(resources.get("badlight", 250)),
	}
	state.army = {
		"kirill": int(army.get("kirill", 0)),
		"egor": int(army.get("egor", 0)),
		"lev": int(army.get("lev", 0)),
	}
	return state


func _frozen_fighters() -> Dictionary:
	var frozen: Dictionary = data.duplicate(true)
	for kind in ["kirill", "egor", "lev"]:
		frozen["fighters"][kind]["speed_cells_per_second"] = 0.0
	return frozen


func test_stars_rules():
	var cfg: Dictionary = data["match"]["stars"]
	check_eq(MatchState.stars_for(0.0, false, cfg), 0, "0% без Пивоварни — 0 звёзд")
	check_eq(MatchState.stars_for(40.0, false, cfg), 0, "40% без Пивоварни — 0 звёзд")
	check_eq(MatchState.stars_for(40.0, true, cfg), 1, "уничтожена только Пивоварня — 1 звезда")
	check_eq(MatchState.stars_for(49.9, true, cfg), 1, "меньше 50% с Пивоварней — 1 звезда")
	check_eq(MatchState.stars_for(50.0, false, cfg), 1, "50% без Пивоварни — 1 звезда")
	check_eq(MatchState.stars_for(50.0, true, cfg), 2, "50% и Пивоварня — 2 звезды")
	check_eq(MatchState.stars_for(99.0, true, cfg), 2, "99% — 2 звезды")
	check_eq(MatchState.stars_for(100.0, true, cfg), 3, "100% — 3 звезды")
	check_eq(MatchState.stars_for(100.0, false, cfg), 3, "100% — 3 звезды независимо от отметки о Пивоварне")


func test_destruction_percent_ignores_walls_and_marks_brewery():
	var state := _village()
	var battle := BattleState.create_training(data, state)
	var buildings_before := battle.buildings.size()
	battle.buildings[100] = {
		"id": 100, "kind": "bar", "origin": Vector2i(24, 5), "size": Vector2i(3, 3),
		"level": 1, "hp": 0, "max_hp": 800, "alive": false, "is_wall": false,
	}
	battle.buildings[101] = {
		"id": 101, "kind": "wall", "origin": Vector2i(0, 0), "size": Vector2i(1, 1),
		"level": 1, "hp": 0, "max_hp": 1, "alive": false, "is_wall": true,
	}
	var stats := battle.destruction_stats()
	check_eq(int(stats["total"]), 2, "в проценте участвуют Пивоварня и Бар, стена не считается")
	check_eq(int(stats["destroyed"]), 1, "разрушен только Бар")
	check_approx(float(stats["percent"]), 50.0, 0.0001, "1 из 2 не-стен — 50%")
	check_true(not bool(stats["brewery_destroyed"]), "Пивоварня ещё цела")
	check_eq(MatchState.stars_for(float(stats["percent"]), bool(stats["brewery_destroyed"]), data["match"]["stars"]), 1, "50% без Пивоварни — 1 звезда")
	battle.buildings[101]["alive"] = true
	var stats_with_wall := battle.destruction_stats()
	check_approx(float(stats_with_wall["percent"]), 50.0, 0.0001, "целая стена не меняет процент")
	check_eq(battle.buildings.size(), buildings_before + 2, "добавлены только тестовые постройки")
	# Проверяем формулу на живом состоянии: отмечаем Пивоварню разрушенной.
	var brewery := {}
	for building in battle.buildings.values():
		if str(building["kind"]) == "brewery":
			brewery = building
			break
	check_true(not brewery.is_empty(), "Пивоварня найдена в снимке боя")
	if not brewery.is_empty():
		brewery["alive"] = false
		var full := battle.destruction_stats()
		check_approx(float(full["percent"]), 100.0, 0.0001, "разрушены все не-стены — 100%")
		check_true(bool(full["brewery_destroyed"]), "Пивоварня отмечена разрушенной")
		check_eq(MatchState.stars_for(float(full["percent"]), bool(full["brewery_destroyed"]), data["match"]["stars"]), 3, "100% — 3 звезды")


func test_comparison_tiebreakers():
	var base := {"stars": 2, "destruction_percent": 60.0, "time_to_score_seconds": 20.0}
	check_eq(MatchState.compare_attacks(base, base.duplicate()), "draw", "полное равенство — ничья")
	check_eq(
		MatchState.compare_attacks({"stars": 3, "destruction_percent": 100.0, "time_to_score_seconds": 90.0}, base),
		"player", "больше звёзд — победа независимо от времени"
	)
	check_eq(
		MatchState.compare_attacks(base, {"stars": 3, "destruction_percent": 100.0, "time_to_score_seconds": 90.0}),
		"opponent", "меньше звёзд — поражение"
	)
	check_eq(
		MatchState.compare_attacks(
			{"stars": 2, "destruction_percent": 70.0, "time_to_score_seconds": 50.0},
			{"stars": 2, "destruction_percent": 60.0, "time_to_score_seconds": 10.0}
		),
		"player", "при равных звёздах решает больший процент разрушения"
	)
	check_eq(
		MatchState.compare_attacks(
			{"stars": 2, "destruction_percent": 60.0, "time_to_score_seconds": 15.0},
			{"stars": 2, "destruction_percent": 60.0, "time_to_score_seconds": 20.0}
		),
		"player", "при равных звёздах и проценте побеждает более быстрое время"
	)
	check_eq(
		MatchState.compare_attacks(
			{"stars": 2, "destruction_percent": 60.0, "time_to_score_seconds": 20.0},
			{"stars": 2, "destruction_percent": 60.0, "time_to_score_seconds": 15.0}
		),
		"opponent", "более медленное время — поражение"
	)


func test_fallback_army_only_when_no_warriors_and_no_way_to_hire():
	var poor := VillageState.create_new(data)
	poor.resources = {"melnik": 0, "badlight": 0}
	poor.army = {"kirill": 0, "egor": 0, "lev": 0}
	check_true(MatchState.needs_fallback(poor), "нет воинов, Бара и ресурсов — нужна страховочная армия")
	var applied := MatchState.grant_fallback(poor, data)
	check_eq(applied, {"kirill": 2, "egor": 2}, "выдаются 2 Кирилла и 2 Егора из JSON")
	check_eq(poor.army, {"kirill": 2, "egor": 2, "lev": 0}, "выданные воины попали в армию")
	check_true(not MatchState.needs_fallback(poor), "после выдачи нехватки воинов уже нет")
	check_eq(poor.resources, {"melnik": 0, "badlight": 0}, "ресурсы страховочная выдача не меняет")

	var with_bar := VillageState.create_new(data)
	with_bar.resources = {"melnik": 500, "badlight": 250}
	with_bar.army = {"kirill": 0, "egor": 0, "lev": 0}
	check_true(bool(with_bar.place_building("bar", Vector2i(24, 5))["ok"]), "Бар построен для проверки найма")
	check_eq(with_bar.resources["melnik"], 100, "постройка Бара списала 400 Мельника")
	check_true(not MatchState.needs_fallback(with_bar), "есть Бар и ресурсы на Егора — страховка не нужна")
	with_bar.resources = {"melnik": 0, "badlight": 0}
	check_true(MatchState.needs_fallback(with_bar), "Бар есть, но ресурсов на найм нет — нужна страховка")
	with_bar.army = {"kirill": 0, "egor": 0, "lev": 1}
	check_true(not MatchState.needs_fallback(with_bar), "воин уже есть — страховка не выдаётся")


func test_two_round_roles_army_consumption_and_rewards():
	var player := _village({"kirill": 1}, {"melnik": 500, "badlight": 250})
	var match_state := MatchState.create_match(data, player, null, 7)
	check_true(match_state != null and match_state.opponent_village != null, "матч создан, соперник — отдельная копия")
	check_true(match_state.opponent_village != player, "копия соперника не является деревней игрока")
	check_eq(match_state.opponent_village.buildings.size(), player.buildings.size(), "у соперника те же постройки")
	check_eq(match_state.round_index, 0, "первый раунд")
	check_eq(match_state.player_role(), "attacker", "в первом раунде игрок атакует")
	check_eq(match_state.phase, "preparation", "матч начинается с подготовки")
	check_approx(match_state.prep_seconds_left, 30.0, 0.001, "подготовка 30 секунд")
	check_approx(match_state.battle_seconds_total, 180.0, 0.001, "бой 180 секунд")
	check_eq(int(match_state.battle.reserve["kirill"]), 1, "резерв боя — армия игрока")
	check_true(not match_state.advance_preparation(29.0), "за 29 секунд бой ещё не начался")
	check_eq(match_state.phase, "preparation", "фаза подготовки сохраняется")
	check_true(match_state.advance_preparation(1.5), "по истечении 30 секунд начинается бой")
	check_eq(match_state.phase, "battle", "фаза боя")

	var cells := match_state.opponent_deploy_cells(1)
	check_eq(cells.size(), 1, "заглушке соперника доступна внешняя полоса")
	check_eq(GridMath.zone_of(cells[0], match_state.battle.grid_size, match_state.battle.village_size), GridMath.Zone.OUTER, "клетка соперника во внешней полосе")
	var deployed := match_state.deploy_attacker_unit("kirill", cells[0])
	check_true(bool(deployed["ok"]), "игрок высадил Кирилла в первом раунде")
	check_eq(int(match_state.battle.reserve["kirill"]), 0, "боевой резерв уменьшен")
	check_eq(int(player.army["kirill"]), 0, "армия атакующей деревни израсходована")
	for building in match_state.battle.buildings.values():
		building["hp"] = 1
	var guard := 0
	while match_state.phase == "battle" and guard < 4000:
		match_state.tick()
		guard += 1
	check_eq(match_state.phase, "round_over", "первый раунд завершён, ожидается смена ролей")
	check_eq(match_state.rounds.size(), 1, "сохранён результат первого раунда")
	var first: Dictionary = match_state.rounds[0]
	check_eq(int(first["stars"]), 3, "разрушена единственная не-стена — 3 звезды")
	check_approx(float(first["destruction_percent"]), 100.0, 0.0001, "100% разрушения")
	check_eq(str(first["end_reason"]), "victory", "бой закончен победой атакующего")
	check_true(float(first["time_to_score_seconds"]) > 0.0, "время до результата записано")
	check_eq(int(match_state.opponent_village.army["kirill"]), 1, "армия защищавшегося соперника не израсходована")
	check_eq(player.buildings.size(), 1, "постройки деревни игрока не затронуты боем")

	check_true(match_state.start_next_round(), "после первого раунда начинается второй")
	check_eq(match_state.round_index, 1, "второй раунд")
	check_eq(match_state.player_role(), "defender", "во втором раунде игрок защищается")
	check_eq(match_state.attacker_side, "opponent", "атакует соперник")
	check_eq(match_state.phase, "preparation", "второй раунд тоже начинается с подготовки")
	check_eq(int(match_state.battle.reserve["kirill"]), 1, "резерв второго боя — армия соперника")
	check_true(match_state.begin_battle(), "второй бой начался")
	check_eq(match_state.battle.units.size(), 1, "заглушка соперника высадила всю армию сразу")
	check_eq(int(match_state.opponent_village.army["kirill"]), 0, "армия соперника израсходована при высадке")
	check_eq(int(player.army["kirill"]), 0, "защищающаяся сторона армию не тратит")

	for building in match_state.battle.buildings.values():
		building["hp"] = 1
	guard = 0
	while match_state.phase == "battle" and guard < 4000:
		match_state.tick()
		guard += 1
	check_eq(match_state.phase, "match_over", "после второго раунда матч завершён")
	check_eq(match_state.rounds.size(), 2, "два результата атаки")
	var second: Dictionary = match_state.rounds[1]
	check_eq(str(second["attacker"]), "opponent", "второй результат принадлежит сопернику")
	check_eq(int(second["stars"]), 3, "соперник тоже разрушил всё")
	check_eq(
		str(match_state.match_result.get("winner", "")),
		MatchState.compare_attacks(first, second), "победитель определён тай-брейками"
	)
	check_eq(str(match_state.match_result.get("winner", "")), "draw", "одинаковая атака с одного места — ничья")
	check_eq(match_state.rewards["player"]["participation"], {"melnik": 100, "badlight": 40}, "игроку начислено участие")
	check_eq(match_state.rewards["player"]["loot_won"], {"melnik": 50, "badlight": 25}, "добыча 10% запасов за 100% разрушения")
	check_eq(match_state.rewards["player"]["loot_lost"], {"melnik": 50, "badlight": 25}, "защитник теряет столько же, сколько взял соперник")
	check_eq(player.resources, {"melnik": 600, "badlight": 290}, "итог ресурсов игрока: +участие, добыча и потери взаимно гасятся")
	check_eq(match_state.rewards["player"]["after"], player.resources, "в отчёте записан итог ресурсов")
	check_eq(player.buildings.size(), 1, "после матча постройки целы (здания восстанавливаются бесплатно)")
	check_eq(int(player.buildings[0].get("level", 0)), 1, "уровень Пивоварни не изменился")


func test_battle_time_limit_ends_round_with_timeout():
	var player := _village({"kirill": 1}, {"melnik": 500, "badlight": 250})
	var match_state := MatchState.create_match(data, player, null, 3)
	match_state.battle.balance = _frozen_fighters()
	for building in match_state.battle.buildings.values():
		building["hp"] = 100000
		building["max_hp"] = 100000
	check_true(match_state.begin_battle(), "бой начался")
	var deployed := match_state.deploy_attacker_unit("kirill", Vector2i(4, 20))
	check_true(bool(deployed["ok"]), "Кирилл высажен")
	var ticks_total := int(round(
		float(data["match"]["battle_seconds"]) * float(data["time"]["ticks_per_second"])
	))
	check_eq(ticks_total, 3600, "180 секунд — 3600 тиков")
	for index in range(ticks_total - 1):
		match_state.tick()
	check_eq(match_state.phase, "battle", "за один тик до лимита бой ещё идёт")
	check_eq(match_state.round_result.is_empty(), true, "результата раунда ещё нет")
	match_state.tick()
	check_eq(match_state.phase, "round_over", "на 3600-м тике бой останавливается по времени")
	check_eq(match_state.round_result["end_reason"], "timeout", "причина — истёкшее время")
	check_eq(int(match_state.round_result["battle_ticks"]), 3600, "записано ровно 180 секунд боя")
	check_eq(int(match_state.round_result["stars"]), 0, "без разрушений звёзд нет")
	check_approx(float(match_state.round_result["destruction_percent"]), 0.0, 0.0001, "0% разрушения")
	check_approx(float(match_state.round_result["time_to_score_seconds"]), 0.0, 0.0001, "время до результата 0 при отсутствии разрушений")
	check_approx(match_state.battle_seconds_left, 0.0, 0.001, "таймер боя дошёл до нуля")
