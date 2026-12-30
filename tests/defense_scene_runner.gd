extends Node
## Раннер интеграционного теста этапа 4: настоящие сцены деревни и боя.
## Проверяет сводку и панель защиты, лимит двух активных, клавиши 1–5,
## три режима прицеливания, ручное наведение кликом, огонь крана и пушек,
## гибель воинов, поражение при пустом резерве и возврат в деревню.

const SAVE_PATH := "res://tests/.tmp/integration_defense.json"
const MAIN_SCENE := "res://scenes/main/main.tscn"
const BATTLE_SCENE := "res://scenes/battle/battle.tscn"

var failures: Array[String] = []
var checks := 0
var _finished := false


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · интеграционный тест защиты (этап 4) ===")
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	check_true(state != null, "деревня создана")
	if state == null:
		await _finish()
		return

	# Деревня: Пивоварня 2, Бар, две пушки, два крана, алтарь; армия 2 Кирилла + 2 Егора.
	state.resources = {"melnik": 100000, "badlight": 100000}
	var brewery_id := int(state.brewery()["id"])
	check_true(bool(state.upgrade_building(brewery_id)["ok"]), "Пивоварня улучшена до 2")
	for item in [
		["bar", Vector2i(24, 5)], ["cannon", Vector2i(5, 20)], ["cannon", Vector2i(7, 20)],
		["crane", Vector2i(9, 20)], ["crane", Vector2i(11, 20)], ["altar", Vector2i(13, 20)],
	]:
		var placed := state.place_building(str(item[0]), item[1])
		check_true(bool(placed["ok"]), "постройка %s в %s: %s" % [str(item[0]), str(item[1]), str(placed.get("message", ""))])
	for kind in ["kirill", "kirill", "egor", "egor"]:
		var trained := state.train_unit(kind)
		check_true(bool(trained["ok"]), "найм %s: %s" % [kind, str(trained.get("message", ""))])
	check_eq(state.army, {"kirill": 2, "egor": 2, "lev": 0}, "в армии два Кирилла и два Егора")
	check_eq(state.buildings.size(), 7, "в деревне семь построек")
	VillageService.save_now()
	check_true(VillageService.last_save_ok, "подготовленная деревня сохранена")

	var cannon1_id := int(state.building_at(Vector2i(5, 20))["id"])
	var cannon2_id := int(state.building_at(Vector2i(7, 20))["id"])
	var crane1_id := int(state.building_at(Vector2i(9, 20))["id"])
	var crane2_id := int(state.building_at(Vector2i(11, 20))["id"])
	var altar_id := int(state.building_at(Vector2i(13, 20))["id"])
	var buildings_before := state.buildings.size()

	# Деревня → бой по настоящей кнопке «В бой».
	get_tree().change_scene_to_file(MAIN_SCENE)
	var main = await _wait_for_scene("Main")
	check_true(main != null, "сцена деревни загрузилась")
	if main == null:
		await _finish()
		return
	await _frames(2)
	main.hud._battle_button.pressed.emit()
	var battle_scene = await _wait_for_scene("Battle")
	check_true(battle_scene != null, "кнопка «В бой» открыла бой")
	if battle_scene == null:
		await _finish()
		return
	await _frames(2)
	battle_scene.set_process(false)
	var battle: BattleState = BattleService.battle
	check_true(battle != null, "текущий бой создан")
	if battle == null:
		await _finish()
		return
	var hud = battle_scene.hud
	# Интеграция проверяет защиту; воины ставятся вплотную к её орудиям служебно.
	battle.deploy_buffer_radius = 0.0

	# Воины стоят на месте (только скорость в копии баланса — для точных проверок),
	# а защитные сооружения получают огромный запас здоровья, чтобы пережить обстрел.
	var stationary: Dictionary = battle.balance.duplicate(true)
	for kind in ["kirill", "egor", "lev"]:
		stationary["fighters"][kind]["speed_cells_per_second"] = 0.0
	battle.balance = stationary
	for defense_id in [cannon1_id, cannon2_id, crane1_id, crane2_id, altar_id]:
		battle.building_by_id(defense_id)["hp"] = 100000
		battle.building_by_id(defense_id)["max_hp"] = 100000
	battle_scene._process(0.0)

	# --- Исходная картина защит ---
	var defense_ids: Array[int] = battle.defense_ids()
	check_eq(defense_ids, [cannon1_id, cannon2_id, crane1_id, crane2_id, altar_id], "пять защит получили слоты 1–5 по порядку постройки")
	check_eq(battle.active_defense_ids(), [cannon1_id, cannon2_id], "в тренировке сразу включены первые две пушки")
	check_eq(battle.active_defense_count(), 2, "активных защит две")
	check_true(bool(battle.building_by_id(cannon1_id)["active"]), "пушка 1 активна")
	check_true(bool(battle.building_by_id(cannon2_id)["active"]), "пушка 2 активна")
	check_true(not bool(battle.building_by_id(crane1_id)["active"]), "кран 1 выключен")
	check_true(not bool(battle.building_by_id(crane2_id)["active"]), "кран 2 выключен")
	check_true(not bool(battle.building_by_id(altar_id)["active"]), "алтарь выключен")
	check_true(hud._defense_summary_panel.visible, "сводка защиты видна в бою")
	check_eq(
		hud._defense_summary_label.text,
		"ЗАЩИТА 2 / 2  ·  1 Пивная пушка ВКЛ  ·  2 Пивная пушка ВКЛ  ·  3 Пивной кран выкл  ·  4 Пивной кран выкл  ·  5 Алтарь Артёма выкл",
		"сводка перечисляет слоты и состояния защит"
	)
	check_true(not hud._defense_panel.visible, "панель защиты скрыта, пока сооружение не выбрано")
	var badge_texts: Array[String] = []
	for label_node in hud.find_children("*", "Label", true, false):
		badge_texts.append((label_node as Label).text)
	check_true(("\n".join(badge_texts)).contains("Атака и защита"), "бейдж сообщает, что защита работает")
	check_true(("\n".join(badge_texts)).contains("1–5 — вкл/выкл защиту"), "подсказка внизу объясняет переключение защит")

	var cannon1_view = battle_scene._building_views.get(cannon1_id)
	var crane1_view = battle_scene._building_views.get(crane1_id)
	var crane2_view = battle_scene._building_views.get(crane2_id)
	var altar_view = battle_scene._building_views.get(altar_id)
	check_true(cannon1_view != null and crane1_view != null and crane2_view != null and altar_view != null, "у защит есть виды")
	if cannon1_view != null and crane1_view != null:
		check_eq(int(cannon1_view.get("slot_number")), 1, "на пушке 1 висит номер слота 1")
		check_true(bool(cannon1_view.get("slot_active")), "номер активной пушки подсвечен")
		check_true(cannon1_view.modulate.r > 0.95, "активная пушка не затемнена")
		check_eq(int(crane1_view.get("slot_number")), 3, "на кране 1 висит номер слота 3")
		check_true(not bool(crane1_view.get("slot_active")), "номер выключенного крана не подсвечен")
		check_true(crane1_view.modulate.r < 0.9, "выключенный кран затемнён")
	if altar_view != null:
		check_eq(int(altar_view.get("slot_number")), 5, "на алтаре висит номер слота 5")
		check_true(altar_view.modulate.r < 0.9, "выключенный алтарь затемнён")
	var health_check: int = int(battle.building_by_id(cannon1_id)["max_hp"])
	check_eq(health_check, 100000, "тестовый запас здоровья защиты")

	# --- Клик по крану открывает панель защиты ---
	var crane1_cell := Vector2i(9, 20)
	var crane1_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(crane1_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(crane1_screen, false)
	check_eq(battle_scene._selected_defense_id, crane1_id, "клик по крану выбрал защиту")
	check_true(hud._defense_panel.visible, "панель управления защитой открыта")
	check_eq(hud.get_defense_panel_id(), crane1_id, "HUD знает id выбранной защиты")
	check_true(hud._defense_title.text == "Пивной кран · ур. 1", "панель называет кран и его уровень")
	check_true(hud._defense_overline.text.contains("СЛОТ 3"), "панель показывает номер слота")
	check_eq(hud._defense_status.text, "Выключено — нажмите «Включить» или клавишу слота", "панель сообщает, что кран выключен")
	check_eq(hud._defense_toggle.text, "Включить", "кнопка предлагает включить")
	check_eq(hud._defense_mode, "nearest", "в панели выбран режим «Ближайший»")
	check_true(hud._defense_mode_buttons.has("manual") and hud._defense_mode_buttons.has("nearest") and hud._defense_mode_buttons.has("until_end"), "в панели три кнопки режимов")
	check_true(bool(crane1_view.get("selected")), "выбранный кран обведён кольцом")
	check_true(battle_scene.markers._range_active, "показан радиус выбранной защиты")
	check_approx(float(battle_scene.markers._range_radius), 6.0, 0.001, "радиус крана 6 клеток")
	check_vec(battle_scene.markers._range_center, battle.defense_center(battle.building_by_id(crane1_id)), 0.001, "радиус нарисован вокруг крана")
	check_eq(battle_scene._selected.size(), 0, "выбор защиты не выбирает воинов")
	check_eq(hud._selection_label.text, "Выбрано: 0", "счётчик выбранных воинов не изменился")

	# --- Три режима через кнопки панели ---
	(hud._defense_mode_buttons["manual"] as Button).pressed.emit()
	await _frames(1)
	check_eq(str(battle.building_by_id(crane1_id)["aim_mode"]), "manual", "кнопка «Ручной» включила ручной режим")
	check_eq(hud._defense_mode, "manual", "панель подсветила ручной режим")
	check_true(hud._defense_hint.text.begins_with("Кликните по воину"), "подсказка ручного режима объясняет клик по воину")
	(hud._defense_mode_buttons["until_end"] as Button).pressed.emit()
	await _frames(1)
	check_eq(str(battle.building_by_id(crane1_id)["aim_mode"]), "until_end", "кнопка «До конца» включила свой режим")
	check_true(hud._defense_hint.text.begins_with("Держит одну цель"), "подсказка режима «До конца»")
	(hud._defense_mode_buttons["nearest"] as Button).pressed.emit()
	await _frames(1)
	check_eq(str(battle.building_by_id(crane1_id)["aim_mode"]), "nearest", "кнопка «Ближайший» включила авторежим")
	check_true(hud._defense_hint.text.begins_with("Всегда бьёт ближайшего"), "подсказка режима «Ближайший»")
	(hud._defense_mode_buttons["manual"] as Button).pressed.emit()
	await _frames(1)
	check_eq(str(battle.building_by_id(crane1_id)["aim_mode"]), "manual", "для ручного наведения снова выбран ручной режим")

	# --- Лимит: третья защита не включается, пока активны две ---
	hud._defense_toggle.pressed.emit()
	check_eq(hud._message_label.text, "Одновременно можно включить не более 2 сооружений", "попытка включить третий кран упирается в лимит")
	check_true(not bool(battle.building_by_id(crane1_id)["active"]), "третий кран остался выключенным")
	check_eq(battle.active_defense_count(), 2, "активных по-прежнему две")
	check_true(hud._defense_summary_label.text.begins_with("ЗАЩИТА 2 / 2"), "сводка показывает лимит 2 / 2")
	check_true(not bool(crane1_view.get("slot_active")), "номер крана остался неактивным")
	check_eq(hud._defense_status.text, "Выключено — нажмите «Включить» или клавишу слота", "панель не изменила состояние")

	# --- Клавиша 1 выключает активную пушку, затем панель включает кран ---
	battle_scene._unhandled_input(_key_event(KEY_1))
	check_true(not bool(battle.building_by_id(cannon1_id)["active"]), "клавиша 1 выключила первую пушку")
	check_eq(battle.active_defense_count(), 1, "осталась одна активная защита")
	check_true(hud._defense_summary_label.text.begins_with("ЗАЩИТА 1 / 2"), "сводка обновилась после клавиши 1")
	check_true(hud._defense_summary_label.text.contains("1 Пивная пушка выкл"), "в сводке пушка 1 стала выключенной")
	check_true(hud._defense_summary_label.text.contains("3 Пивной кран выкл"), "кран 3 всё ещё выключен")
	check_eq(hud._message_label.text, "Выключено: Пивная пушка", "HUD сообщает о выключении")
	check_true(not bool(cannon1_view.get("slot_active")), "номер пушки 1 перестал быть активным")
	check_true(cannon1_view.modulate.r < 0.9, "выключенная пушка затемнена")
	check_eq(battle_scene._selected_defense_id, crane1_id, "клавиша 1 не сбивает выбранный кран")
	hud._defense_toggle.pressed.emit()
	check_true(bool(battle.building_by_id(crane1_id)["active"]), "теперь панель включает кран")
	check_eq(int(battle.building_by_id(crane1_id)["arm_ticks_left"]), 60, "включённый кран получает 3 секунды подготовки")
	check_eq(battle.active_defense_count(), 2, "снова активны две защиты")
	check_eq(hud._message_label.text, "Включено: Пивной кран · стрельба через 3,0 с", "сообщение о включении с задержкой")
	check_true(hud._defense_summary_label.text.begins_with("ЗАЩИТА 2 / 2"), "сводка снова 2 / 2")
	check_true(hud._defense_status.text.begins_with("Включено · стрельба через 3,0 с"), "панель показывает заряд 3,0 с")
	check_eq(hud._defense_toggle.text, "Выключить", "кнопка предлагает выключить")
	check_true(bool(crane1_view.get("slot_active")), "номер крана подсвечен")
	check_true(crane1_view.modulate.r > 0.95, "активный кран больше не затемнён")

	# --- Клавиши 2–5 и лимит ---
	battle_scene._unhandled_input(_key_event(KEY_4))
	check_eq(hud._message_label.text, "Одновременно можно включить не более 2 сооружений", "клавиша 4 упирается в лимит")
	check_true(not bool(battle.building_by_id(crane2_id)["active"]), "второй кран не включён при двух активных")
	battle_scene._unhandled_input(_key_event(KEY_2))
	check_true(not bool(battle.building_by_id(cannon2_id)["active"]), "клавиша 2 выключила вторую пушку")
	check_eq(battle.active_defense_ids(), [crane1_id], "активен только кран 1")
	battle_scene._unhandled_input(_key_event(KEY_4))
	check_true(bool(battle.building_by_id(crane2_id)["active"]), "клавиша 4 включила второй кран")
	check_eq(int(battle.building_by_id(crane2_id)["arm_ticks_left"]), 60, "второй кран тоже заряжается 3 секунды")
	check_eq(battle.active_defense_ids(), [crane1_id, crane2_id], "активны оба крана")
	battle_scene._unhandled_input(_key_event(KEY_1))
	check_eq(hud._message_label.text, "Одновременно можно включить не более 2 сооружений", "клавиша 1 теперь тоже упирается в лимит")
	check_true(not bool(battle.building_by_id(cannon1_id)["active"]), "первая пушка осталась выключенной")
	check_eq(battle.active_defense_count(), 2, "лимит соблюдён и клавишами")

	# --- Высадка двух воинов ---
	(hud._deploy_buttons["kirill"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "kirill", "выбран Кирилл для высадки")
	check_eq(battle_scene._selected_defense_id, -1, "выбор типа высадки закрывает панель защиты")
	check_true(not hud._defense_panel.visible, "панель защиты скрыта")
	check_true(not battle_scene.markers._range_active, "радиус защиты убран")
	var kirill_cell := Vector2i(4, 20)
	var kirill_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(kirill_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(kirill_screen, false)
	check_eq(battle.units.size(), 1, "Кирилл высажен")
	var kirill_id := _first_unit_of_kind(battle, "kirill")
	check_eq(int(state.army["kirill"]), 1, "Кирилл списан из армии")
	(hud._deploy_buttons["egor"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "egor", "выбран Егор для высадки")
	var egor_cell := Vector2i(4, 22)
	var egor_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(egor_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(egor_screen, false)
	check_eq(battle.units.size(), 2, "Егор высажен")
	var egor_id := _first_unit_of_kind(battle, "egor")
	check_eq(int(state.army["egor"]), 1, "Егор списан из армии")
	battle_scene._process(0.0)
	check_eq(battle_scene._unit_views.size(), 2, "у обоих воинов есть виды")
	# Снимаем режим высадки повторным нажатием кнопки типа.
	(hud._deploy_buttons["egor"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "", "повторное нажатие сняло тип высадки")

	# --- Ручное наведение: выбрать кран, затем кликнуть по воину ---
	battle_scene._handle_click(crane1_screen, false)
	check_eq(battle_scene._selected_defense_id, crane1_id, "кран снова выбран для ручного наведения")
	check_true(hud._defense_panel.visible, "панель крана открыта")
	check_eq(hud._defense_mode, "manual", "кран сохранил ручной режим")
	check_true(hud._defense_status.text.begins_with("Включено · стрельба через 3,0 с"), "кран активен и ещё заряжается")
	var kirill_screen_now: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(kirill_id)["pos"], battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(kirill_screen_now, false)
	check_eq(int(battle.building_by_id(crane1_id)["manual_target_id"]), kirill_id, "клик по Кириллу назначил его целью крана")
	check_eq(int(battle.building_by_id(crane1_id)["target_unit_id"]), kirill_id, "кран сразу взял назначенного Кирилла")
	check_eq(hud._message_label.text, "Цель защиты: Кирилл", "HUD подтвердил выбор цели защиты")
	check_eq(hud._defense_target.text, "Цель: Кирилл · ручной приказ", "панель показывает ручную цель")
	check_eq(battle_scene._selected_defense_id, crane1_id, "кран остаётся выбранным после наведения")
	check_eq(battle_scene._selected.size(), 0, "клик по воину в ручном режиме не выбирает отряд")
	var egor_screen_now: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(egor_id)["pos"], battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(egor_screen_now, false)
	check_eq(int(battle.building_by_id(crane1_id)["manual_target_id"]), egor_id, "повторный клик переназначил цель на Егора")
	check_eq(hud._message_label.text, "Цель защиты: Егор", "HUD подтвердил новую цель")
	check_eq(hud._defense_target.text, "Цель: Егор · ручной приказ", "панель обновила ручную цель")
	(hud._defense_mode_buttons["nearest"] as Button).pressed.emit()
	await _frames(1)
	check_eq(str(battle.building_by_id(crane1_id)["aim_mode"]), "nearest", "возврат к режиму «Ближайший»")
	check_eq(int(battle.building_by_id(crane1_id)["manual_target_id"]), -1, "смена режима сняла ручной приказ")
	check_eq(int(battle.building_by_id(crane1_id)["target_unit_id"]), -1, "смена режима сбросила цель до следующего тика")
	battle_scene._unhandled_input(_key_event(KEY_ESCAPE))
	check_eq(battle_scene._selected_defense_id, -1, "Esc снял выбор защиты")
	check_true(not hud._defense_panel.visible, "Esc закрыл панель защиты")
	check_true(not battle_scene.markers._range_active, "Esc убрал радиус защиты")

	# --- Огонь крана: 3 секунды заряда, затем 2 урона каждый тик по одной цели ---
	var ticks_start := battle.ticks
	for index in range(14):
		battle_scene._process(0.25)   # 14 × 5 = 70 тиков
	check_eq(battle.ticks, ticks_start + 70, "за 14 вызовов прошло 70 тиков")
	check_eq(_event_count_for(battle, "defense_spray", crane1_id), 11, "кран 1 стрелял 11 тиков после 60-тикового заряда")
	check_eq(_event_count_for(battle, "defense_spray", crane2_id), 0, "второй кран не достаёт до воинов (дальше 6 клеток)")
	check_eq(int(battle.unit_by_id(kirill_id)["hp"]), 900 - 22, "Кирилл получил 2 × 11 = 22 урона от крана")
	check_eq(int(battle.unit_by_id(egor_id)["hp"]), 350, "Егор, хотя и в радиусе, не выбран целью крана")
	check_eq(int(battle.building_by_id(crane2_id)["target_unit_id"]), -1, "второй кран не держит цель вне радиуса")
	check_true(int(battle_scene.effects.sprays_spawned) == 11, "сцена показала 11 струй крана")
	check_eq(int(battle_scene.effects.cannon_shots_spawned), 0, "пушки пока выключены — снарядов нет")
	check_true(not battle_scene._finished, "бой продолжается")
	check_true(not hud.is_result_visible(), "оверлей результата ещё не показан")

	# --- Переключаем активные защиты на две пушки и добиваем первый отряд ---
	battle_scene._unhandled_input(_key_event(KEY_3))
	check_true(not bool(battle.building_by_id(crane1_id)["active"]), "клавиша 3 выключила первый кран")
	battle_scene._unhandled_input(_key_event(KEY_1))
	check_true(bool(battle.building_by_id(cannon1_id)["active"]), "клавиша 1 включила первую пушку")
	battle_scene._unhandled_input(_key_event(KEY_4))
	check_true(not bool(battle.building_by_id(crane2_id)["active"]), "клавиша 4 выключила второй кран")
	battle_scene._unhandled_input(_key_event(KEY_2))
	check_true(bool(battle.building_by_id(cannon2_id)["active"]), "клавиша 2 включила вторую пушку")
	check_eq(battle.active_defense_ids(), [cannon1_id, cannon2_id], "снова активны две пушки")
	check_eq(hud._message_label.text, "Включено: Пивная пушка · стрельба через 3,0 с", "HUD сообщает о включении пушки")
	var guard := 0
	while _alive_unit_count(battle) > 0 and guard < 500:
		battle_scene._process(0.25)
		guard += 1
	check_eq(_alive_unit_count(battle), 0, "обе пушки убили обоих высаженных воинов")
	check_true(guard < 500, "первый отряд погиб без зависания")
	check_eq(battle.reserve_total(), 2, "в резерве осталось ещё двое воинов")
	check_eq(battle.outcome, "ongoing", "пока в резерве есть воины, поражения нет")
	check_eq(battle_scene._unit_views.size(), 0, "виды погибших воинов убраны с поля")
	check_true(not hud.is_result_visible(), "оверлей поражения ещё не показан")
	check_true(not _has_outcome_event(battle), "события исхода ещё нет")
	check_true(int(battle_scene.effects.cannon_shots_spawned) > 0, "сцена показала снаряды пушек")
	check_eq(sum_event_type(battle, "defense_fire"), int(battle_scene.effects.cannon_shots_spawned), "каждый выстрел пушки дал эффект снаряда")
	check_true(not battle_scene._finished, "бой всё ещё идёт")

	# --- Высаживаем остаток резерва; после его гибели — поражение ---
	var kirill_cell2 := Vector2i(4, 21)
	(hud._deploy_buttons["kirill"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "kirill", "снова выбран Кирилл")
	var kirill_screen2: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(kirill_cell2, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(kirill_screen2, false)
	check_eq(int(battle.reserve["kirill"]), 0, "последний Кирилл высажен")
	check_eq(battle_scene._deploy_kind, "", "резерв Кирилла пуст — режим высадки сброшен")
	var egor_cell2 := Vector2i(4, 23)
	(hud._deploy_buttons["egor"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "egor", "снова выбран Егор")
	var egor_screen2: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(egor_cell2, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(egor_screen2, false)
	check_eq(int(battle.reserve["egor"]), 0, "последний Егор высажен")
	check_eq(battle.reserve_total(), 0, "резерв полностью пуст")
	check_eq(_alive_unit_count(battle), 2, "на поле снова два воина")
	var finish_guard := 0
	while _alive_unit_count(battle) > 0 and finish_guard < 800:
		battle_scene._process(0.25)
		finish_guard += 1
	check_eq(_alive_unit_count(battle), 0, "последние Кирилл и Егор погибли под огнём пушек")
	# У атакующей деревни есть Алтарь, поэтому обычный резерв исчерпан, но
	# Артём ещё не высажен — бой не может закончиться поражением.
	check_true(battle.attacker_artem_pending(), "Артём атаки доступен, но ещё не высажен")
	check_eq(battle.outcome, "ongoing", "пока Артём не высажен, поражение не наступает")
	(hud._hero_deploy_button as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "artem", "кнопка героя выбрала Артёма для высадки")
	var artem_cell := Vector2i(4, 21)
	var artem_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(artem_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(artem_screen, false)
	check_true(battle.attacker_artem_deployed, "Артём высажен в атаку")
	check_eq(_alive_unit_count(battle), 1, "на поле остался один боец — Артём")
	check_eq(battle.reserve_total(), 0, "высадка Артёма не меняет резерв обычных воинов")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "герой не списан из постоянной армии")
	check_eq(battle_scene._deploy_kind, "", "после высадки героя режим высадки сброшен")
	check_true((hud._hero_deploy_button as Button).disabled, "кнопка героя заблокирована после высадки")
	check_true(hud._hero_ability_button.visible, "у высаженного Артёма видна кнопка способности")
	var artem_guard := 0
	while battle.outcome == "ongoing" and artem_guard < 800:
		battle_scene._process(0.25)
		artem_guard += 1
	check_eq(battle.outcome, "defeat", "последние воины и Артём погибли при пустом резерве — поражение")
	check_true(artem_guard < 800, "поражение наступило без зависания")
	check_true(battle_scene._finished, "сцена зафиксировала поражение")
	check_true(hud.is_result_visible(), "показан итоговый оверлей")
	check_eq(hud._result_title.text, "Воины погибли", "заголовок поражения")
	check_true(hud._result_text.text.contains("резерв пуст"), "итог объясняет, почему поражение")
	check_true(hud._result_text.text.contains("Защита деревни устояла"), "итог сообщает, что деревня устояла")
	check_eq(battle_scene._unit_views.size(), 0, "на поле не осталось видов воинов")
	check_eq(battle_scene._rubble_count, 0, "ни одна постройка защиты не разрушена (у тестовых защит огромный запас)")
	check_eq(battle_scene._building_views.size(), buildings_before, "виды всех семи построек на месте")
	check_eq(battle.active_defense_count(), 2, "активные пушки остались включёнными после победы защитников")
	check_true(not _alive_units_objects(battle), "живых воинов в модели нет")
	check_true(hud.find_child("BattleResultExitButton", true, false) != null, "в оверлее есть кнопка возврата")
	# Деревня не пострадала от боя.
	check_eq(state.buildings.size(), buildings_before, "постройки деревни целы")
	check_eq(state.count_buildings("cannon"), 2, "обе пушки в деревне на месте")
	check_eq(state.count_buildings("crane"), 2, "оба крана в деревне на месте")
	check_eq(state.count_buildings("altar"), 1, "алтарь в деревне на месте")
	check_eq(state.count_buildings("bar"), 1, "Бар в деревне на месте")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "высаженные воины израсходованы")
	var save_read := SaveStore.read_json(SAVE_PATH)
	check_true(bool(save_read["ok"]), "файл сохранения после боя читается")
	if bool(save_read["ok"]):
		var saved: Dictionary = save_read["data"]
		check_eq(int(saved["army"]["kirill"]), 0, "в файле Кириллы израсходованы")
		check_eq(int(saved["army"]["egor"]), 0, "в файле Егоры израсходованы")
		check_eq((saved["buildings"] as Array).size(), buildings_before, "в файле все постройки деревни")
	check_eq(str(battle.events[battle.events.size() - 1].get("outcome", "")), "defeat", "последним событием стало поражение")

	# --- Кнопка оверлея возвращает в деревню ---
	hud._result_button.pressed.emit()
	var main_after = await _wait_for_scene("Main")
	check_true(main_after != null, "кнопка возврата открыла деревню")
	if main_after != null:
		await _frames(2)
		check_true(BattleService.battle == null, "после выхода бой сброшен")
		check_eq(main_after.state.buildings.size(), buildings_before, "в деревне все постройки на месте")
		check_eq(main_after.state.army_total(), 0, "армия деревни пуста — все воины израсходованы")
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


func _alive_unit_count(battle: BattleState) -> int:
	var count := 0
	for unit in battle.units.values():
		if bool(unit["alive"]):
			count += 1
	return count


func _alive_units_objects(battle: BattleState) -> bool:
	for unit in battle.units.values():
		if bool(unit["alive"]):
			return true
	return false


func _first_unit_of_kind(battle: BattleState, kind: String) -> int:
	var ids := battle.units.keys()
	ids.sort()
	for unit_id in ids:
		if str(battle.units[unit_id]["kind"]) == kind and bool(battle.units[unit_id]["alive"]):
			return int(unit_id)
	return -1


func _event_count_for(battle: BattleState, event_type: String, defense_id: int) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) == event_type and int(event.get("defense_id", -1)) == defense_id:
			count += 1
	return count


func sum_event_type(battle: BattleState, event_type: String) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) == event_type:
			count += 1
	return count


func _has_outcome_event(battle: BattleState) -> bool:
	for event in battle.events:
		if str(event.get("type", "")) == "outcome":
			return true
	return false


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
		print("ALL STAGE 4 DEFENSE INTEGRATION CHECKS PASSED.")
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
