extends Node
## Гость в двухпроцессном LAN-тесте этапа 9. Соединяется с хозяином на
## 127.0.0.1, отправляет свою деревню, получает снимки, в первом раунде
## командует защитой, во втором — атакой, проверяет финальную деревню.

const MAIN_PATH := "res://scenes/main/main.tscn"
const PORT := 24677
const SAVE_PATH := "res://tests/.tmp/lan_client_village.json"
const RESULT_PATH := "res://tests/.tmp/lan_client_result.json"
const ROUND1_FLAG := "res://tests/.tmp/lan_guest_round1.flag"
const FINAL_FLAG := "res://tests/.tmp/lan_guest_final.flag"

var failures: Array[String] = []
var checks := 0
var state: VillageState = null
var _command_results: Array[Dictionary] = []


func _ready() -> void:
	NetService.command_result.connect(_on_command_result)
	_run.call_deferred()


func _run() -> void:
	print("=== LAN-тест: ГОСТЬ ===")
	SaveStore.delete_all(SAVE_PATH)
	SaveStore.delete_all(RESULT_PATH)
	SaveStore.delete_all(ROUND1_FLAG)
	SaveStore.delete_all(FINAL_FLAG)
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
	main.hud._network_ip_edit.text = "127.0.0.1"
	main.hud._network_port_edit.text = str(PORT)
	await _frames(1)
	main.hud._network_join_button.pressed.emit()
	var connected_ok := await _wait_until(func() -> bool: return NetService.state == "connected", 15.0)
	check_true(connected_ok, "гость подключился к хозяину по 127.0.0.1")
	if not connected_ok:
		await _finish()
		return
	check_eq(NetService.role, "client", "гость в роли клиента")
	var battle_ok := await _wait_for_scene("Battle", 25.0)
	check_true(battle_ok, "гость перешёл в бой после команды хозяина")
	if not battle_ok:
		await _finish()
		return
	var bs: Node = get_tree().current_scene
	var m: MatchState = MatchService.match_state
	check_true(m != null, "клиентский вид матча создан")
	if m == null:
		await _finish()
		return
	check_eq(m.network_role, "guest", "матч помечен как гостевой")
	check_eq(m.bot_difficulty, "", "в сетевом матче нет бота")
	check_true(str(bs.match_hud._round_label.text).contains("СЕТЬ: ГОСТЬ"), "в HUD матча подпись сети: гость")
	check_eq(m.phase, "preparation", "первый раунд начинается с подготовки")
	check_eq(m.player_role(), "defender", "в первом раунде гость защищается")
	check_true(not m.auto_deploy_placeholder, "заглушка автовысадки отключена у гостя")
	# Защитник-гость в подготовке переключает свою пушку и ставит ручной режим.
	var guest_cannon_id := _defense_id_by_kind(m.battle, "cannon")
	check_true(guest_cannon_id != -1, "у гостя есть пушка")
	bs._toggle_defense(guest_cannon_id)
	bs._on_defense_mode_requested(guest_cannon_id, "manual")
	var guest_defense_ok := await _wait_until(
		func() -> bool: return _defense_changed(m, guest_cannon_id), 10.0
	)
	check_true(guest_defense_ok, "клиент получил снимок с переключённой пушкой и режимом manual")
	# Защитник не может высаживать: проверяем отказ авторитетного сервера.
	NetService.client_send_command({"type": "deploy", "kind": "kirill", "cell": [4, 20]})
	var rejected_ok := await _wait_command_reason("not_attacker", 8.0)
	check_true(rejected_ok, "сервер отклонил высадку от защитника")
	check_eq(m.battle.units.size(), 0, "после отклонённой высадки воинов на поле нет")
	var battle_phase_ok := await _wait_until(func() -> bool: return m.phase == "battle", 15.0)
	check_true(battle_phase_ok, "хозяин начал первый бой")
	if not battle_phase_ok:
		await _finish()
		return
	var host_units_ok := await _wait_until(func() -> bool: return _host_units_received(m), 15.0)
	check_true(host_units_ok, "клиент получил снимки с четырьмя воинами хозяина")
	check_eq(m.battle.units.size(), 4, "в бою четыре воина хозяина")
	if host_units_ok:
		_write_file(ROUND1_FLAG, "seen")
	var round_over_ok := await _wait_until(func() -> bool: return m.phase == "round_over", 15.0)
	check_true(round_over_ok, "гость получил конец первого раунда")
	if not round_over_ok:
		await _finish()
		return
	check_eq(int(m.round_result.get("stars", 0)), 3, "первый раунд — три звезды")
	await _frames(3)
	check_true(bs.match_hud._round_overlay.visible, "оверлей первого раунда показан гостю")
	bs.match_hud._round_button.pressed.emit()
	var old_id := bs.get_instance_id()
	var next_ok := await _wait_for_new_battle(old_id, 15.0)
	check_true(next_ok, "гость перешёл ко второму раунду")
	if not next_ok:
		await _finish()
		return
	bs = get_tree().current_scene
	m = MatchService.match_state
	check_eq(m.round_index, 1, "идёт второй раунд")
	check_eq(m.player_role(), "attacker", "во втором раунде гость атакует")
	# Хозяин в подготовке выключает свою пушку и ставит manual — это должно
	# прийти гостю снимком до начала боя.
	var host_cannon_id := _defense_id_by_kind(m.battle, "cannon")
	check_true(host_cannon_id != -1, "в бою видна пушка хозяина")
	var host_defense_ok := await _wait_until(
		func() -> bool: return _defense_changed(m, host_cannon_id), 12.0
	)
	check_true(host_defense_ok, "гость увидел ручной режим и выключенную пушку хозяина")
	await _frames(2)
	bs.match_hud._start_button.pressed.emit()
	var battle2_ok := await _wait_until(func() -> bool: return m.phase == "battle", 12.0)
	check_true(battle2_ok, "гость начал второй бой командой хозяину")
	if not battle2_ok:
		await _finish()
		return
	# Высадка двух Кириллов и двух Егоров через клиентские обработчики сцены.
	var cells := m.opponent_deploy_cells(4)
	check_eq(cells.size(), 4, "у гостя есть четыре клетки высадки")
	var plan: Array = [
		["kirill", cells[0]], ["kirill", cells[1]], ["egor", cells[2]], ["egor", cells[3]],
	]
	for item in plan:
		bs._set_deploy_kind(str(item[0]))
		bs._try_deploy(item[1])
	var deploy_ok := await _wait_until(func() -> bool: return m.battle.units.size() >= 4, 10.0)
	check_true(deploy_ok, "команды высадки гостя дошли до сервера")
	check_eq(m.battle.units.size(), 4, "клиент увидел четырёх своих воинов")
	if not deploy_ok:
		await _finish()
		return
	var kirill_id := -1
	var egor_id := -1
	for unit in m.battle.alive_units():
		if str(unit["kind"]) == "kirill":
			kirill_id = int(unit["id"])
		elif str(unit["kind"]) == "egor":
			egor_id = int(unit["id"])
	check_true(kirill_id != -1, "найден Кирилл гостя")
	check_true(egor_id != -1, "найден Егор гостя")
	var selected_units: Array[int] = [kirill_id]
	bs.set("_selected", selected_units)
	var host_brewery_id := int(m.opponent_village.brewery()["id"])
	bs._order_attack_on(host_brewery_id)
	var order_ok := await _wait_until(
		func() -> bool: return _unit_has_target(m, kirill_id, host_brewery_id), 8.0
	)
	check_true(order_ok, "приказ гостя атаковать Пивоварню хозяина применён сервером")
	var empty_selection: Array[int] = []
	bs.set("_selected", empty_selection)
	if egor_id != -1:
		# Кнопка способности сама выбирает готового Егора и отправляет команду.
		bs._on_attack_ability_requested("egor")
	var ability_ok := await _wait_until(
		func() -> bool: return _any_egor_on_ability_cooldown(m), 8.0
	)
	check_true(ability_ok, "способность «Дальний залп» гостя применена сервером")
	var final_ok := await _wait_until(func() -> bool: return _guest_final_received(), 15.0)
	check_true(final_ok, "гость получил match_over и свою итоговую деревню")
	if not final_ok:
		await _finish()
		return
	check_true(not str(m.match_result.get("winner", "")) == "", "итог матча определён для гостя")
	check_true(not m.match_result.get("player_attack", {}).is_empty(), "атака гостя есть в итоге")
	check_eq(VillageService.state.resources, {"melnik": 100, "badlight": 40}, "гость получил участие 100/40")
	check_eq(VillageService.state.army_total(), 0, "итоговая армия гостя израсходована и применена локально")
	_write_file(FINAL_FLAG, "final")
	var home_ok := await _wait_for_scene("Main", 15.0)
	check_true(home_ok, "гость вернулся в деревню после закрытия матча хозяином")
	if home_ok:
		check_true(not NetService.has_session(), "сетевая сессия закрыта у гостя")
		check_eq(VillageService.state.resources, {"melnik": 100, "badlight": 40}, "финальные ресурсы сохранены в деревне гостя")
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


func _on_command_result(_request_id: int, result: Dictionary) -> void:
	_command_results.append(result.duplicate(true))


func _any_egor_on_ability_cooldown(match_state: MatchState) -> bool:
	for unit in match_state.battle.units.values():
		if str(unit.get("kind", "")) == "egor" and int(unit.get("ability_cooldown", 0)) > 0:
			return true
	return false


func _wait_command_reason(reason: String, timeout_seconds: float) -> bool:
	return await _wait_until(
		func() -> bool: return _has_command_reason(reason), timeout_seconds
	)


func _has_command_reason(reason: String) -> bool:
	for result in _command_results:
		if not bool(result.get("ok", true)) and str(result.get("reason", "")) == reason:
			return true
	return false


func _defense_changed(m: MatchState, defense_id: int) -> bool:
	if defense_id == -1:
		return false
	var building := m.battle.building_by_id(defense_id)
	return (
		not building.is_empty()
		and str(building.get("aim_mode", "")) == "manual"
		and not bool(building.get("active", true))
	)


func _host_units_received(m: MatchState) -> bool:
	var counts := {"kirill": 0, "egor": 0}
	for unit in m.battle.alive_units():
		var kind := str(unit["kind"])
		if counts.has(kind):
			counts[kind] = int(counts[kind]) + 1
	return int(counts["kirill"]) == 2 and int(counts["egor"]) == 2


func _unit_has_target(m: MatchState, unit_id: int, target_id: int) -> bool:
	var unit := m.battle.unit_by_id(unit_id)
	return (
		not unit.is_empty()
		and int(unit.get("target_id", -1)) == target_id
		and bool(unit.get("explicit", false))
	)


func _guest_final_received() -> bool:
	var m := MatchService.match_state
	if m == null or m.phase != "match_over":
		return false
	return (
		VillageService.state != null
		and int(VillageService.state.resources.get("melnik", -1)) == 100
		and int(VillageService.state.resources.get("badlight", -1)) == 40
		and VillageService.state.army_total() == 0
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
	print("LAN CLIENT: проверок %d, провалено %d" % [checks, failures.size()])
	for message in failures:
		print("  [FAIL] %s" % message)
	print("LAN CLIENT: " + ("PASSED" if failures.is_empty() else "FAILED"))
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
