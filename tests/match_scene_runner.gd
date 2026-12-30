extends Node
## Раннер интеграционного теста этапа 6 в настоящих сценах деревни и боя:
## кнопка «Матч», подготовка, смена ролей, выбор защит и режимов, бой по
## таймеру, звёзды, экран победителя, награды и возврат в деревню.

const SAVE_PATH := "res://tests/.tmp/integration_match.json"
const MAIN_SCENE := "res://scenes/main/main.tscn"
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")

var failures: Array[String] = []
var checks := 0
var _finished := false
var scene: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · интеграционный тест матча (этап 6) ===")
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	check_true(state != null, "деревня создана")
	if state == null:
		await _finish()
		return
	state.resources = {"melnik": 100000, "badlight": 100000}
	var brewery_id := int(state.brewery()["id"])
	var upgraded := state.upgrade_building(brewery_id)
	check_true(bool(upgraded["ok"]), "Пивоварня улучшена до 2: %s" % str(upgraded.get("message", "")))
	var placements := [
		["bar", Vector2i(24, 5)],
		["cannon", Vector2i(10, 20)], ["crane", Vector2i(8, 20)], ["cannon", Vector2i(6, 20)],
	]
	for item in placements:
		var placed := state.place_building(str(item[0]), item[1])
		check_true(bool(placed["ok"]), "постройка %s в %s: %s" % [
			str(item[0]), str(item[1]), str(placed.get("message", ""))
		])
	for kind in ["kirill", "egor", "lev"]:
		var trained := state.train_unit(kind)
		check_true(bool(trained["ok"]), "найм %s: %s" % [kind, str(trained.get("message", ""))])
	check_eq(state.army, {"kirill": 1, "egor": 1, "lev": 1}, "в армии по одному воину каждого типа")
	check_eq(state.count_buildings("cannon"), 2, "построены две пушки")
	check_eq(state.count_buildings("crane"), 1, "построен один кран")
	var buildings_before := state.buildings.size()
	var army_before := state.army.duplicate(true)
	# Чистые стартовые запасы в пределах склада — чтобы точно проверить добычу.
	state.resources = {"melnik": 500, "badlight": 250}
	VillageService.save_now()

	# --- Деревня и кнопка «Матч» ---
	get_tree().change_scene_to_file(MAIN_SCENE)
	var main = await _wait_for_scene("Main")
	check_true(main != null, "сцена деревни загрузилась")
	if main == null:
		await _finish()
		return
	await _frames(2)
	check_true(main.hud._match_button != null, "в деревне есть кнопка «Матч»")
	check_eq(main.hud._match_button.text, "Матч", "кнопка матча подписана")
	check_eq(main.hud._battle_button.text, "В бой", "тренировка осталась отдельной кнопкой")
	main.hud._match_button.pressed.emit()
	check_true(main.hud._match_setup_backdrop.visible, "кнопка «Матч» открыла выбор сложности")
	check_eq(main.hud._match_opponent, "medium", "по умолчанию выбрана средняя чужая деревня")
	check_true(main.hud._match_setup_note.text.contains("Средняя"), "окно называет среднюю деревню")
	check_true(main.hud._match_setup_note.text.contains("защит 5"), "окно показывает состав средней деревни")
	main.hud._match_setup_opponent_buttons["strong"].pressed.emit()
	check_eq(main.hud._match_opponent, "strong", "в окне можно выбрать сильную деревню")
	check_true(main.hud._match_setup_note.text.contains("Сильная"), "окно называет выбранную сильную деревню")
	check_true(main.hud._match_setup_note.text.contains("армия 9"), "окно показывает состав сильной деревни")
	main.hud._match_setup_opponent_buttons["easy"].pressed.emit()
	check_eq(main.hud._match_opponent, "easy", "в окне можно выбрать лёгкую деревню")
	check_true(main.hud._match_setup_note.text.contains("Лёгкая"), "окно называет выбранную лёгкую деревню")
	check_true(main.hud._match_setup_note.text.contains("защит 2"), "окно показывает состав лёгкой деревни")
	main.hud._match_setup_start_button.pressed.emit()
	scene = await _wait_for_scene("Battle")
	check_true(scene != null, "кнопка «Матч» открыла сцену боя")
	if scene == null:
		await _finish()
		return
	await _frames(2)
	scene.set_process(false)

	var match_state: MatchState = MatchService.match_state
	check_true(match_state != null, "MatchService создал матч")
	if match_state == null:
		await _finish()
		return
	# Этот сценарий проверяет базовый матч этапа 6 и идёт без бота: заглушка
	# предсказуемо держит первые две защиты и во втором раунде высаживает всех.
	# Поведение настоящего бота проверяет отдельный тест этапа 7.
	match_state.bots.clear()
	match_state.bot_difficulty = ""
	var match_hud = scene.match_hud
	check_true(match_hud != null, "HUD матча добавлен в сцену")
	match_hud.call("refresh", match_state)   # подпись раунда пересчитана без суффикса бота
	check_eq(match_state.phase, "preparation", "матч начинается с подготовки")
	check_eq(match_state.round_index, 0, "первый раунд")
	check_eq(match_state.player_role(), "attacker", "в первом раунде игрок атакует")
	check_true(not match_state.fallback_granted, "страховочная армия не понадобилась")
	var easy_reference: VillageState = REFERENCE_SCRIPT.build_preset(GameData.balance, "easy")
	check_eq(match_state.opponent_preset, "easy", "матч помнит выбранную чужую деревню")
	check_eq(match_state.opponent_label, "Лёгкая", "матч помнит название выбранной деревни")
	check_true(match_state.opponent_village != state, "соперник — не деревня игрока")
	check_eq(match_state.opponent_village.army, easy_reference.army, "у соперника армия эталонной лёгкой деревни")
	check_eq(match_state.opponent_village.buildings.size(), easy_reference.buildings.size(), "у соперника постройки эталонной лёгкой деревни")
	check_eq(match_state.opponent_village.resources, easy_reference.resources, "у соперника стартовый запас эталона")
	check_eq(match_state.opponent_village.brewery_level(), 1, "у лёгкого соперника Пивоварня 1")
	check_eq(match_state.battle.reserve, army_before, "резерв первого боя — армия игрока")
	var defense_ids: Array[int] = match_state.battle.defense_ids()
	check_eq(defense_ids.size(), 2, "в лёгкой чужой деревне две защиты")
	check_eq(
		match_state.battle.active_defense_ids(), [defense_ids[0], defense_ids[1]],
		"по умолчанию активны первые две защиты по слотам"
	)
	check_true(scene.hud._bottom_panel.visible, "атакующему видна панель войск")
	check_true(not scene.hud._badge_panel.visible, "тренировочный бейдж скрыт")
	check_true(not scene.hud._exit_button.visible, "кнопка выхода в деревню скрыта")
	check_true(not scene.hud._defense_panel.visible, "панель защиты изначально закрыта")
	check_eq(match_hud._phase_label.text, "ПОДГОТОВКА", "HUD показывает подготовку")
	check_eq(match_hud._role_label.text, "ВЫ АТАКУЕТЕ", "HUD показывает роль атакующего")
	check_eq(match_hud._round_label.text, "МАТЧ · РАУНД 1 ИЗ 2 · СОПЕРНИК: ЛЁГКАЯ", "HUD показывает номер раунда и выбранную чужую деревню")
	check_true(match_hud._start_button.visible, "кнопка «Начать бой» видна в подготовке")
	check_true(not match_hud._round_overlay.visible, "итог раунда скрыт")
	check_true(not match_hud._match_overlay.visible, "итог матча скрыт")
	check_true(not scene.hud._result_overlay.visible, "тренировочный оверлей не показан")
	check_true(match_state.prep_seconds_left > 0.0 and match_state.prep_seconds_left <= 30.0, "таймер подготовки запущен")
	check_true(match_hud._timer_label.text.begins_with("00:"), "таймер подготовки показан как 00:…")

	# --- Атакующий не управляет чужой защитой и не высаживается до боя ---
	_focus_camera(Vector2i(9, 20), 0.9)
	var active_before: Array[int] = match_state.battle.active_defense_ids()
	scene._handle_click(_screen_for_cell(Vector2i(8, 20)), false)
	check_eq(scene._selected_defense_id, -1, "атакующему панель чужой защиты не открывается")
	check_true(not scene.hud._defense_panel.visible, "панель чужой защиты не показана")
	scene._unhandled_input(_key_event(KEY_1))
	check_eq(match_state.battle.active_defense_ids(), active_before, "клавиша 1 не переключает чужую защиту")
	(scene.hud._deploy_buttons["kirill"] as Button).pressed.emit()
	check_eq(scene._deploy_kind, "", "во время подготовки высадка не включается")
	check_true(
		scene.hud._message_label.text.contains("только в фазе боя"),
		"HUD объясняет, что высадка доступна только в бою"
	)

	# --- Старт первого боя, высадка и быстрая победа атакующего ---
	match_hud._start_button.pressed.emit()
	scene._process(0.0)
	check_eq(match_state.phase, "battle", "кнопка «Начать бой» начала бой")
	check_true(not match_hud._start_button.visible, "кнопка старта скрыта в бою")
	check_eq(match_hud._phase_label.text, "БОЙ", "фаза в HUD — бой")
	(scene.hud._deploy_buttons["kirill"] as Button).pressed.emit()
	check_eq(scene._deploy_kind, "kirill", "выбран Кирилл для высадки")
	# Клетка 0:20 — на пять клеток левее ближайшей пушки (она занимает 6:20),
	# поэтому новая запретная зона высадки её не закрывает.
	scene._handle_click(_screen_for_cell(Vector2i(0, 20)), false)
	check_eq(match_state.battle.units.size(), 1, "Кирилл высажен в бою")
	check_eq(state.army, {"kirill": 0, "egor": 1, "lev": 1}, "высадка израсходовала Кирилла из армии игрока")
	check_eq(match_state.opponent_village.army, easy_reference.army, "армия эталонного соперника в первом раунде не тронута")

	for building_id in match_state.battle.active_defense_ids():
		var toggled := match_state.battle.toggle_defense(int(building_id))
		check_true(bool(toggled.get("ok", false)), "защита соперника выключена для ускорения теста")
	check_eq(match_state.battle.active_defense_count(), 0, "в тестовом первом раунде соперник не стреляет")
	for building in match_state.battle.buildings.values():
		if not bool(building.get("is_wall", false)):
			building["hp"] = 1
	var guard := 0
	while match_state.phase == "battle" and guard < 4000:
		scene._process(0.05)
		guard += 1
	check_eq(match_state.phase, "round_over", "первый раунд завершён (итераций %d)" % guard)
	check_eq(match_state.rounds.size(), 1, "результат первого раунда записан")
	var first: Dictionary = match_state.rounds[0]
	check_eq(int(first["stars"]), 3, "за разрушение всех зданий — 3 звезды")
	check_approx(float(first["destruction_percent"]), 100.0, 0.0001, "100% разрушения")
	check_eq(str(first["end_reason"]), "victory", "победа в первом раунде")
	check_true(float(first["time_to_score_seconds"]) > 0.0, "время до результата записано")
	check_true(match_hud._round_overlay.visible, "показан экран итога раунда")
	check_true(not match_hud._match_overlay.visible, "итог матча ещё не показан")
	check_true(not scene.hud._result_overlay.visible, "тренировочный оверлей не показан")
	check_true(match_hud._round_title.text.contains("Раунд 1 завершён"), "заголовок итога раунда")
	check_eq(match_hud._round_stars.stars, 3, "на экране раунда три звезды")
	check_true(match_hud._round_stats.text.contains("100%"), "в итоге раунда указан процент")
	check_true(match_hud._round_stats.text.contains("уничтожена"), "в итоге раунда Пивоварня уничтожена")
	check_true(match_hud._round_subtitle.text.contains("Теперь вы защищаете"), "итог раунда объясняет смену ролей")
	check_eq(match_hud._round_button.text, "Ко второму раунду", "кнопка перехода ко второму раунду")
	check_eq(state.buildings.size(), buildings_before, "деревня игрока в первом раунде не пострадала")
	check_eq(match_state.opponent_village.buildings.size(), easy_reference.buildings.size(), "постройки эталонного соперника остались в модели после разрушения")

	# --- Переход ко второму раунду: игрок защищается ---
	var old_battle_id := scene.get_instance_id()
	match_hud._round_button.pressed.emit()
	scene = await _wait_for_new_scene("Battle", old_battle_id)
	check_true(scene != null, "кнопка открыла бой второго раунда")
	if scene == null:
		await _finish()
		return
	await _frames(2)
	scene.set_process(false)
	match_state = MatchService.match_state
	check_true(match_state != null, "MatchService хранит матч после смены ролей")
	if match_state == null:
		await _finish()
		return
	match_hud = scene.match_hud
	check_eq(match_state.round_index, 1, "начался второй раунд")
	check_eq(match_state.phase, "preparation", "второй раунд начинается с подготовки")
	check_eq(match_state.player_role(), "defender", "во втором раунде игрок защищается")
	check_eq(match_state.attacker_village, match_state.opponent_village, "атакует деревня соперника")
	check_eq(match_state.defender_village, state, "защищается деревня игрока")
	check_eq(match_state.opponent_village.army, easy_reference.army, "армия эталонного соперника сохранилась к его атаке")
	check_eq(state.army, {"kirill": 0, "egor": 1, "lev": 1}, "у игрока остались невысаженные воины")
	check_true(not scene.hud._bottom_panel.visible, "защитнику панель войск скрыта")
	check_true(not scene.hud._badge_panel.visible, "тренировочный бейдж скрыт и во втором раунде")
	check_true(not scene.hud._exit_button.visible, "выход из матча скрыт")
	check_true(match_hud._defender_hint_panel.visible, "защитнику показана подсказка по управлению")
	check_eq(match_hud._role_label.text, "ВЫ ЗАЩИЩАЕТЕ", "HUD показывает роль защитника")
	check_eq(match_hud._round_label.text, "МАТЧ · РАУНД 2 ИЗ 2 · СОПЕРНИК: ЛЁГКАЯ", "HUD показывает второй раунд и выбранную чужую деревню")
	check_true(match_hud._start_button.visible, "кнопка старта видна в подготовке защитника")
	defense_ids = match_state.battle.defense_ids()
	var cannon1_id := defense_ids[0]
	var crane_id := defense_ids[1]
	var cannon2_id := defense_ids[2]
	check_eq(
		match_state.battle.active_defense_ids(), [cannon1_id, crane_id],
		"в подготовке защитника по умолчанию активны первые две защиты"
	)

	# --- Выбор защит и режимов во время подготовки защитника ---
	_focus_camera(Vector2i(9, 20), 0.9)
	scene._handle_click(_screen_for_cell(Vector2i(6, 20)), false)
	check_eq(scene._selected_defense_id, cannon2_id, "клик по третьей защите открыл панель")
	check_true(scene.hud._defense_panel.visible, "панель защиты видна защитнику")
	check_true(scene.hud._defense_title.text.contains("Пивная пушка"), "панель называет выбранную пушку")
	check_true(scene.hud._defense_status.text.contains("Выключено"), "выключенная защита подписана в подготовке")
	check_true(scene.hud._defense_ability_button.disabled, "способность защиты недоступна в подготовке")
	var used_before := _event_count(match_state.battle, "ability_used")
	scene._unhandled_input(_key_event(KEY_SPACE))
	check_eq(_event_count(match_state.battle, "ability_used"), used_before, "Пробел в подготовке не применяет способность")
	scene.hud._defense_toggle.pressed.emit()
	scene._process(0.0)
	check_eq(match_state.battle.active_defense_ids(), [cannon1_id, crane_id], "третья защита не включается при двух активных")
	check_true(scene.hud._message_label.text.contains("не более 2 сооружений"), "HUD объясняет лимит двух защит")
	scene._unhandled_input(_key_event(KEY_2))
	scene._process(0.0)
	check_eq(match_state.battle.active_defense_ids(), [cannon1_id], "клавиша 2 выключила кран перед боем")
	scene.hud._defense_toggle.pressed.emit()
	scene._process(0.0)
	check_eq(
		match_state.battle.active_defense_ids(), [cannon1_id, cannon2_id],
		"кнопка панели включила третью защиту вместо крана"
	)
	check_true(scene.hud._defense_status.text.contains("после начала боя"), "статус в подготовке говорит о зарядке после старта")
	scene.hud._defense_mode_buttons["manual"].pressed.emit()
	scene._process(0.0)
	check_eq(str(match_state.battle.building_by_id(cannon2_id)["aim_mode"]), "manual", "режим «Ручной» задан в подготовке")
	scene.hud._defense_mode_buttons["nearest"].pressed.emit()
	scene._process(0.0)
	check_eq(str(match_state.battle.building_by_id(cannon2_id)["aim_mode"]), "nearest", "режим «Ближайший» возвращён в подготовке")

	# --- Подготовка истекает сама; соперник высаживает всю армию ---
	scene._process(31.0)
	check_eq(match_state.phase, "battle", "подготовка сама заканчивается по таймеру")
	check_true(not match_hud._start_button.visible, "в бою кнопка старта скрыта")
	check_eq(match_state.battle.units.size(), 3, "соперник высадил все три войска лёгкой деревни")
	check_eq(match_state.opponent_village.army, {"kirill": 0, "egor": 0, "lev": 0}, "армия соперника израсходована на высадке")
	check_eq(state.army, {"kirill": 0, "egor": 1, "lev": 1}, "защищающийся игрок армию не расходует")
	var kinds := {}
	for unit in match_state.battle.units.values():
		var unit_kind := str(unit["kind"])
		kinds[unit_kind] = int(kinds.get(unit_kind, 0)) + 1
	check_eq(kinds, {"kirill": 2, "egor": 1}, "соперник высадил двух Кириллов и Егора")

	# --- Защитник не выбирает вражеских воинов и не использует Q ---
	var enemy_ids: Array[int] = []
	for raw_id in match_state.battle.units.keys():
		enemy_ids.append(int(raw_id))
	enemy_ids.sort()
	var enemy_id := int(enemy_ids[0])
	var selected_before: int = scene._selected.size()
	scene._handle_click(_screen_for_unit(enemy_id), false)
	check_eq(scene._selected.size(), selected_before, "защитник не выбирает вражеских воинов")
	check_eq(scene._selected_defense_id, cannon2_id, "выбранная защита остаётся выбранной")
	var enemy_ability_before := 0
	for unit in match_state.battle.units.values():
		enemy_ability_before += int(unit.get("ability_cooldown", 0))
	scene._unhandled_input(_key_event(KEY_Q))
	var enemy_ability_after := 0
	for unit in match_state.battle.units.values():
		enemy_ability_after += int(unit.get("ability_cooldown", 0))
	check_eq(enemy_ability_after, enemy_ability_before, "Q не включает способности вражеских воинов у защитника")

	# --- Ускоряем второй бой: здания крепкие, враги с 1 HP, пушки убивают их ---
	for building in match_state.battle.buildings.values():
		building["hp"] = 1000000
		building["max_hp"] = 1000000
	for unit in match_state.battle.units.values():
		unit["hp"] = 1
	guard = 0
	while match_state.phase == "battle" and guard < 3950:
		scene._process(0.05)
		guard += 1
	check_eq(match_state.phase, "match_over", "второй раунд завершил матч (итераций %d)" % guard)
	check_eq(match_state.rounds.size(), 2, "сыграны оба раунда")
	var second: Dictionary = match_state.rounds[1]
	check_eq(str(second["attacker"]), "opponent", "второй раунд — атака соперника")
	check_eq(int(second["stars"]), 0, "соперник ничего не разрушил — 0 звёзд")
	check_approx(float(second["destruction_percent"]), 0.0, 0.0001, "0% разрушения у соперника")
	check_eq(str(match_state.match_result.get("winner", "")), "player", "победитель матча — игрок по звёздам")
	check_true(match_hud._match_overlay.visible, "показан экран победителя")
	check_true(not match_hud._round_overlay.visible, "экран раунда закрыт")
	check_eq(match_hud._match_title.text, "Победа!", "заголовок победы")
	check_eq(match_hud._player_attack_stars.stars, 3, "в итоге у игрока 3 звезды")
	check_eq(match_hud._opponent_attack_stars.stars, 0, "в итоге у соперника 0 звёзд")
	check_true(match_hud._match_reward_label.text.contains("За участие"), "в итоге есть награда за участие")
	check_true(match_hud._match_reward_label.text.contains("Добыча с соперника"), "в итоге есть добыча")
	check_true(
		match_hud._match_note_label.text.contains("Постройки после боя восстановлены бесплатно"),
		"в итоге сказано о восстановлении построек"
	)
	check_eq(state.resources, {"melnik": 625, "badlight": 305}, "участие и добыча с лёгкой чужой деревни начислены игроку")
	check_eq(state.army, {"kirill": 0, "egor": 1, "lev": 1}, "невысаженные Егор и Лев остались в армии")
	check_eq(state.buildings.size(), buildings_before, "после матча все постройки целы")

	var saved := SaveStore.read_json(SAVE_PATH)
	check_true(bool(saved["ok"]), "сохранение после матча читается")
	if bool(saved["ok"]):
		check_eq(int(saved["data"]["resources"]["melnik"]), 625, "в файле сохранён Мельник после наград")
		check_eq(int(saved["data"]["resources"]["badlight"]), 305, "в файле сохранён Бадлайт после наград")
		check_eq(int(saved["data"]["army"]["kirill"]), 0, "в файле Кирилл израсходован")
		check_eq(int(saved["data"]["army"]["egor"]), 1, "в файле остался Егор")
		check_eq(int(saved["data"]["army"]["lev"]), 1, "в файле остался Лев")
		check_eq((saved["data"]["buildings"] as Array).size(), buildings_before, "в файле все постройки деревни")

	# --- Выход из матча в деревню ---
	var old_battle_id_after := scene.get_instance_id()
	match_hud._match_button.pressed.emit()
	var main_after = await _wait_for_new_scene("Main", old_battle_id_after)
	check_true(main_after != null, "кнопка «Вернуться в деревню» вернула в деревню")
	if main_after != null:
		await _frames(2)
		check_true(MatchService.match_state == null, "матч сброшен после выхода")
		check_true(BattleService.battle == null, "бой сброшен после выхода")
		check_eq(state.resources, {"melnik": 625, "badlight": 305}, "в деревне видны начисленные ресурсы")
		check_eq(state.army, {"kirill": 0, "egor": 1, "lev": 1}, "в деревне осталась та же армия")
		check_true(main_after.hud._match_button != null, "в деревне снова доступна кнопка «Матч»")
		check_eq(state.buildings.size(), buildings_before, "после выхода постройки целы")

		# --- Страховочная армия через настоящий MatchService ---
		state.army = {"kirill": 0, "egor": 0, "lev": 0}
		state.resources = {"melnik": 0, "badlight": 0}
		var old_main_id := main_after.get_instance_id()
		main_after.hud._match_button.pressed.emit()
		main_after.hud._match_setup_start_button.pressed.emit()
		scene = await _wait_for_new_scene("Battle", old_main_id)
		check_true(scene != null, "матч запускается и без армии и ресурсов")
		if scene != null:
			await _frames(2)
			scene.set_process(false)
			match_state = MatchService.match_state
			check_true(match_state != null and match_state.fallback_granted, "сработало правило нехватки армии")
			check_eq(state.army, {"kirill": 2, "egor": 2, "lev": 0}, "бесплатно выданы 2 Кирилла и 2 Егора")
			check_eq(match_state.fallback_grant, {"kirill": 2, "egor": 2}, "выдача записана в матче по JSON")
			check_eq(match_state.opponent_village.army, {"kirill": 3, "egor": 3, "lev": 2}, "у нового соперника своя эталонная армия, а не копия страховки")
			check_eq(match_state.battle.reserve, {"kirill": 2, "egor": 2, "lev": 0}, "резерв боя получил выданных воинов")
			check_true(
				scene.hud._message_label.text.contains("Бесплатно выдана стартовая армия"),
				"HUD сообщает о бесплатной стартовой армии"
			)
			check_eq(scene.match_state.player_role(), "attacker", "второй матч тоже начинается с атаки игрока")
			var saved_fallback := SaveStore.read_json(SAVE_PATH)
			check_true(bool(saved_fallback["ok"]), "деревня со страховочной армией сохранена")
			if bool(saved_fallback["ok"]):
				check_eq(int(saved_fallback["data"]["army"]["kirill"]), 2, "в файле два бесплатных Кирилла")
				check_eq(int(saved_fallback["data"]["army"]["egor"]), 2, "в файле два бесплатных Егора")
				check_eq(int(saved_fallback["data"]["army"]["lev"]), 0, "Лев по страховке не выдаётся")
		MatchService.clear()
		get_tree().change_scene_to_file(MAIN_SCENE)
		await _frames(2)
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


func _wait_for_new_scene(expected_name: String, old_instance_id: int, max_frames: int = 900) -> Node:
	for index in range(max_frames):
		await get_tree().process_frame
		var current := get_tree().current_scene
		if current != null and current.name == expected_name and current.get_instance_id() != old_instance_id:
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
	var battle: BattleState = scene.battle
	return scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(unit_id)["pos"], battle.grid_size, battle.tile_size)
	)


func _event_count(battle: BattleState, event_type: String) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) == event_type:
			count += 1
	return count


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
		print("ALL STAGE 6 MATCH INTEGRATION CHECKS PASSED.")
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
