class_name LanAuthority
extends RefCounted
## Этап 9: авторитетная логика LAN-матча. Хост владеет MatchState и применяет
## команды обеих сторон; гость присылает только команды, а не готовые изменения
## состояния. Здесь проверяются сторона отправителя, фаза матча и владение
## объектами; конкретные правила (ресурсы, кулдауны, лимит двух защит, зоны
## высадки) по-прежнему проверяют MatchState и BattleState.
##
## Класс не знает о сети, сценах и UI — это позволяет тестировать правила
## команд в изоляции.

const SIDE_HOST := MatchState.SIDE_PLAYER
const SIDE_GUEST := MatchState.SIDE_OPPONENT
const DEFENSE_PHASES: Array[String] = ["preparation", "battle"]

var match_state: MatchState = null
var host_village: VillageState = null
var guest_village: VillageState = null
var host_fallback_granted := false
var host_fallback_grant := {}
var guest_fallback_granted := false
var guest_fallback_grant := {}
var host_ready_next_round := false
var guest_ready_next_round := false
var seed_value := 1


func create(
	balance_data: Dictionary, host: VillageState, guest: VillageState, seed_value_value: int = 1
) -> Dictionary:
	## Создаёт матч «деревня хоста против деревни гостя». Каждой стороне при
	## необходимости выдаётся страховочная армия (2 Кирилла + 2 Егора) в её
	## собственную копию деревни; матч идёт без бота.
	if host == null or guest == null:
		return _fail("no_village", "Нужны деревни обеих сторон")
	host_fallback_granted = false
	host_fallback_grant = {}
	guest_fallback_granted = false
	guest_fallback_grant = {}
	if MatchState.needs_fallback(host):
		host_fallback_grant = MatchState.grant_fallback(host, balance_data)
		host_fallback_granted = not host_fallback_grant.is_empty()
	if MatchState.needs_fallback(guest):
		guest_fallback_grant = MatchState.grant_fallback(guest, balance_data)
		guest_fallback_granted = not guest_fallback_grant.is_empty()
	if host.army_total() <= 0:
		return _fail("host_no_army", "У хозяина нет армии даже после страховочной выдачи")
	if guest.army_total() <= 0:
		return _fail("guest_no_army", "У гостя нет армии даже после страховочной выдачи")
	seed_value = seed_value_value
	host_village = host
	guest_village = guest
	match_state = MatchState.create_match(balance_data, host, guest, seed_value)
	match_state.fallback_granted = host_fallback_granted
	match_state.fallback_grant = host_fallback_grant.duplicate(true)
	match_state.bot_difficulty = ""
	match_state.bots.clear()
	match_state.network_role = "host"
	match_state.auto_deploy_placeholder = false
	host_ready_next_round = false
	guest_ready_next_round = false
	return _ok({
		"match": match_state,
		"host_fallback_granted": host_fallback_granted,
		"host_fallback_grant": host_fallback_grant.duplicate(true),
		"guest_fallback_granted": guest_fallback_granted,
		"guest_fallback_grant": guest_fallback_grant.duplicate(true),
	})


func guest_fallback_info() -> Dictionary:
	return {
		"granted": guest_fallback_granted,
		"grant": guest_fallback_grant.duplicate(true),
	}


func side_of_host() -> String:
	return SIDE_HOST


func side_of_guest() -> String:
	return SIDE_GUEST


func apply_command(sender_side: String, command: Dictionary) -> Dictionary:
	## Применяет команду, проверяя, что её отправитель — та сторона, которой
	## команда разрешена. Возвращает словарь {ok, reason, message, ...}.
	if match_state == null or match_state.battle == null:
		return _fail("no_match", "Матч ещё не создан")
	if sender_side != SIDE_HOST and sender_side != SIDE_GUEST:
		return _fail("bad_sender", "Неизвестная сторона отправителя")
	var command_type := str(command.get("type", ""))
	match command_type:
		"begin_battle":
			if match_state.phase != "preparation":
				return _fail("not_preparation", "Бой уже начался или недоступен")
			if not match_state.begin_battle():
				return _fail("not_preparation", "Не удалось начать бой")
			return _ok({"started_battle": true})
		"next_round_ready":
			return _next_round_ready(sender_side)
		"deploy":
			return _deploy(sender_side, command)
		"order_attack":
			return _order_attack(sender_side, command)
		"order_move":
			return _order_move(sender_side, command)
		"attack_ability":
			return _attack_ability(sender_side, command)
		"toggle_defense":
			return _toggle_defense(sender_side, command)
		"defense_mode":
			return _defense_mode(sender_side, command)
		"defense_ability":
			return _defense_ability(sender_side, command)
		"defense_target":
			return _defense_target(sender_side, command)
		_:
			return _fail("unknown_command", "Неизвестная команда")


func _next_round_ready(sender_side: String) -> Dictionary:
	if match_state.phase != "round_over":
		return _fail("not_round_over", "Следующий раунд сейчас недоступен")
	if sender_side == SIDE_HOST:
		host_ready_next_round = true
	else:
		guest_ready_next_round = true
	if not (host_ready_next_round and guest_ready_next_round):
		return _ok({"waiting": true, "message": "Ожидаем подтверждения второго игрока"})
	host_ready_next_round = false
	guest_ready_next_round = false
	if not match_state.start_next_round():
		return _fail("round_failed", "Не удалось начать следующий раунд")
	return _ok({"started_round": true, "round_index": match_state.round_index})


func _can_attack(sender_side: String) -> bool:
	return (
		match_state.phase == "battle"
		and sender_side == match_state.attacker_side
		and match_state.battle != null and match_state.battle.outcome == "ongoing"
	)


func _is_defender(sender_side: String) -> bool:
	return sender_side == match_state.defender_side


func _is_own_defense(building_id: int) -> bool:
	if match_state.battle == null:
		return false
	var building := match_state.battle.building_by_id(building_id)
	if building.is_empty() or not bool(building.get("alive", false)):
		return false
	return match_state.battle.is_defense_kind(str(building.get("kind", "")))


func _deploy(sender_side: String, command: Dictionary) -> Dictionary:
	if match_state.phase != "battle" or sender_side != match_state.attacker_side:
		return _fail("not_attacker", "Высадка доступна только атакующей стороне в бою")
	var kind := str(command.get("kind", ""))
	if kind not in BattleState.ATTACK_UNIT_KINDS:
		return _fail("unknown_kind", "Неизвестный тип воина")
	var cell := _cell_from_command(command.get("cell", null))
	if cell == GridMath.INVALID_CELL:
		return _fail("bad_cell", "Некорректная клетка высадки")
	return match_state.deploy_attacker_unit(kind, cell)


func _order_attack(sender_side: String, command: Dictionary) -> Dictionary:
	if not _can_attack(sender_side):
		return _fail("not_attacker", "Приказ доступен только атакующей стороне в бою")
	if sender_side != match_state.attacker_side:
		return _fail("not_attacker", "Нельзя командовать чужими воинами")
	var raw_units: Array = command.get("units", []) as Array
	var units: Array[int] = []
	for raw_id in raw_units:
		units.append(int(raw_id))
	if units.is_empty():
		return _fail("no_units", "Не выбрано ни одного воина")
	var target_id := int(command.get("target_id", -1))
	var target := match_state.battle.building_by_id(target_id)
	if target.is_empty() or not bool(target.get("alive", false)):
		return _fail("no_target", "Цель уже разрушена")
	return match_state.battle.order_attack(units, target_id)


func _attack_ability(sender_side: String, command: Dictionary) -> Dictionary:
	if not _can_attack(sender_side):
		return _fail("not_attacker", "Способность доступна только атакующей стороне в бою")
	var unit_id := int(command.get("unit_id", -1))
	if unit_id == -1:
		return _fail("no_unit", "Воин не выбран")
	return match_state.battle.activate_attack_ability(unit_id)


func _order_move(sender_side: String, command: Dictionary) -> Dictionary:
	if not _can_attack(sender_side):
		return _fail("not_attacker", "Приказ доступен только атакующей стороне в бою")
	var raw_units: Array = command.get("units", []) as Array
	var units: Array[int] = []
	for raw_id in raw_units:
		units.append(int(raw_id))
	if units.is_empty():
		return _fail("no_units", "Не выбрано ни одного воина")
	var cell := _cell_from_command(command.get("cell", null))
	if cell == GridMath.INVALID_CELL:
		return _fail("bad_cell", "Некорректная клетка приказа")
	return match_state.battle.order_move(units, cell)


func _toggle_defense(sender_side: String, command: Dictionary) -> Dictionary:
	if not _is_defender(sender_side) or match_state.phase not in DEFENSE_PHASES:
		return _fail("not_defender", "Защитой управляет только защищающаяся сторона")
	var defense_id := int(command.get("defense_id", -1))
	if not _is_own_defense(defense_id):
		return _fail("not_defense", "Это не ваше действующее защитное сооружение")
	return match_state.battle.toggle_defense(defense_id)


func _defense_mode(sender_side: String, command: Dictionary) -> Dictionary:
	if not _is_defender(sender_side) or match_state.phase not in DEFENSE_PHASES:
		return _fail("not_defender", "Режим защиты меняет только защищающаяся сторона")
	var defense_id := int(command.get("defense_id", -1))
	if not _is_own_defense(defense_id):
		return _fail("not_defense", "Это не ваше действующее защитное сооружение")
	var mode := str(command.get("mode", ""))
	if mode == "":
		return _fail("bad_mode", "Не указан режим прицеливания")
	return match_state.battle.set_defense_aim_mode(defense_id, mode)


func _defense_ability(sender_side: String, command: Dictionary) -> Dictionary:
	if not _is_defender(sender_side) or match_state.phase != "battle":
		return _fail("not_defender", "Способность защиты доступна только защищающейся стороне в бою")
	var defense_id := int(command.get("defense_id", -1))
	if not _is_own_defense(defense_id):
		return _fail("not_defense", "Это не ваше действующее защитное сооружение")
	return match_state.battle.activate_defense_ability(defense_id)


func _defense_target(sender_side: String, command: Dictionary) -> Dictionary:
	if not _is_defender(sender_side) or match_state.phase != "battle":
		return _fail("not_defender", "Ручную цель задаёт только защищающаяся сторона в бою")
	var defense_id := int(command.get("defense_id", -1))
	if not _is_own_defense(defense_id):
		return _fail("not_defense", "Это не ваше действующее защитное сооружение")
	var building := match_state.battle.building_by_id(defense_id)
	if str(building.get("aim_mode", "")) != "manual":
		return _fail("not_manual", "Защита не в ручном режиме")
	var unit_id := int(command.get("unit_id", -1))
	var unit := match_state.battle.unit_by_id(unit_id)
	if unit.is_empty() or not bool(unit.get("alive", false)):
		return _fail("no_unit", "Воин уже погиб")
	return match_state.battle.order_defense_target(defense_id, unit_id)


static func _cell_from_command(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value as Vector2i
	if value is Vector2:
		var point := value as Vector2
		return Vector2i(roundi(point.x), roundi(point.y))
	if value is Array and (value as Array).size() >= 2:
		return Vector2i(int((value as Array)[0]), int((value as Array)[1]))
	return GridMath.INVALID_CELL


static func _ok(extra: Dictionary = {}) -> Dictionary:
	var result := {"ok": true, "reason": "ok", "message": ""}
	result.merge(extra, true)
	return result


static func _fail(reason: String, message: String) -> Dictionary:
	return {"ok": false, "reason": reason, "message": message}
