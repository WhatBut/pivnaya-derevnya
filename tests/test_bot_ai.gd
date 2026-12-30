extends "res://tests/test_case.gd"
## Этап 7: бот-атакующий и бот-защитник. Проверяются решения через публичные
## команды боя: группы и задержка реакции, условия способностей, приказ Льву
## по стенам на пути к Пивоварне, две ближайшие защиты, режим и способности.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _village(army: Dictionary = {}, placements: Array = [], brewery_level: int = 1) -> VillageState:
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 100000, "badlight": 100000}
	if brewery_level >= 2:
		state.upgrade_building(int(state.brewery()["id"]))
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		state.army[str(kind)] = int(army[kind])
	for item in placements:
		var placed := state.place_building(str(item[0]), item[1])
		check_true(
			bool(placed.get("ok", false)),
			"постройка %s в %s: %s" % [str(item[0]), str(item[1]), str(placed.get("message", ""))]
		)
	return state


func _building_id(state: VillageState, cell: Vector2i) -> int:
	return int(state.building_at(cell).get("id", -1))


func _unit_of_kind(battle: BattleState, kind: String) -> Dictionary:
	var ids: Array = battle.units.keys()
	ids.sort()
	for raw_id in ids:
		var unit := battle.unit_by_id(int(raw_id))
		if bool(unit.get("alive", false)) and str(unit["kind"]) == kind:
			return unit
	return {}


func _event_kinds(battle: BattleState, event_type: String) -> Array[String]:
	var result: Array[String] = []
	for event in battle.events:
		if str(event.get("type", "")) == event_type:
			result.append(str(event.get("kind", "")))
	return result


func test_difficulty_delays_come_from_balance():
	var cases := [
		["easy", 2.0, 40], ["medium", 1.0, 20], ["hard", 0.3, 6],
	]
	for item in cases:
		var player := _village({"kirill": 1})
		var opponent := _village()
		var match_state := MatchState.create_match(data, player, opponent, 5)
		var bot := BotAI.new(data, "player", str(item[0]))
		match_state.attach_bot("player", bot)
		check_eq(bot.difficulty, str(item[0]), "сложность %s" % str(item[0]))
		check_approx(bot.reaction_delay_seconds, float(item[1]), 0.0001, "задержка %s с" % str(item[0]))
		check_eq(bot.reaction_ticks, int(item[2]), "задержка %s в тиках" % str(item[0]))
	var unknown := BotAI.new(data, "player", "unknown")
	check_eq(unknown.difficulty, "medium", "неизвестная сложность откатывается на среднюю")


func test_attacker_deploys_groups_from_one_side_after_delay():
	var player := _village({"kirill": 2, "egor": 2, "lev": 1})
	var opponent := _village()
	var match_state := MatchState.create_match(data, player, opponent, 11)
	var bot := BotAI.new(data, "player", "medium")
	match_state.attach_bot("player", bot)
	bot.deploy_side = "left"
	match_state.begin_battle()
	for index in range(19):
		match_state.tick()
	check_eq(match_state.battle.units.size(), 0, "до задержки реакции бот не высаживает воинов")
	check_eq(int(match_state.battle.reserve["kirill"]), 2, "резерв до реакции не израсходован")
	match_state.tick()
	check_eq(match_state.battle.units.size(), 3, "на 20-м тике высажена первая группа")
	check_eq(match_state.battle.reserve, {"kirill": 1, "egor": 1, "lev": 0}, "резерв первой группы")
	check_eq(player.army, {"kirill": 1, "egor": 1, "lev": 0}, "армия атакующего израсходована на группу")
	check_eq(_event_kinds(match_state.battle, "unit_deployed"), ["kirill", "egor", "lev"], "в группе Кирилл первым, затем Егор и Лев")
	var cells: Array[Vector2i] = []
	for unit in match_state.battle.units.values():
		var position: Vector2 = unit["pos"]
		cells.append(Vector2i(roundi(position.x), roundi(position.y)))
		check_eq(
			GridMath.zone_of(Vector2i(roundi(position.x), roundi(position.y)), match_state.battle.grid_size, match_state.battle.village_size),
			GridMath.Zone.OUTER, "воин высажен во внешней полосе"
		)
		check_eq(roundi(position.x), 4, "вся группа высажена с левой стороны")
	check_eq(cells.size(), 3, "три клетки первой группы")
	for index in range(19):
		match_state.tick()
	check_eq(match_state.battle.units.size(), 3, "до следующей реакции новых воинов нет")
	match_state.tick()
	check_eq(match_state.battle.units.size(), 5, "на следующей реакции высажена вторая группа")
	check_eq(match_state.battle.reserve, {"kirill": 0, "egor": 0, "lev": 0}, "резерв исчерпан после второй группы")
	check_eq(player.army, {"kirill": 0, "egor": 0, "lev": 0}, "армия атакующего израсходована полностью")
	check_eq(_event_kinds(match_state.battle, "unit_deployed"), ["kirill", "egor", "lev", "kirill", "egor"], "вторая группа снова начинается с Кирилла")


func test_attacker_uses_ability_when_health_is_below_half():
	var player := _village({"egor": 1}, [], 2)
	var opponent := _village()
	var match_state := MatchState.create_match(data, player, opponent, 21)
	var bot := BotAI.new(data, "player", "medium")
	match_state.attach_bot("player", bot)
	bot.deploy_side = "left"
	match_state.begin_battle()
	for index in range(20):
		match_state.tick()
	var egor := _unit_of_kind(match_state.battle, "egor")
	check_true(not egor.is_empty(), "Егор высажен на 20-м тике")
	if egor.is_empty():
		return
	var unit_id := int(egor["id"])
	check_eq(int(egor["long_shots_left"]), 0, "на полном здоровье без целей рядом способность не включена")
	check_eq(int(match_state.battle.targets_near(egor["pos"], 4.0, true)), 0, "рядом с Егором целей нет")
	egor["hp"] = 174  # 350 * 0.5 = 175, ниже половины — 174
	for index in range(19):
		match_state.tick()
	check_eq(int(match_state.battle.unit_by_id(unit_id)["long_shots_left"]), 0, "до следующей реакции способность ещё не включена")
	match_state.tick()
	check_eq(int(match_state.battle.unit_by_id(unit_id)["long_shots_left"]), 3, "при здоровье ниже 50% включён «Дальний залп»")
	check_eq(int(match_state.battle.unit_by_id(unit_id)["ability_cooldown"]), 360, "перезарядка залпа 360 тиков")
	check_eq(int(match_state.battle.unit_by_id(unit_id)["hp"]), 174, "здоровье Егора для проверки не менялось")


func test_attacker_uses_ability_with_two_targets_nearby_at_full_health():
	var player := _village({"egor": 1}, [], 2)
	# Два не-стеновых здания в 1 и 4 клетках от клетки высадки (4, 35).
	var opponent := _village({}, [
		["melnik_well", Vector2i(5, 35)],
		["badlight_well", Vector2i(8, 35)],
	])
	var match_state := MatchState.create_match(data, player, opponent, 22)
	# Проверяется решение бота о способности, а не правило высадки:
	# ставим бойцов вплотную к двум складам служебно.
	match_state.battle.deploy_buffer_radius = 0.0
	var bot := BotAI.new(data, "player", "medium")
	match_state.attach_bot("player", bot)
	bot.deploy_side = "left"
	match_state.begin_battle()
	for index in range(20):
		match_state.tick()
	var egor := _unit_of_kind(match_state.battle, "egor")
	check_true(not egor.is_empty(), "Егор высажен")
	if egor.is_empty():
		return
	check_eq(int(egor["hp"]), int(egor["max_hp"]), "здоровье полное")
	check_eq(int(match_state.battle.targets_near(egor["pos"], 4.0, true)), 2, "рядом две цели в дальности Егора")
	check_eq(int(egor["long_shots_left"]), 3, "при двух целях рядом «Дальний залп» включён на полном здоровье")
	check_eq(int(egor["ability_cooldown"]), 360, "перезарядка залпа после решения бота")


func test_attacker_orders_lev_to_break_wall_on_path_to_brewery():
	var player := _village({"lev": 1})
	var opponent := _village()
	var brewery_id := int(opponent.brewery()["id"])
	var origin: Vector2i = opponent.brewery()["origin"]
	var footprint := BuildingRules.footprint(data, "brewery")
	var wall_cells: Array[Vector2i] = []
	for y in range(origin.y - 1, origin.y + footprint.y + 1):
		for x in range(origin.x - 1, origin.x + footprint.x + 1):
			var on_ring := (
				x == origin.x - 1 or x == origin.x + footprint.x
				or y == origin.y - 1 or y == origin.y + footprint.y
			)
			if on_ring:
				wall_cells.append(Vector2i(x, y))
	check_true(wall_cells.size() >= 20, "вокруг Пивоварни подготовлено кольцо стен")
	for cell in wall_cells:
		var wall_result := opponent.place_building("wall", cell)
		check_true(bool(wall_result.get("ok", false)), "стена в %s: %s" % [str(cell), str(wall_result.get("message", ""))])
	var match_state := MatchState.create_match(data, player, opponent, 23)
	var bot := BotAI.new(data, "player", "medium")
	match_state.attach_bot("player", bot)
	bot.deploy_side = "left"
	match_state.begin_battle()
	for index in range(20):
		match_state.tick()
	var lev := _unit_of_kind(match_state.battle, "lev")
	check_true(not lev.is_empty(), "Лев высажен на 20-м тике")
	if lev.is_empty():
		return
	var unit_id := int(lev["id"])
	var walls := match_state.battle.wall_ids_on_path(unit_id, brewery_id)
	check_true(not walls.is_empty(), "A*-путь Льва к Пивоварне проходит через стену")
	var target_id := int(lev["target_id"])
	check_true(bool(lev.get("explicit", false)), "бот отдал Льву явный приказ")
	check_eq(str(lev["target_kind"]), "building", "Лев атакует постройку")
	check_true(bool(match_state.battle.building_by_id(target_id).get("is_wall", false)), "цель Льва — стена")
	check_true(walls.has(target_id), "стена выбрана именно с пути к Пивоварне")
	var order_logged := false
	for entry in match_state.battle.command_log:
		if str(entry.get("type", "")) == "order" and int(entry.get("target", -1)) == target_id:
			if (entry.get("units", []) as Array).has(unit_id):
				order_logged = true
	check_true(order_logged, "приказ Льву записан в журнал команд")


func test_defender_keeps_two_defenses_nearest_to_enemies_and_nearest_mode():
	var player := _village({"kirill": 1})
	var opponent := _village({}, [
		["cannon", Vector2i(15, 10)],
		["crane", Vector2i(12, 10)],
		["cannon", Vector2i(5, 10)],
	])
	var far_cannon_id := _building_id(opponent, Vector2i(15, 10))
	var crane_id := _building_id(opponent, Vector2i(12, 10))
	var near_cannon_id := _building_id(opponent, Vector2i(5, 10))
	var match_state := MatchState.create_match(data, player, opponent, 31)
	# Сцена проверяет выбор двух ближайших защит; высадка к пушке служебная.
	match_state.battle.deploy_buffer_radius = 0.0
	check_true(bool(match_state.battle.set_defense_aim_mode(far_cannon_id, "manual")["ok"]), "до бота дальней пушке задан ручной режим")
	var bot := BotAI.new(data, "opponent", "medium")
	match_state.attach_bot("opponent", bot)
	check_eq(str(match_state.battle.building_by_id(far_cannon_id)["aim_mode"]), "nearest", "в подготовке бот ставит режим «Ближайший»")
	check_eq(match_state.battle.active_defense_ids(), [far_cannon_id, crane_id], "без врагов активны первые две защиты")
	match_state.begin_battle()
	var deployed := match_state.deploy_attacker_unit("kirill", Vector2i(4, 10))
	check_true(bool(deployed["ok"]), "игрок высадил Кирилла рядом с ближней пушкой")
	for index in range(20):
		match_state.tick()
	check_eq(match_state.battle.active_defense_ids(), [crane_id, near_cannon_id], "бот держит две защиты, ближайшие к врагу")
	check_eq(match_state.battle.active_defense_count(), 2, "активных защит по-прежнему две")
	check_true(not match_state.battle.active_defense_ids().has(far_cannon_id), "дальняя пушка освободила слот")
	check_eq(str(match_state.battle.building_by_id(near_cannon_id)["aim_mode"]), "nearest", "новая активная защита в режиме «Ближайший»")
	var logged_toggle := false
	for entry in match_state.battle.command_log:
		if str(entry.get("type", "")) == "defense_toggle":
			logged_toggle = true
	check_true(logged_toggle, "переключение защит ботом записано в журнал команд")


func test_defender_uses_ability_only_when_target_exists():
	var player := _village({"kirill": 1})
	var opponent := _village({}, [["cannon", Vector2i(5, 10)]])
	var cannon_id := _building_id(opponent, Vector2i(5, 10))
	var match_state := MatchState.create_match(data, player, opponent, 32)
	# Проверяется применение способности пушки при появлении цели рядом.
	match_state.battle.deploy_buffer_radius = 0.0
	var bot := BotAI.new(data, "opponent", "medium")
	match_state.attach_bot("opponent", bot)
	match_state.begin_battle()
	for index in range(60):
		match_state.tick()
	check_eq(int(match_state.battle.building_by_id(cannon_id)["arm_ticks_left"]), 0, "пушка заряжена к 60-му тику")
	check_eq(int(match_state.battle.building_by_id(cannon_id)["target_unit_id"]), -1, "целей в радиусе нет")
	check_eq(_count_events(match_state.battle, "ability_used"), 0, "без цели способность защиты не применяется")
	var deployed := match_state.deploy_attacker_unit("kirill", Vector2i(4, 10))
	check_true(bool(deployed["ok"]), "Кирилл высажен под пушку после её заряда")
	for index in range(20):
		match_state.tick()
	check_eq(_count_events(match_state.battle, "ability_used"), 1, "появилась цель — бот применил способность пушки")
	check_true(bool(match_state.battle.building_by_id(cannon_id)["salvo_ready"]), "заряжен следующий выстрел с пенным залпом")
	check_eq(int(match_state.battle.building_by_id(cannon_id)["ability_cooldown"]), 600, "перезарядка пенного залпа 600 тиков")


func _count_events(battle: BattleState, event_type: String) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) == event_type:
			count += 1
	return count
