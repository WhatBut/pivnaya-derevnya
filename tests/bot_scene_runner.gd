extends Node
## Раннер интеграционного теста этапа 7: окно выбора сложности в деревне и
## настоящий бой с ботом. В первом раунде бот-защитник переключает две
## ближайшие защиты; во втором бот-атакующий высаживает группу только после
## задержки реакции, Кирилла первым, и матч доходит до экрана победителя.

const SAVE_PATH := "res://tests/.tmp/integration_bot.json"
const MAIN_SCENE := "res://scenes/main/main.tscn"
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")

var failures: Array[String] = []
var checks := 0
var _finished := false
var scene: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · интеграционный тест бота (этап 7) ===")
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	check_true(state != null, "деревня создана")
	if state == null:
		await _finish()
		return
	state.resources = {"melnik": 100000, "badlight": 100000}
	var placements := [
		["bar", Vector2i(24, 5)],
		["cannon", Vector2i(15, 10)],
		["crane", Vector2i(12, 10)],
		["cannon", Vector2i(5, 10)],
	]
	for item in placements:
		var placed := state.place_building(str(item[0]), item[1])
		check_true(bool(placed.get("ok", false)), "постройка %s в %s: %s" % [
			str(item[0]), str(item[1]), str(placed.get("message", ""))
		])
	var trained := state.train_unit("kirill")
	check_true(bool(trained.get("ok", false)), "Кирилл нанят: %s" % str(trained.get("message", "")))
	check_eq(state.army, {"kirill": 1, "egor": 0, "lev": 0}, "армия для матча")
	state.resources = {"melnik": 500, "badlight": 250}
	VillageService.save_now()

	# --- Деревня: кнопка «Матч» открывает выбор сложности ---
	get_tree().change_scene_to_file(MAIN_SCENE)
	var main = await _wait_for_scene("Main")
	check_true(main != null, "сцена деревни загрузилась")
	if main == null:
		await _finish()
		return
	await _frames(2)
	check_true(not main.hud._match_setup_backdrop.visible, "окно сложности изначально закрыто")
	main.hud._match_button.pressed.emit()
	await _frames(1)
	check_true(main.hud._match_setup_backdrop.visible, "кнопка «Матч» открыла окно сложности")
	check_eq(main.hud._match_opponent, "medium", "по умолчанию выбрана средняя чужая деревня")
	check_true(main.hud._match_setup_note.text.contains("Средняя"), "окно показывает среднюю чужую деревню")
	check_true(main.hud._match_setup_note.text.contains("защит 5"), "окно показывает состав средней чужой деревни")
	check_eq(main.hud._match_difficulty, "medium", "по умолчанию выбрана средняя сложность")
	check_true(main.hud._match_setup_note.text.contains("Средний"), "окно показывает среднюю сложность")
	main.hud._match_setup_difficulty_buttons["hard"].pressed.emit()
	await _frames(1)
	check_eq(main.hud._match_difficulty, "hard", "в окне выбрана сложная сложность")
	check_true(main.hud._match_setup_note.text.contains("Сложный"), "окно показывает выбранную сложность")
	check_true(main.hud._match_setup_note.text.contains("0,3"), "задержка реакции берётся из JSON")
	var cancel_button := main.hud.find_child("MatchSetupCancelButton", true, false) as Button
	check_true(cancel_button != null, "в окне есть кнопка «Отмена»")
	if cancel_button != null:
		cancel_button.pressed.emit()
		await _frames(1)
	check_true(not main.hud._match_setup_backdrop.visible, "«Отмена» закрывает окно сложности")
	check_eq(get_tree().current_scene.name, "Main", "отмена не запускает бой")
	main.hud._match_button.pressed.emit()
	await _frames(1)
	check_true(main.hud._match_setup_backdrop.visible, "окно открывается снова")
	main.hud._match_setup_start_button.pressed.emit()
	scene = await _wait_for_scene("Battle")
	check_true(scene != null, "«Начать матч» открыл бой")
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
	var medium_reference: VillageState = REFERENCE_SCRIPT.build_preset(GameData.balance, "medium")
	check_eq(match_state.opponent_preset, "medium", "матч получил среднюю эталонную деревню")
	check_eq(match_state.opponent_label, "Средняя", "в матче записано название чужой деревни")
	check_true(match_state.opponent_village != state, "соперник — отдельная чужая деревня")
	check_eq(match_state.opponent_village.army, medium_reference.army, "у соперника армия эталонной средней деревни")
	check_eq(match_state.opponent_village.buildings.size(), medium_reference.buildings.size(), "у соперника постройки эталонной средней деревни")
	check_eq(match_state.opponent_village.brewery_level(), 2, "у эталонного соперника Пивоварня 2")
	var bot = match_state.bots.get("opponent") if match_state.bots.has("opponent") else null
	check_true(bot != null, "настоящий бот подключён к стороне соперника")
	check_eq(match_state.bot_difficulty, "hard", "матч помнит выбранную сложность")
	if bot != null:
		check_eq(bot.difficulty, "hard", "бот создан со сложной сложностью")
		check_eq(bot.reaction_ticks, 6, "задержка сложного бота 0,3 с = 6 тиков")
	check_true(scene.match_hud._round_label.text.contains("БОТ: СЛОЖНЫЙ"), "HUD матча показывает сложность бота")
	check_eq(match_state.phase, "preparation", "матч начинается с подготовки")
	check_eq(match_state.player_role(), "attacker", "первый раунд игрок атакует")
	var reference_defense_ids: Array[int] = match_state.battle.defense_ids()
	check_eq(reference_defense_ids.size(), 5, "в эталонной средней деревне пять защит")
	var initial_bot_pair: Array[int] = [reference_defense_ids[0], reference_defense_ids[1]]
	check_eq(
		match_state.battle.active_defense_ids(), initial_bot_pair,
		"в подготовке бот держит первые две защиты чужой деревни по слотам"
	)

	# --- Первый раунд: бот-защитник переключает защиты на ближайшие ---
	scene.match_hud._start_button.pressed.emit()
	scene._process(0.0)
	check_eq(match_state.phase, "battle", "бой первого раунда начался")
	_focus_camera(Vector2i(9, 10), 0.9)
	(scene.hud._deploy_buttons["kirill"] as Button).pressed.emit()
	scene._handle_click(_screen_for_cell(Vector2i(4, 10)), false)
	check_eq(match_state.battle.units.size(), 1, "игрок высадил Кирилла рядом с ближней пушкой")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "Кирилл израсходован из армии игрока")
	var player_unit_id := int(match_state.battle.units.keys()[0])
	for index in range(5):
		scene._process(0.05)
	check_eq(
		match_state.battle.active_defense_ids(), initial_bot_pair,
		"до задержки реакции бот держит прежние защиты"
	)
	scene._process(0.05)
	var nearest_pair := _nearest_defense_pair(match_state.battle, player_unit_id, 2)
	check_eq(
		match_state.battle.active_defense_ids(), nearest_pair,
		"на 6-м тике бот включил две защиты, ближайшие к врагу"
	)
	for defense_id in nearest_pair:
		check_eq(
			str(match_state.battle.building_by_id(defense_id)["aim_mode"]), "nearest",
			"защита %d в режиме «Ближайший»" % defense_id
		)
	var released_slot := false
	for defense_id in initial_bot_pair:
		if not match_state.battle.active_defense_ids().has(defense_id):
			released_slot = true
	check_true(released_slot, "бот освободил слот дальней защиты")
	var bot_toggle_logged := false
	for entry in match_state.battle.command_log:
		if str(entry.get("type", "")) == "defense_toggle":
			bot_toggle_logged = true
	check_true(bot_toggle_logged, "переключение защит ботом записано в журнал команд")

	# Ускоряем завершение первого раунда, не убирая бота из матча.
	if bot != null:
		bot.next_action_tick = 1000000000
	for defense_id in match_state.battle.active_defense_ids():
		match_state.battle.toggle_defense(int(defense_id))
	check_eq(match_state.battle.active_defense_count(), 0, "защиты выключены для ускорения теста")
	for building in match_state.battle.buildings.values():
		if not bool(building.get("is_wall", false)):
			building["hp"] = 1
	var guard := 0
	while match_state.phase == "battle" and guard < 4000:
		scene._process(0.05)
		guard += 1
	check_eq(match_state.phase, "round_over", "первый раунд завершён")
	check_eq(int(match_state.round_result.get("stars", 0)), 3, "игрок разрушил всё за первый раунд")
	check_true(scene.match_hud._round_overlay.visible, "показан экран итога первого раунда")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "высаженный Кирилл остался израсходованным")

	# --- Второй раунд: бот-атакующий высаживает группу после задержки ---
	var old_battle_id := scene.get_instance_id()
	scene.match_hud._round_button.pressed.emit()
	scene = await _wait_for_new_scene("Battle", old_battle_id)
	check_true(scene != null, "начался второй раунд")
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
	check_eq(match_state.round_index, 1, "второй раунд")
	check_eq(match_state.player_role(), "defender", "теперь игрок защищается")
	check_eq(match_state.bot_difficulty, "hard", "сложность бота сохранилась во втором раунде")
	check_true(match_state.bots.has("opponent"), "бот остался в матче")
	check_eq(match_state.opponent_village.army, {"kirill": 3, "egor": 3, "lev": 2}, "эталонная армия бота сохранилась к его атаке")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "армия защищающегося игрока не восстанавливается")
	check_true(scene.match_hud._start_button.visible, "подготовка защитника идёт")
	scene.match_hud._start_button.pressed.emit()
	scene._process(0.0)
	check_eq(match_state.phase, "battle", "бой второго раунда начался")
	check_eq(match_state.battle.units.size(), 0, "в начале боя бот-атакующий ещё не высадил воинов")
	for index in range(5):
		scene._process(0.05)
	check_eq(match_state.battle.units.size(), 0, "на 5-м тике задержка реакции ещё не прошла")
	scene._process(0.05)
	check_eq(match_state.battle.units.size(), 4, "на 6-м тике бот высадил группу из трёх воинов и Артёма")
	var bot_unit: Dictionary = match_state.battle.units.values()[0]
	check_eq(str(bot_unit.get("kind", "")), "kirill", "в группе бота первым идёт Кирилл")
	check_true(match_state.battle.attacker_artem_available, "у атакующей эталонной деревни есть Алтарь — Артём доступен")
	check_true(match_state.battle.attacker_artem_deployed, "бот высадил Артёма вместе с первой группой")
	check_true(
		match_state.battle.units.values().any(func(unit: Variant) -> bool: return str((unit as Dictionary).get("kind", "")) == "artem"),
		"среди высаженных бойцов есть Артём-атакующий"
	)
	var bot_cell := Vector2i(roundi((bot_unit["pos"] as Vector2).x), roundi((bot_unit["pos"] as Vector2).y))
	check_eq(
		GridMath.zone_of(bot_cell, match_state.battle.grid_size, match_state.battle.village_size),
		GridMath.Zone.OUTER, "бот высадил Кирилла во внешней полосе"
	)
	check_eq(match_state.opponent_village.army, {"kirill": 2, "egor": 2, "lev": 1}, "высадка первой группы израсходовала по одному воину каждого типа")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "защищающийся игрок армию не расходует")

	# Ускоряем финал: здания игрока крепкие, у врага 1 HP.
	for building in match_state.battle.buildings.values():
		building["hp"] = 1000000
		building["max_hp"] = 1000000
	for unit in match_state.battle.units.values():
		unit["hp"] = 1
	guard = 0
	while match_state.phase == "battle" and guard < 3950:
		scene._process(0.05)
		guard += 1
	check_eq(match_state.phase, "match_over", "матч дошёл до конца")
	check_eq(str(match_state.match_result.get("winner", "")), "player", "победил игрок по итогам двух раундов")
	check_eq(int(match_state.rounds[1].get("stars", -1)), 0, "бот-атакующий не разрушил ни одного здания")
	check_true(scene.match_hud._match_overlay.visible, "показан экран победителя")
	check_eq(scene.match_hud._match_title.text, "Победа!", "заголовок экрана победителя")
	check_true(scene.hud._badge_panel.visible == false, "тренировочный бейдж скрыт до конца матча")

	var old_battle_id_after := scene.get_instance_id()
	scene.match_hud._match_button.pressed.emit()
	var main_after = await _wait_for_new_scene("Main", old_battle_id_after)
	check_true(main_after != null, "кнопка вернула в деревню")
	if main_after != null:
		await _frames(2)
		check_true(MatchService.match_state == null, "матч сброшен после выхода")
		check_true(BattleService.battle == null, "бой сброшен после выхода")
		check_true(main_after.hud._match_button != null, "в деревне снова доступна кнопка «Матч»")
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


func _nearest_defense_pair(battle: BattleState, unit_id: int, limit: int) -> Array[int]:
	## Повторяет выбор BotAI: две живые защиты, ближайшие к воину, затем по id.
	var unit := battle.unit_by_id(unit_id)
	if unit.is_empty():
		return []
	var scored: Array[Dictionary] = []
	for raw_id in battle.defense_ids():
		var building := battle.building_by_id(int(raw_id))
		if building.is_empty() or not bool(building["alive"]):
			continue
		if str(building["kind"]) == "altar" and bool(building.get("artem_dead", false)):
			continue
		var center := battle.defense_center(building)
		scored.append({"id": int(raw_id), "distance": center.distance_to(unit["pos"] as Vector2)})
	scored.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		if not is_equal_approx(float(first["distance"]), float(second["distance"])):
			return float(first["distance"]) < float(second["distance"])
		return int(first["id"]) < int(second["id"])
	)
	var chosen: Array[int] = []
	for index in range(mini(limit, scored.size())):
		chosen.append(int(scored[index]["id"]))
	chosen.sort()
	return chosen


func _finish() -> void:
	if _finished:
		return
	_finished = true
	print("\nИТОГ: проверок %d, провалено %d" % [checks, failures.size()])
	for failure in failures:
		print("  [FAIL] %s" % failure)
	if failures.is_empty():
		print("ALL STAGE 7 BOT INTEGRATION CHECKS PASSED.")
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
