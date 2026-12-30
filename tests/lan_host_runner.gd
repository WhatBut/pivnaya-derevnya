extends Node
## Хозяин в двухпроцессном LAN-тесте этапа 9. Запускается launcher-ом вместе
## с lan_client_runner.gd на одном компьютере (127.0.0.1). Проверяет реальный
## путь: кнопка «Сеть» → создание игры → подключение гостя → старт матча →
## раунд 1 (хозяин атакует, гость защищается) → раунд 2 (гость атакует) →
## экран победителя → возврат в деревню с наградами.

const MAIN_PATH := "res://scenes/main/main.tscn"
const PORT := 24677
const SAVE_PATH := "res://tests/.tmp/lan_host_village.json"
const RESULT_PATH := "res://tests/.tmp/lan_host_result.json"
const READY_FLAG := "res://tests/.tmp/lan_host_ready.flag"
const GUEST_ROUND1_FLAG := "res://tests/.tmp/lan_guest_round1.flag"
const GUEST_FINAL_FLAG := "res://tests/.tmp/lan_guest_final.flag"

var failures: Array[String] = []
var checks := 0
var state: VillageState = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== LAN-тест: ХОЗЯИН ===")
	SaveStore.delete_all(SAVE_PATH)
	SaveStore.delete_all(RESULT_PATH)
	VillageService.use_save_path(SAVE_PATH)
	state = VillageService.state
	_prepare_village(state)
	get_tree().change_scene_to_file(MAIN_PATH)
	await _wait_until(func() -> bool: return _current_scene_is("Main"), 10.0)
	var main: Node = get_tree().current_scene
	check_true(main != null and main.name == "Main", "главная сцена деревни загружена")
	if main == null:
		await _finish()
		return
	main.hud._network_button.pressed.emit()
	await _frames(2)
	check_true(main.hud._network_backdrop.visible, "кнопка «Сеть» открыла окно локальной игры")
	main.hud._network_port_edit.text = str(PORT)
	await _frames(1)
	main.hud._network_host_button.pressed.emit()
	await _frames(3)
	check_eq(NetService.role, "host", "хозяин создал игру")
	check_eq(NetService.state, "listening", "хозяин слушает порт")
	if NetService.role != "host":
		await _finish()
		return
	_write_file(READY_FLAG, "ready")
	var lobby_ok := await _wait_until(func() -> bool: return NetService.guest_connected and NetService.guest_village_received, 20.0)
	check_true(lobby_ok, "гость подключился и прислал деревню")
	if not lobby_ok:
		await _finish()
		return
	await _frames(3)
	check_true(str(main.hud._network_status_label.text).contains("Гость подключён"), "окно хозяина показывает подключённого гостя")
	check_true(main.hud._network_start_button.visible and not main.hud._network_start_button.disabled, "кнопка «Начать матч» доступна хозяину")
	main.hud._network_start_button.pressed.emit()
	var battle_ok := await _wait_for_scene("Battle", 15.0)
	check_true(battle_ok, "хозяин перешёл в сцену боя после старта матча")
	if not battle_ok:
		await _finish()
		return
	var bs: Node = get_tree().current_scene
	var m: MatchState = MatchService.match_state
	check_true(m != null, "матч создан на хосте")
	if m == null:
		await _finish()
		return
	check_eq(m.network_role, "host", "матч помечен как хозяинский")
	check_eq(m.bot_difficulty, "", "в сетевом матче нет бота")
	check_true(str(bs.match_hud._round_label.text).contains("СЕТЬ: ХОЗЯИН"), "в HUD матча подпись сети: хозяин")
	check_eq(m.phase, "preparation", "первый раунд начинается с подготовки")
	check_eq(m.attacker_side, "player", "хозяин атакует в первом раунде")
	check_true(not m.auto_deploy_placeholder, "заглушка автовысадки отключена в LAN-матче")
	# Гость в подготовке переключает свою пушку и меняет режим; ждём это на хосте.
	var guest_cannon_id := _defense_id_by_kind(m.battle, "cannon")
	check_true(guest_cannon_id != -1, "у гостя есть пушка для проверки команд")
	var guest_commands_ok := await _wait_until(
		func() -> bool: return _guest_defense_commands_applied(m, guest_cannon_id), 10.0
	)
	check_true(guest_commands_ok, "команды защиты гостя применились на авторитетном хосте")
	await _frames(2)
	bs.match_hud._start_button.pressed.emit()
	await _frames(4)
	check_eq(m.phase, "battle", "хозяин начал первый бой")
	# Хозяин высаживает страховочных 2 Кирилла + 2 Егора через обычный метод сцены.
	var cells := m.opponent_deploy_cells(4)
	check_eq(cells.size(), 4, "найдены четыре клетки внешней полосы")
	var plan: Array = [
		["kirill", cells[0]], ["kirill", cells[1]], ["egor", cells[2]], ["egor", cells[3]],
	]
	for item in plan:
		bs._set_deploy_kind(str(item[0]))
		bs._try_deploy(item[1])
	await _frames(3)
	check_eq(m.battle.units.size(), 4, "хозяин высадил четырёх воинов")
	check_eq(state.army_total(), 0, "армия хозяина израсходована на высадку")
	var own_units: Array[int] = []
	for unit in m.battle.alive_units():
		own_units.append(int(unit["id"]))
	bs.set("_selected", own_units)
	var guest_brewery_id := int(m.opponent_village.brewery()["id"])
	bs._order_attack_on(guest_brewery_id)
	await _frames(3)
	check_true(
		not m.battle.units.is_empty() and int(m.battle.units[own_units[0]]["target_id"]) == guest_brewery_id
		and bool(m.battle.units[own_units[0]]["explicit"]),
		"хозяин отдал приказ атаковать Пивоварню гостя"
	)
	var guest_seen_ok := await _wait_for_file(GUEST_ROUND1_FLAG, 15.0)
	check_true(guest_seen_ok, "гость подтвердил получение снимков с четырьмя воинами")
	if not guest_seen_ok:
		await _finish()
		return
	_force_attack_victory(m)
	var round_over_ok := await _wait_until(func() -> bool: return m.phase == "round_over", 8.0)
	check_true(round_over_ok, "первый раунд завершён на хосте")
	if not round_over_ok:
		await _finish()
		return
	check_eq(int(m.round_result.get("stars", 0)), 3, "первый раунд — три звезды")
	await _frames(3)
	check_true(bs.match_hud._round_overlay.visible, "оверлей первого раунда показан хозяину")
	bs.match_hud._round_button.pressed.emit()
	var old_id := bs.get_instance_id()
	var next_ok := await _wait_for_new_battle(old_id, 15.0)
	check_true(next_ok, "хозяин перешёл ко второму раунду")
	if not next_ok:
		await _finish()
		return
	bs = get_tree().current_scene
	m = MatchService.match_state
	check_eq(m.round_index, 1, "идёт второй раунд")
	check_eq(m.player_role(), "defender", "хозяин защищается во втором раунде")
	# Хозяин в подготовке сам выключает свою пушку и ставит ручной режим.
	var host_cannon_id := _defense_id_by_kind(m.battle, "cannon")
	check_true(host_cannon_id != -1, "у хозяина есть пушка во втором раунде")
	bs._toggle_defense(host_cannon_id)
	bs._on_defense_mode_requested(host_cannon_id, "manual")
	await _frames(3)
	check_true(not bool(m.battle.building_by_id(host_cannon_id).get("active", true)), "хозяин выключил свою пушку")
	check_eq(str(m.battle.building_by_id(host_cannon_id).get("aim_mode", "")), "manual", "хозяин поставил ручной режим")
	var battle2_ok := await _wait_until(func() -> bool: return m.phase == "battle", 12.0)
	check_true(battle2_ok, "гость начал второй бой")
	if not battle2_ok:
		await _finish()
		return
	# Ждём, пока авторитетный сервер применит команды гостя-атакующего.
	var guest_attack_ok := await _wait_until(func() -> bool: return _guest_attack_ready(m), 15.0)
	check_true(guest_attack_ok, "команды атаки гостя применились на хосте")
	if not guest_attack_ok:
		await _finish()
		return
	check_eq(m.battle.units.size(), 4, "гость высадил четырёх воинов")
	check_eq(int(m.opponent_village.army_total()), 0, "армия гостя на сервере израсходована")
	_force_attack_victory(m)
	var match_over_ok := await _wait_until(func() -> bool: return m.phase == "match_over", 8.0)
	check_true(match_over_ok, "второй раунд завершён, матч окончен")
	if not match_over_ok:
		await _finish()
		return
	check_true(not str(m.match_result.get("winner", "")) == "", "итог матча определён")
	await _frames(4)
	check_true(bs.match_hud._match_overlay.visible, "экран победителя показан хозяину")
	# Даём гостю получить финальный снимок с его итоговой деревней.
	var guest_final_ok := await _wait_for_file(GUEST_FINAL_FLAG, 15.0)
	check_true(guest_final_ok, "гость получил итоговую деревню и финал матча")
	if not guest_final_ok:
		await _finish()
		return
	bs.match_hud._match_button.pressed.emit()
	var home_ok := await _wait_for_scene("Main", 10.0)
	check_true(home_ok, "хозяин вернулся в деревню после матча")
	if home_ok:
		check_true(not NetService.has_session(), "сетевая сессия закрыта после возврата")
		check_eq(state.resources, {"melnik": 100, "badlight": 40}, "хозяин получил участие 100/40 и не потерял добычу")
		check_eq(state.army_total(), 0, "армия хозяина осталась израсходованной")
	await _finish()


func _prepare_village(village: VillageState) -> void:
	village.resources = {"melnik": 500000, "badlight": 500000}
	village.upgrade_building(int(village.brewery()["id"]))
	village.place_building("bar", Vector2i(24, 5))
	village.place_building("cannon", Vector2i(15, 10))
	village.place_building("crane", Vector2i(12, 10))
	village.resources = {"melnik": 0, "badlight": 0}
	village.army = {"kirill": 2, "egor": 2, "lev": 0}
	VillageService.save_now()


func _force_attack_victory(m: MatchState) -> void:
	## Ускорение теста: делаем все не-стены разрушенными, не дожидаясь
	## реального боя. Атакующая сторона получает победу и 100 %.
	for building in m.battle.buildings.values():
		if not bool(building.get("is_wall", false)):
			building["alive"] = false
			building["hp"] = 0
	m.battle.outcome = "victory"


func _guest_attack_ready(m: MatchState) -> bool:
	if m.battle.units.size() < 4:
		return false
	var target_id := int(m.player_village.brewery()["id"])
	var target_ok := false
	var ability_ok := false
	for unit in m.battle.units.values():
		if not bool(unit.get("alive", false)):
			continue
		if int(unit.get("target_id", -1)) == target_id and bool(unit.get("explicit", false)):
			target_ok = true
		if str(unit.get("kind", "")) == "egor" and int(unit.get("ability_cooldown", 0)) > 0:
			ability_ok = true
	return target_ok and ability_ok


func _guest_defense_commands_applied(m: MatchState, defense_id: int) -> bool:
	var building := m.battle.building_by_id(defense_id)
	return (
		not building.is_empty()
		and str(building.get("aim_mode", "")) == "manual"
		and not bool(building.get("active", true))
	)


func _defense_id_by_kind(battle: BattleState, kind: String) -> int:
	for building in battle.buildings.values():
		if str(building["kind"]) == kind and bool(building.get("alive", false)):
			return int(building["id"])
	return -1


func _write_file(path: String, text_value: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(text_value)
		file.close()


func _wait_for_file(path: String, timeout_seconds: float) -> bool:
	return await _wait_until(func() -> bool: return FileAccess.file_exists(path), timeout_seconds)


func _wait_for_scene(scene_name: String, timeout_seconds: float) -> bool:
	return await _wait_until(func() -> bool: return _current_scene_is(scene_name), timeout_seconds)


func _wait_for_new_battle(old_instance_id: int, timeout_seconds: float) -> bool:
	return await _wait_until(
		func() -> bool: return _current_scene_is_new_battle(old_instance_id), timeout_seconds
	)


func _current_scene_is(scene_name: String) -> bool:
	var current := get_tree().current_scene
	return current != null and str(current.name) == scene_name


func _current_scene_is_new_battle(old_instance_id: int) -> bool:
	var current := get_tree().current_scene
	return (
		current != null and str(current.name) == "Battle"
		and current.get_instance_id() != old_instance_id
	)


func _wait_until(condition: Callable, timeout_seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if bool(condition.call()):
			return true
		await get_tree().create_timer(0.01).timeout
	return bool(condition.call())


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _finish() -> void:
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures}
	var file := FileAccess.open(RESULT_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(result, "  "))
		file.close()
	print("LAN HOST: проверок %d, провалено %d" % [checks, failures.size()])
	for message in failures:
		print("  [FAIL] %s" % message)
	print("LAN HOST: " + ("PASSED" if failures.is_empty() else "FAILED"))
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0 if failures.is_empty() else 1)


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
