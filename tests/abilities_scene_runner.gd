extends Node
## Раннер интеграционного теста этапа 5 в настоящей сцене боя: кнопки
## способностей с кругом перезарядки, Q, Пробел, панель защиты, способности
## пушки, крана и алтаря, Артём как герой защиты и возврат в деревню.

const SAVE_PATH := "res://tests/.tmp/integration_abilities.json"
const MAIN_SCENE := "res://scenes/main/main.tscn"

var failures: Array[String] = []
var checks := 0
var _finished := false
var scene: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · интеграционный тест способностей и Артёма (этап 5) ===")
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	check_true(state != null, "деревня создана")
	if state == null:
		await _finish()
		return
	state.resources = {"melnik": 100000, "badlight": 100000}
	var brewery_id := int(state.brewery()["id"])
	check_true(bool(state.upgrade_building(brewery_id)["ok"]), "Пивоварня улучшена до 2")
	for item in [
		["bar", Vector2i(24, 5)], ["cannon", Vector2i(10, 10)], ["crane", Vector2i(13, 10)],
		["altar", Vector2i(5, 10)], ["melnik_well", Vector2i(5, 25)],
	]:
		var placed := state.place_building(str(item[0]), item[1])
		check_true(bool(placed["ok"]), "постройка %s в %s: %s" % [str(item[0]), str(item[1]), str(placed.get("message", ""))])
	for kind in ["kirill", "kirill", "egor", "egor", "lev"]:
		var trained := state.train_unit(kind)
		check_true(bool(trained["ok"]), "найм %s: %s" % [kind, str(trained.get("message", ""))])
	check_eq(state.army, {"kirill": 2, "egor": 2, "lev": 1}, "в армии 2 Кирилла, 2 Егора и Лев")
	VillageService.save_now()
	var cannon_id := int(state.building_at(Vector2i(10, 10))["id"])
	var crane_id := int(state.building_at(Vector2i(13, 10))["id"])
	var altar_id := int(state.building_at(Vector2i(5, 10))["id"])
	var well_id := int(state.building_at(Vector2i(5, 25))["id"])
	var buildings_before := state.buildings.size()

	get_tree().change_scene_to_file(MAIN_SCENE)
	var main = await _wait_for_scene("Main")
	check_true(main != null, "сцена деревни загрузилась")
	if main == null:
		await _finish()
		return
	await _frames(2)
	main.hud._battle_button.pressed.emit()
	scene = await _wait_for_scene("Battle")
	check_true(scene != null, "кнопка «В бой» открыла бой")
	if scene == null:
		await _finish()
		return
	await _frames(2)
	scene.set_process(false)
	var battle: BattleState = BattleService.battle
	check_true(battle != null, "бой создан")
	if battle == null:
		await _finish()
		return
	var hud = scene.hud
	# Интеграция проверяет способности и Артёма; бойцы высаживаются вплотную
	# к защитам служебно, поэтому зона высадки у зданий здесь отключена.
	battle.deploy_buffer_radius = 0.0
	# Воины атакующего неподвижны (для точных проверок), скорость Артёма обычная.
	var slowed_balance: Dictionary = battle.balance.duplicate(true)
	for kind in ["kirill", "egor", "lev"]:
		slowed_balance["fighters"][kind]["speed_cells_per_second"] = 0.0
	battle.balance = slowed_balance
	for building_id in [well_id, cannon_id, crane_id, altar_id]:
		battle.building_by_id(building_id)["hp"] = 100000
		battle.building_by_id(building_id)["max_hp"] = 100000
	scene._process(0.0)

	# --- Исходное состояние способностей и защит ---
	check_eq(hud._attack_ability_buttons.size(), 3, "в HUD три кнопки способностей воинов")
	for kind in BattleState.TRAINABLE_KINDS:
		var button: Button = hud._attack_ability_buttons[kind]
		check_true(button.get_node_or_null("CooldownOverlay") != null, "у кнопки %s есть круг перезарядки" % kind)
		check_true(button.disabled, "без высаженных воинов кнопка %s недоступна" % kind)
	check_true(not (hud._attack_ability_buttons["kirill"] as Button).visible, "у обычного атакующего Кирилла нет кнопки способности")
	check_true((hud._attack_ability_buttons["egor"] as Button).visible, "кнопка Егора видна")
	check_true((hud._attack_ability_buttons["egor"] as Button).text.contains("Дальний залп"), "кнопка Егора названа по новой способности")
	check_true((hud._attack_ability_buttons["lev"] as Button).visible, "кнопка Льва видна")
	check_true((hud._attack_ability_buttons["lev"] as Button).text.contains("Разгон бочки"), "кнопка Льва названа по способности")
	check_eq(battle.active_defense_ids(), [cannon_id, crane_id], "в начале активны пушка и кран, алтарь выключен")
	check_true(not battle.artem.is_empty() and bool(battle.artem["alive"]), "Артём создан у алтаря, но пока бездействует")
	check_true(scene._artem_view != null and str(scene._artem_view.kind) == "artem", "у Артёма есть отдельный вид на поле")
	check_eq(hud._defense_ability_button.text, "Способность", "кнопка способности защиты ещё не привязана к сооружению")

	# --- Высадка трёх воинов для проверки их способностей ---
	_focus_camera(Vector2i(6, 26), 0.85)
	# Клетки разнесены, чтобы клик по воину не попадал в радиус соседнего.
	var deploy_cells := {"kirill": Vector2i(3, 24), "egor": Vector2i(3, 28), "lev": Vector2i(2, 26)}
	for kind in ["kirill", "egor", "lev"]:
		(hud._deploy_buttons[kind] as Button).pressed.emit()
		await _frames(1)
		check_eq(scene._deploy_kind, kind, "выбран тип %s для высадки" % kind)
		scene._handle_click(_screen_for_cell(deploy_cells[kind]), false)
	check_eq(battle.units.size(), 3, "высажены Кирилл, Егор и Лев")
	check_eq(state.army, {"kirill": 1, "egor": 1, "lev": 0}, "высаженные списаны из армии, резерв Кирилла и Егора остался")
	scene._process(0.0)
	var kirill_id := _first_unit_of_kind(battle, "kirill")
	var egor_id := _first_unit_of_kind(battle, "egor")
	var lev_id := _first_unit_of_kind(battle, "lev")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 900, "Кирилл на месте и полон сил")
	check_true((hud._attack_ability_buttons["kirill"] as Button).disabled, "у Кирилла нет доступной способности")
	for kind in ["egor", "lev"]:
		check_true(not (hud._attack_ability_buttons[kind] as Button).disabled, "после высадки кнопка %s доступна" % kind)
		check_true(bool((hud._attack_ability_buttons[kind] as Button).get("ability_ready")), "круг %s показывает готовность" % kind)

	# --- Без Пивоварни 2 способности закрыты, и кнопки, и Q это объясняют ---
	battle.attacker_brewery_level = 1
	scene._refresh_attack_ability_ui()
	for kind in ["egor", "lev"]:
		var locked_button: Button = hud._attack_ability_buttons[kind]
		check_true(locked_button.disabled, "%s: на Пивоварне 1 кнопка закрыта" % kind)
		check_true(locked_button.text.contains("Пивоварня 2"), "%s: кнопка показывает требуемый уровень" % kind)
		check_true(not bool(locked_button.get("ability_ready")), "%s: круг закрытой способности не горит" % kind)
	scene._unhandled_input(_key_event(KEY_Q))
	check_eq(hud._message_label.text, "Нет готовых способностей воинов", "Q не применяет закрытые способности и сообщает об этом")
	check_eq(int(battle.unit_by_id(egor_id)["long_shots_left"]), 0, "закрытый Дальний залп не заряжен")
	check_true(not bool(battle.unit_by_id(lev_id)["boost_ready"]), "закрытый Разгон бочки не заряжен")
	battle.attacker_brewery_level = 2
	scene._refresh_attack_ability_ui()
	for kind in ["egor", "lev"]:
		check_true(not (hud._attack_ability_buttons[kind] as Button).disabled, "%s: на Пивоварне 2 кнопка снова доступна" % kind)

	# --- Кнопка «Дальний залп» сразу активирует способность Егора ---
	(hud._attack_ability_buttons["egor"] as Button).pressed.emit()
	await _frames(1)
	check_eq(int(battle.unit_by_id(egor_id)["long_shots_left"]), 3, "кнопка сразу дала Егору три дальних выстрела")
	check_eq(int(battle.unit_by_id(egor_id)["ability_cooldown"]), 360, "перезарядка Дальнего залпа 18 секунд")
	check_eq(int(battle.unit_by_id(kirill_id)["ability_cooldown"]), 0, "у Кирилла нет способности и перезарядки")
	check_true(hud._message_label.text == "Способность: Дальний залп", "HUD подтвердил дальний залп")
	check_eq(scene._selected.size(), 0, "после кнопки способности отряд не выделяется")
	check_true(not bool((hud._attack_ability_buttons["egor"] as Button).get("armed")), "кнопка не ждёт дополнительного клика по воину")
	check_true((hud._attack_ability_buttons["egor"] as Button).disabled, "кнопка Егора ушла на перезарядку")
	check_approx(float((hud._attack_ability_buttons["egor"] as Button).get("cooldown_total")), 18.0, 0.01, "полный круг Егора — 18 секунд")

	# --- Клавиша Q пропускает Кирилла без способности и Егора на перезарядке, заряжая Льва ---
	scene._unhandled_input(_key_event(KEY_Q))
	check_true(bool(battle.unit_by_id(lev_id)["boost_ready"]), "Q сразу зарядил Льву следующий разгон")
	check_eq(int(battle.unit_by_id(lev_id)["ability_cooldown"]), 500, "перезарядка разгона 25 секунд")
	check_true(hud._message_label.text == "Способность: Разгон бочки", "HUD подтвердил разгон бочки")
	check_true((hud._attack_ability_buttons["lev"] as Button).disabled, "кнопка Льва ушла на перезарядку")
	# Повторный Q: готовых способностей нет.
	scene._unhandled_input(_key_event(KEY_Q))
	check_eq(hud._message_label.text, "Нет готовых способностей воинов", "HUD объясняет, почему Q ничего не выбрала")

	# --- Даём защитам 3 секунды заряда (и заодно идут перезарядки способностей) ---
	for index in range(14):
		scene._process(0.25)
	check_ge(battle.ticks, 60, "за 70 тиков защиты успели зарядиться")

	# --- Панель пушки и её способность ---
	_focus_camera(Vector2i(9, 10), 0.85)
	scene._process(0.0)
	scene._handle_click(_screen_for_cell(Vector2i(10, 10)), false)
	check_eq(scene._selected_defense_id, cannon_id, "клик по пушке открыл панель")
	check_eq(hud._defense_title.text, "Пивная пушка · ур. 1", "панель называет пушку")
	check_eq(hud._defense_ability_button.text, "Способность: Пенный залп", "кнопка способности пушки подписана из JSON")
	check_eq(hud._defense_ability_note.text, AbilityTexts.defense_hint(battle.balance, "cannon"), "подсказка способности пушки из JSON")
	check_true(not hud._defense_ability_button.disabled, "после 3 секунд заряда способность пушки доступна")
	hud._defense_ability_button.pressed.emit()
	await _frames(1)
	check_true(bool(battle.building_by_id(cannon_id)["salvo_ready"]), "кнопка панели зарядила следующий выстрел пушки")
	check_eq(int(battle.building_by_id(cannon_id)["ability_cooldown"]), 600, "перезарядка пенного залпа 30 секунд")
	check_true(hud._message_label.text == "Способность: Пенный залп", "HUD подтвердил пенный залп")
	check_true(hud._defense_ability_button.disabled, "кнопка способности пушки ушла на перезарядку")
	check_approx(float(hud._defense_ability_button.get("cooldown_left")), 30.0, 0.02, "на круге пушки 30 секунд")
	check_approx(float(hud._defense_ability_button.get("cooldown_total")), 30.0, 0.001, "полный круг пушки 30 секунд")
	var cannon_used_before := _event_count(battle, "ability_used", "defense_id", cannon_id)
	scene._unhandled_input(_key_event(KEY_SPACE))
	check_eq(scene._selected_defense_id, cannon_id, "Пробел не снимает выбранное сооружение")
	check_true(hud._message_label.text.begins_with("Способность перезаряжается"), "Пробел по перезаряженной способности объясняет отказ")
	check_eq(_event_count(battle, "ability_used", "defense_id", cannon_id), cannon_used_before, "повторная активация на перезарядке не прошла")
	check_true(bool(battle.building_by_id(cannon_id)["salvo_ready"]), "заряд залпа при этом не потерян")

	# --- Кран, «Полный напор», Пробел ---
	scene._handle_click(_screen_for_cell(Vector2i(13, 10)), false)
	check_eq(scene._selected_defense_id, crane_id, "клик по крану открыл его панель")
	check_eq(hud._defense_title.text, "Пивной кран · ур. 1", "панель называет кран")
	check_eq(hud._defense_ability_button.text, "Способность: Полный напор", "кнопка способности крана подписана из JSON")
	check_eq(hud._defense_ability_note.text, AbilityTexts.defense_hint(battle.balance, "crane"), "подсказка способности крана из JSON")
	scene._unhandled_input(_key_event(KEY_SPACE))
	check_eq(int(battle.building_by_id(crane_id)["pressure_ticks"]), 80, "Пробел включил полный напор на 80 тиков")
	check_eq(int(battle.building_by_id(crane_id)["ability_cooldown"]), 600, "перезарядка полного напора 30 секунд")
	check_true(hud._message_label.text == "Способность: Полный напор", "HUD подтвердил полный напор")
	check_true(hud._defense_ability_button.disabled, "кнопка способности крана ушла на перезарядку")

	# --- Алтарь: включаем вместо пушек и крана, проверяем Артёма ---
	scene._unhandled_input(_key_event(KEY_1))
	scene._unhandled_input(_key_event(KEY_2))
	scene._unhandled_input(_key_event(KEY_3))
	check_eq(battle.active_defense_ids(), [altar_id], "активен только алтарь")
	check_true(bool(battle.building_by_id(altar_id)["active"]), "алтарь включён клавишей 3")
	# Высаживаем оставшегося Кирилла рядом с алтарём для проверки Артёма.
	(hud._deploy_buttons["kirill"] as Button).pressed.emit()
	await _frames(1)
	check_eq(scene._deploy_kind, "kirill", "выбран последний Кирилл")
	scene._handle_click(_screen_for_cell(Vector2i(4, 11)), false)
	check_eq(int(battle.reserve["kirill"]), 0, "резерв Кирилла израсходован")
	var reserve_kirill := _first_unit_of_kind(battle, "kirill")
	# Его id — второй из двух Кириллов: берём последнего по id.
	var kirill_ids: Array[int] = []
	for raw_id in battle.units.keys():
		if str(battle.units[raw_id]["kind"]) == "kirill":
			kirill_ids.append(int(raw_id))
	kirill_ids.sort()
	if kirill_ids.size() >= 2:
		reserve_kirill = kirill_ids[1]
	check_eq(int(battle.unit_by_id(reserve_kirill)["hp"]), 900, "второй Кирилл высажен рядом с алтарём")
	check_true(scene._artem_view != null and bool(battle.artem["alive"]), "Артём на поле")
	# Алтарь заряжается 3 секунды, затем Артём подходит и бьёт с замахом 10 тиков.
	var hit_seen_at := -1
	var guard := 0
	while _event_count(battle, "artem_hit", "altar_id", altar_id) == 0 and guard < 200 and battle.outcome == "ongoing":
		scene._process(0.05)
		guard += 1
	check_eq(_event_count(battle, "artem_hit", "altar_id", altar_id) >= 1, true, "Артём догнал и ударил Кирилла (тик %d)" % battle.ticks)
	hit_seen_at = battle.ticks if _event_count(battle, "artem_hit", "altar_id", altar_id) >= 1 else -1
	check_true(hit_seen_at > 0, "удар Артёма зафиксирован во времени")
	check_eq(int(battle.unit_by_id(reserve_kirill)["hp"]), 900 - 220, "удар Артёма нанёс 220 урона")
	check_true(scene._artem_view != null and int(scene._artem_view.hp) > 0, "вид Артёма обновил здоровье")
	check_vec(scene._artem_view.position, IsoMath.flat_to_world(battle.artem["pos"], battle.grid_size, battle.tile_size), 0.01, "вид Артёма стоит в его клетке")
	# Выбираем алтарь (панель) и применяем «Удар о землю» Пробелом.
	scene._handle_click(_screen_for_cell(Vector2i(5, 10)), false)
	check_eq(scene._selected_defense_id, altar_id, "клик по алтарю открыл его панель")
	check_eq(hud._defense_title.text, "Алтарь Артёма · ур. 1", "панель называет алтарь")
	check_eq(hud._defense_ability_button.text, "Способность: Удар о землю", "кнопка способности алтаря подписана из JSON")
	check_eq(hud._defense_ability_note.text, AbilityTexts.defense_hint(battle.balance, "altar"), "подсказка способности алтаря из JSON")
	check_true(not hud._defense_ability_button.disabled, "способность алтаря доступна")
	var hp_before_slam := int(battle.unit_by_id(reserve_kirill)["hp"])
	scene._unhandled_input(_key_event(KEY_SPACE))
	check_true(hud._message_label.text == "Способность: Удар о землю", "HUD подтвердил удар о землю")
	check_eq(int(battle.building_by_id(altar_id)["ability_cooldown"]), 500, "перезарядка удара о землю 25 секунд")
	check_true(hud._defense_ability_button.disabled, "кнопка способности алтаря ушла на перезарядку")
	var slam_event := _first_event(battle, "artem_slam")
	check_approx(float(slam_event.get("radius", 0.0)), 2.0, 0.001, "радиус удара о землю 2")
	check_true((slam_event.get("hit_units", []) as Array).has(reserve_kirill), "Кирилл рядом с Артёмом попал под удар")
	check_eq(int(battle.unit_by_id(reserve_kirill)["hp"]), hp_before_slam - 150, "удар о землю нанёс 150 урона")
	check_eq(int(battle.unit_by_id(reserve_kirill)["stun_ticks"]), 20, "Кирилл оглушён на 20 тиков")
	check_true(bool(battle.unit_by_id(reserve_kirill)["alive"]), "Кирилл пережил удар")
	# В бою остался живой Егор в резерве, поэтому бой не окончен.
	check_eq(battle.reserve_total(), 1, "в резерве остался Егор")
	check_eq(battle.outcome, "ongoing", "бой продолжается")

	# --- Артём в атаке: отдельная кнопка героя, высадка без траты армии и способность ---
	check_true(battle.attacker_artem_available, "при Алтаре Артём доступен в атаке")
	check_true(battle.attacker_artem_pending(), "до высадки Артём ожидает приказа")
	check_true(hud._hero_deploy_button.visible, "в панели высадки есть отдельная кнопка Артёма")
	check_true(not (hud._hero_deploy_button as Button).disabled, "кнопка Артёма доступна при Алтаре")
	check_true((hud._hero_deploy_button as Button).text.contains("Артём"), "кнопка героя подписана «Артём»")
	check_true((hud._hero_deploy_button as Button).text.contains("×1"), "кнопка героя показывает одного Артёма")
	check_true(hud._hero_ability_button.visible, "кнопка способности героя видна при Алтаре")
	check_true((hud._hero_ability_button as Button).disabled, "до высадки способность Артёма недоступна")
	var before_hero_army: Dictionary = state.army.duplicate(true)
	var before_hero_reserve: Dictionary = battle.reserve.duplicate(true)
	var before_hero_units := battle.units.size()
	(hud._hero_deploy_button as Button).pressed.emit()
	await _frames(1)
	check_eq(scene._deploy_kind, "artem", "кнопка героя выбрала тип высадки artem")
	var artem_outer_cell := Vector2i(3, 30)
	var artem_outer_screen: Vector2 = scene.camera.world_to_screen(
		IsoMath.cell_to_world(artem_outer_cell, battle.grid_size, battle.tile_size)
	)
	scene._handle_click(artem_outer_screen, false)
	check_true(battle.attacker_artem_deployed, "Артём высажен на допустимую клетку")
	var attacker_artem_id := _first_unit_of_kind(battle, "artem")
	check_true(attacker_artem_id != -1, "в units боя появился Артём-атакующий")
	check_eq(battle.units.size(), before_hero_units + 1, "на поле прибавился один боец")
	check_eq(state.army, before_hero_army, "армия деревни не изменилась от высадки героя")
	check_eq(battle.reserve, before_hero_reserve, "резерв обычных воинов не изменился")
	check_eq(scene._deploy_kind, "", "после высадки Артёма режим высадки сброшен")
	check_true((hud._hero_deploy_button as Button).disabled, "кнопка высадки героя заблокирована после высадки")
	scene._process(0.0)
	check_true(not (hud._hero_ability_button as Button).disabled, "после высадки «Удар о землю» доступен")
	check_true(bool((hud._hero_ability_button as Button).get("ability_ready")), "круг способности Артёма показывает готовность")
	(hud._hero_ability_button as Button).pressed.emit()
	await _frames(1)
	check_eq(int(battle.unit_by_id(attacker_artem_id).get("ability_cooldown", 0)), 500, "удар героя ушёл на перезарядку 25 секунд")
	check_eq(hud._message_label.text, "Способность: Удар о землю", "HUD подтвердил удар о землю атакующего Артёма")
	check_true((hud._hero_ability_button as Button).disabled, "кнопка способности героя заблокирована на перезарядке")
	var hero_slam_event := false
	for event in battle.events:
		if (
			str(event.get("type", "")) == "ability_used"
			and str(event.get("side", "")) == "attacker"
			and str(event.get("kind", "")) == "artem"
			and str(event.get("ability", "")) == "ground_slam"
		):
			hero_slam_event = true
	check_true(hero_slam_event, "событие способности атакующего Артёма записано в бой")

	# --- Выход в деревню ---
	var exit_button := hud.find_child("ExitBattleButton", true, false) as Button
	check_true(exit_button != null, "в бою есть кнопка «В деревню»")
	if exit_button != null:
		exit_button.pressed.emit()
		var main_after = await _wait_for_scene("Main")
		check_true(main_after != null, "кнопка вернула в деревню")
		if main_after != null:
			await _frames(2)
			check_true(BattleService.battle == null, "после выхода бой сброшен")
			check_eq(state.buildings.size(), buildings_before, "все постройки деревни целы")
			check_eq(state.army, {"kirill": 0, "egor": 1, "lev": 0}, "высаженные воины израсходованы, невысаженный Егор остался")
			var saved := SaveStore.read_json(SAVE_PATH)
			check_true(bool(saved["ok"]), "сохранение после боя читается")
			if bool(saved["ok"]):
				check_eq(int(saved["data"]["army"]["kirill"]), 0, "в файле Кириллы израсходованы")
				check_eq(int(saved["data"]["army"]["egor"]), 1, "в файле остался один Егор")
				check_eq(int(saved["data"]["army"]["lev"]), 0, "в файле Лев израсходован")
				check_eq((saved["data"]["buildings"] as Array).size(), buildings_before, "в файле все постройки деревни")
	await _finish()


# ---------------------------------------------------------------------------
# Вспомогательные методы
# ---------------------------------------------------------------------------

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _wait_for_scene(expected_name: String, max_frames: int = 900) -> Node:
	for index in range(max_frames):
		await get_tree().process_frame
		var current := get_tree().current_scene
		if current != null and current.name == expected_name:
			return current
	return null


func _focus_camera(cell: Vector2i, zoom_value: float) -> void:
	if scene == null:
		return
	scene.camera.zoom = Vector2.ONE * zoom_value
	scene.camera.position = IsoMath.cell_to_world(cell, scene.grid_size, scene.tile_size)
	scene.camera.clamp_to_bounds()
	scene._process(0.0)


func _screen_for_cell(cell: Vector2i) -> Vector2:
	return scene.camera.world_to_screen(IsoMath.cell_to_world(cell, scene.grid_size, scene.tile_size))


func _screen_for_unit(unit_id: int) -> Vector2:
	var battle: BattleState = BattleService.battle
	return scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(unit_id)["pos"], battle.grid_size, battle.tile_size)
	)


func _first_unit_of_kind(battle: BattleState, kind: String) -> int:
	var ids := battle.units.keys()
	ids.sort()
	for unit_id in ids:
		if bool(battle.units[unit_id]["alive"]) and str(battle.units[unit_id]["kind"]) == kind:
			return int(unit_id)
	return -1


func _event_count(battle: BattleState, event_type: String, key: String = "", key_value: int = -1) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) != event_type:
			continue
		if key != "" and int(event.get(key, -1)) != key_value:
			continue
		count += 1
	return count


func _first_event(battle: BattleState, event_type: String) -> Dictionary:
	for event in battle.events:
		if str(event.get("type", "")) == event_type:
			return event
	return {}


func _key_event(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _finish() -> void:
	if _finished:
		return
	_finished = true
	print("\nИТОГ: проверок %d, провалено %d" % [checks, failures.size()])
	for failure in failures:
		print("  [FAIL] %s" % failure)
	if failures.is_empty():
		print("ALL STAGE 5 ABILITIES INTEGRATION CHECKS PASSED.")
	if FileAccess.file_exists(SaveStore.absolute_path(SAVE_PATH)):
		SaveStore.delete_all(SAVE_PATH)
	await _frames(1)
	get_tree().quit(1 if failures.size() > 0 else 0)


# ---------------------------------------------------------------------------
# Проверки
# ---------------------------------------------------------------------------

func check_true(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	checks += 1
	if actual != expected:
		failures.append("%s: ожидалось «%s», получено «%s»" % [
			message if message != "" else "равенство", str(expected), str(actual)
		])


func check_approx(actual: float, expected: float, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if absf(actual - expected) > eps:
		failures.append("%s: ожидалось %.4f, получено %.4f" % [
			message if message != "" else "приближённое равенство", expected, actual
		])


func check_vec(actual: Vector2, expected: Vector2, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if actual.distance_to(expected) > eps:
		failures.append("%s: ожидалось %s, получено %s" % [
			message if message != "" else "вектор", str(expected), str(actual)
		])


func check_ge(actual: int, expected: int, message: String = "") -> void:
	checks += 1
	if actual < expected:
		failures.append("%s: ожидалось не меньше %d, получено %d" % [
			message if message != "" else "не меньше", expected, actual
		])
