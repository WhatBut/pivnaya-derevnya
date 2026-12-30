extends "res://tests/test_case.gd"
## Этап 9: LAN-протокол без реальной сети — снимок боя, разворот снимка для
## гостя, авторитетная проверка команд по стороне и фазе, готовность раунда.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _village(with_defenses: bool) -> VillageState:
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 100000, "badlight": 100000}
	state.upgrade_building(int(state.brewery()["id"]))
	state.place_building("bar", Vector2i(24, 5))
	if with_defenses:
		state.place_building("cannon", Vector2i(15, 10))
		state.place_building("crane", Vector2i(12, 10))
		state.place_building("altar", Vector2i(14, 12))
	# Нет армии и ресурсов на найм — обеим сторонам сработает страховка 2+2.
	state.resources = {"melnik": 0, "badlight": 0}
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	return state


func _authority() -> LanAuthority:
	var authority := LanAuthority.new()
	var created := authority.create(data, _village(false), _village(true), 7)
	check_true(bool(created.get("ok", false)), "авторитетный матч создан")
	return authority


func _defense_id_by_kind(authority: LanAuthority, kind: String) -> int:
	for building in authority.match_state.battle.buildings.values():
		if str(building["kind"]) == kind:
			return int(building["id"])
	return -1


func _first_alive_unit(authority: LanAuthority, kind: String) -> int:
	for unit in authority.match_state.battle.alive_units():
		if str(unit["kind"]) == kind:
			return int(unit["id"])
	return -1


func test_guest_snapshot_orientation():
	check_eq(LanProtocol.swap_side("player"), "opponent", "player меняется на opponent")
	check_eq(LanProtocol.swap_side("opponent"), "player", "opponent меняется на player")
	check_eq(LanProtocol.swap_side("draw"), "draw", "ничья не меняется")
	var canonical := {
		"attacker_side": "player", "defender_side": "opponent",
		"rounds": [{"attacker": "player", "defender": "opponent", "stars": 3}],
		"round_result": {"attacker": "opponent", "defender": "player", "stars": 2},
		"match_result": {
			"winner": "player",
			"player_attack": {"attacker": "player", "defender": "opponent", "stars": 3},
			"opponent_attack": {"attacker": "opponent", "defender": "player", "stars": 2},
		},
		"rewards": {"player": {"loot_won": {"melnik": 50}}, "opponent": {"loot_won": {"melnik": 60}}},
		"fallback_granted": false, "fallback_grant": {},
	}
	var guest := LanProtocol.orient_snapshot_for_guest(
		canonical, true, {"kirill": 2, "egor": 2}
	)
	check_eq(guest["attacker_side"], "opponent", "атака хоста стала атакой opponent")
	check_eq(guest["defender_side"], "player", "защита гостя стала player")
	check_eq((guest["rounds"] as Array)[0]["attacker"], "opponent", "роль в раунде развёрнута")
	check_eq((guest["rounds"] as Array)[0]["defender"], "player", "защита в раунде развёрнута")
	check_eq((guest["round_result"] as Dictionary)["attacker"], "player", "текущий результат развёрнут")
	check_eq((guest["match_result"] as Dictionary)["winner"], "opponent", "победитель-хозяин стал opponent")
	check_eq((guest["match_result"] as Dictionary)["player_attack"]["stars"], 2, "атака гостя — player_attack")
	check_eq((guest["match_result"] as Dictionary)["opponent_attack"]["stars"], 3, "атака хоста — opponent_attack")
	check_eq((guest["match_result"] as Dictionary)["player_attack"]["attacker"], "player", "атака гостя внутри тоже развёрнута")
	check_eq((guest["rewards"] as Dictionary)["player"]["loot_won"]["melnik"], 60, "награда гостя стала player")
	check_eq((guest["rewards"] as Dictionary)["opponent"]["loot_won"]["melnik"], 50, "награда хоста стала opponent")
	check_true(bool(guest["fallback_granted"]), "страховка гостя отражена в снимке")
	check_eq(guest["fallback_grant"]["kirill"], 2, "выдача страховки гостю")
	check_eq(guest["network_role"], "guest", "роль сети в госте")
	check_eq(canonical["attacker_side"], "player", "исходный снимок не изменён")
	check_eq(canonical["match_result"]["winner"], "player", "исходный результат не изменён")


func test_authority_creates_distinct_villages_and_checks_sides():
	var authority := _authority()
	var m := authority.match_state
	check_true(m != null, "MatchState создан")
	check_true(m.opponent_village != m.player_village, "у сторон разные деревни")
	check_eq(m.attacker_side, "player", "хозяин атакует в первом раунде")
	check_eq(m.defender_side, "opponent", "гость защищается в первом раунде")
	check_true(authority.host_fallback_granted and authority.guest_fallback_granted, "страховка выдана обеим сторонам")
	check_true(int(m.player_village.army["kirill"]) >= 2, "у хозяина есть страховочные воины")
	check_true(int(m.opponent_village.army["kirill"]) >= 2, "у гостя есть страховочные воины")
	check_eq(m.network_role, "host", "роль хозяина в состоянии")
	check_eq(m.bot_difficulty, "", "в сетевом матче нет бота")
	var cannon_id := _defense_id_by_kind(authority, "cannon")
	check_true(cannon_id != -1, "у гостя есть пушка")
	check_eq(str(m.battle.building_by_id(cannon_id).get("aim_mode", "")), "nearest", "стартовый режим пушки")
	# В подготовке гость-защитник может менять режим и переключать защиту.
	var mode_result := authority.apply_command("opponent", {
		"type": "defense_mode", "defense_id": cannon_id, "mode": "manual",
	})
	check_true(bool(mode_result.get("ok", false)), "гость-защитник меняет режим в подготовке")
	check_eq(str(m.battle.building_by_id(cannon_id).get("aim_mode", "")), "manual", "режим применён на сервере")
	var toggle_result := authority.apply_command("opponent", {"type": "toggle_defense", "defense_id": cannon_id})
	check_true(bool(toggle_result.get("ok", false)), "гость-защитник переключает свою защиту")
	# Хозяин в первом раунде атакующий и не может управлять защитой гостя.
	var host_toggle := authority.apply_command("player", {"type": "toggle_defense", "defense_id": cannon_id})
	check_true(not bool(host_toggle.get("ok", false)), "атакующий хозяин не управляет защитой")
	check_eq(str(host_toggle.get("reason", "")), "not_defender", "причина отказа — не защитник")
	# Гость-защитник не может высаживать и приказывать как атакующий.
	var deploy_before := authority.apply_command("opponent", {
		"type": "deploy", "kind": "kirill", "cell": [4, 20],
	})
	check_true(not bool(deploy_before.get("ok", false)), "защитник не высаживает воинов")
	check_eq(authority.match_state.battle.units.size(), 0, "после запрета воинов нет")
	check_true(bool(authority.apply_command("opponent", {"type": "begin_battle"}).get("ok", false)), "бой начат командой гостя")
	check_eq(m.phase, "battle", "матч перешёл в фазу боя")
	var deploy_after := authority.apply_command("opponent", {
		"type": "deploy", "kind": "kirill", "cell": [4, 20],
	})
	check_true(not bool(deploy_after.get("ok", false)), "защитник не высаживает и в бою")
	check_eq(str(deploy_after.get("reason", "")), "not_attacker", "причина — не атакующий")
	var host_cells := m.opponent_deploy_cells(1)
	check_true(not host_cells.is_empty(), "есть клетка высадки")
	if not host_cells.is_empty():
		var host_deploy := authority.apply_command("player", {
			"type": "deploy", "kind": "egor", "cell": [host_cells[0].x, host_cells[0].y],
		})
		check_true(bool(host_deploy.get("ok", false)), "атакующий хозяин высаживает воина")
		check_eq(m.battle.units.size(), 1, "на сервере один воин")
		var unit_id := _first_alive_unit(authority, "egor")
		check_true(unit_id != -1, "воин найден")
		var guest_order := authority.apply_command("opponent", {
			"type": "order_attack", "units": [unit_id], "target_id": int(m.opponent_village.brewery()["id"]),
		})
		check_true(not bool(guest_order.get("ok", false)), "защитник не приказывает воинам")
		var host_ability := authority.apply_command("player", {"type": "attack_ability", "unit_id": unit_id})
		check_true(bool(host_ability.get("ok", false)), "атакующий применяет способность Егора")
		var host_unit_position := m.battle.unit_by_id(unit_id)["pos"] as Vector2
		var move_cell := GridMath.INVALID_CELL
		for candidate in m.opponent_deploy_cells(8):
			if candidate != Vector2i(roundi(host_unit_position.x), roundi(host_unit_position.y)):
				move_cell = candidate
				break
		check_true(move_cell != GridMath.INVALID_CELL, "есть другая свободная клетка для приказа движения")
		if move_cell != GridMath.INVALID_CELL:
			var host_move := authority.apply_command("player", {
				"type": "order_move", "units": [unit_id],
				"cell": [move_cell.x, move_cell.y],
			})
			check_true(bool(host_move.get("ok", false)), "атакующий хозяин отдаёт приказ движения")
			check_eq(str(m.battle.unit_by_id(unit_id).get("target_kind", "")), "move", "приказ движения применён на сервере")
			var guest_move := authority.apply_command("opponent", {
				"type": "order_move", "units": [unit_id],
				"cell": [move_cell.x, move_cell.y],
			})
			check_true(not bool(guest_move.get("ok", false)), "защитник не отдаёт приказ движения")
			check_eq(str(guest_move.get("reason", "")), "not_attacker", "причина — не атакующая сторона")


func test_next_round_requires_both_players_and_swaps_attack():
	var authority := _authority()
	var m := authority.match_state
	var early_ready := authority.apply_command("player", {"type": "next_round_ready"})
	check_true(not bool(early_ready.get("ok", false)), "нельзя начать раунд до его конца")
	check_eq(str(early_ready.get("reason", "")), "not_round_over", "причина — раунд не окончен")
	# Ускоряем тест: переводим матч в состояние «раунд окончен».
	m.phase = "round_over"
	var host_ready := authority.apply_command("player", {"type": "next_round_ready"})
	check_true(bool(host_ready.get("ok", false)), "хозяин отметил готовность")
	check_true(bool(host_ready.get("waiting", false)), "после одного голоса раунд ещё не начат")
	check_eq(m.round_index, 0, "номер раунда не изменился")
	var guest_ready := authority.apply_command("opponent", {"type": "next_round_ready"})
	check_true(bool(guest_ready.get("ok", false)), "гость отметил готовность")
	check_true(bool(guest_ready.get("started_round", false)), "второй голос начал раунд")
	check_eq(m.round_index, 1, "начался второй раунд")
	check_eq(m.phase, "preparation", "второй раунд с подготовки")
	check_eq(m.attacker_side, "opponent", "во втором раунде атакует гость")
	check_eq(m.defender_side, "player", "хозяин защищается")
	check_eq(authority.apply_command("player", {"type": "begin_battle"}).get("ok", false), true, "второй бой начат")
	var guest_cells := m.opponent_deploy_cells(1)
	check_true(not guest_cells.is_empty(), "есть клетка высадки гостя")
	if not guest_cells.is_empty():
		var guest_deploy := authority.apply_command("opponent", {
			"type": "deploy", "kind": "egor", "cell": [guest_cells[0].x, guest_cells[0].y],
		})
		check_true(bool(guest_deploy.get("ok", false)), "гость-атакующий высаживает Егора")
		check_eq(m.battle.units.size(), 1, "в бою второй раунд один воин")
	# У атакующей деревни гостя есть Алтарь: авторитетный сервер принимает
	# высадку Артёма и не списывает его из обычной армии.
	check_true(m.battle.attacker_artem_available, "у гостя с Алтарём Артём доступен в атаке")
	var guest_army_before := m.opponent_village.army.duplicate(true)
	var hero_cells := m.opponent_deploy_cells(1)
	if not hero_cells.is_empty():
		var guest_hero := authority.apply_command("opponent", {
			"type": "deploy", "kind": "artem", "cell": [hero_cells[0].x, hero_cells[0].y],
		})
		check_true(bool(guest_hero.get("ok", false)), "LAN-сервер принял высадку Артёма-атакующего")
		check_eq(m.battle.units.size(), 2, "в бою второй раунд появился Артём")
		check_true(m.battle.attacker_artem_deployed, "снимок LAN отметил высадку героя")
		check_eq(m.opponent_village.army, guest_army_before, "высадка Артёма не изменила армию гостя")
		var snapshot: Dictionary = m.battle.to_network_snapshot()
		var client_view := BattleState.create_network_view(data, snapshot)
		check_true(client_view.attacker_artem_available, "снимок LAN передал доступность Артёма")
		check_true(client_view.attacker_artem_deployed, "снимок LAN передал факт высадки Артёма")
		check_true(not client_view.attacker_artem_pending(), "в клиентском виде герой уже не ждёт высадки")
	var host_toggle := authority.apply_command("player", {"type": "toggle_defense", "defense_id": _defense_id_by_kind(authority, "cannon")})
	check_true(not bool(host_toggle.get("ok", false)) or _defense_id_by_kind(authority, "cannon") == -1, "защита второго раунда: хозяин — защитник, но пушки у него нет")


func test_battle_snapshot_roundtrip_keeps_state():
	var authority := _authority()
	var m := authority.match_state
	check_true(bool(authority.apply_command("opponent", {"type": "begin_battle"}).get("ok", false)), "бой начат")
	var cells := m.opponent_deploy_cells(1)
	check_true(not cells.is_empty(), "есть клетка для воина")
	if cells.is_empty():
		return
	check_true(bool(authority.apply_command("player", {
		"type": "deploy", "kind": "kirill", "cell": [cells[0].x, cells[0].y],
	}).get("ok", false)), "воин высажен")
	for tick_index in range(65):
		m.tick()
	var battle := m.battle
	var snapshot := battle.to_network_snapshot(0)
	var view := BattleState.create_network_view(data, snapshot)
	check_eq(view.ticks, battle.ticks, "тики боя перенесены")
	check_eq(view.outcome, battle.outcome, "исход боя перенесён")
	check_eq(view.reserve, battle.reserve, "резерв перенесён")
	check_eq(view.units.size(), battle.units.size(), "число воинов совпадает")
	check_eq(view.buildings.size(), battle.buildings.size(), "число построек совпадает")
	check_true(not view.artem.is_empty(), "Артём перенесён")
	check_eq(view.events.size(), battle.events.size(), "события перенесены")
	check_true(view.events.size() > 0, "в бою уже были события")
	var unit_id := _first_alive_unit(authority, "kirill")
	check_true(unit_id != -1 and view.units.has(unit_id), "воин есть в клиентском виде")
	if unit_id != -1 and view.units.has(unit_id):
		var server_unit: Dictionary = battle.units[unit_id]
		var client_unit: Dictionary = view.units[unit_id]
		check_eq(client_unit["hp"], server_unit["hp"], "здоровье воина перенесено")
		check_eq(client_unit["kind"], server_unit["kind"], "тип воина перенесён")
		check_vec(client_unit["pos"], server_unit["pos"], 0.0001, "позиция воина перенесена")
		check_eq(client_unit["target_id"], server_unit["target_id"], "цель воина перенесена")
	var cannon := authority.match_state.battle.buildings.values()
	var cannon_origin := Vector2i(15, 10)
	var server_building := battle.building_at(cannon_origin)
	check_true(not server_building.is_empty(), "на сервере пушка занимает клетку")
	check_true(not view.building_at(cannon_origin).is_empty(), "занятость клеток восстановлена")
	# Дельта событий: новый снимок содержит только новые события и обновляет вид.
	var cursor := battle.events.size()
	for tick_index in range(5):
		m.tick()
	var delta := battle.to_network_snapshot(cursor)
	check_eq((delta["events"] as Array).size(), battle.events.size() - cursor, "в дельте только новые события")
	view.apply_network_snapshot(delta, true)
	check_eq(view.ticks, battle.ticks, "тики обновлены снимком")
	check_eq(view.events.size(), battle.events.size(), "события вида пополнились дельтой")
