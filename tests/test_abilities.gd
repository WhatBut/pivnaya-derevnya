extends "res://tests/test_case.gd"
## Этап 5: способности воинов и защит с перезарядкой, Артём как герой защиты
## (замах 10 тиков, удар раз в 40 тиков, зона 6, гибель и отключение алтаря).

var data: Dictionary = {}
var _frozen_balance_cache: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _frozen_balance() -> Dictionary:
	## Воины атакующего стоят на месте, чтобы точно проверять урон и время;
	## скорость Артёма не трогаем — он должен подходить и бить.
	if _frozen_balance_cache.is_empty():
		_frozen_balance_cache = data.duplicate(true)
		for kind in ["kirill", "egor", "lev"]:
			_frozen_balance_cache["fighters"][kind]["speed_cells_per_second"] = 0.0
	return _frozen_balance_cache


func _add_building(battle: BattleState, spec: Dictionary) -> void:
	var kind := str(spec["kind"])
	var building_id := int(spec["id"])
	var origin: Vector2i = spec["origin"]
	var level := int(spec.get("level", 1))
	var fp := BuildingRules.footprint(data, kind)
	var entry := BuildingRules.level_entry(data, kind, level)
	var max_hp := int(spec.get("hp", int(entry.get("hp", 1))))
	battle.buildings[building_id] = {
		"id": building_id, "kind": kind, "origin": origin, "size": fp, "level": level,
		"hp": max_hp, "max_hp": max_hp, "alive": true, "is_wall": kind == "wall",
	}
	for dy in range(fp.y):
		for dx in range(fp.x):
			battle._occupancy[origin + Vector2i(dx, dy)] = building_id


func _make(
	army: Dictionary, specs: Array, freeze_attackers: bool = true, auto_activate: bool = false,
	brewery_level: int = 2
) -> BattleState:
	var state := VillageState.create_new(data)
	if brewery_level >= 2:
		state.resources = {"melnik": 1000000, "badlight": 1000000}
		state.upgrade_building(int(state.brewery()["id"]))
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		state.army[kind] = int(army[kind])
	var battle := BattleState.create_training(data, state, 9)
	battle.buildings.clear()
	battle._occupancy.clear()
	battle.units.clear()
	battle.artem.clear()
	battle.events.clear()
	battle.command_log.clear()
	battle.ticks = 0
	battle.outcome = "ongoing"
	battle.next_unit_id = 1
	# Арены проверяют способности; высадка в них служебная и ставится рядом с целями.
	battle.deploy_buffer_radius = 0.0
	battle.balance = _frozen_balance() if freeze_attackers else data.duplicate(true)
	battle.reserve = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		battle.reserve[kind] = int(army[kind])
	for spec in specs:
		_add_building(battle, spec)
	battle._ensure_defense_data()
	if auto_activate:
		battle.auto_activate_defenses()
	return battle


func _deploy(battle: BattleState, kind: String, cell: Vector2i) -> int:
	var result := battle.deploy_unit(kind, cell)
	check_true(bool(result["ok"]), "высадка %s в %s: %s" % [kind, str(cell), str(result.get("message", ""))])
	return int(result.get("id", -1))


func _event_count(battle: BattleState, event_type: String, id_value: int = -1) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) != event_type:
			continue
		if id_value != -1 and int(event.get(
			"defense_id", event.get("unit_id", event.get("altar_id", event.get("id", -1)))
		)) != id_value:
			continue
		count += 1
	return count


func _first_event(battle: BattleState, event_type: String) -> Dictionary:
	for event in battle.events:
		if str(event.get("type", "")) == event_type:
			return event
	return {}


# ---------------------------------------------------------------------------
# Способности воинов
# ---------------------------------------------------------------------------

func test_kirill_is_regular_attacker_without_ability():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "bar", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var unit_id := _deploy(battle, "kirill", Vector2i(3, 1))
	var info := battle.attack_ability_type_info("kirill")
	check_eq(str(info.get("ability_id", "")), "", "у Кирилла нет способности")
	check_true(not bool(info.get("unlocked", true)), "кнопка способности Кирилла не открывается")
	check_true(not battle.unit_ability_ready(unit_id), "Кирилл не может применить способность")
	var activation := battle.activate_attack_ability(unit_id)
	check_true(not bool(activation["ok"]), "активация способности Кирилла отклоняется")
	check_eq(str(activation.get("reason", "")), "no_ability", "причина — у воина нет способности")
	battle.tick()
	check_eq(int(battle.building_by_id(1)["hp"]), 100000 - 40, "Кирилл бьёт как обычный атакующий: 40 урона")
	check_eq(int(battle.unit_by_id(unit_id)["cooldown"]), 20, "обычная перезарядка атаки Кирилла — 20 тиков")
	check_eq(_event_count(battle, "ability_used"), 0, "события способности у Кирилла нет")
	check_eq(_event_count(battle, "unit_attack"), 1, "обычная атака Кирилла состоялась")


func test_abilities_require_brewery_level_two_and_network_snapshot_keeps_level():
	var locked := _make(
		{"egor": 1, "lev": 1},
		[{"id": 1, "kind": "bar", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false, 1
	)
	var egor_id := _deploy(locked, "egor", Vector2i(4, 2))
	var lev_id := _deploy(locked, "lev", Vector2i(3, 1))
	check_eq(locked.attacker_brewery_level, 1, "в бою с Пивоварней 1 способности закрыты")
	for kind in ["egor", "lev", "artem"]:
		var info := locked.attack_ability_type_info(kind)
		check_eq(int(info.get("unlock_brewery_level", 0)), 2, "%s: способность требует Пивоварню 2" % kind)
		check_true(not bool(info.get("unlocked", true)), "%s: на Пивоварне 1 способность закрыта" % kind)
		check_true(not bool(info.get("ready", true)), "%s: закрытая способность не готова" % kind)
	for entry in [[egor_id, "egor"], [lev_id, "lev"]]:
		var unit_id := int(entry[0])
		var kind := str(entry[1])
		check_true(not locked.unit_ability_ready(unit_id), "%s: unit_ability_ready не пропускает закрытую способность" % kind)
		var activation := locked.activate_attack_ability(unit_id)
		check_true(not bool(activation["ok"]), "%s: активация закрытой способности отклоняется" % kind)
		check_eq(str(activation.get("reason", "")), "ability_locked", "%s: причина — способность ещё не открыта" % kind)
		check_true(str(activation.get("message", "")).contains("Пивоварни"), "%s: сообщение подсказывает про Пивоварню" % kind)
		check_eq(int(locked.unit_by_id(unit_id)["ability_cooldown"]), 0, "%s: закрытая способность не уходит в перезарядку" % kind)
	check_eq(_event_count(locked, "ability_used"), 0, "на Пивоварне 1 способности не срабатывают")
	var snapshot := locked.to_network_snapshot()
	check_eq(int(snapshot.get("attacker_brewery_level", 0)), 1, "снимок боя передаёт уровень Пивоварни")
	var view := BattleState.create_network_view(data, snapshot)
	check_eq(view.attacker_brewery_level, 1, "клиентский вид боя получает уровень Пивоварни")
	check_true(not view.unit_ability_ready(egor_id), "клиент тоже не может применить закрытую способность")

	var unlocked := _make(
		{"egor": 1, "lev": 1},
		[{"id": 1, "kind": "bar", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false, 2
	)
	var open_egor := _deploy(unlocked, "egor", Vector2i(4, 2))
	var open_lev := _deploy(unlocked, "lev", Vector2i(3, 1))
	check_eq(unlocked.attacker_brewery_level, 2, "в бою с Пивоварней 2 способности открыты")
	for entry in [[open_egor, "egor"], [open_lev, "lev"]]:
		var unit_id := int(entry[0])
		var kind := str(entry[1])
		check_true(bool(unlocked.attack_ability_type_info(kind).get("unlocked", false)), "%s: на Пивоварне 2 способность открыта" % kind)
		check_true(bool(unlocked.attack_ability_type_info(kind).get("ready", false)), "%s: на Пивоварне 2 способность готова" % kind)
		check_true(bool(unlocked.activate_attack_ability(unit_id)["ok"]), "%s: на Пивоварне 2 способность активируется" % kind)


func test_egor_gets_three_long_shots_beyond_cannon_range():
	var battle := _make(
		{"egor": 1},
		[{"id": 1, "kind": "bar", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var unit_id := _deploy(battle, "egor", Vector2i(10, 1))
	var bar := battle.building_by_id(1)
	var unit := battle.unit_by_id(unit_id)
	var cannon_range := int(Balance.level_entry(data["defenses"]["cannon"]["levels"], 2)["range"])
	check_approx(battle._attack_range(unit), 4.0, 0.001, "обычная дальность Егора — 4 клетки")
	check_true(battle.unit_ability_ready(unit_id), "до активации способность Егора готова")
	var activation := battle.activate_attack_ability(unit_id)
	check_true(bool(activation["ok"]), "«Дальний залп» активируется")
	check_eq(str(activation["ability"]), "cork_volley", "id способности из JSON")
	check_eq(int(activation["cooldown_ticks"]), 360, "перезарядка 18 с = 360 тиков")
	check_eq(int(unit["long_shots_left"]), 3, "заряд — ровно три выстрела")
	check_approx(battle._attack_range(unit), 10.0, 0.001, "дальность на время залпа — 10 клеток")
	check_true(battle._attack_range(unit) > float(cannon_range), "дальность залпа больше дальности пушки")
	check_true(battle._distance_to_building(unit["pos"], bar) > 4.0, "цель вне обычной дальности Егора")
	battle.tick()
	check_eq(int(bar["hp"]), 100000 - 35, "первый дальний выстрел на 1-м тике")
	check_eq(int(unit["long_shots_left"]), 2, "после первого выстрела осталось два")
	check_eq(int(unit["cooldown"]), 20, "скорострельность не меняется: интервал 20 тиков")
	battle.advance_ticks(19)
	battle.tick()
	check_eq(int(bar["hp"]), 100000 - 70, "второй дальний выстрел на 21-м тике")
	check_eq(int(unit["long_shots_left"]), 1, "после второго выстрела остался один")
	battle.advance_ticks(19)
	battle.tick()
	check_eq(int(bar["hp"]), 100000 - 105, "третий дальний выстрел на 41-м тике")
	check_eq(int(unit["long_shots_left"]), 0, "после третьего выстрела заряд израсходован")
	check_approx(battle._attack_range(unit), 4.0, 0.001, "после третьего выстрела дальность снова 4")
	battle.advance_ticks(19)
	battle.tick()
	check_eq(int(bar["hp"]), 100000 - 105, "четвёртого дальнего выстрела нет")
	check_eq(_event_count(battle, "unit_attack"), 3, "состоялось ровно три выстрела")
	battle.advance_ticks(359 - battle.ticks)
	check_true(not battle.unit_ability_ready(unit_id), "за 1 тик до конца перезарядки залп ещё не готов")
	battle.tick()
	check_true(battle.unit_ability_ready(unit_id), "через 360 тиков «Дальний залп» снова готов")
	check_true(bool(battle.activate_attack_ability(unit_id)["ok"]), "«Дальний залп» активируется повторно")
	check_eq(int(battle.unit_by_id(unit_id)["long_shots_left"]), 3, "повторная активация снова даёт три выстрела")


func test_lev_barrel_boost_accelerates_and_hits_area_for_300_damage():
	var battle := _make(
		{"lev": 1},
		[
			{"id": 1, "kind": "bar", "origin": Vector2i(0, 0), "hp": 100000},
			{"id": 2, "kind": "wall", "origin": Vector2i(3, 2), "hp": 400},
			{"id": 3, "kind": "wall", "origin": Vector2i(3, 4), "hp": 400},
		],
		true, false
	)
	var unit_id := _deploy(battle, "lev", Vector2i(3, 1))
	var activation := battle.activate_attack_ability(unit_id)
	check_true(bool(activation["ok"]), "«Разгон бочки» активируется")
	check_eq(str(activation["ability"]), "barrel_boost", "id способности из JSON")
	check_eq(int(activation["cooldown_ticks"]), 500, "перезарядка 25 с = 500 тиков")
	check_true(bool(battle.unit_by_id(unit_id)["boost_ready"]), "следующий удар заряжен")
	battle.balance["fighters"]["lev"]["speed_cells_per_second"] = 2.2
	check_approx(battle._effective_speed(battle.unit_by_id(unit_id)), 5.5, 0.001, "Разгон ускоряет Льва с 2,2 до 5,5 клетки/с")
	battle.balance["fighters"]["lev"]["speed_cells_per_second"] = 0.0
	battle.tick()
	# Точка удара — ближайшая к Льву клетка основной цели bar: (2;1).
	check_eq(int(battle.building_by_id(1)["hp"]), 100000 - 300, "основная цель получила 300 урона")
	check_eq(int(battle.building_by_id(2)["hp"]), 400 - 300, "стена в 1,41 клетках от удара тоже получила 300")
	check_eq(int(battle.building_by_id(3)["hp"]), 400, "стена в 3,16 клетках от удара не задета")
	check_true(not bool(battle.unit_by_id(unit_id)["boost_ready"]), "заряд потрачен на следующий удар")
	battle.balance["fighters"]["lev"]["speed_cells_per_second"] = 2.2
	check_approx(battle._effective_speed(battle.unit_by_id(unit_id)), 2.2, 0.001, "после тарана скорость снова обычная")
	battle.balance["fighters"]["lev"]["speed_cells_per_second"] = 0.0
	check_eq(int(battle.unit_by_id(unit_id)["cooldown"]), 30, "после удара обычная перезарядка Льва 30 тиков")
	var boost_event := _first_event(battle, "lev_boost")
	check_eq(boost_event.get("center", Vector2.ZERO), Vector2(2, 1), "центр удара — клетка цели рядом со Львом")
	check_approx(float(boost_event.get("radius", 0.0)), 1.5, 0.001, "радиус 1,5 из JSON")
	check_eq(boost_event.get("hit_buildings", []), [1, 2], "в событии перечислены обе поражённые постройки")
	battle.advance_ticks(29)
	check_eq(int(battle.building_by_id(1)["hp"]), 100000 - 300, "до следующего удара урон не идёт")
	battle.tick()
	check_eq(int(battle.building_by_id(1)["hp"]), 100000 - 360, "следующий удар обычный: 60 урона")
	check_eq(int(battle.building_by_id(2)["hp"]), 100, "обычный удар Льва по основной цели не задевает стену в стороне")
	var early := battle.activate_attack_ability(unit_id)
	check_eq(str(early["reason"]), "cooldown", "во время перезарядки способность недоступна")
	battle.advance_ticks(500 - battle.ticks)
	check_true(battle.unit_ability_ready(unit_id), "через 25 секунд «Разгон бочки» снова готов")
	check_eq(int(battle.building_by_id(1)["hp"]) < 100000 - 360, true, "обычные атаки Льва всё это время продолжались")


func test_egor_long_shots_also_count_when_firing_at_defending_artem():
	var battle := _make(
		{"egor": 1},
		[{"id": 1, "kind": "altar", "origin": Vector2i(2, 0), "hp": 100000}],
		true, false
	)
	var unit_id := _deploy(battle, "egor", Vector2i(3, 5))
	var artem_hp := int(battle.artem["hp"])
	# Артём стоит в 7 клетках: вне обычной дальности Егора, но в пределах залпа.
	battle.artem["pos"] = Vector2(10, 5)
	var unit := battle.unit_by_id(unit_id)
	unit["target_kind"] = BattleState.ARTEM_TARGET_KIND
	unit["target_id"] = BattleState.ARTEM_TARGET_ID
	unit["path"] = []
	check_true(bool(battle.artem["alive"]), "защищающийся Артём жив")
	check_true(bool(battle.activate_attack_ability(unit_id)["ok"]), "«Дальний залп» активируется перед стрельбой по Артёму")
	battle.tick()
	check_eq(int(battle.artem["hp"]), artem_hp - 35, "первый дальний выстрел попал в Артёма")
	check_eq(int(unit["long_shots_left"]), 2, "выстрел по Артёму тоже израсходовал один из трёх")
	check_eq(str(battle.artem["state"]), "idle", "выключенный алтарь не позволяет Артёму ответить")
	battle.advance_ticks(19)
	battle.tick()
	check_eq(int(battle.artem["hp"]), artem_hp - 70, "второй выстрел по Артёму с дальней дистанции")
	check_eq(int(unit["long_shots_left"]), 1, "после второго выстрела по Артёму остался один")
	battle.advance_ticks(19)
	battle.tick()
	check_eq(int(battle.artem["hp"]), artem_hp - 105, "третий выстрел по Артёму с дальней дистанции")
	check_eq(int(unit["long_shots_left"]), 0, "три выстрела по Артёму израсходовали залп")


# ---------------------------------------------------------------------------
# Способности защит
# ---------------------------------------------------------------------------

func test_cannon_foam_salvo_radius_two_and_slow():
	var battle := _make(
		{"kirill": 1, "egor": 1, "lev": 1},
		[{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var kirill_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var egor_id := _deploy(battle, "egor", Vector2i(5, 3))
	var lev_id := _deploy(battle, "lev", Vector2i(5, 4))
	battle.toggle_defense(1)
	battle.advance_ticks(59)
	var early := battle.activate_defense_ability(1)
	check_true(not bool(early["ok"]), "пока пушка заряжается, способность недоступна")
	check_eq(str(early["reason"]), "arming", "причина — заряд 3 секунды")
	battle.tick()
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 900 - 90, "60-й тик: обычный выстрел бьёт Кирилла")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 90, "обычный радиус 1 задевает и Егора в 1 клетке")
	check_eq(int(battle.unit_by_id(lev_id)["hp"]), 650, "Лев в 2 клетках от обычного взрыва не задет")
	var shot_before := _first_event(battle, "defense_fire")
	check_eq(shot_before.get("salvo", true), false, "первый выстрел без способности")
	check_approx(float(shot_before.get("splash_radius", 0.0)), 1.0, 0.001, "обычный радиус взрыва 1")
	var activation := battle.activate_defense_ability(1)
	check_true(bool(activation["ok"]), "«Пенный залп» активируется")
	check_eq(str(activation["ability"]), "foam_salvo", "id способности из JSON")
	check_eq(int(activation["cooldown_ticks"]), 600, "перезарядка 30 с = 600 тиков")
	check_true(bool(battle.defense_by_slot(1)["salvo_ready"]), "следующий выстрел заряжен пенным залпом")
	var again := battle.activate_defense_ability(1)
	check_eq(str(again["reason"]), "cooldown", "повторно во время перезарядки нельзя")
	battle.advance_ticks(29)
	check_eq(int(battle.unit_by_id(lev_id)["hp"]), 650, "до 90-го тика Лев не тронут")
	battle.tick()
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 900 - 180, "залп на 90-м тике: Кирилл получил 90")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 180, "Егор тоже под пенным залпом")
	check_eq(int(battle.unit_by_id(lev_id)["hp"]), 650 - 90, "радиус 2 задевает и Льва в 2 клетках")
	check_true(not bool(battle.defense_by_slot(1)["salvo_ready"]), "заряд израсходован следующим выстрелом")
	var salvo_event: Dictionary = {}
	for event in battle.events:
		if str(event.get("type", "")) == "defense_fire" and bool(event.get("salvo", false)):
			salvo_event = event
	check_eq(salvo_event.is_empty(), false, "есть событие выстрела с пенным залпом")
	if not salvo_event.is_empty():
		check_approx(float(salvo_event.get("splash_radius", 0.0)), 2.0, 0.001, "радиус пенного залпа 2 из JSON")
	for unit_id in [kirill_id, egor_id, lev_id]:
		var unit := battle.unit_by_id(unit_id)
		check_true(int(unit["slow_ticks"]) > 0, "воин %d замедлен после пенного залпа" % unit_id)
		check_approx(float(unit["slow_percent"]), 30.0, 0.001, "замедление 30% из JSON")
	var kirill_unit := battle.unit_by_id(kirill_id)
	var kirill_fighter: Dictionary = battle.balance["fighters"]["kirill"]
	check_eq(battle._attack_interval_for(kirill_unit, kirill_fighter), 29, "замедление 30% растягивает интервал атаки 20 → 29 тиков")
	battle.balance["fighters"]["kirill"]["speed_cells_per_second"] = 2.0
	check_approx(battle._effective_speed(kirill_unit), 1.4, 0.001, "скорость 2 клетки/с под замедлением 30% становится 1,4")
	battle.balance["fighters"]["kirill"]["speed_cells_per_second"] = 0.0
	check_true(_first_event(battle, "ability_used").get("ability", "") == "foam_salvo", "событие активации способности пушки")


func test_crane_full_pressure_boost_and_overheat():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "crane", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var unit_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var crane := battle.defense_by_slot(1)
	battle.toggle_defense(1)
	battle.advance_ticks(60)
	check_eq(int(battle.unit_by_id(unit_id)["hp"]), 900 - 2, "60-й тик: обычная струя на 2 урона")
	var activation := battle.activate_defense_ability(1)
	check_true(bool(activation["ok"]), "«Полный напор» активируется")
	check_eq(str(activation["ability"]), "full_pressure", "id способности из JSON")
	check_eq(int(activation["cooldown_ticks"]), 600, "перезарядка 30 с = 600 тиков")
	check_eq(int(crane["pressure_ticks"]), 80, "напор на 4 с = 80 тиков")
	var early := battle.activate_defense_ability(1)
	check_eq(str(early["reason"]), "cooldown", "пока способность на перезарядке, повторно нельзя")
	battle.advance_ticks(80)
	check_eq(battle.ticks, 140, "прошло 80 тиков после активации")
	check_eq(int(battle.unit_by_id(unit_id)["hp"]), 900 - 2 - 240, "80 тиков усиленной струи по 3 урона (×1,5 от 2)")
	check_eq(_event_count(battle, "defense_spray", 1), 81, "один обычный и 80 усиленных тиков струи")
	check_eq(int(crane["pressure_ticks"]), 0, "напор закончился")
	check_eq(int(crane["overheat_ticks"]), 40, "начался перегрев на 2 с = 40 тиков")
	battle.advance_ticks(40)
	check_eq(battle.ticks, 180, "прошло 40 тиков перегрева")
	check_eq(int(battle.unit_by_id(unit_id)["hp"]), 900 - 2 - 240, "во время перегрева урона нет")
	check_eq(_event_count(battle, "defense_spray", 1), 81, "во время перегрева струя не льётся")
	check_eq(int(crane["overheat_ticks"]), 0, "перегрев завершён")
	check_eq(int(crane["target_unit_id"]), -1, "во время перегрева цель сброшена")
	battle.tick()
	check_eq(int(battle.unit_by_id(unit_id)["hp"]), 900 - 2 - 240 - 2, "после перегрева кран снова бьёт обычные 2 урона")
	check_eq(_event_count(battle, "defense_spray", 1), 82, "струя возобновилась")
	var boosted_event: Dictionary = {}
	for event in battle.events:
		if str(event.get("type", "")) == "defense_spray" and bool(event.get("boosted", false)):
			boosted_event = event
	check_eq(boosted_event.is_empty(), false, "есть событие усиленной струи")
	if not boosted_event.is_empty():
		check_approx(float(boosted_event.get("damage", 0.0)), 3.0, 0.001, "урон усиленной струи ×1,5: 3 за тик")


func test_defense_abilities_require_active_armed_and_respect_cooldown():
	for case in [
		["cannon", Vector2i(30, 0), "foam_salvo", 600],
		["crane", Vector2i(30, 0), "full_pressure", 600],
		["altar", Vector2i(28, 0), "ground_slam", 500],
	]:
		var kind := str(case[0])
		var battle := _make(
			{"kirill": 1},
			[{"id": 1, "kind": kind, "origin": case[1], "hp": 100000}],
			true, false
		)
		_deploy(battle, "kirill", Vector2i(0, 20))
		var ability := battle.defense_ability_state(1)
		check_eq(str(ability["reason"]), "inactive", "%s: у выключенной защиты способности нет" % kind)
		check_true(bool(battle.toggle_defense(1)["ok"]), "%s включается" % kind)
		var arming := battle.activate_defense_ability(1)
		check_eq(str(arming["reason"]), "arming", "%s: во время заряда способность недоступна" % kind)
		battle.advance_ticks(60)
		check_true(bool(battle.defense_ability_state(1)["ok"]), "%s: после 3 секунд заряда способность доступна" % kind)
		var activation := battle.activate_defense_ability(1)
		check_true(bool(activation["ok"]), "%s: способность активируется" % kind)
		check_eq(str(activation["ability"]), str(case[2]), "%s: id способности из JSON" % kind)
		check_eq(int(activation["cooldown_ticks"]), int(case[3]), "%s: перезарядка из JSON" % kind)
		var busy := battle.activate_defense_ability(1)
		check_eq(str(busy["reason"]), "cooldown", "%s: во время перезарядки повторно нельзя" % kind)
		battle.advance_ticks(int(case[3]) - 1)
		check_true(not bool(battle.defense_ability_state(1)["ok"]), "%s: за 1 тик до конца перезарядки ещё нельзя" % kind)
		battle.tick()
		check_true(bool(battle.defense_ability_state(1)["ok"]), "%s: ровно через перезарядку способность снова доступна" % kind)
		var check_too := battle.activate_defense_ability(1)
		check_true(bool(check_too["ok"]), "%s: способность снова активируется" % kind)
		if kind == "altar":
			check_eq(int(battle.units.values()[0]["hp"]), 900, "удар о землю вдали от воинов никого не задел")
		else:
			check_eq(_event_count(battle, "defense_spray", 1) + _event_count(battle, "defense_fire", 1), 0,
				"%s: вдали от цели нет выстрелов и струй — проверялись только перезарядки" % kind)
		check_true(battle.outcome == "ongoing", "%s: бой продолжается" % kind)


# ---------------------------------------------------------------------------
# Артём
# ---------------------------------------------------------------------------

func test_artem_attacks_every_40_ticks_with_10_tick_windup():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "altar", "origin": Vector2i(2, 0), "hp": 100000}],
		true, false
	)
	var unit_id := _deploy(battle, "kirill", Vector2i(5, 2))
	check_eq(battle.artem.get("pos", Vector2.ZERO), Vector2(3, 3), "Артём появляется перед алтарём (3;3)")
	var altar_center := battle.defense_center(battle.building_by_id(1))
	check_true(bool(battle.toggle_defense(1)["ok"]), "алтарь включается")
	var hit_ticks: Array[int] = []
	var hit_hps: Array[int] = []
	var windup_start_tick := -1
	var windup_value := -1
	var damage_before_hit := -1
	var previous_windup := 0
	var max_distance := 0.0
	var target_kind_after_first_hit := ""
	var explicit_after_first_hit := true
	for index in range(300):
		var hits_before := _event_count(battle, "artem_hit", 1)
		battle.tick()
		var windup := int(battle.artem.get("windup_ticks", 0))
		if previous_windup == 0 and windup > 0 and windup_start_tick == -1:
			windup_start_tick = battle.ticks
			windup_value = windup
			damage_before_hit = int(battle.unit_by_id(unit_id)["hp"])
		previous_windup = windup
		var hits_after := _event_count(battle, "artem_hit", 1)
		if hits_after > hits_before:
			hit_ticks.append(battle.ticks)
			hit_hps.append(int(battle.unit_by_id(unit_id)["hp"]))
			if hit_ticks.size() == 1:
				target_kind_after_first_hit = str(battle.unit_by_id(unit_id)["target_kind"])
				explicit_after_first_hit = bool(battle.unit_by_id(unit_id)["explicit"])
		max_distance = maxf(max_distance, ((battle.artem["pos"] as Vector2) - altar_center).length())
		if battle.outcome != "ongoing":
			break
	var fighter: Dictionary = data["fighters"]["artem"]
	check_eq(windup_value, int(fighter["attack_windup_ticks"]), "замах длится 10 тиков из JSON")
	check_true(windup_start_tick > 60, "после 3 секунд включения алтаря Артём начинает замах")
	check_eq(damage_before_hit, 900, "в начале замаха урона ещё нет")
	check_true(hit_ticks.size() >= 2, "Артём успел ударить несколько раз")
	if hit_ticks.size() >= 1:
		check_eq(hit_ticks[0], windup_start_tick + int(fighter["attack_windup_ticks"]), "первый удар в момент касания — через 10 тиков после начала замаха")
		check_eq(hit_hps[0], 900 - int(fighter["damage"]), "первый удар наносит 220 урона")
	if hit_ticks.size() >= 2:
		check_eq(hit_ticks[1] - hit_ticks[0], int(fighter["attack_interval_ticks"]), "интервал между ударами ровно 40 тиков")
		check_eq(hit_hps[1], 900 - 2 * int(fighter["damage"]), "второй удар ещё 220 урона")
	for index in range(1, hit_ticks.size()):
		check_eq(hit_ticks[index] - hit_ticks[index - 1], int(fighter["attack_interval_ticks"]), "все удары идут раз в 40 тиков (%d)" % index)
	check_true(max_distance <= 6.0001, "Артём не выходит за зону обороны 6 клеток от алтаря")
	check_eq(target_kind_after_first_hit, "building", "воин с живой целью после удара Артёма остаётся на своей цели")
	check_true(not explicit_after_first_hit, "цель была выбрана автоматически, а не игроком")
	check_eq(hit_hps[hit_hps.size() - 1], 0, "пятым ударом (5 × 220) Артём убивает Кирилла")
	check_eq(_event_count(battle, "artem_hit", 1), 5, "до гибели Кирилла прошло ровно 5 ударов")
	check_eq(battle.outcome, "defeat", "последний воин погиб, резерв пуст — поражение")
	check_eq(battle.artem.get("pos", Vector2.ZERO).y >= 3.0, true, "Артём остаётся в зоне у алтаря")


func test_explicit_order_keeps_player_target_under_attack():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "altar", "origin": Vector2i(2, 0), "hp": 100000}],
		true, false
	)
	var unit_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var ordered := battle.order_attack([unit_id], 1)
	check_true(bool(ordered["ok"]), "игрок приказал атаковать алтарь")
	check_true(bool(battle.toggle_defense(1)["ok"]), "алтарь включён")
	var first_hit_tick := -1
	for index in range(200):
		battle.tick()
		if _event_count(battle, "artem_hit", 1) >= 1:
			first_hit_tick = battle.ticks
			break
	check_true(first_hit_tick != -1, "Артём ударил воина")
	var unit := battle.unit_by_id(unit_id)
	check_eq(int(unit["hp"]), 900 - 220, "воин получил 220 урона")
	check_eq(str(unit["target_kind"]), "building", "атакованный воин не сменяет цель игрока")
	check_eq(int(unit["target_id"]), 1, "цель остаётся алтарём, который приказал игрок")
	check_true(bool(unit["explicit"]), "явный приказ игрока сохраняется")
	check_true(not bool(unit["assisting"]), "личная атака не включает режим помощи")
	check_true(bool(unit["alive"]), "воин пережил первый удар")


func test_artem_death_disables_altar_and_helper_returns_to_previous_target():
	var battle := _make(
		{"kirill": 1, "egor": 1},
		[{"id": 1, "kind": "altar", "origin": Vector2i(2, 0), "hp": 100000}],
		true, false
	)
	var victim_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var helper_id := _deploy(battle, "egor", Vector2i(6, 2))
	battle.artem["hp"] = 20  # тестовое сокращение здоровья, чтобы проверить гибель Артёма
	battle.toggle_defense(1)
	var artem_hit_tick := -1
	for index in range(200):
		battle.tick()
		if _event_count(battle, "artem_hit", 1) >= 1:
			artem_hit_tick = battle.ticks
			break
	check_true(artem_hit_tick != -1, "Артём ударил Кирилла")
	check_eq(int(battle.unit_by_id(victim_id)["hp"]), 900 - 220, "Кирилл пережил удар")
	check_eq(str(battle.unit_by_id(victim_id)["target_kind"]), "building", "у пострадавшего с живой целью цель не меняется")
	check_eq(int(battle.unit_by_id(victim_id)["target_id"]), 1, "Кирилл продолжает бить выбранный алтарь")
	check_eq(str(battle.unit_by_id(helper_id)["target_kind"]), "artem", "Егор рядом начал помогать против Артёма")
	check_true(bool(battle.unit_by_id(helper_id)["assisting"]), "помощь Егора зафиксирована как липкая")
	check_eq(int((battle.unit_by_id(helper_id)["assist_return"] as Dictionary).get("target_id", -1)), 1, "Егор запомнил прежнюю цель — алтарь")
	var death_tick := -1
	for index in range(100):
		battle.tick()
		if _event_count(battle, "artem_died") >= 1:
			death_tick = battle.ticks
			break
	check_true(death_tick != -1, "Егор-помощник добил Артёма (у героя оставалось 20 здоровья)")
	check_eq(death_tick - artem_hit_tick <= 40, true, "Егор добил Артёма в пределах пары своих выстрелов")
	check_true(not bool(battle.artem["alive"]), "Артём погиб")
	check_eq(int(battle.artem["hp"]), 0, "у погибшего Артёма 0 здоровья")
	check_true(not bool(battle.building_by_id(1)["active"]), "алтарь выключился после гибели Артёма")
	check_true(bool(battle.building_by_id(1).get("artem_dead", false)), "алтарь помечен как потерявший Артёма")
	check_eq(battle.active_defense_count(), 0, "погибший Артём освобождает слот активной защиты")
	check_eq(str(battle.toggle_defense(1)["reason"]), "artem_dead", "алтарь до конца боя нельзя включить снова")
	check_eq(str(battle.set_defense_aim_mode(1, "nearest")["reason"]), "artem_dead", "режим мёртвого алтаря не меняется")
	check_eq(_event_count(battle, "artem_died"), 1, "событие гибели Артёма одно")
	battle.tick()
	check_true(not bool(battle.unit_by_id(helper_id)["assisting"]), "помощь завершена после гибели агрессора")
	check_eq(str(battle.unit_by_id(helper_id)["target_kind"]), "building", "после помощи Егор возвращается к постройкам")
	battle.tick()
	check_eq(int(battle.unit_by_id(helper_id)["target_id"]), 1, "Егор восстановил прежнюю цель — алтарь")


func test_destroying_altar_kills_artem_and_frees_slot():
	var battle := _make(
		{"lev": 1},
		[{"id": 1, "kind": "altar", "origin": Vector2i(2, 0), "hp": 5}],
		true, false
	)
	var unit_id := _deploy(battle, "lev", Vector2i(3, 3))
	check_true(not battle.artem.is_empty() and bool(battle.artem["alive"]), "до разрушения алтаря Артём жив")
	check_true(bool(battle.toggle_defense(1)["ok"]), "алтарь включён и занимает слот")
	check_eq(battle.active_defense_count(), 1, "активный алтарь считается в лимите двух")
	# Лев стоит вплотную к алтарю: одного удара 60 урона хватит для 5 HP.
	battle.tick()
	check_eq(_event_count(battle, "building_destroyed", 1), 1, "алтарь разрушен")
	check_eq(_event_count(battle, "artem_died", 1), 1, "разрушение алтаря порождает гибель Артёма")
	check_true(not bool(battle.artem["alive"]), "Артём погибает вместе с алтарём")
	check_eq(int(battle.artem["hp"]), 0, "у погибшего Артёма 0 здоровья")
	check_true(bool(battle.building_by_id(1).get("artem_dead", false)), "разрушенный алтарь помечен как потерявший Артёма")
	check_true(not bool(battle.building_by_id(1)["active"]), "разрушенный алтарь не активен")
	check_eq(battle.active_defense_count(), 0, "разрушенный алтарь освобождает слот")
	check_true(bool(battle.unit_by_id(unit_id)["alive"]), "разрушивший алтарь Лев жив")


func test_artem_idle_when_altar_disabled_and_phase5_slam():
	var battle := _make(
		{"kirill": 1, "egor": 1, "lev": 1},
		[{"id": 1, "kind": "altar", "origin": Vector2i(2, 0), "hp": 100000}],
		true, false
	)
	var kirill_id := _deploy(battle, "kirill", Vector2i(4, 4))
	var egor_id := _deploy(battle, "egor", Vector2i(2, 4))
	var lev_id := _deploy(battle, "lev", Vector2i(5, 4))
	check_true(bool(battle.toggle_defense(1)["ok"]), "алтарь включён")
	battle.advance_ticks(60)
	# На 60-м тике заряд окончен, Артём в радиусе 1,5 от Кирилла и начал замах.
	check_true(int(battle.artem["windup_ticks"]) > 0, "после заряда Артём сразу начинает замах, если враг рядом")
	var windup_before_disable := int(battle.artem["windup_ticks"])
	battle.toggle_defense(1)
	check_true(not bool(battle.building_by_id(1)["active"]), "алтарь выключен")
	check_eq(int(battle.artem["windup_ticks"]), 0, "выключение алтаря сбрасывает незавершённый замах")
	check_eq(str(battle.artem["state"]), "idle", "выключенный Артём стоит бездействуя")
	var pos_after_disable: Vector2 = battle.artem["pos"]
	var hp_before := int(battle.unit_by_id(kirill_id)["hp"])
	battle.advance_ticks(80)
	check_vec(battle.artem["pos"], pos_after_disable, 0.001, "Артём стоит на месте, пока алтарь выключен")
	check_eq(_event_count(battle, "artem_hit", 1), 0, "бездействующий Артём не бьёт")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), hp_before, "здоровье воина не изменилось")
	check_true(windup_before_disable > 0 and windup_before_disable <= 10, "замах был в пределах 10 тиков")

	# Включаем снова, используем «Удар о землю» в момент, когда Артём снова готов.
	check_true(bool(battle.toggle_defense(1)["ok"]), "алтарь снова включается, пока Артём жив")
	battle.advance_ticks(60)
	check_true(int(battle.defense_by_slot(1)["arm_ticks_left"]) == 0, "заряд алтаря снова окончен")
	var artem_pos: Vector2 = battle.artem["pos"]
	var distance_kirill := ((battle.unit_by_id(kirill_id)["pos"] as Vector2) - artem_pos).length()
	var distance_egor := ((battle.unit_by_id(egor_id)["pos"] as Vector2) - artem_pos).length()
	var distance_lev := ((battle.unit_by_id(lev_id)["pos"] as Vector2) - artem_pos).length()
	var expected_hit: Array[int] = []
	if distance_kirill <= 2.0 + 0.0001:
		expected_hit.append(kirill_id)
	if distance_egor <= 2.0 + 0.0001:
		expected_hit.append(egor_id)
	if distance_lev <= 2.0 + 0.0001:
		expected_hit.append(lev_id)
	var slam := battle.activate_defense_ability(1)
	check_true(bool(slam["ok"]), "«Удар о землю» активируется")
	check_eq(str(slam["ability"]), "ground_slam", "id способности из JSON")
	check_eq(int(slam["cooldown_ticks"]), 500, "перезарядка 25 с = 500 тиков")
	var slam_event := _first_event(battle, "artem_slam")
	check_approx(float(slam_event.get("radius", 0.0)), 2.0, 0.001, "радиус удара 2 из JSON")
	check_eq(slam_event.get("hit_units", []), expected_hit, "удар задел ровно воинов в радиусе 2")
	check_true(expected_hit.size() >= 1, "в тестовой расстановке под удар попал хотя бы один воин")
	for raw_id in [kirill_id, egor_id, lev_id]:
		var unit := battle.unit_by_id(int(raw_id))
		if expected_hit.has(int(raw_id)):
			check_eq(int(unit["hp"]), int(unit["max_hp"]) - 150, "воин %d получил 150 урона от удара о землю" % int(raw_id))
			check_eq(int(unit["stun_ticks"]), 20, "воин %d оглушён на 1 с (20 тиков)" % int(raw_id))
			if str(unit["target_kind"]) == "artem":
				check_true(bool(unit["assisting"]), "воин %d переключился на Артёма только как помощник" % int(raw_id))
			else:
				check_eq(str(unit["target_kind"]), "building", "задетый воин %d без помощи не меняет цель" % int(raw_id))
				check_eq(int(unit["target_id"]), 1, "задетый воин %d продолжает бить алтарь" % int(raw_id))
				check_true(not bool(unit["assisting"]), "обычная цель воина %d не является помощью" % int(raw_id))
		else:
			check_eq(int(unit["hp"]), int(unit["max_hp"]), "воин %d вне радиуса не получил урона" % int(raw_id))
			check_eq(int(unit["stun_ticks"]), 0, "воин %d вне радиуса не оглушён" % int(raw_id))
	battle.advance_ticks(20)
	for raw_id in expected_hit:
		check_eq(str(battle.unit_by_id(int(raw_id))["state"]), "stunned", "воин %d пропускает ходы все 20 тиков оглушения" % int(raw_id))
	battle.tick()
	for raw_id in expected_hit:
		check_true(str(battle.unit_by_id(int(raw_id))["state"]) != "stunned", "воин %d действует после 1 секунды оглушения" % int(raw_id))
	# «Выключенный Артём бездействует» уже проверено выше; Алтарь с мёртвым Артёмом — в соседнем тесте.
	check_eq(battle.artem.get("alive", false), true, "после удара Артём жив")
	check_eq(_event_count(battle, "ability_used") > 0, true, "активация способности попала в события")


func test_attack_ability_validation_and_cooldown_boundaries():
	# Неизвестный воин.
	var empty := _make({"egor": 1}, [{"id": 1, "kind": "bar", "origin": Vector2i(0, 0), "hp": 100000}], true, false)
	check_eq(str(empty.activate_attack_ability(99)["reason"]), "no_unit", "несуществующий воин не может применить способность")
	check_eq(str(empty.defense_ability_state(99)["reason"]), "not_defense", "не-защита не имеет способности защиты")
	var unit_id := _deploy(empty, "egor", Vector2i(4, 2))
	empty.unit_by_id(unit_id)["stun_ticks"] = 5
	check_eq(str(empty.activate_attack_ability(unit_id)["reason"]), "stunned", "оглушённый воин не может применить способность")
	check_eq(int(empty.unit_by_id(unit_id)["long_shots_left"]), 0, "оглушение не зарядило дальний залп")
	empty.unit_by_id(unit_id)["stun_ticks"] = 0
	empty.unit_by_id(unit_id)["alive"] = false
	check_eq(str(empty.activate_attack_ability(unit_id)["reason"]), "no_unit", "погибший воин не может применить способность")
	# Границы перезарядки для каждого типа: активация на 0-м тике, готовность на N-м.
	for case in [["egor", Vector2i(4, 2), 360], ["lev", Vector2i(3, 1), 500]]:
		var kind := str(case[0])
		var army := {"kirill": 0, "egor": 0, "lev": 0}
		army[kind] = 1
		var battle := _make(army, [{"id": 1, "kind": "bar", "origin": Vector2i(0, 0), "hp": 100000}], true, false)
		var deployed := _deploy(battle, kind, case[1])
		check_true(bool(battle.activate_attack_ability(deployed)["ok"]), "%s: способность активируется на 0-м тике" % kind)
		battle.advance_ticks(int(case[2]) - 1)
		check_true(not battle.unit_ability_ready(deployed), "%s: за 1 тик до конца перезарядки ещё не готова" % kind)
		battle.tick()
		check_true(battle.unit_ability_ready(deployed), "%s: перезарядка %d тиков завершена" % [kind, int(case[2])])
		check_true(bool(battle.activate_attack_ability(deployed)["ok"]), "%s: способность снова активируется" % kind)
