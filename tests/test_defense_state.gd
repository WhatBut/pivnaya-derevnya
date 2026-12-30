extends "res://tests/test_case.gd"
## Защитные сооружения этапа 4: два активных, задержка 3 с, три режима
## прицеливания, пушка со взрывом, кран с непрерывной струёй, гибель воинов.

var data: Dictionary = {}
var _stationary_data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _stationary_balance() -> Dictionary:
	## Для точных проверок дальности/режимов воины стоят на месте:
	## скорость — единственное, что здесь меняется, и только в копии для теста.
	if _stationary_data.is_empty():
		_stationary_data = data.duplicate(true)
		for kind in ["kirill", "egor", "lev", "artem"]:
			if (_stationary_data["fighters"] as Dictionary).has(kind):
				_stationary_data["fighters"][kind]["speed_cells_per_second"] = 0.0
	return _stationary_data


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


func _make(army: Dictionary, specs: Array, stationary: bool = false, auto_activate: bool = true) -> BattleState:
	## Контролируемая арена для защиты. Защиты и воины — из точного набора теста.
	var state := VillageState.create_new(data)
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		state.army[kind] = int(army[kind])
	var battle := BattleState.create_training(data, state, 5)
	battle.buildings.clear()
	battle._occupancy.clear()
	battle.units.clear()
	battle.events.clear()
	battle.command_log.clear()
	battle.ticks = 0
	battle.outcome = "ongoing"
	battle.next_unit_id = 1
	# Арены проверяют защиту; воины высаживаются рядом с ней служебно.
	battle.deploy_buffer_radius = 0.0
	battle.reserve = {"kirill": 0, "egor": 0, "lev": 0}
	for kind in army.keys():
		battle.reserve[kind] = int(army[kind])
	for spec in specs:
		_add_building(battle, spec)
	battle.balance = _stationary_balance() if stationary else data
	battle._ensure_defense_data()
	if auto_activate:
		battle.auto_activate_defenses()
	return battle


func _deploy(battle: BattleState, kind: String, cell: Vector2i) -> int:
	var result := battle.deploy_unit(kind, cell)
	check_true(bool(result["ok"]), "высадка %s в %s: %s" % [kind, str(cell), str(result.get("message", ""))])
	return int(result.get("id", -1))


func _unit_of_kind(battle: BattleState, kind: String) -> Dictionary:
	for unit in battle.units.values():
		if str(unit["kind"]) == kind:
			return unit
	return {}


func _event_count(battle: BattleState, event_type: String, defense_id: int = -1) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) != event_type:
			continue
		if defense_id != -1 and int(event.get("defense_id", -1)) != defense_id:
			continue
		count += 1
	return count


func _has_event(battle: BattleState, event_type: String, id_value: int = -1) -> bool:
	for event in battle.events:
		if str(event.get("type", "")) != event_type:
			continue
		if id_value == -1 or int(event.get("id", -1)) == id_value:
			return true
	return false


func _three_defenses() -> Array:
	return [
		{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000},
		{"id": 2, "kind": "crane", "origin": Vector2i(2, 0), "hp": 100000},
		{"id": 3, "kind": "altar", "origin": Vector2i(4, 0), "hp": 100000},
	]


# ---------------------------------------------------------------------------
# Состав защит, лимит двух активных, задержка
# ---------------------------------------------------------------------------

func test_five_defense_slots_and_auto_activation():
	var specs: Array = [
		{"id": 10, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000},
		{"id": 11, "kind": "cannon", "origin": Vector2i(2, 0), "hp": 100000},
		{"id": 12, "kind": "crane", "origin": Vector2i(4, 0), "hp": 100000},
		{"id": 13, "kind": "crane", "origin": Vector2i(6, 0), "hp": 100000},
		{"id": 14, "kind": "altar", "origin": Vector2i(8, 0), "hp": 100000},
	]
	var battle := _make({}, specs)
	check_eq(battle.defense_ids(), [10, 11, 12, 13, 14], "пять защит в порядке слотов 1–5")
	check_eq(battle.defense_slot_of(10), 1, "пушка №1 — слот 1")
	check_eq(battle.defense_slot_of(12), 3, "кран №1 — слот 3")
	check_eq(battle.defense_slot_of(14), 5, "алтарь — слот 5")
	check_eq(int(battle.defense_by_slot(4).get("id", -1)), 13, "слот 4 — второй кран")
	check_true(battle.defense_by_slot(0).is_empty(), "слота 0 нет")
	check_true(battle.defense_by_slot(6).is_empty(), "шестого слота нет")
	check_eq(battle.max_active_defenses(), 2, "лимит активных из JSON — 2")
	check_eq(battle.defense_activation_delay_ticks(), 60, "задержка включения 3 с × 20 тиков = 60 тиков")
	check_eq(battle.active_defense_ids(), [10, 11], "в тренировке сразу активны первые две защиты")
	check_eq(battle.active_defense_count(), 2, "активных ровно две")
	check_true(bool(battle.defense_by_slot(1).get("active", false)), "первая пушка активна")
	check_true(bool(battle.defense_by_slot(2).get("active", false)), "вторая пушка активна")
	check_true(not bool(battle.defense_by_slot(3).get("active", true)), "третий кран выключен")
	check_true(not bool(battle.defense_by_slot(5).get("active", true)), "алтарь выключен")
	for slot in [1, 2]:
		var building := battle.defense_by_slot(slot)
		check_eq(int(building.get("arm_ticks_left", -1)), 60, "активная защита %d заряжается 60 тиков" % slot)
		check_eq(str(building.get("aim_mode", "")), "nearest", "режим по умолчанию — «Ближайший»")
		check_eq(int(building.get("target_unit_id", -1)), -1, "цели пока нет")
		check_eq(int(building.get("cooldown", -1)), 0, "перезарядка пустая")
	check_eq(battle.auto_activate_defenses(), 0, "повторная автoактивация ничего не меняет — лимит уже занят")
	check_eq(battle.active_defense_count(), 2, "активных по-прежнему две")
	check_eq(battle.defense_range_for(battle.defense_by_slot(1)), 8.0, "дальность пушки 8 клеток")
	check_eq(battle.defense_range_for(battle.defense_by_slot(3)), 6.0, "дальность крана 6 клеток")
	check_eq(battle.defense_range_for(battle.defense_by_slot(5)), 6.0, "зона алтаря 6 клеток")
	check_eq(battle.defense_center(battle.defense_by_slot(1)), Vector2(0.5, 0.5), "центр защиты 2×2 между её клетками")


func test_third_defense_cannot_be_enabled_with_two_active():
	# Один неподвижный воин вдали нужен, чтобы бой не закончился поражением
	# сам по себе (без воинов и резерва он заканчивается на первом тике).
	var battle := _make({"kirill": 1}, _three_defenses(), true, true)
	_deploy(battle, "kirill", Vector2i(0, 10))
	check_eq(battle.active_defense_count(), 2, "две защиты уже активны")
	var commands_before := battle.command_log.size()
	var third := battle.toggle_defense(3)
	check_true(not bool(third["ok"]), "третью защиту включить нельзя, пока активны две")
	check_eq(str(third["reason"]), "limit", "причина — лимит активных")
	check_eq(str(third["message"]), "Одновременно можно включить не более 2 сооружений", "понятное сообщение о лимите")
	check_true(not bool(battle.defense_by_slot(3)["active"]), "третья защита осталась выключенной")
	check_eq(battle.active_defense_count(), 2, "активных всё ещё две")
	check_eq(battle.command_log.size(), commands_before, "неудачное включение не попало в журнал команд")
	check_eq(int(battle.defense_by_slot(1)["arm_ticks_left"]), 60, "неудачная попытка не сбила заряд первой защиты")
	check_eq(int(battle.defense_by_slot(2)["arm_ticks_left"]), 60, "неудачная попытка не сбила заряд второй защиты")

	# Выключаем одну — место освобождается.
	var off := battle.toggle_defense(1)
	check_true(bool(off["ok"]), "активную защиту можно выключить")
	check_true(not bool(off["active"]), "результат сообщает, что защита выключена")
	check_true(not bool(battle.defense_by_slot(1)["active"]), "первая пушка выключена")
	check_eq(battle.active_defense_count(), 1, "активной осталась одна")
	check_eq(battle.active_defense_ids(), [2], "активен только кран")
	var on_third := battle.toggle_defense(3)
	check_true(bool(on_third["ok"]), "после освобождения места третья защита включается")
	check_true(bool(on_third["active"]), "результат сообщает, что защита включена")
	check_true(bool(battle.defense_by_slot(3)["active"]), "алтарь стал активным")
	check_eq(battle.active_defense_ids(), [2, 3], "активны кран и алтарь")
	check_eq(int(battle.defense_by_slot(3)["arm_ticks_left"]), 60, "включённая защита получает задержку 60 тиков")
	check_eq(int(battle.defense_by_slot(3)["cooldown"]), 0, "задержка заряда не мешает новой защите")
	check_eq(battle.active_defense_count(), 2, "снова активны две")
	var blocked_again := battle.toggle_defense(1)
	check_eq(str(blocked_again["reason"]), "limit", "четвёртая попытка при двух активных тоже блокируется")
	check_eq(battle.active_defense_count(), 2, "лимит соблюдён")

	# Повторное включение сбрасывает заряд: выключили — включили — снова 60 тиков.
	battle.advance_ticks(10)
	check_eq(int(battle.defense_by_slot(3)["arm_ticks_left"]), 50, "алтарь заряжается: 60 − 10 = 50 тиков")
	battle.toggle_defense(3)
	check_true(not bool(battle.defense_by_slot(3)["active"]), "алтарь выключен")
	check_eq(int(battle.defense_by_slot(3)["arm_ticks_left"]), 0, "у выключенной защиты заряд сброшен")
	battle.toggle_defense(3)
	check_eq(int(battle.defense_by_slot(3)["arm_ticks_left"]), 60, "повторное включение снова требует 3 секунды")

	# Разрушенная защита выключается и освобождает место.
	battle.defense_by_slot(3)["alive"] = false
	check_eq(battle.active_defense_count(), 1, "разрушенная защита не считается активной")
	check_eq(battle.active_defense_ids(), [2], "в активных остался только кран (вторая пушка)")
	var destroyed := battle.toggle_defense(3)
	check_true(not bool(destroyed["ok"]), "разрушенную защиту включить нельзя")
	check_eq(str(destroyed["reason"]), "destroyed", "причина — сооружение разрушено")
	var enable_first := battle.toggle_defense(1)
	check_true(bool(enable_first["ok"]), "освободившееся место можно занять другой защитой")
	check_eq(battle.active_defense_ids(), [1, 2], "активны кран и первая пушка, разрушенный алтарь не в счёт")
	check_eq(battle.active_defense_count(), 2, "лимит снова заполнен")

	# Служебные ошибки.
	var not_defense := _make({}, [
		{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000},
		{"id": 2, "kind": "bar", "origin": Vector2i(5, 5), "hp": 100000},
	])
	var non_def := not_defense.toggle_defense(2)
	check_eq(str(non_def["reason"]), "not_defense", "обычное здание не переключается как защита")
	check_eq(str(not_defense.toggle_defense(99)["reason"]), "not_defense", "несуществующая защита отклоняется")
	check_eq(not_defense.defense_ids(), [1], "в список защит попадает только защитное сооружение")


# ---------------------------------------------------------------------------
# Пушка: задержка, урон, перезарядка, взрыв
# ---------------------------------------------------------------------------

func test_cannon_fires_after_three_seconds_then_every_30_ticks():
	var battle := _make(
		{"kirill": 1},
		[{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var unit_id := _deploy(battle, "kirill", Vector2i(3, 1))
	battle.toggle_defense(1)
	check_eq(battle.ticks, 0, "включение не тратит тик")
	battle.advance_ticks(59)
	var unit := battle.unit_by_id(unit_id)
	check_eq(battle.ticks, 59, "прошло 59 тиков")
	check_eq(int(unit["hp"]), 900, "через 2,95 с пушка ещё не стреляла")
	check_eq(int(battle.defense_by_slot(1)["arm_ticks_left"]), 1, "остался последний тик заряда")
	check_eq(_event_count(battle, "defense_fire", 1), 0, "выстрелов ещё не было")
	battle.tick()
	unit = battle.unit_by_id(unit_id)
	check_eq(battle.ticks, 60, "ровно 3 секунды после включения")
	check_eq(int(unit["hp"]), 810, "первый выстрел пушки ур. 1: 900 − 90")
	check_eq(int(battle.defense_by_slot(1)["cooldown"]), 30, "после выстрела перезарядка 30 тиков")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), unit_id, "пушка держит цель в поле зрения")
	check_eq(int(battle.defense_by_slot(1)["arm_ticks_left"]), 0, "заряд завершён")
	check_eq(_event_count(battle, "defense_fire", 1), 1, "событие выстрела одно")
	if _event_count(battle, "defense_fire", 1) == 1:
		var shot: Dictionary = battle.events.filter(
			func(event: Dictionary) -> bool: return str(event.get("type", "")) == "defense_fire"
		)[0]
		check_eq(str(shot.get("defense_kind", "")), "cannon", "событие выстрела пушки")
		check_eq(int(shot.get("defense_id", -1)), 1, "в событии id пушки")
		check_eq(int(shot.get("target_unit_id", -1)), unit_id, "в событии цель-воин")
		check_vec(shot.get("from", Vector2.ZERO), Vector2(0.5, 0.5), 0.001, "выстрел из центра пушки")
		check_vec(shot.get("to", Vector2.ZERO), Vector2(3.0, 1.0), 0.001, "снаряд летит в воина")
		check_approx(float(shot.get("splash_radius", 0.0)), 1.0, 0.001, "радиус взрыва из JSON")
	battle.advance_ticks(29)
	check_eq(int(battle.unit_by_id(unit_id)["hp"]), 810, "29 тиков после выстрела — второго ещё нет")
	check_eq(int(battle.defense_by_slot(1)["cooldown"]), 1, "остался 1 тик перезарядки")
	battle.tick()
	check_eq(int(battle.unit_by_id(unit_id)["hp"]), 720, "второй выстрел через 30 тиков: −90")
	check_eq(int(battle.defense_by_slot(1)["cooldown"]), 30, "перезарядка снова 30 тиков")
	check_eq(battle.outcome, "ongoing", "воин жив — бой продолжается")
	check_true(not _has_event(battle, "unit_died"), "воин пока не погиб")


func test_cannon_level_two_splash_damages_everyone_in_radius():
	var battle := _make(
		{"kirill": 1, "egor": 1, "lev": 1},
		[{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "level": 2, "hp": 100000}],
		true, false
	)
	var kirill_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var egor_id := _deploy(battle, "egor", Vector2i(5, 3))
	var lev_id := _deploy(battle, "lev", Vector2i(5, 4))
	check_eq(battle.defense_by_slot(1)["aim_mode"], "nearest", "режим по умолчанию — ближайший")
	battle.toggle_defense(1)
	battle.advance_ticks(60)
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 900 - 120, "цель-Кирилл получил 120 урона пушки ур. 2")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 120, "Егор в 1 клетке от попадания тоже получил 120")
	check_eq(int(battle.unit_by_id(lev_id)["hp"]), 650, "Лев в 2 клетках от попадания не задет")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "цель — ближайший Кирилл")
	check_eq(_event_count(battle, "defense_fire", 1), 1, "один выстрел — одна область взрыва")
	if _event_count(battle, "defense_fire", 1) == 1:
		var shot: Dictionary = battle.events.filter(
			func(event: Dictionary) -> bool: return str(event.get("type", "")) == "defense_fire"
		)[0]
		check_approx(float(shot.get("splash_radius", 0.0)), 1.0, 0.001, "у пушки ур. 2 радиус взрыва 1")
		check_eq(str(shot.get("defense_kind", "")), "cannon", "взрыв делает только пушка")
	check_true(not _has_event(battle, "unit_died"), "после первого выстрела все живы")
	# Второй выстрел: Егор (350 − 120 = 230) переживает 120, но не проходит проверку —
	# просто убеждаемся, что урон по области повторяется, а не только по цели.
	battle.advance_ticks(30)
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 900 - 240, "Кирилл получил второй залп")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 240, "Егор снова попал под взрыв")
	check_eq(int(battle.unit_by_id(lev_id)["hp"]), 650, "Лев вне радиуса не задет и вторым взрывом")
	check_eq(_event_count(battle, "defense_fire", 1), 2, "два выстрела за 30 тиков")


func test_cannon_does_not_fire_without_target_in_range():
	var battle := _make(
		{"kirill": 2},
		[{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	# (9,1) от центра пушки (0.5,0.5): ~8.5 клетки > дальности 8.
	var far_id := _deploy(battle, "kirill", Vector2i(9, 1))
	battle.toggle_defense(1)
	battle.advance_ticks(100)
	check_eq(int(battle.unit_by_id(far_id)["hp"]), 900, "воин за дальностью 8 не получает урона")
	check_eq(_event_count(battle, "defense_fire", 1), 0, "выстрелов по цели вне радиуса нет")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), -1, "пушка не держит цель вне радиуса")
	check_true(bool(battle.defense_by_slot(1)["active"]), "пушка при этом остаётся активной")
	# Воин внутри радиуса (8,1): расстояние ~7.52 — цель появляется.
	var near_id := _deploy(battle, "kirill", Vector2i(8, 1))
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), near_id, "в радиусе пушка берёт ближайшего")
	check_eq(int(battle.unit_by_id(near_id)["hp"]), 810, "воин в радиусе сразу получает выстрел (перезарядка была пуста)")
	check_eq(_event_count(battle, "defense_fire", 1), 1, "выстрел по появившейся цели")


# ---------------------------------------------------------------------------
# Кран: непрерывная струя по одной цели
# ---------------------------------------------------------------------------

func test_crane_sprays_every_tick_to_single_target():
	var battle := _make(
		{"kirill": 1, "egor": 1, "lev": 1},
		[{"id": 1, "kind": "crane", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var kirill_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var egor_id := _deploy(battle, "egor", Vector2i(5, 3))
	var lev_id := _deploy(battle, "lev", Vector2i(5, 4))
	battle.toggle_defense(1)
	battle.advance_ticks(59)
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 900, "до 60-го тика струя не льётся")
	check_eq(_event_count(battle, "defense_spray", 1), 0, "событий струи ещё нет")
	battle.tick()
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 898, "на 60-м тике кран ур. 1 наносит 2 урона")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350, "соседний Егор под струю не попадает")
	check_eq(int(battle.unit_by_id(lev_id)["hp"]), 650, "соседний Лев под струю не попадает")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "кран держит одну ближайшую цель")
	check_eq(_event_count(battle, "defense_spray", 1), 1, "за тик — одна струя")
	if _event_count(battle, "defense_spray", 1) == 1:
		var spray: Dictionary = battle.events.filter(
			func(event: Dictionary) -> bool: return str(event.get("type", "")) == "defense_spray"
		)[0]
		check_eq(str(spray.get("defense_kind", "")), "crane", "событие струи крана")
		check_eq(int(spray.get("defense_id", -1)), 1, "id крана в событии")
		check_eq(int(spray.get("target_unit_id", -1)), kirill_id, "цель струи — Кирилл")
		check_eq(int(spray.get("damage", 0)), 2, "урон за тик — 2")
		check_vec(spray.get("from", Vector2.ZERO), Vector2(0.5, 0.5), 0.001, "струя бьёт из центра крана")
		check_vec(spray.get("to", Vector2.ZERO), Vector2(5.0, 2.0), 0.001, "струя тянется к цели")
	battle.advance_ticks(9)
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 898 - 18, "за 10 тиков струи: 900 − 2 × 10 = 880")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350, "Егор не получил урона от крана")
	check_eq(int(battle.unit_by_id(lev_id)["hp"]), 650, "Лев не получил урона от крана")
	check_eq(_event_count(battle, "defense_spray", 1), 10, "по одному событию струи на каждый тик")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "цель не изменилась")
	check_eq(int(battle.defense_by_slot(1)["cooldown"]), 0, "у крана нет перезарядки выстрела")

	# Уровень 2: 3 урона каждый тик.
	var second := _make(
		{"egor": 1},
		[{"id": 1, "kind": "crane", "origin": Vector2i(0, 0), "level": 2, "hp": 100000}],
		true, false
	)
	var egor_second := _deploy(second, "egor", Vector2i(5, 2))
	second.toggle_defense(1)
	second.advance_ticks(60)
	check_eq(int(second.unit_by_id(egor_second)["hp"]), 350 - 3, "кран ур. 2 наносит 3 урона за тик")
	second.advance_ticks(9)
	check_eq(int(second.unit_by_id(egor_second)["hp"]), 350 - 30, "10 тиков крана ур. 2 = 30 урона")


# ---------------------------------------------------------------------------
# Режимы прицеливания
# ---------------------------------------------------------------------------

func test_nearest_mode_switches_to_new_closer_enemy():
	var battle := _make(
		{"kirill": 1, "egor": 1},
		[{"id": 1, "kind": "crane", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var kirill_id := _deploy(battle, "kirill", Vector2i(5, 2))   # ближе к крану
	var egor_id := _deploy(battle, "egor", Vector2i(5, 4))
	battle.toggle_defense(1)
	battle.advance_ticks(60)
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "«Ближайший» взял Кирилла")
	var kirill_hp := int(battle.unit_by_id(kirill_id)["hp"])
	# Егор подходит ближе Кирилла — режим обязан переключиться.
	battle.unit_by_id(egor_id)["pos"] = Vector2(5, 1)
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), egor_id, "«Ближайший» переключился на подошедшего Егора")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 2, "Егор получил урон струи после переключения")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), kirill_hp, "Кирилл больше не получает урон в этом тике")
	# Кирилл снова становится ближе — режим возвращается к нему.
	battle.unit_by_id(kirill_id)["pos"] = Vector2(5, 0)
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "«Ближайший» вернулся к Кириллу, когда тот снова ближе")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), kirill_hp - 2, "Кирилл снова получает урон")
	check_eq(str(battle.defense_by_slot(1)["aim_mode"]), "nearest", "режим остался «Ближайший»")


func test_until_end_keeps_target_until_death_or_leaving_range():
	var battle := _make(
		{"kirill": 1, "egor": 1},
		[{"id": 1, "kind": "crane", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var kirill_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var egor_id := _deploy(battle, "egor", Vector2i(5, 4))
	var mode := battle.set_defense_aim_mode(1, "until_end")
	check_true(bool(mode["ok"]), "режим «До конца» устанавливается")
	check_eq(str(battle.defense_by_slot(1)["aim_mode"]), "until_end", "режим сохранён")
	battle.toggle_defense(1)
	battle.advance_ticks(60)
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "«До конца» взял ближайшего — Кирилла")
	# Егор становится ближе, но цель не меняется.
	battle.unit_by_id(egor_id)["pos"] = Vector2(5, 1)
	var kirill_hp := int(battle.unit_by_id(kirill_id)["hp"])
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "«До конца» не переключается на более близкого Егора")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), kirill_hp - 2, "урон продолжает получать прежняя цель")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350, "новый ближайший Егор не тронут")
	# Цель погибает — выбирается следующая.
	battle.unit_by_id(kirill_id)["hp"] = 1
	battle.tick()
	check_true(not bool(battle.unit_by_id(kirill_id)["alive"]), "Кирилл погиб от струи")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 0, "у погибшего 0 здоровья")
	check_true(_has_event(battle, "unit_died", kirill_id), "событие о гибели Кирилла")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), -1, "мёртвая цель сброшена")
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), egor_id, "после гибели цели выбран следующий ближайший — Егор")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 2, "Егор получил урон")
	check_eq(str(battle.defense_by_slot(1)["aim_mode"]), "until_end", "режим «До конца» сохраняется")
	check_eq(battle.outcome, "ongoing", "в резерве ещё есть воины — бой продолжается")

	# Уход из радиуса тоже освобождает цель.
	var second := _make(
		{"kirill": 1, "egor": 1},
		[{"id": 1, "kind": "crane", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var second_kirill := _deploy(second, "kirill", Vector2i(5, 2))
	var second_egor := _deploy(second, "egor", Vector2i(5, 4))
	second.set_defense_aim_mode(1, "until_end")
	second.toggle_defense(1)
	second.advance_ticks(60)
	check_eq(int(second.defense_by_slot(1)["target_unit_id"]), second_kirill, "во втором бою цель — Кирилл")
	second.unit_by_id(second_kirill)["pos"] = Vector2(5, 7)   # расстояние до центра > 6
	second.tick()
	check_eq(int(second.defense_by_slot(1)["target_unit_id"]), second_egor, "ушёл из радиуса — «До конца» берёт следующую цель")
	check_eq(int(second.unit_by_id(second_egor)["hp"]), 350 - 2, "новой цели нанесён урон")
	check_eq(int(second.unit_by_id(second_kirill)["hp"]), 898, "ушедший воин больше не получает урона (осталось 898 после 60-го тика)")


func test_manual_mode_order_fallback_and_validation():
	var battle := _make(
		{"kirill": 1, "egor": 1},
		[{"id": 1, "kind": "crane", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var kirill_id := _deploy(battle, "kirill", Vector2i(5, 2))
	var egor_id := _deploy(battle, "egor", Vector2i(5, 4))
	# Неизвестный режим и не-защита отклоняются.
	check_eq(str(battle.set_defense_aim_mode(1, "мусор")["reason"]), "bad_mode", "неизвестный режим отклоняется")
	check_eq(str(battle.set_defense_aim_mode(99, "manual")["reason"]), "not_defense", "режим у не-защиты отклоняется")
	check_true(bool(battle.set_defense_aim_mode(1, "manual")["ok"]), "ручной режим можно выбрать в подготовке, пока защита выключена")
	check_eq(battle.order_defense_target(1, egor_id).get("reason", ""), "inactive", "выключенная защита не принимает цель")
	battle.set_defense_aim_mode(1, "nearest")
	battle.toggle_defense(1)
	var wrong_mode := battle.order_defense_target(1, egor_id)
	check_eq(str(wrong_mode["reason"]), "wrong_mode", "в режиме «Ближайший» ручной приказ не принимается")
	check_eq(str(wrong_mode["message"]), "Сначала выберите ручной режим прицеливания", "понятное сообщение о режиме")
	battle.set_defense_aim_mode(1, "manual")
	battle.advance_ticks(60)
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "без приказа «Ручной» работает как «Ближайший»")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 898, "ближайший Кирилл получил урон")
	battle.unit_by_id(egor_id)["pos"] = Vector2(6, 6)
	var out_of_range := battle.order_defense_target(1, egor_id)
	check_eq(str(out_of_range["reason"]), "out_of_range", "нельзя назначить воина вне радиуса")
	battle.unit_by_id(egor_id)["pos"] = Vector2(5, 4)
	check_eq(str(battle.order_defense_target(1, 999)["reason"]), "no_unit", "несуществующий воин не назначается")
	var commands_before := battle.command_log.size()
	var order := battle.order_defense_target(1, egor_id)
	check_true(bool(order["ok"]), "ручной приказ по Егору принят")
	check_eq(int(order["unit"]), egor_id, "результат называет выбранного воина")
	check_eq(int(battle.defense_by_slot(1)["manual_target_id"]), egor_id, "ручная цель записана")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), egor_id, "цель сразу переключена на Егора")
	check_eq(battle.command_log.size(), commands_before + 1, "ручной приказ попал в журнал команд")
	if battle.command_log.size() == commands_before + 1:
		check_eq(str(battle.command_log[commands_before]["type"]), "defense_target", "тип команды — defense_target")
		check_eq(int(battle.command_log[commands_before]["defense"]), 1, "в журнале id защиты")
		check_eq(int(battle.command_log[commands_before]["unit"]), egor_id, "в журнале id воина")
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), egor_id, "ручной режим бьёт выбранного Егора")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 2, "Егор получил урон")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 898, "Кирилл больше не получает урон")
	# Даже если Кирилл стал ближе, ручной приказ держится.
	battle.unit_by_id(kirill_id)["pos"] = Vector2(5, 0)
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), egor_id, "ручной приказ не перебивается более близким Кириллом")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 898, "Кирилл не тронут")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 4, "Егор продолжает получать урон")
	# Егор выходит из радиуса — приказ снимается, работает «Ближайший».
	battle.unit_by_id(kirill_id)["pos"] = Vector2(5, 2)
	battle.unit_by_id(egor_id)["pos"] = Vector2(6, 6)
	battle.tick()
	check_eq(int(battle.defense_by_slot(1)["manual_target_id"]), -1, "ушедшая цель снята с ручного приказа")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), kirill_id, "после выхода цели из радиуса выбран ближайший Кирилл")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 898 - 2, "Кирилл получил урон")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350 - 4, "Егор вне радиуса не тронут")
	# Смена режима сбрасывает выбранные цели.
	battle.set_defense_aim_mode(1, "manual")
	battle.order_defense_target(1, kirill_id)
	battle.set_defense_aim_mode(1, "nearest")
	check_eq(int(battle.defense_by_slot(1)["target_unit_id"]), -1, "смена режима сбрасывает цель")
	check_eq(int(battle.defense_by_slot(1)["manual_target_id"]), -1, "смена режима сбрасывает ручной приказ")
	var same_mode := battle.set_defense_aim_mode(1, "nearest")
	check_true(bool(same_mode["ok"]) and not bool(same_mode["changed"]), "повторный выбор того же режима ничего не ломает")


# ---------------------------------------------------------------------------
# Алтарь и поражение
# ---------------------------------------------------------------------------

func test_altar_counts_as_active_and_targets_artem_in_zone():
	var battle := _make(
		{"kirill": 1},
		[
			{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000},
			{"id": 2, "kind": "altar", "origin": Vector2i(2, 0), "hp": 100000},
		],
		true, false
	)
	var unit_id := _deploy(battle, "kirill", Vector2i(5, 2))
	check_eq(battle.active_defense_count(), 0, "до включения защит нет")
	check_true(bool(battle.toggle_defense(2)["ok"]), "алтарь включается и занимает слот")
	check_true(bool(battle.toggle_defense(1)["ok"]), "пушка включается вторым слотом")
	check_eq(battle.active_defense_count(), 2, "алтарь считается в лимите двух")
	check_true(bool(battle.set_defense_aim_mode(2, "manual")["ok"]), "режим алтарю задать можно")
	battle.advance_ticks(100)
	check_eq(int(battle.defense_by_slot(2)["target_unit_id"]), unit_id, "алтарь с Артёмом ведёт цель в зоне 6")
	check_true(not battle.artem.is_empty() and bool(battle.artem["alive"]), "Артём появляется у алтаря")
	check_eq(_event_count(battle, "defense_fire", 1), 2, "пушка при этом работает по своему графику")
	check_eq(int(battle.unit_by_id(unit_id)["hp"]), 900 - 180, "в этом тесте Артём неподвижен (обнулена скорость), урон только от пушки")
	check_eq(int(battle.defense_by_slot(2)["arm_ticks_left"]), 0, "задержка алтаря истекает, как у всех")


func test_defeat_only_when_field_and_reserve_are_empty():
	var battle := _make(
		{"kirill": 2},
		[{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000}],
		true, false
	)
	var first_id := _deploy(battle, "kirill", Vector2i(5, 2))
	battle.toggle_defense(1)
	check_eq(battle.reserve["kirill"], 1, "в резерве остался один Кирилл")
	battle.advance_ticks(360)
	check_true(not bool(battle.unit_by_id(first_id)["alive"]), "первый Кирилл погиб под огнём пушки (10 × 90 урона)")
	check_eq(battle.reserve_total(), 1, "в резерве ещё есть воин")
	check_eq(battle.outcome, "ongoing", "пока в резерве есть воин, поражения нет")
	check_true(_has_event(battle, "unit_died", first_id), "событие гибели первого Кирилла")
	check_true(not _has_event(battle, "outcome"), "исхода боя ещё нет")
	check_eq(int(battle.building_by_id(1)["hp"]), int(battle.building_by_id(1)["max_hp"]), "пушка даже не поцарапана")
	var second_id := _deploy(battle, "kirill", Vector2i(5, 3))
	check_eq(battle.reserve_total(), 0, "резерв пуст")
	var guard := 0
	while battle.outcome == "ongoing" and guard < 600:
		battle.tick()
		guard += 1
	check_eq(battle.outcome, "defeat", "последний воин погиб, резерв пуст — поражение")
	check_eq(battle.reserve_total(), 0, "резерв действительно пуст")
	check_true(not bool(battle.unit_by_id(second_id)["alive"]), "второй Кирилл тоже погиб")
	check_true(_has_event(battle, "unit_died", second_id), "событие гибели второго Кирилла")
	check_true(_has_event(battle, "outcome", -1), "событие исхода есть")
	var outcome_events: Array = battle.events.filter(
		func(event: Dictionary) -> bool: return str(event.get("type", "")) == "outcome"
	)
	check_eq(outcome_events.size(), 1, "событие исхода ровно одно")
	if outcome_events.size() == 1:
		check_eq(str(outcome_events[0].get("outcome", "")), "defeat", "событие сообщает о поражении")
	check_eq(battle.active_defense_count(), 1, "пушка осталась активной")
	var frozen_ticks := battle.ticks
	var frozen_events := battle.events.size()
	battle.advance_ticks(20)
	check_eq(battle.ticks, frozen_ticks, "после поражения тики не идут")
	check_eq(battle.events.size(), frozen_events, "новых событий после поражения нет")
	check_eq(battle.outcome, "defeat", "исход не меняется")
	check_eq(str(battle.can_deploy("kirill", Vector2i(5, 4))["reason"]), "finished", "после поражения высадка невозможна")


func test_no_attacker_means_defeat_but_destroying_all_wins():
	# У атакующего с самого начала нет ни воинов на поле, ни резерва.
	var empty := _make({}, [
		{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 100000},
	], true, true)
	empty.tick()
	check_eq(empty.outcome, "defeat", "без воинов на поле и в резерве бой заканчивается поражением")
	var outcome_events: Array = empty.events.filter(
		func(event: Dictionary) -> bool: return str(event.get("type", "")) == "outcome"
	)
	check_eq(outcome_events.size(), 1, "событие исхода одно")
	if outcome_events.size() == 1:
		check_eq(str(outcome_events[0].get("outcome", "")), "defeat", "исход — поражение")

	# Победа важнее: все не-стены разрушены, даже если воинов не осталось.
	var win := _make({"kirill": 1}, [
		{"id": 1, "kind": "cannon", "origin": Vector2i(0, 0), "hp": 40},
	], true, false)
	var unit_id := _deploy(win, "kirill", Vector2i(3, 1))
	win.building_by_id(1)["hp"] = 40
	win.unit_by_id(unit_id)["hp"] = 40
	win.toggle_defense(1)
	win.advance_ticks(20)
	# Последнее не-стена разрушено, но и воинов не осталось: победа важнее.
	win.building_by_id(1)["hp"] = 0
	win.building_by_id(1)["alive"] = false
	win.unit_by_id(unit_id)["alive"] = false
	win.advance_ticks(1)
	check_eq(win.outcome, "victory", "если все не-стены разрушены, исход — победа даже при пустом резерве")
