class_name BattleState
extends RefCounted
## Боевая симуляция: детерминированные тики, высадка воинов на любой свободной
## клетке вне 4-клеточного радиуса от живых зданий и стен,
## непрерывное движение по сглаженным маршрутам (A* — опорный обход препятствий),
## приказы атаковать выбранную цель или идти в клетку с остановкой, ответная
## атака и помощь союзникам, рассредоточение вокруг целей, автоатака ближайшего
## здания, ломание мешающих стен, а также защитные
## сооружения: не более двух активных, задержка включения, три режима
## прицеливания, пушка со взрывом и кран с непрерывной струёй. Этап 5:
## способности воинов и защит с перезарядкой, Артём как герой защиты.
## Без узлов и отрисовки.

## Штраф за проход через стену. Достаточно большой, чтобы при наличии
## открытого обхода (даже в десяток клеток) воин обходил стену, а не ломал её.
const WALL_PATH_COST := 40.0
const TRAINABLE_KINDS: Array[String] = ["kirill", "egor", "lev"]
const ATTACK_UNIT_KINDS: Array[String] = ["kirill", "egor", "lev", "artem"]
const ATTACK_HERO_KIND := "artem"
const DIRECTIONS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const ARTEM_TARGET_ID := -2
const ARTEM_TARGET_KIND := "artem"
const MOVE_TARGET_ID := -3
const MOVE_TARGET_KIND := "move"
const NO_GOAL := Vector2(-99999.0, -99999.0)
## Минимальная дистанция между центрами двух живых воинов. Она не даёт им
## сходиться в одну точку и помогает расходиться вокруг построек.
const UNIT_SEPARATION := 0.72
const UNIT_BODY_RADIUS := 0.2
const MOVE_ARRIVAL_EPSILON := 0.08
const ALLY_HELP_RADIUS := 2.0
## Запас вокруг прямоугольника следа каждого живого здания, внутри которого
## нельзя высаживать воинов. Измеряется евклидовым расстоянием от клетки до
## ближайшей клетки следа (та же метрика, что у дальности атаки).
const DEPLOY_BUFFER_RADIUS := 4.0

var balance: Dictionary = {}
var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO
var village_origin := Vector2i.ZERO
var tick_rate := 20
var tick_seconds := 0.05

# id -> {id, kind, origin, size, level, hp, max_hp, alive, is_wall}
var buildings: Dictionary = {}
# id -> {id, kind, pos: Vector2, cell: Vector2i, hp, max_hp, target_id,
#        blocking_wall_id, path: Array[Vector2] (непрерывные точки маршрута),
#        path_target_id, path_goal, move_target, hold_position, cooldown, state,
#        facing, explicit, alive}
var units: Dictionary = {}
## Артём — герой защиты (не входит в units атакующего): создаётся у алтаря.
var artem: Dictionary = {}
## Артём в атаке — отдельный герой на стороне атакующего. Он доступен, если
## в атакующей деревне есть Алтарь Артёма, не занимает reserve обычных воинов
## и не списывается из постоянной армии. Живёт в units с kind == "artem".
var attacker_artem_available := false
var attacker_artem_deployed := false
## Уровень Пивоварни атакующей деревни. От него зависит открытие способностей
## воинов; в тренировке это Пивоварня той же деревни, что и у защитника.
var attacker_brewery_level := 1
var reserve: Dictionary = {"kirill": 0, "egor": 0, "lev": 0}
var ticks := 0
var outcome := "ongoing"       ## ongoing | victory | defeat
var events: Array[Dictionary] = []
var command_log: Array[Dictionary] = []
var next_unit_id := 1
var rng := RandomNumberGenerator.new()
## Радиус запретной зоны высадки. В игре всегда 4; контролируемые тестовые
## арены выставляют 0, чтобы проверять бой независимо от правил расстановки.
var deploy_buffer_radius := DEPLOY_BUFFER_RADIUS

var _occupancy: Dictionary = {}


static func create_training(balance_data: Dictionary, village: VillageState, seed_value: int = 1) -> BattleState:
	## Тренировка: одна и та же деревня — и атакующая, и защищающаяся сторона.
	return create_versus(balance_data, village, village, seed_value)


static func create_versus(
	balance_data: Dictionary, attacker_village: VillageState, defender_village: VillageState,
	seed_value: int = 1
) -> BattleState:
	## Снимок боя для матча: армия берётся у атакующей деревни, постройки — у
	## защищающейся. Обе деревни остаются нетронутыми; расход армии выполняет
	## вызывающая сторона через единый метод высадки.
	var battle := BattleState.new()
	battle.balance = balance_data
	var world: Dictionary = balance_data["world"]
	battle.grid_size = Vector2i(int(world["width"]), int(world["height"]))
	battle.tile_size = Vector2i(int(world["tile_width"]), int(world["tile_height"]))
	var zone: Dictionary = world["building_zone"]
	battle.village_size = Vector2i(int(zone["width"]), int(zone["height"]))
	battle.village_origin = GridMath.building_origin(battle.grid_size, battle.village_size)
	battle.tick_rate = int(balance_data["time"]["ticks_per_second"])
	battle.tick_seconds = 1.0 / float(battle.tick_rate)
	battle.rng.seed = seed_value
	for kind in TRAINABLE_KINDS:
		battle.reserve[kind] = int(attacker_village.army.get(kind, 0))
	battle.attacker_artem_available = village_has_altar(attacker_village)
	battle.attacker_artem_deployed = false
	battle.attacker_brewery_level = attacker_village.brewery_level()
	for source in defender_village.buildings:
		var kind := str(source["kind"])
		var level := int(source["level"])
		var origin: Vector2i = source["origin"]
		var footprint_size := BuildingRules.footprint(battle.balance, kind)
		var entry := BuildingRules.level_entry(battle.balance, kind, level)
		var max_hp := int(entry.get("hp", 1))
		var building := {
			"id": int(source["id"]),
			"kind": kind,
			"origin": origin,
			"size": footprint_size,
			"level": level,
			"hp": max_hp,
			"max_hp": max_hp,
			"alive": true,
			"is_wall": kind == "wall",
		}
		battle.buildings[int(building["id"])] = building
		for dy in range(footprint_size.y):
			for dx in range(footprint_size.x):
				battle._occupancy[origin + Vector2i(dx, dy)] = int(building["id"])
	battle._ensure_defense_data()
	battle.auto_activate_defenses()
	return battle


static func village_has_altar(village: VillageState) -> bool:
	## Алтарь — источник Артёма и в защите, и в атаке.
	if village == null:
		return false
	for building in village.buildings:
		if str(building.get("kind", "")) == "altar":
			return true
	return false


func _ok(extra: Dictionary = {}) -> Dictionary:
	var result := {"ok": true, "reason": "ok", "message": ""}
	result.merge(extra, true)
	return result


func _fail(reason_code: String, message: String) -> Dictionary:
	return {"ok": false, "reason": reason_code, "message": message}


func building_by_id(building_id: int) -> Dictionary:
	return buildings.get(building_id, {}) as Dictionary


func building_at(cell: Vector2i) -> Dictionary:
	if not _occupancy.has(cell):
		return {}
	return building_by_id(int(_occupancy[cell]))


func unit_by_id(unit_id: int) -> Dictionary:
	return units.get(unit_id, {}) as Dictionary


func alive_units() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ids := units.keys()
	ids.sort()
	for id in ids:
		if bool(units[id]["alive"]):
			result.append(units[id])
	return result


func destruction_stats() -> Dictionary:
	## Процент разрушения для матча: только не-стены. Уничтоженная Пивоварня
	## отмечается отдельно для правила звёзд.
	var total := 0
	var destroyed := 0
	var brewery_destroyed := false
	for building in buildings.values():
		if bool(building.get("is_wall", false)):
			continue
		total += 1
		if not bool(building["alive"]):
			destroyed += 1
			if str(building["kind"]) == "brewery":
				brewery_destroyed = true
	var percent := 0.0
	if total > 0:
		percent = float(destroyed) * 100.0 / float(total)
	return {
		"total": total, "destroyed": destroyed, "percent": percent,
		"brewery_destroyed": brewery_destroyed,
	}


func distance_to_building(position: Vector2, building: Dictionary) -> float:
	## Расстояние от точки до прямоугольника постройки (для бота и проверок).
	return _distance_to_building(position, building)


func targets_near(position: Vector2, radius: float, include_walls: bool = true) -> int:
	## Число живых целей рядом с точкой: постройки (по желанию и стены) и Артём.
	## Используется ботом-атакующим для условия «рядом 2 и более целей».
	var count := 0
	for building in buildings.values():
		if not bool(building["alive"]):
			continue
		if not include_walls and bool(building.get("is_wall", false)):
			continue
		if _distance_to_building(position, building) <= radius + 0.0001:
			count += 1
	if _artem_is_alive() and ((artem["pos"] as Vector2) - position).length() <= radius + 0.0001:
		count += 1
	return count


func wall_ids_on_path(unit_id: int, target_building_id: int) -> Array[int]:
	## Стены, которые A*-путь воина к цели реально проходит насквозь. Порядок —
	## от воина к цели. Нужно боту-атакующему для приказа Льву ломать стены.
	var result: Array[int] = []
	var unit := unit_by_id(unit_id)
	var target := building_by_id(target_building_id)
	if unit.is_empty() or not bool(unit["alive"]) or target.is_empty() or not bool(target["alive"]):
		return result
	var path: Array = _find_path(unit, target)
	for raw_cell in path:
		var cell: Vector2i = raw_cell
		var occupant_id := int(_occupancy.get(cell, -1))
		if occupant_id == -1 or occupant_id == target_building_id:
			continue
		var wall := building_by_id(occupant_id)
		if wall.is_empty() or not bool(wall["alive"]) or not bool(wall.get("is_wall", false)):
			continue
		if not result.has(occupant_id):
			result.append(occupant_id)
	return result


func unit_at_cell(cell: Vector2i) -> Dictionary:
	for unit in units.values():
		if bool(unit["alive"]) and Vector2i(roundi(unit["pos"].x), roundi(unit["pos"].y)) == cell:
			return unit
	return {}


func reserve_total() -> int:
	var total := 0
	for kind in TRAINABLE_KINDS:
		total += int(reserve.get(kind, 0))
	return total


func attacker_artem_pending() -> bool:
	## Герой ещё не высажен и ждёт своего часа. reserve_total() намеренно
	## считает только обычных воинов, поэтому ожидающий Артём проверяется
	## отдельно в условии поражения.
	return attacker_artem_available and not attacker_artem_deployed


func _cell_in_deploy_buffer(cell: Vector2i) -> bool:
	if deploy_buffer_radius <= 0.0:
		return false
	for raw_id in buildings.keys():
		var building: Dictionary = buildings[raw_id]
		if not bool(building.get("alive", false)):
			continue
		if _distance_cell_to_building(cell, building) <= deploy_buffer_radius + 0.0001:
			return true
	return false


func check_deploy_cell(cell: Vector2i) -> Dictionary:
	## Геометрия высадки без привязки к типу и резерву. Этим же пользуются бот
	## и заглушка соперника, чтобы не выбирать заведомо запрещённые клетки.
	if not GridMath.in_bounds(cell, grid_size):
		return _fail("outside_map", "Клетка вне поля")
	if _occupancy.has(cell):
		return _fail("occupied", "Клетка занята постройкой")
	if _cell_in_deploy_buffer(cell):
		return _fail("deploy_buffer", "Нельзя высаживать воинов в пределах 4 клеток от зданий и стен")
	return _ok()


func can_deploy(kind: String, cell: Vector2i) -> Dictionary:
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	if kind not in ATTACK_UNIT_KINDS:
		return _fail("unknown", "Неизвестный тип воина")
	if kind == ATTACK_HERO_KIND:
		if not attacker_artem_available:
			return _fail("artem_unavailable", "Артём не участвует в атаке: в атакующей деревне нужен Алтарь Артёма")
		if attacker_artem_deployed:
			return _fail("artem_deployed", "Артём уже высажен")
	elif int(reserve.get(kind, 0)) <= 0:
		return _fail("no_reserve", "В резерве не осталось воинов этого типа")
	return check_deploy_cell(cell)


func deploy_unit(kind: String, cell: Vector2i) -> Dictionary:
	var check := can_deploy(kind, cell)
	if not bool(check["ok"]):
		return check
	var fighter: Dictionary = balance["fighters"][kind]
	var unit := {
		"id": next_unit_id,
		"kind": kind,
		"pos": Vector2(cell),
		"hp": int(fighter["hp"]),
		"max_hp": int(fighter["hp"]),
		"target_id": -1,
		"blocking_wall_id": -1,
		"path": [],
		"path_target_id": -1,
		"path_goal": NO_GOAL,
		"move_target": Vector2.ZERO,
		"hold_position": false,
		"assisting": false,
		"assist_return": {},
		"cooldown": 0,
		"state": "idle",
		"facing": Vector2(1, 0),
		"explicit": false,
		"alive": true,
		"target_kind": "building",
		"ability_cooldown": 0,
		"shield_ticks": 0,
		"volley_ticks": 0,
		"long_shots_left": 0,
		"boost_ready": false,
		"slow_ticks": 0,
		"slow_percent": 0.0,
		"stun_ticks": 0,
		"damage_pending": 0.0,
	}
	units[next_unit_id] = unit
	next_unit_id += 1
	if kind == ATTACK_HERO_KIND:
		# Герой приходит с Алтарём: постоянная армия и reserve обычных воинов
		# не расходуются.
		attacker_artem_deployed = true
	else:
		reserve[kind] = int(reserve[kind]) - 1
	command_log.append({"tick": ticks, "type": "deploy", "kind": kind, "cell": [cell.x, cell.y]})
	events.append({"type": "unit_deployed", "id": int(unit["id"]), "kind": kind, "cell": cell})
	return _ok({"id": int(unit["id"]), "unit": unit})


func order_attack(unit_ids: Array, target_id: int) -> Dictionary:
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	var target := building_by_id(target_id)
	if target.is_empty() or not bool(target["alive"]):
		return _fail("no_target", "Цель уже разрушена")
	var affected: Array[int] = []
	for raw_id in unit_ids:
		var unit_id := int(raw_id)
		var unit := unit_by_id(unit_id)
		if unit.is_empty() or not bool(unit["alive"]):
			continue
		unit["target_id"] = target_id
		unit["blocking_wall_id"] = -1
		unit["path"] = []
		unit["path_target_id"] = -1
		unit["path_goal"] = NO_GOAL
		unit["move_target"] = Vector2.ZERO
		unit["hold_position"] = false
		unit["assisting"] = false
		unit["assist_return"] = {}
		unit["explicit"] = true
		unit["target_kind"] = "building"
		affected.append(unit_id)
	if affected.is_empty():
		return _fail("no_units", "Не выбрано ни одного живого воина")
	command_log.append({"tick": ticks, "type": "order", "units": affected, "target": target_id})
	return _ok({"count": affected.size(), "target": target_id})


func order_move(unit_ids: Array, cell: Vector2i) -> Dictionary:
	## Приказ идти в выбранную клетку. В отличие от автоатаки, по прибытии воин
	## остаётся на месте до нового приказа или пока его не атакуют.
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	if not GridMath.in_bounds(cell, grid_size):
		return _fail("outside_map", "Клетка вне поля")
	var occupied := building_at(cell)
	if not occupied.is_empty() and bool(occupied["alive"]):
		return _fail("occupied", "Клетка занята постройкой")
	var affected: Array[int] = []
	for raw_id in unit_ids:
		var unit_id := int(raw_id)
		var unit := unit_by_id(unit_id)
		if not unit.is_empty() and bool(unit["alive"]):
			affected.append(unit_id)
	if affected.is_empty():
		return _fail("no_units", "Не выбрано ни одного живого воина")
	affected.sort()
	var used_goals: Array[Vector2] = []
	for index in range(affected.size()):
		var unit := unit_by_id(affected[index])
		var goal := _formation_goal_for_cell(cell, index, used_goals)
		used_goals.append(goal)
		_ensure_unit_ability_fields(unit)
		unit["target_kind"] = MOVE_TARGET_KIND
		unit["target_id"] = -1
		unit["blocking_wall_id"] = -1
		unit["path"] = []
		unit["path_target_id"] = MOVE_TARGET_ID
		unit["path_goal"] = NO_GOAL
		unit["move_target"] = goal
		unit["explicit"] = true
		unit["hold_position"] = false
		unit["assisting"] = false
		unit["assist_return"] = {}
		if (unit["pos"] as Vector2).distance_to(goal) <= MOVE_ARRIVAL_EPSILON:
			_finish_move_order(unit)
	command_log.append({
		"tick": ticks, "type": "move", "units": affected, "cell": [cell.x, cell.y],
	})
	return _ok({"count": affected.size(), "cell": cell})


func _finish_move_order(unit: Dictionary) -> void:
	unit["target_kind"] = "building"
	unit["target_id"] = -1
	unit["blocking_wall_id"] = -1
	unit["path"] = []
	unit["path_target_id"] = -1
	unit["path_goal"] = NO_GOAL
	unit["move_target"] = Vector2.ZERO
	unit["explicit"] = true
	unit["hold_position"] = true
	unit["assisting"] = false
	unit["assist_return"] = {}
	unit["state"] = "idle"
	events.append({
		"type": "unit_move_finished", "id": int(unit["id"]), "unit_id": int(unit["id"]),
		"kind": str(unit["kind"]), "pos": unit["pos"],
	})


# ---------------------------------------------------------------------------
# Способности воинов и защит (этап 5): перезарядка, эффекты, замедление
# ---------------------------------------------------------------------------

func _ticks_for_seconds(seconds: float) -> int:
	return int(round(maxf(0.0, seconds) * float(tick_rate)))


func _fighter_ability(kind: String) -> Dictionary:
	var fighter: Dictionary = (balance.get("fighters", {}) as Dictionary).get(kind, {}) as Dictionary
	return fighter.get("ability", {}) as Dictionary


func attack_ability_unlock_level(kind: String) -> int:
	return int(_fighter_ability(kind).get("unlock_brewery_level", 1))


func attack_ability_unlocked(kind: String) -> bool:
	## Способности обычных воинов и Артёма открываются на 2 уровне Пивоварни.
	## У Кирилла способности нет, поэтому он никогда не считается готовым.
	return (
		not _fighter_ability(kind).is_empty()
		and attacker_brewery_level >= attack_ability_unlock_level(kind)
	)


func _defense_ability(kind: String) -> Dictionary:
	var defense: Dictionary = (balance.get("defenses", {}) as Dictionary).get(kind, {}) as Dictionary
	return defense.get("ability", {}) as Dictionary


func unit_ability_ready(unit_id: int) -> bool:
	var unit := unit_by_id(unit_id)
	if unit.is_empty() or not bool(unit["alive"]):
		return false
	_ensure_unit_ability_fields(unit)
	var kind := str(unit["kind"])
	return int(unit["ability_cooldown"]) <= 0 and attack_ability_unlocked(kind)


func unit_ability_seconds_left(unit_id: int) -> float:
	var unit := unit_by_id(unit_id)
	if unit.is_empty() or not bool(unit["alive"]):
		return 0.0
	_ensure_unit_ability_fields(unit)
	return float(int(unit["ability_cooldown"])) * tick_seconds


func attack_ability_type_info(kind: String) -> Dictionary:
	## Сводка для кнопки способности типа воина: готов ли хоть один живой воин,
	## минимальная перезарядка среди живых (её и показывает круг).
	var ability := _fighter_ability(kind)
	var unlock_level := attack_ability_unlock_level(kind)
	var unlocked := attack_ability_unlocked(kind)
	var result := {
		"kind": kind, "label": str(ability.get("label", "")),
		"ability_id": str(ability.get("id", "")), "alive": 0, "ready": false,
		"ready_count": 0, "cooldown_ticks": 0,
		"cooldown_total_ticks": _ticks_for_seconds(float(ability.get("cooldown_seconds", 0.0))),
		"unlocked": unlocked, "unlock_brewery_level": unlock_level,
	}
	if ability.is_empty():
		return result
	var alive_count := 0
	var ready_count := 0
	var min_cooldown := -1
	var ids := units.keys()
	ids.sort()
	for raw_id in ids:
		var unit: Dictionary = units[raw_id]
		if not bool(unit["alive"]) or str(unit["kind"]) != kind:
			continue
		_ensure_unit_ability_fields(unit)
		alive_count += 1
		var cooldown_ticks := int(unit["ability_cooldown"])
		if unlocked and cooldown_ticks <= 0:
			ready_count += 1
		if min_cooldown == -1 or cooldown_ticks < min_cooldown:
			min_cooldown = cooldown_ticks
	result["alive"] = alive_count
	result["ready_count"] = ready_count
	result["ready"] = unlocked and ready_count > 0
	result["cooldown_ticks"] = maxi(0, min_cooldown) if alive_count > 0 else 0
	return result


func activate_attack_ability(unit_id: int) -> Dictionary:
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	var unit := unit_by_id(unit_id)
	if unit.is_empty() or not bool(unit["alive"]):
		return _fail("no_unit", "Воин уже погиб")
	_ensure_unit_ability_fields(unit)
	var kind := str(unit["kind"])
	var ability := _fighter_ability(kind)
	if ability.is_empty():
		return _fail("no_ability", "У этого воина нет способности")
	if not attack_ability_unlocked(kind):
		return _fail(
			"ability_locked",
			"Способность откроется на %d уровне Пивоварни" % attack_ability_unlock_level(kind)
		)
	if int(unit["stun_ticks"]) > 0:
		return _fail("stunned", "Воин оглушён и не может применить способность")
	if int(unit["ability_cooldown"]) > 0:
		var seconds := float(int(unit["ability_cooldown"])) * tick_seconds
		return _fail("cooldown", ("Способность перезаряжается: %.1f с" % seconds).replace(".", ","))
	var cooldown_ticks := _ticks_for_seconds(float(ability.get("cooldown_seconds", 0.0)))
	match kind:
		"egor":
			# Счётчик только следующих выстрелов: время его не уменьшает.
			unit["long_shots_left"] = maxi(0, int(ability.get("long_shots", 0)))
		"lev":
			unit["boost_ready"] = true
		"artem":
			# «Удар о землю» атакующего героя бьёт постройки в радиусе 2 и
			# задевает защищающегося Артёма, если тот стоит рядом. Здания не
			# имеют оглушения; защитный Артём получает stun_ticks.
			var center: Vector2 = unit["pos"]
			var radius := float(ability.get("radius", 2.0))
			var damage := float(ability.get("damage", 0.0))
			var stun_ticks := _ticks_for_seconds(float(ability.get("stun_seconds", 0.0)))
			var hit_buildings: Array[int] = []
			var building_ids := buildings.keys()
			building_ids.sort()
			for raw_building_id in building_ids:
				var building := building_by_id(int(raw_building_id))
				if bool(building["alive"]) and _building_any_cell_within(building, center, radius):
					hit_buildings.append(int(building["id"]))
			var hit_artem := (
				_artem_is_alive()
				and ((artem["pos"] as Vector2) - center).length() <= radius + 0.0001
			)
			events.append({
				"type": "attack_artem_slam", "unit_id": unit_id, "center": center,
				"radius": radius, "hit_buildings": hit_buildings, "hit_artem": hit_artem,
			})
			for raw_building_id in hit_buildings:
				_damage_building(building_by_id(int(raw_building_id)), damage, unit)
			if _artem_is_alive() and ((artem["pos"] as Vector2) - center).length() <= radius + 0.0001:
				_damage_artem(damage, unit)
				if _artem_is_alive() and stun_ticks > 0:
					artem["stun_ticks"] = maxi(int(artem.get("stun_ticks", 0)), stun_ticks)
		_:
			return _fail("no_ability", "У этого воина нет способности")
	unit["ability_cooldown"] = cooldown_ticks
	var ability_id := str(ability.get("id", ""))
	events.append({"type": "ability_used", "side": "attacker", "unit_id": unit_id, "kind": kind, "ability": ability_id})
	command_log.append({"tick": ticks, "type": "ability", "side": "attacker", "unit": unit_id, "ability": ability_id})
	return _ok({"unit": unit_id, "kind": kind, "ability": ability_id, "cooldown_ticks": cooldown_ticks})


func defense_ability_state(defense_id: int) -> Dictionary:
	_ensure_defense_data()
	var building := building_by_id(defense_id)
	if building.is_empty() or not is_defense_kind(str(building["kind"])):
		return _fail("not_defense", "Это не защитное сооружение")
	var kind := str(building["kind"])
	var ability := _defense_ability(kind)
	if ability.is_empty():
		return _fail("no_ability", "У этого сооружения нет способности")
	if not bool(building["alive"]):
		return _fail("destroyed", "Сооружение уже разрушено")
	if not bool(building.get("active", false)):
		return _fail("inactive", "Сначала включите сооружение")
	if int(building["arm_ticks_left"]) > 0:
		return _fail("arming", "Сооружение ещё готовится к стрельбе")
	if kind == "altar" and not _artem_can_serve(building):
		return _fail("artem_dead", "Артём погиб — алтарь до конца боя не работает")
	if int(building["ability_cooldown"]) > 0:
		var seconds := float(int(building["ability_cooldown"])) * tick_seconds
		return _fail("cooldown", ("Способность перезаряжается: %.1f с" % seconds).replace(".", ","))
	return _ok({"id": defense_id})


func activate_defense_ability(defense_id: int) -> Dictionary:
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	var state := defense_ability_state(defense_id)
	if not bool(state["ok"]):
		return state
	var building := building_by_id(defense_id)
	var kind := str(building["kind"])
	var ability := _defense_ability(kind)
	var cooldown_ticks := _ticks_for_seconds(float(ability.get("cooldown_seconds", 0.0)))
	match kind:
		"cannon":
			building["salvo_ready"] = true
		"crane":
			building["pressure_ticks"] = _ticks_for_seconds(float(ability.get("duration_seconds", 0.0)))
			building["overheat_ticks"] = 0
		"altar":
			if not _artem_is_alive():
				return _fail("artem_dead", "Артём погиб — алтарь не работает")
			var center: Vector2 = artem["pos"]
			var radius := float(ability.get("radius", 2.0))
			var damage := float(ability.get("damage", 0.0))
			var stun_ticks := _ticks_for_seconds(float(ability.get("stun_seconds", 0.0)))
			var hit_units: Array[int] = []
			var ids := units.keys()
			ids.sort()
			for raw_id in ids:
				var unit: Dictionary = units[raw_id]
				if not bool(unit["alive"]):
					continue
				if ((unit["pos"] as Vector2) - center).length() <= radius + 0.0001:
					hit_units.append(int(raw_id))
			events.append({
				"type": "artem_slam", "altar_id": defense_id, "center": center,
				"radius": radius, "hit_units": hit_units,
			})
			for raw_id in hit_units:
				var unit := unit_by_id(int(raw_id))
				if not bool(unit["alive"]):
					continue
				_damage_unit(unit, damage, building, true)
				if bool(unit["alive"]):
					unit["stun_ticks"] = maxi(int(unit["stun_ticks"]), stun_ticks)
		_:
			return _fail("no_ability", "У этого сооружения нет способности")
	building["ability_cooldown"] = cooldown_ticks
	var ability_id := str(ability.get("id", ""))
	events.append({"type": "ability_used", "side": "defender", "defense_id": defense_id, "kind": kind, "ability": ability_id})
	command_log.append({"tick": ticks, "type": "ability", "side": "defender", "defense": defense_id, "ability": ability_id})
	return _ok({"defense": defense_id, "kind": kind, "ability": ability_id, "cooldown_ticks": cooldown_ticks})


func _apply_slow(unit: Dictionary, percent: float, ticks: int) -> void:
	if not bool(unit["alive"]) or percent <= 0.0 or ticks <= 0:
		return
	_ensure_unit_ability_fields(unit)
	var was_slowed := int(unit["slow_ticks"]) > 0
	# Замедление ставится в фазе защит и сразу уменьшается в фазе воинов этого же тика.
	# +1 даёт ровно ticks тиков реального замедления.
	unit["slow_ticks"] = maxi(int(unit["slow_ticks"]), ticks + 1)
	var previous := float(unit["slow_percent"]) if was_slowed else 0.0
	unit["slow_percent"] = maxf(previous, percent)


func _effective_speed(unit: Dictionary) -> float:
	var speed := _speed(unit)
	if str(unit["kind"]) == "lev" and bool(unit.get("boost_ready", false)):
		speed *= maxf(1.0, float(_fighter_ability("lev").get("speed_multiplier", 1.0)))
	if int(unit.get("slow_ticks", 0)) > 0:
		speed *= 1.0 - clampf(float(unit.get("slow_percent", 0.0)) / 100.0, 0.0, 0.9)
	return speed


func _attack_interval_for(unit: Dictionary, fighter: Dictionary) -> int:
	## Интервал атаки с учётом замедления.
	var interval := float(fighter.get("attack_interval_ticks", 1))
	if int(unit.get("slow_ticks", 0)) > 0:
		interval /= maxf(0.1, 1.0 - clampf(float(unit["slow_percent"]) / 100.0, 0.0, 0.9))
	return maxi(1, int(ceil(interval)))


func _aggressor_from_source(source: Dictionary, artem_hit: bool) -> Dictionary:
	if artem_hit:
		if _artem_is_alive():
			return {"kind": ARTEM_TARGET_KIND, "id": ARTEM_TARGET_ID}
		return {}
	var building_id := int(source.get("id", -1))
	if building_id < 0:
		return {}
	var building := building_by_id(building_id)
	if building.is_empty() or not bool(building["alive"]):
		return {}
	return {"kind": "building", "id": building_id}


func _unit_targets_aggressor(unit: Dictionary, aggressor: Dictionary) -> bool:
	if str(unit.get("target_kind", "building")) != str(aggressor.get("kind", "building")):
		return false
	if str(aggressor.get("kind", "building")) == ARTEM_TARGET_KIND:
		return true
	return int(unit.get("target_id", -1)) == int(aggressor.get("id", -1))


func _unit_has_live_target(unit: Dictionary) -> bool:
	if not bool(unit.get("alive", false)):
		return false
	var target_kind := str(unit.get("target_kind", "building"))
	if target_kind == ARTEM_TARGET_KIND:
		return _artem_is_alive()
	if target_kind != "building":
		return false
	var target_id := int(unit.get("target_id", -1))
	if target_id < 0:
		return false
	var target := building_by_id(target_id)
	return not target.is_empty() and bool(target["alive"])


func _assign_retaliation_target(unit: Dictionary, aggressor: Dictionary, force: bool = false) -> void:
	if not bool(unit.get("alive", false)) or aggressor.is_empty():
		return
	if (
		not force
		and _unit_targets_aggressor(unit, aggressor)
		and str(unit.get("target_kind", "building")) != MOVE_TARGET_KIND
		and not bool(unit.get("hold_position", false))
	):
		return
	_ensure_unit_ability_fields(unit)
	unit["target_kind"] = str(aggressor["kind"])
	unit["target_id"] = -1 if str(aggressor["kind"]) == ARTEM_TARGET_KIND else int(aggressor["id"])
	unit["blocking_wall_id"] = -1
	unit["path"] = []
	unit["path_target_id"] = -1
	unit["path_goal"] = NO_GOAL
	unit["move_target"] = Vector2.ZERO
	unit["hold_position"] = false
	unit["explicit"] = false


func _begin_assist(unit: Dictionary, aggressor: Dictionary) -> void:
	## Помощь — липкая цель. Запоминаем прежний приказ, чтобы после уничтожения
	## агрессора вернуться к нему, а не выбирать случайное новое здание.
	if not bool(unit.get("alive", false)) or aggressor.is_empty():
		return
	_ensure_unit_ability_fields(unit)
	if bool(unit.get("assisting", false)):
		return
	unit["assist_return"] = {
		"target_kind": str(unit.get("target_kind", "building")),
		"target_id": int(unit.get("target_id", -1)),
		"explicit": bool(unit.get("explicit", false)),
		"hold_position": bool(unit.get("hold_position", false)),
		"move_target": unit.get("move_target", Vector2.ZERO),
	}
	unit["assisting"] = true
	_assign_retaliation_target(unit, aggressor, true)


func _finish_assist(unit: Dictionary) -> void:
	## Возвращает прежний приказ после того, как агрессор уничтожен. Приказ
	## игрока во время помощи сбрасывает assist_return и ничего не восстанавливает.
	if not bool(unit.get("assisting", false)):
		return
	_ensure_unit_ability_fields(unit)
	var previous: Dictionary = unit.get("assist_return", {}) as Dictionary
	unit["assisting"] = false
	unit["assist_return"] = {}
	unit["target_id"] = -1
	unit["target_kind"] = "building"
	unit["blocking_wall_id"] = -1
	unit["path"] = []
	unit["path_target_id"] = -1
	unit["path_goal"] = NO_GOAL
	unit["move_target"] = Vector2.ZERO
	unit["hold_position"] = false
	unit["explicit"] = false
	var previous_kind := str(previous.get("target_kind", "building"))
	if previous_kind == MOVE_TARGET_KIND:
		unit["target_kind"] = MOVE_TARGET_KIND
		unit["move_target"] = previous.get("move_target", Vector2.ZERO)
		unit["explicit"] = true
		return
	if previous_kind == ARTEM_TARGET_KIND:
		if _artem_is_alive():
			unit["target_kind"] = ARTEM_TARGET_KIND
			unit["explicit"] = bool(previous.get("explicit", false))
			return
	var previous_id := int(previous.get("target_id", -1))
	if previous_kind == "building" and previous_id >= 0:
		var previous_target := building_by_id(previous_id)
		if not previous_target.is_empty() and bool(previous_target["alive"]):
			unit["target_id"] = previous_id
			unit["explicit"] = bool(previous.get("explicit", false))
			return
	if bool(previous.get("hold_position", false)):
		unit["hold_position"] = true
		unit["explicit"] = bool(previous.get("explicit", false))


func _provoke_retaliation(victim: Dictionary, source: Dictionary, artem_hit: bool) -> void:
	## Воин с живой целью её не меняет. Если цели нет (идёт, удерживает позицию
	## или только что высажен), он отвечает агрессору. Живые союзники в радиусе
	## двух клеток начинают липкую помощь: агрессор остаётся их целью до конца,
	## даже если их самих атакуют или рядом появится другой пострадавший.
	var aggressor := _aggressor_from_source(source, artem_hit)
	if aggressor.is_empty():
		return
	if (
		not bool(victim.get("assisting", false))
		and not _unit_has_live_target(victim)
	):
		_assign_retaliation_target(victim, aggressor)
	var center: Vector2 = victim["pos"]
	var ids := units.keys()
	ids.sort()
	for raw_id in ids:
		var ally: Dictionary = units[raw_id]
		if int(ally["id"]) == int(victim["id"]) or not bool(ally["alive"]):
			continue
		if ((ally["pos"] as Vector2) - center).length() <= ALLY_HELP_RADIUS + 0.0001:
			_begin_assist(ally, aggressor)


# ---------------------------------------------------------------------------
# Защитные сооружения: активность, лимит 2, режимы прицеливания, огонь
# ---------------------------------------------------------------------------

func is_defense_kind(kind: String) -> bool:
	return (balance.get("defenses", {}) as Dictionary).has(kind)


func _ensure_defense_data() -> void:
	## Ленивая инициализация полей защиты: так же работают тестовые арены,
	## которые собирают постройки вручную, минуя create_training.
	for building in buildings.values():
		if not is_defense_kind(str(building["kind"])):
			continue
		if not building.has("active"):
			building["active"] = false
			building["aim_mode"] = "nearest"
			building["manual_target_id"] = -1
			building["target_unit_id"] = -1
			building["arm_ticks_left"] = 0
			building["cooldown"] = 0
		if not building.has("ability_cooldown"):
			building["ability_cooldown"] = 0
			building["salvo_ready"] = false
			building["pressure_ticks"] = 0
			building["overheat_ticks"] = 0
	_ensure_artem_data()


func _ensure_unit_ability_fields(unit: Dictionary) -> void:
	for key in ["target_kind", "ability_cooldown", "shield_ticks", "volley_ticks", "long_shots_left", "slow_ticks", "stun_ticks"]:
		if not unit.has(key):
			unit[key] = "building" if key == "target_kind" else 0
	for key in ["move_target"]:
		if not unit.has(key):
			unit[key] = Vector2.ZERO
	for key in ["path_goal"]:
		if not unit.has(key):
			unit[key] = NO_GOAL
	for key in ["hold_position"]:
		if not unit.has(key):
			unit[key] = false
	for key in ["assisting"]:
		if not unit.has(key):
			unit[key] = false
	for key in ["assist_return"]:
		if not unit.has(key):
			unit[key] = {}
	for key in ["boost_ready"]:
		if not unit.has(key):
			unit[key] = false
	for key in ["slow_percent", "damage_pending"]:
		if not unit.has(key):
			unit[key] = 0.0


func max_active_defenses() -> int:
	return int((balance.get("defense_rules", {}) as Dictionary).get("max_active", 2))


func defense_activation_delay_ticks() -> int:
	var seconds := float((balance.get("defense_rules", {}) as Dictionary).get("activation_delay_seconds", 0))
	return int(round(seconds * float(tick_rate)))


func defense_ids() -> Array[int]:
	## Все защитные сооружения в постоянном порядке слотов (по id постройки).
	## Разрушенные тоже остаются в списке, чтобы номера слотов не «прыгали».
	var result: Array[int] = []
	for building_id in buildings.keys():
		if is_defense_kind(str(buildings[building_id]["kind"])):
			result.append(int(building_id))
	result.sort()
	return result


func defense_clip() -> int:
	## В ТЗ горячие клавиши 1–5; в текущем балансе защит не больше пяти.
	return 5


func defense_slot_of(building_id: int) -> int:
	var ids := defense_ids()
	for index in range(ids.size()):
		if ids[index] == building_id:
			return index + 1
	return -1


func defense_by_slot(slot: int) -> Dictionary:
	var ids := defense_ids()
	if slot < 1 or slot > ids.size():
		return {}
	return building_by_id(ids[slot - 1])


func active_defense_ids() -> Array[int]:
	var result: Array[int] = []
	for building_id in defense_ids():
		var building: Dictionary = buildings[building_id]
		if bool(building.get("active", false)) and bool(building["alive"]):
			result.append(building_id)
	return result


func active_defense_count() -> int:
	return active_defense_ids().size()


func defense_range_for(building: Dictionary) -> float:
	var entry := BuildingRules.level_entry(balance, str(building["kind"]), int(building["level"]))
	return float(entry.get("range", 0.0))


func defense_center(building: Dictionary) -> Vector2:
	return _building_center(building)


func _activate_defense(building: Dictionary) -> void:
	building["active"] = true
	building["arm_ticks_left"] = defense_activation_delay_ticks()
	building["cooldown"] = 0
	building["target_unit_id"] = -1
	building["manual_target_id"] = -1


func auto_activate_defenses() -> int:
	## Тренировка не имеет фазы подготовки, поэтому первые по порядку защиты
	## сразу выбираются активными (не больше max_active). Их можно выключить.
	_ensure_defense_data()
	var activated := 0
	var limit := max_active_defenses()
	for building_id in defense_ids():
		if active_defense_count() >= limit:
			break
		var building: Dictionary = buildings[building_id]
		if not bool(building["alive"]) or bool(building["active"]):
			continue
		_activate_defense(building)
		activated += 1
	return activated


# ---------------------------------------------------------------------------
# Артём — герой защиты у алтаря (этап 5)
# ---------------------------------------------------------------------------

func _find_altar_building() -> Dictionary:
	var ids: Array[int] = []
	for building_id in buildings.keys():
		if str(buildings[building_id]["kind"]) == "altar":
			ids.append(int(building_id))
	ids.sort()
	if ids.is_empty():
		return {}
	return building_by_id(ids[0])


func _ensure_artem_data() -> void:
	## Артём создаётся лениво при первом обращении к бою с алтарём. После
	## гибели он остаётся в artem с alive=false, чтобы алтарь был отключён.
	var altar := _find_altar_building()
	if altar.is_empty():
		if not artem.is_empty():
			artem.clear()
		return
	if not artem.is_empty():
		if int(artem.get("altar_id", -1)) != int(altar["id"]):
			artem.clear()
		else:
			if not artem.has("stun_ticks"):
				artem["stun_ticks"] = 0
			return
	if not bool(altar["alive"]):
		return
	var fighter: Dictionary = balance["fighters"]["artem"]
	var spawn_cell := _artem_spawn_cell(altar)
	var max_hp := int(fighter["hp"])
	artem = {
		"id": 0, "kind": "artem", "altar_id": int(altar["id"]),
		"pos": Vector2(spawn_cell), "home_cell": spawn_cell,
		"hp": max_hp, "max_hp": max_hp, "alive": true,
		"target_unit_id": -1, "path": [], "path_target_id": -1,
		"cooldown": 0, "windup_ticks": 0, "state": "idle", "facing": Vector2(0, 1),
		"stun_ticks": 0,
	}


func _artem_spawn_cell(altar: Dictionary) -> Vector2i:
	var origin: Vector2i = altar["origin"]
	var size: Vector2i = altar["size"]
	var front_point := Vector2(origin.x + (size.x - 1) * 0.5, origin.y + size.y)
	var best_cell := GridMath.INVALID_CELL
	var best_distance := INF
	for dy in range(-1, size.y + 1):
		for dx in range(-1, size.x + 1):
			if dx >= 0 and dx < size.x and dy >= 0 and dy < size.y:
				continue
			var cell := origin + Vector2i(dx, dy)
			if not GridMath.in_bounds(cell, grid_size) or _occupancy.has(cell):
				continue
			var distance := Vector2(cell).distance_to(front_point)
			if (
				distance < best_distance - 0.0001
				or (
					absf(distance - best_distance) <= 0.0001
					and (best_cell == GridMath.INVALID_CELL or cell.y < best_cell.y or (cell.y == best_cell.y and cell.x < best_cell.x))
				)
			):
				best_distance = distance
				best_cell = cell
	if best_cell == GridMath.INVALID_CELL:
		# Все соседние клетки заняты — Артём становится в центр алтаря.
		best_cell = origin + Vector2i(size.x / 2, size.y / 2)
	return best_cell


func _artem_is_alive() -> bool:
	return not artem.is_empty() and bool(artem.get("alive", false))


func _artem_can_serve(altar: Dictionary) -> bool:
	## Артём жив, привязан к этому алтарю, а алтарь цел.
	return (
		_artem_is_alive()
		and int(artem.get("altar_id", -1)) == int(altar.get("id", -2))
		and bool(altar.get("alive", false))
	)


func _artem_idle() -> void:
	if artem.is_empty():
		return
	artem["windup_ticks"] = 0
	artem["path"] = []
	artem["path_target_id"] = -1
	artem["target_unit_id"] = -1
	if bool(artem.get("alive", false)):
		artem["state"] = "idle"


func _artem_update(altar: Dictionary, target: Dictionary) -> void:
	## Удар раз в 40 тиков, замах 10 тиков, урон в момент касания (через
	## 10 тиков после начала замаха). Движение — только в зоне обороны.
	if not _artem_can_serve(altar) or target.is_empty() or not bool(target["alive"]):
		_artem_idle()
		return
	var fighter: Dictionary = balance["fighters"]["artem"]
	var attack_range := float(fighter.get("range", 1.5))
	var attack_point: Vector2 = target["pos"]
	artem["target_unit_id"] = int(target["id"])
	if int(artem["windup_ticks"]) > 0:
		artem["windup_ticks"] = int(artem["windup_ticks"]) - 1
		artem["state"] = "attacking"
		if int(artem["windup_ticks"]) == 0:
			var contact_target := unit_by_id(int(target["id"]))
			if (
				not contact_target.is_empty() and bool(contact_target["alive"])
				and ((artem["pos"] as Vector2).distance_to(contact_target["pos"])) <= attack_range + 0.0001
			):
				# Урон в момент касания, а не в начале замаха.
				_damage_unit(contact_target, float(fighter.get("damage", 0)), altar, true)
				events.append({
					"type": "artem_hit", "altar_id": int(altar["id"]),
					"target_unit_id": int(contact_target["id"]),
					"from": artem["pos"], "to": contact_target["pos"],
				})
			artem["state"] = "idle"
		return
	var distance := ((artem["pos"] as Vector2) - attack_point).length()
	if distance <= attack_range + 0.0001:
		artem["path"] = []
		artem["path_target_id"] = -1
		if int(artem["cooldown"]) <= 0:
			artem["windup_ticks"] = int(fighter.get("attack_windup_ticks", 0))
			artem["cooldown"] = int(fighter.get("attack_interval_ticks", 1))
			artem["state"] = "attacking"
			var direction := attack_point - (artem["pos"] as Vector2)
			if direction.length_squared() > 0.0001:
				artem["facing"] = direction.normalized()
		else:
			artem["state"] = "idle"
		return
	if (artem["path"] as Array).is_empty() or int(artem["path_target_id"]) != int(target["id"]):
		var cells := _find_artem_path(altar, artem["pos"], attack_point, attack_range)
		artem["path"] = _smooth_artem_route(
			artem["pos"] as Vector2, _cells_to_points(cells),
			_building_center(altar), defense_range_for(altar)
		)
		artem["path_target_id"] = int(target["id"])
	if (artem["path"] as Array).is_empty():
		artem["state"] = "idle"
		return
	var next_point: Vector2 = (artem["path"] as Array)[0]
	var before: Vector2 = artem["pos"]
	var step := float(fighter.get("speed_cells_per_second", 0.0)) * tick_seconds
	artem["pos"] = before.move_toward(next_point, step)
	if not (artem["pos"] as Vector2).is_equal_approx(before):
		artem["facing"] = ((artem["pos"] as Vector2) - before).normalized()
	artem["state"] = "moving"
	if (artem["pos"] as Vector2).distance_to(next_point) < 0.0001:
		artem["pos"] = next_point
		(artem["path"] as Array).pop_front()


func _damage_artem(amount: float, _source: Dictionary) -> void:
	if not _artem_is_alive() or amount <= 0.0:
		return
	artem["hp"] = maxi(0, int(artem["hp"]) - int(round(amount)))
	if int(artem["hp"]) <= 0:
		_kill_artem()


func _kill_artem() -> void:
	## Если Артём погиб, алтарь до конца боя не работает и освобождает слот.
	if artem.is_empty() or not bool(artem.get("alive", false)):
		return
	artem["alive"] = false
	artem["hp"] = 0
	artem["state"] = "dead"
	artem["windup_ticks"] = 0
	artem["path"] = []
	artem["path_target_id"] = -1
	artem["target_unit_id"] = -1
	artem["stun_ticks"] = 0
	var altar := building_by_id(int(artem.get("altar_id", -1)))
	if not altar.is_empty():
		altar["active"] = false
		altar["target_unit_id"] = -1
		altar["manual_target_id"] = -1
		altar["arm_ticks_left"] = 0
		altar["artem_dead"] = true
	events.append({"type": "artem_died", "altar_id": int(artem.get("altar_id", -1))})


func toggle_defense(building_id: int) -> Dictionary:
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	_ensure_defense_data()
	var building := building_by_id(building_id)
	if building.is_empty() or not is_defense_kind(str(building["kind"])):
		return _fail("not_defense", "Это не защитное сооружение")
	if not bool(building["alive"]):
		return _fail("destroyed", "Сооружение уже разрушено")
	if str(building["kind"]) == "altar" and not _artem_can_serve(building):
		return _fail("artem_dead", "Артём погиб — алтарь до конца боя не работает")
	if bool(building["active"]):
		if str(building["kind"]) == "altar":
			_artem_idle()
		building["active"] = false
		building["target_unit_id"] = -1
		building["manual_target_id"] = -1
		building["arm_ticks_left"] = 0
		building["cooldown"] = 0
		events.append({"type": "defense_toggled", "id": building_id, "active": false})
		command_log.append({"tick": ticks, "type": "defense_toggle", "id": building_id, "active": false})
		return _ok({"id": building_id, "active": false})
	var limit := max_active_defenses()
	if active_defense_count() >= limit:
		return _fail("limit", "Одновременно можно включить не более %d сооружений" % limit)
	_activate_defense(building)
	events.append({"type": "defense_toggled", "id": building_id, "active": true})
	command_log.append({"tick": ticks, "type": "defense_toggle", "id": building_id, "active": true})
	return _ok({"id": building_id, "active": true, "arm_ticks": int(building["arm_ticks_left"])})


func set_defense_aim_mode(building_id: int, mode: String) -> Dictionary:
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	_ensure_defense_data()
	var building := building_by_id(building_id)
	if building.is_empty() or not is_defense_kind(str(building["kind"])):
		return _fail("not_defense", "Это не защитное сооружение")
	if not bool(building["alive"]):
		return _fail("destroyed", "Сооружение уже разрушено")
	if str(building["kind"]) == "altar" and not _artem_can_serve(building):
		return _fail("artem_dead", "Артём погиб — алтарь до конца боя не работает")
	var allowed: Array = (balance.get("defense_rules", {}) as Dictionary).get("aim_modes", [])
	if not (mode in allowed):
		return _fail("bad_mode", "Неизвестный режим прицеливания")
	if str(building["aim_mode"]) == mode:
		return _ok({"id": building_id, "mode": mode, "changed": false})
	building["aim_mode"] = mode
	building["target_unit_id"] = -1
	building["manual_target_id"] = -1
	command_log.append({"tick": ticks, "type": "defense_mode", "id": building_id, "mode": mode})
	return _ok({"id": building_id, "mode": mode, "changed": true})


func order_defense_target(defense_id: int, unit_id: int) -> Dictionary:
	## Ручной режим: защитник указывает конкретного воина. Цель действует,
	## пока жива и в радиусе; затем сооружение возвращается к «Ближайшему».
	if outcome != "ongoing":
		return _fail("finished", "Бой уже закончен")
	_ensure_defense_data()
	var building := building_by_id(defense_id)
	if building.is_empty() or not is_defense_kind(str(building["kind"])):
		return _fail("not_defense", "Это не защитное сооружение")
	if not bool(building["alive"]):
		return _fail("destroyed", "Сооружение уже разрушено")
	if str(building["kind"]) == "altar" and not _artem_can_serve(building):
		return _fail("artem_dead", "Артём погиб — алтарь до конца боя не работает")
	if not bool(building.get("active", false)):
		return _fail("inactive", "Сначала включите сооружение")
	if str(building["aim_mode"]) != "manual":
		return _fail("wrong_mode", "Сначала выберите ручной режим прицеливания")
	var unit := unit_by_id(unit_id)
	if unit.is_empty() or not bool(unit["alive"]):
		return _fail("no_unit", "Воин уже погиб")
	if not _unit_in_defense_range(building, unit):
		return _fail("out_of_range", "Воин вне радиуса поражения")
	building["manual_target_id"] = unit_id
	building["target_unit_id"] = unit_id
	command_log.append({"tick": ticks, "type": "defense_target", "defense": defense_id, "unit": unit_id})
	return _ok({"defense": defense_id, "unit": unit_id})


func _unit_in_defense_range(building: Dictionary, unit: Dictionary) -> bool:
	if unit.is_empty() or not bool(unit["alive"]):
		return false
	var distance := (_building_center(building) - (unit["pos"] as Vector2)).length()
	return distance <= defense_range_for(building) + 0.0001


func _nearest_unit_in_defense_range(building: Dictionary) -> int:
	var center := _building_center(building)
	var range_value := defense_range_for(building)
	var best_id := -1
	var best_distance_squared := INF
	var ids := units.keys()
	ids.sort()
	for raw_id in ids:
		var unit: Dictionary = units[raw_id]
		if not bool(unit["alive"]):
			continue
		var distance_squared := (center - (unit["pos"] as Vector2)).length_squared()
		if distance_squared > range_value * range_value + 0.0001:
			continue
		if distance_squared < best_distance_squared - 0.000001:
			best_distance_squared = distance_squared
			best_id = int(raw_id)
	return best_id


func _choose_defense_target(building: Dictionary) -> int:
	var mode := str(building.get("aim_mode", "nearest"))
	if mode == "manual":
		var manual_id := int(building["manual_target_id"])
		var manual_unit := unit_by_id(manual_id)
		if manual_id != -1 and _unit_in_defense_range(building, manual_unit):
			return manual_id
		# Приказ снят (цель погибла или вышла из радиуса) — работаем как «Ближайший».
		building["manual_target_id"] = -1
		return _nearest_unit_in_defense_range(building)
	if mode == "until_end":
		var current_id := int(building["target_unit_id"])
		var current_unit := unit_by_id(current_id)
		if current_id != -1 and _unit_in_defense_range(building, current_unit):
			return current_id
		return _nearest_unit_in_defense_range(building)
	return _nearest_unit_in_defense_range(building)


func _update_defenses() -> void:
	for building_id in defense_ids():
		var building: Dictionary = buildings[building_id]
		if not bool(building["alive"]):
			if building.has("target_unit_id"):
				building["target_unit_id"] = -1
			continue
		var kind := str(building["kind"])
		if int(building["ability_cooldown"]) > 0:
			building["ability_cooldown"] = int(building["ability_cooldown"]) - 1
		# Таймеры крана идут в реальном времени, даже если он выключен или заряжается.
		var pressure_this_tick := false
		var overheat_this_tick := false
		if kind == "crane":
			var crane_ability := _defense_ability("crane")
			pressure_this_tick = int(building["pressure_ticks"]) > 0
			overheat_this_tick = int(building["overheat_ticks"]) > 0
			if pressure_this_tick:
				building["pressure_ticks"] = int(building["pressure_ticks"]) - 1
				if int(building["pressure_ticks"]) == 0:
					building["overheat_ticks"] = _ticks_for_seconds(float(crane_ability.get("overheat_seconds", 0.0)))
			elif overheat_this_tick:
				building["overheat_ticks"] = int(building["overheat_ticks"]) - 1
		if not bool(building.get("active", false)):
			if building.has("target_unit_id"):
				building["target_unit_id"] = -1
			if kind == "altar":
				_artem_idle()
			continue
		# Включение: 3 секунды (60 тиков) на подготовку, затем огонь.
		if int(building["arm_ticks_left"]) > 0:
			building["arm_ticks_left"] = int(building["arm_ticks_left"]) - 1
			if int(building["arm_ticks_left"]) > 0:
				building["target_unit_id"] = -1
				if kind == "altar":
					_artem_idle()
				continue
		if kind == "cannon" and int(building["cooldown"]) > 0:
			building["cooldown"] = int(building["cooldown"]) - 1
		if kind == "altar":
			if not _artem_can_serve(building):
				building["target_unit_id"] = -1
				continue
			if not artem.is_empty() and int(artem.get("stun_ticks", 0)) > 0:
				# «Удар о землю» атакующего Артёма оглушает защитника:
				# пропускаем замах, движение и выбор цели на время stun_ticks.
				artem["stun_ticks"] = int(artem["stun_ticks"]) - 1
				artem["windup_ticks"] = 0
				artem["path"] = []
				artem["path_target_id"] = -1
				artem["state"] = "stunned"
				building["target_unit_id"] = -1
				continue
			# У Артёма своя перезарядка удара — она идёт, пока он действует.
			if not artem.is_empty() and int(artem["cooldown"]) > 0:
				artem["cooldown"] = int(artem["cooldown"]) - 1
		if kind == "crane" and overheat_this_tick:
			# Перегрев после «Полного напора»: 2 секунды без урона.
			building["target_unit_id"] = -1
			continue
		var target_id := _choose_defense_target(building)
		building["target_unit_id"] = target_id
		if target_id == -1:
			if kind == "altar":
				_artem_idle()
			continue
		var target := unit_by_id(target_id)
		if kind == "cannon":
			if int(building["cooldown"]) <= 0:
				_fire_cannon(building, target)
				var entry := BuildingRules.level_entry(balance, "cannon", int(building["level"]))
				building["cooldown"] = int(entry.get("shot_interval_ticks", 1))
		elif kind == "crane":
			_spray_crane(building, target, pressure_this_tick)
		elif kind == "altar":
			_artem_update(building, target)


func _fire_cannon(building: Dictionary, target: Dictionary) -> void:
	var entry := BuildingRules.level_entry(balance, "cannon", int(building["level"]))
	var damage := float(entry.get("damage_per_shot", 0))
	var splash_radius := float(entry.get("splash_radius", 0.0))
	var ability := _defense_ability("cannon")
	var salvo := bool(building.get("salvo_ready", false))
	if salvo:
		# «Пенный залп»: следующий выстрел получает радиус 2 и замедление.
		splash_radius = float(ability.get("next_shot_splash_radius", splash_radius))
	var center := _building_center(building)
	var impact: Vector2 = target["pos"]
	var target_id := int(target["id"])
	events.append({
		"type": "defense_fire", "defense_id": int(building["id"]), "defense_kind": "cannon",
		"target_unit_id": target_id, "from": center, "to": impact, "splash_radius": splash_radius,
		"salvo": salvo,
	})
	# Взрыв бьёт всех живых воинов в радиусе splash_radius от точки попадания.
	var ids := units.keys()
	ids.sort()
	for raw_id in ids:
		var unit: Dictionary = units[raw_id]
		if not bool(unit["alive"]):
			continue
		if ((unit["pos"] as Vector2) - impact).length() <= splash_radius + 0.0001:
			_damage_unit(unit, damage, building)
			if salvo and bool(unit["alive"]):
				_apply_slow(
					unit, float(ability.get("slow_percent", 0.0)),
					_ticks_for_seconds(float(ability.get("slow_seconds", 0.0)))
				)
	if salvo:
		building["salvo_ready"] = false


func _spray_crane(building: Dictionary, target: Dictionary, boosted: bool = false) -> void:
	var entry := BuildingRules.level_entry(balance, "crane", int(building["level"]))
	var damage := float(entry.get("damage_per_tick", 0))
	if boosted:
		damage *= float(_defense_ability("crane").get("damage_multiplier", 1.0))
	events.append({
		"type": "defense_spray", "defense_id": int(building["id"]), "defense_kind": "crane",
		"target_unit_id": int(target["id"]), "from": _building_center(building),
		"to": target["pos"], "damage": damage, "boosted": boosted,
	})
	_damage_unit(target, damage, building)


func _damage_unit(unit: Dictionary, damage: float, source: Dictionary, artem_hit: bool = false) -> void:
	if not bool(unit["alive"]) or damage <= 0:
		return
	_ensure_unit_ability_fields(unit)
	var effective_damage := damage
	if str(unit["kind"]) == "kirill" and int(unit["shield_ticks"]) > 0:
		# «Крышка-щит»: 50% урона поглощается. Дробный остаток копится в
		# damage_pending, чтобы, например, 3 × 0,5 = 1,5 считались точно.
		var reduction := clampf(float(_fighter_ability("kirill").get("damage_reduction_percent", 0.0)) / 100.0, 0.0, 1.0)
		effective_damage *= 1.0 - reduction
	var total_damage := float(unit["damage_pending"]) + effective_damage
	var applied := int(floor(total_damage + 0.0000001))
	unit["damage_pending"] = maxf(0.0, total_damage - float(applied))
	if applied > 0:
		unit["hp"] = maxi(0, int(unit["hp"]) - applied)
	if damage > 0.0:
		# Ответная атака и помощь союзникам срабатывают до проверки гибели:
		# даже если пострадавший погиб, союзники в радиусе 2 клеток видят удар.
		_provoke_retaliation(unit, source, artem_hit)
	if int(unit["hp"]) > 0:
		return
	unit["alive"] = false
	unit["state"] = "dead"
	unit["path"] = []
	unit["path_goal"] = NO_GOAL
	unit["path_target_id"] = -1
	unit["move_target"] = Vector2.ZERO
	unit["hold_position"] = false
	unit["assisting"] = false
	unit["assist_return"] = {}
	unit["target_id"] = -1
	unit["blocking_wall_id"] = -1
	unit["target_kind"] = "building"
	events.append({
		"type": "unit_died", "id": int(unit["id"]), "unit_id": int(unit["id"]),
		"kind": str(unit["kind"]), "defense_id": int(source["id"]), "by_artem": artem_hit,
		"pos": unit["pos"], "cell": [roundi(unit["pos"].x), roundi(unit["pos"].y)],
	})


func _forget_dead_defense_targets() -> void:
	for building in buildings.values():
		if not is_defense_kind(str(building["kind"])) or not bool(building["alive"]):
			continue
		for key in ["target_unit_id", "manual_target_id"]:
			if not building.has(key):
				continue
			var unit_id := int(building[key])
			if unit_id == -1:
				continue
			var unit := unit_by_id(unit_id)
			if unit.is_empty() or not bool(unit["alive"]):
				building[key] = -1


func _alive_unit_count() -> int:
	var count := 0
	for unit in units.values():
		if bool(unit["alive"]):
			count += 1
	return count


func tick() -> void:
	if outcome != "ongoing":
		return
	ticks += 1
	_ensure_defense_data()
	# Защита стреляет первой: погибший в этом тике воин уже не успевает ударить.
	_update_defenses()
	var ids := units.keys()
	ids.sort()
	for unit_id in ids:
		var unit: Dictionary = units[unit_id]
		if not bool(unit["alive"]):
			continue
		_ensure_unit_ability_fields(unit)
		var was_stunned := int(unit["stun_ticks"]) > 0
		# Таймеры способностей, эффектов и атак идут у живых воинов каждый тик.
		if int(unit["ability_cooldown"]) > 0:
			unit["ability_cooldown"] = int(unit["ability_cooldown"]) - 1
		if int(unit["shield_ticks"]) > 0:
			unit["shield_ticks"] = int(unit["shield_ticks"]) - 1
		if int(unit["slow_ticks"]) > 0:
			unit["slow_ticks"] = int(unit["slow_ticks"]) - 1
		if int(unit["stun_ticks"]) > 0:
			unit["stun_ticks"] = int(unit["stun_ticks"]) - 1
		if int(unit["cooldown"]) > 0:
			unit["cooldown"] = int(unit["cooldown"]) - 1
		if was_stunned:
			unit["state"] = "stunned"
			continue
		# Ответная атака на Артёма и приказ движения обрабатываются отдельными ветками.
		if str(unit.get("target_kind", "building")) == ARTEM_TARGET_KIND:
			_tick_unit_against_artem(unit)
			continue
		if str(unit.get("target_kind", "building")) == MOVE_TARGET_KIND:
			_tick_unit_move_order(unit)
			continue
		# Прибывший по приказу воин без цели удерживает позицию. Важно проверить
		# это до _clear_target: иначе он сбросит удержание и сам возьмёт автоцель.
		if (
			int(unit["target_id"]) == -1
			and bool(unit.get("hold_position", false))
		):
			unit["state"] = "idle"
			unit["path"] = []
			unit["path_target_id"] = -1
			unit["path_goal"] = NO_GOAL
			continue
		var target := building_by_id(int(unit["target_id"]))
		if target.is_empty() or not bool(target["alive"]):
			if bool(unit.get("assisting", false)):
				_finish_assist(unit)
				continue
			_clear_target(unit)
		if int(unit["target_id"]) == -1:
			var auto_target := _nearest_non_wall_target(unit)
			if auto_target.is_empty():
				unit["state"] = "idle"
				continue
			unit["target_id"] = int(auto_target["id"])
			unit["explicit"] = false
			target = auto_target
		# 1. Мешающая стена на пути: атакуем её, пока она не разрушена.
		if int(unit["blocking_wall_id"]) != -1:
			var wall := building_by_id(int(unit["blocking_wall_id"]))
			if wall.is_empty() or not bool(wall["alive"]):
				unit["blocking_wall_id"] = -1
			elif _distance_to_building(unit["pos"], wall) <= _attack_range(unit) + 0.0001:
				_attack_target(unit, wall)
				continue
			else:
				unit["blocking_wall_id"] = -1
		# 2. Цель в радиусе: одиночный воин атакует с места, а группа сначала
		# расходится по своим местам вокруг постройки. Бойцы с нулевой скоростью
		# (обездвиженные тестовой ареной) не могут перестроиться и бьют с места.
		var attack_range := _attack_range(unit)
		var in_attack_range := _distance_to_building(unit["pos"], target) <= attack_range + 0.0001
		# Атака начинается сразу, как только цель вошла в дальность. Сначала
		# расходиться по кругу и только потом бить нельзя: иначе группа бегает
		# вокруг здания. Равномерность обеспечивает _separate_units.
		if in_attack_range:
			unit["path"] = []
			unit["path_goal"] = NO_GOAL
			_attack_target(unit, target)
			continue
		# 3. Цель ещё вне дальности — подходим со своей стороны.
		var goal := _building_attack_slot(unit, target)
		_ensure_building_route(unit, target, goal)
		if (unit["path"] as Array).is_empty():
			unit["state"] = "idle"
			continue
		var blocking := _wall_at_next_waypoint(unit)
		if not blocking.is_empty():
			unit["blocking_wall_id"] = int(blocking["id"])
			if _distance_to_building(unit["pos"], blocking) <= attack_range + 0.0001:
				_attack_target(unit, blocking)
				continue
		_advance_unit_along_path(unit)
	_forget_dead_defense_targets()
	_separate_units()
	if not _has_alive_non_wall_building():
		outcome = "victory"
		events.append({"type": "outcome", "outcome": "victory"})
	elif _alive_unit_count() == 0 and reserve_total() == 0 and not attacker_artem_pending():
		outcome = "defeat"
		events.append({"type": "outcome", "outcome": "defeat"})


func advance_ticks(count: int) -> void:
	for index in range(count):
		if outcome != "ongoing":
			return
		tick()


func _clear_target(unit: Dictionary) -> void:
	unit["target_id"] = -1
	unit["blocking_wall_id"] = -1
	unit["path"] = []
	unit["path_target_id"] = -1
	unit["path_goal"] = NO_GOAL
	unit["move_target"] = Vector2.ZERO
	unit["hold_position"] = false
	unit["assisting"] = false
	unit["assist_return"] = {}
	unit["explicit"] = false
	unit["target_kind"] = "building"


func _attack_target(unit: Dictionary, target: Dictionary) -> void:
	unit["state"] = "attacking"
	_face_building(unit, target)
	if int(unit["cooldown"]) > 0:
		return
	_ensure_unit_ability_fields(unit)
	var fighter: Dictionary = balance["fighters"][str(unit["kind"])]
	unit["cooldown"] = _attack_interval_for(unit, fighter)
	_consume_long_shot(unit)
	if str(unit["kind"]) == "lev" and bool(unit["boost_ready"]):
		# «Разгон бочки»: следующий удар — 300 урона в радиусе 1,5.
		unit["boost_ready"] = false
		_lev_barrel_strike(unit, target)
		return
	var damage := float(fighter["damage"])
	if bool(target["is_wall"]):
		damage *= float(fighter.get("damage_multiplier_vs_walls", 1))
	# Событие атаки — только для визуализации в сцене. Симуляция от него не
	# зависит; у каждого вида воина своя анимация и свой эффект в battle.gd.
	events.append({
		"type": "unit_attack", "unit_id": int(unit["id"]), "kind": str(unit["kind"]),
		"from": unit["pos"], "to": _building_center(target),
		"target_kind": "building", "target_id": int(target["id"]),
		"against_wall": bool(target["is_wall"]), "boosted": false,
	})
	_damage_building(target, damage, unit)


func _damage_building(target: Dictionary, damage: float, unit: Dictionary) -> void:
	if not bool(target["alive"]) or damage <= 0.0:
		return
	target["hp"] = maxi(0, int(target["hp"]) - int(round(damage)))
	if int(target["hp"]) <= 0 and bool(target["alive"]):
		target["alive"] = false
		_remove_from_occupancy(target)
		events.append({"type": "building_destroyed", "id": int(target["id"]), "kind": str(target["kind"])})
		if is_defense_kind(str(target["kind"])):
			# Разрушенное сооружение выключается и освобождает место в лимите.
			target["active"] = false
			target["target_unit_id"] = -1
			target["manual_target_id"] = -1
			target["arm_ticks_left"] = 0
			target["cooldown"] = 0
		if str(target["kind"]) == "altar":
			_kill_artem()
		if int(unit["blocking_wall_id"]) == int(target["id"]):
			unit["blocking_wall_id"] = -1


func _nearest_building_cell_to(position: Vector2, building: Dictionary) -> Vector2:
	var origin: Vector2i = building["origin"]
	var size: Vector2i = building["size"]
	return Vector2(
		clampi(roundi(position.x), origin.x, origin.x + size.x - 1),
		clampi(roundi(position.y), origin.y, origin.y + size.y - 1)
	)


func _building_any_cell_within(building: Dictionary, center: Vector2, radius: float) -> bool:
	var origin: Vector2i = building["origin"]
	var size: Vector2i = building["size"]
	var radius_squared := radius * radius + 0.0001
	for dy in range(size.y):
		for dx in range(size.x):
			if (Vector2(origin.x + dx, origin.y + dy) - center).length_squared() <= radius_squared:
				return true
	return false


func _lev_barrel_strike(unit: Dictionary, primary_target: Dictionary) -> void:
	## Удар «Разгона бочки»: 300 урона всем постройкам в радиусе 1,5 клетки
	## от ближайшей к Льву клетки основной цели (включая саму цель).
	var ability := _fighter_ability("lev")
	var radius := float(ability.get("radius", 1.5))
	var damage := float(ability.get("damage", 0.0))
	var center := _nearest_building_cell_to(unit["pos"], primary_target)
	var hit_ids: Array[int] = []
	var all_ids := buildings.keys()
	all_ids.sort()
	for raw_id in all_ids:
		var building: Dictionary = buildings[raw_id]
		if bool(building["alive"]) and _building_any_cell_within(building, center, radius):
			hit_ids.append(int(raw_id))
	events.append({
		"type": "lev_boost", "unit_id": int(unit["id"]), "center": center,
		"radius": radius, "hit_buildings": hit_ids,
	})
	for raw_id in hit_ids:
		_damage_building(building_by_id(int(raw_id)), damage, unit)


func _formation_offset(index: int) -> Vector2:
	## Квадратные кольца вокруг клетки приказа: центр, соседи, второй пояс...
	## Соседние точки отличаются на клетку, поэтому группа не сходится в одну.
	if index <= 0:
		return Vector2.ZERO
	var remaining := index
	var ring := 1
	while remaining > ring * 8:
		remaining -= ring * 8
		ring += 1
	var side_length := ring * 2
	var side := int((remaining - 1) / side_length)
	var offset := (remaining - 1) % side_length
	match side:
		0:
			return Vector2(-ring + offset, -ring)
		1:
			return Vector2(ring, -ring + offset)
		2:
			return Vector2(ring - offset, ring)
		_:
			return Vector2(-ring, ring - offset)


func _point_in_map(point: Vector2, margin: float = 0.05) -> bool:
	return (
		point.x >= margin and point.y >= margin
		and point.x <= float(grid_size.x - 1) - margin
		and point.y <= float(grid_size.y - 1) - margin
	)


func _point_blocked_by_buildings(point: Vector2, margin: float, ignore_id: int = -1) -> bool:
	## Физический прямоугольник постройки — клетки ±0,5. margin — радиус
	## круглого корпуса воина. Расстояние считается до ближайшей точки
	## прямоугольника, поэтому по диагонали у угла остаётся честный зазор.
	for building in buildings.values():
		if not bool(building["alive"]) or int(building["id"]) == ignore_id:
			continue
		var origin: Vector2i = building["origin"]
		var size: Vector2i = building["size"]
		var min_x := float(origin.x) - 0.5
		var max_x := float(origin.x + size.x) - 0.5
		var min_y := float(origin.y) - 0.5
		var max_y := float(origin.y + size.y) - 0.5
		var dx := maxf(maxf(min_x - point.x, point.x - max_x), 0.0)
		var dy := maxf(maxf(min_y - point.y, point.y - max_y), 0.0)
		if dx * dx + dy * dy < margin * margin:
			return true
	return false


func _formation_goal_for_cell(cell: Vector2i, index: int, used: Array[Vector2]) -> Vector2:
	var base := Vector2(cell)
	var attempt := index
	while attempt < index + 160:
		var goal := base + _formation_offset(attempt)
		if (
			_point_in_map(goal, 0.1)
			and not _point_blocked_by_buildings(goal, 0.28)
			and not used.has(goal)
		):
			return goal
		attempt += 1
	return base


func _perimeter_point(
	center: Vector2, half_extents: Vector2, standoff: float, direction: Vector2
) -> Vector2:
	## Точка на луче от центра постройки: пересечение сторон прямоугольника
	## клеток плюс зазор standoff. Для точечной цели прямоугольник нулевой.
	var boundary := INF
	if absf(direction.x) > 0.0001:
		boundary = minf(boundary, half_extents.x / absf(direction.x))
	if absf(direction.y) > 0.0001:
		boundary = minf(boundary, half_extents.y / absf(direction.y))
	if not is_finite(boundary):
		boundary = 0.0
	return center + direction * (maxf(0.0, boundary) + standoff)


func _nearest_free_slot(
	center: Vector2, half_extents: Vector2, standoff: float, angle: float, ignore_id: int
) -> Vector2:
	for attempt in range(25):
		var offset := 0.0
		if attempt > 0:
			var step := float(int((attempt + 1) / 2))
			offset = step * (PI / 12.0) * (1.0 if attempt % 2 == 1 else -1.0)
		var use_angle := angle + offset
		var direction := Vector2(cos(use_angle), sin(use_angle))
		var point := _perimeter_point(center, half_extents, standoff, direction)
		point.x = clampf(point.x, 0.1, float(grid_size.x - 1) - 0.1)
		point.y = clampf(point.y, 0.1, float(grid_size.y - 1) - 0.1)
		if not _point_blocked_by_buildings(point, 0.22, ignore_id):
			return point
	var fallback := center + Vector2(cos(angle), sin(angle)) * standoff
	fallback.x = clampf(fallback.x, 0.1, float(grid_size.x - 1) - 0.1)
	fallback.y = clampf(fallback.y, 0.1, float(grid_size.y - 1) - 0.1)
	return fallback


func _combat_slot(
	unit: Dictionary, center: Vector2, half_extents: Vector2, in_range: bool, ignore_id: int
) -> Vector2:
	## Подход выбирается по стороне, с которой воин уже идёт к цели. Полный
	## круг не строится: бойцы не обязаны обходить здание с другой стороны,
	## а расходятся мягким расталкиванием уже по мере сближения.
	# Зазор измеряется от центров клеток постройки, а физический фасад выступает
	# ещё на полклетки. 0,05 оставляет корпусу воина место даже по диагонали.
	var standoff := maxf(0.3, _attack_range(unit) - 0.05)
	if in_range:
		return unit["pos"]
	var angle := 0.0
	var direction: Vector2 = (unit["pos"] as Vector2) - center
	if direction.length_squared() > 0.0001:
		angle = atan2(direction.y, direction.x)
	return _nearest_free_slot(center, half_extents, standoff, angle, ignore_id)


func _building_attack_slot(unit: Dictionary, target: Dictionary) -> Vector2:
	var size: Vector2i = target["size"]
	var center := _building_center(target)
	var half_extents := Vector2(float(size.x - 1) * 0.5, float(size.y - 1) * 0.5)
	var in_range := _distance_to_building(unit["pos"], target) <= _attack_range(unit) + 0.0001
	return _combat_slot(unit, center, half_extents, in_range, int(target["id"]))


func _artem_attack_slot(unit: Dictionary) -> Vector2:
	var center: Vector2 = artem["pos"]
	var in_range := ((unit["pos"] as Vector2) - center).length() <= _attack_range(unit) + 0.0001
	return _combat_slot(unit, center, Vector2.ZERO, in_range, -1)


func _resolve_unit_position(position: Vector2, unit_id: int = -1) -> Vector2:
	## Не даёт корпусу воина войти в физический прямоугольник постройки.
	var pos := position
	for iteration in range(3):
		var moved := false
		for building in buildings.values():
			if not bool(building["alive"]):
				continue
			var origin: Vector2i = building["origin"]
			var size: Vector2i = building["size"]
			var min_x := float(origin.x) - 0.5
			var max_x := float(origin.x + size.x) - 0.5
			var min_y := float(origin.y) - 0.5
			var max_y := float(origin.y + size.y) - 0.5
			var inside_x := pos.x > min_x and pos.x < max_x
			var inside_y := pos.y > min_y and pos.y < max_y
			if inside_x and inside_y:
				var push_left := pos.x - min_x
				var push_right := max_x - pos.x
				var push_up := pos.y - min_y
				var push_down := max_y - pos.y
				var smallest := minf(minf(push_left, push_right), minf(push_up, push_down))
				if smallest == push_left:
					pos.x = min_x - UNIT_BODY_RADIUS
				elif smallest == push_right:
					pos.x = max_x + UNIT_BODY_RADIUS
				elif smallest == push_up:
					pos.y = min_y - UNIT_BODY_RADIUS
				else:
					pos.y = max_y + UNIT_BODY_RADIUS
				moved = true
			else:
				var closest := Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_y, max_y))
				var delta := pos - closest
				var distance_squared := delta.length_squared()
				if distance_squared < UNIT_BODY_RADIUS * UNIT_BODY_RADIUS:
					if distance_squared > 0.000001:
						pos = closest + delta / sqrt(distance_squared) * UNIT_BODY_RADIUS
					else:
						pos.x = min_x - UNIT_BODY_RADIUS
					moved = true
		pos.x = clampf(pos.x, UNIT_BODY_RADIUS, float(grid_size.x - 1) - UNIT_BODY_RADIUS)
		pos.y = clampf(pos.y, UNIT_BODY_RADIUS, float(grid_size.y - 1) - UNIT_BODY_RADIUS)
		if not moved:
			break
	return pos


func _separate_units() -> void:
	## Мягкое расталкивание: даже без общей формации никто не остаётся в одной
	## точке с союзником. После сдвига позиция снова выталкивается из построек.
	var ids := units.keys()
	ids.sort()
	for iteration in range(2):
		for first_index in range(ids.size()):
			var first: Dictionary = units[ids[first_index]]
			if not bool(first["alive"]):
				continue
			for second_index in range(first_index + 1, ids.size()):
				var second: Dictionary = units[ids[second_index]]
				if not bool(second["alive"]):
					continue
				var delta: Vector2 = (second["pos"] as Vector2) - (first["pos"] as Vector2)
				var distance := delta.length()
				if distance >= UNIT_SEPARATION:
					continue
				var direction := Vector2.RIGHT
				if distance > 0.0001:
					direction = delta / distance
				else:
					var angle := float(int(first["id"]) * 37 + int(second["id"]) * 17) * 0.173
					direction = Vector2(cos(angle), sin(angle))
				var push := (UNIT_SEPARATION - distance) * 0.5 + 0.0001
				first["pos"] = _resolve_unit_position((first["pos"] as Vector2) - direction * push, int(first["id"]))
				second["pos"] = _resolve_unit_position((second["pos"] as Vector2) + direction * push, int(second["id"]))


func _advance_unit_along_path(unit: Dictionary) -> bool:
	var route: Array = unit.get("path", []) as Array
	if route.is_empty():
		return false
	var step := _effective_speed(unit) * tick_seconds
	if step <= 0.0:
		unit["state"] = "moving"
		return false
	var before: Vector2 = unit["pos"]
	var position := before
	var remaining := step
	while not route.is_empty():
		var next_point: Vector2 = route[0]
		var distance := position.distance_to(next_point)
		if distance <= remaining + 0.000001:
			position = next_point
			remaining -= distance
			route.pop_front()
			if remaining <= 0.000001:
				break
		else:
			position = position.move_toward(next_point, remaining)
			remaining = 0.0
			break
	unit["path"] = route
	position = _resolve_unit_position(position, int(unit["id"]))
	unit["pos"] = position
	if not position.is_equal_approx(before):
		unit["facing"] = (position - before).normalized()
		unit["state"] = "moving"
		return true
	return false


func _wall_at_next_waypoint(unit: Dictionary) -> Dictionary:
	var route: Array = unit.get("path", []) as Array
	if route.is_empty():
		return {}
	var next_point: Vector2 = route[0]
	var next_cell := Vector2i(roundi(next_point.x), roundi(next_point.y))
	var occupant_id := int(_occupancy.get(next_cell, -1))
	if occupant_id == -1:
		return {}
	var blocker := building_by_id(occupant_id)
	if blocker.is_empty() or not bool(blocker["alive"]) or not bool(blocker["is_wall"]):
		return {}
	return blocker


func _tick_unit_move_order(unit: Dictionary) -> void:
	if str(unit.get("target_kind", "building")) != MOVE_TARGET_KIND:
		return
	var goal: Vector2 = unit.get("move_target", Vector2.ZERO)
	if (unit["pos"] as Vector2).distance_to(goal) <= MOVE_ARRIVAL_EPSILON:
		_finish_move_order(unit)
		return
	_ensure_move_route(unit, goal)
	if (unit["path"] as Array).is_empty():
		unit["state"] = "idle"
		return
	var blocking := _wall_at_next_waypoint(unit)
	if not blocking.is_empty():
		unit["blocking_wall_id"] = int(blocking["id"])
		if _distance_to_building(unit["pos"], blocking) <= _attack_range(unit) + 0.0001:
			_attack_target(unit, blocking)
			return
	_advance_unit_along_path(unit)
	if (
		(unit["pos"] as Vector2).distance_to(goal) <= MOVE_ARRIVAL_EPSILON
		and (unit["path"] as Array).is_empty()
	):
		_finish_move_order(unit)


func _tick_unit_against_artem(unit: Dictionary) -> void:
	## Ветка воина, который дерётся с Артёмом: ответная атака или помощь
	## союзнику. Атака начинается сразу при входе в дальность.
	if not _artem_is_alive():
		if bool(unit.get("assisting", false)):
			_finish_assist(unit)
		else:
			_clear_target(unit)
			unit["state"] = "idle"
		return
	var attack_range := _attack_range(unit)
	var artem_position: Vector2 = artem["pos"]
	var in_range := ((unit["pos"] as Vector2) - artem_position).length() <= attack_range + 0.0001
	if in_range:
		unit["path"] = []
		unit["path_goal"] = NO_GOAL
		_attack_artem_from_unit(unit)
		return
	var goal := _artem_attack_slot(unit)
	_ensure_artem_route(unit, goal)
	if (unit["path"] as Array).is_empty():
		unit["state"] = "idle"
		return
	var blocking := _wall_at_next_waypoint(unit)
	if not blocking.is_empty():
		unit["blocking_wall_id"] = int(blocking["id"])
		if _distance_to_building(unit["pos"], blocking) <= attack_range + 0.0001:
			_attack_target(unit, blocking)
			return
	_advance_unit_along_path(unit)


func _attack_artem_from_unit(unit: Dictionary) -> void:
	unit["state"] = "attacking"
	var direction: Vector2 = (artem["pos"] as Vector2) - (unit["pos"] as Vector2)
	if direction.length_squared() > 0.0001:
		unit["facing"] = direction.normalized()
	if int(unit["cooldown"]) > 0:
		return
	var fighter: Dictionary = balance["fighters"][str(unit["kind"])]
	unit["cooldown"] = _attack_interval_for(unit, fighter)
	_consume_long_shot(unit)
	var damage := float(fighter["damage"])
	var boosted := false
	if str(unit["kind"]) == "lev" and bool(unit["boost_ready"]):
		# «Разгон бочки» по Артёму: 300 урона герою.
		unit["boost_ready"] = false
		damage = float(_fighter_ability("lev").get("damage", damage))
		boosted = true
	events.append({
		"type": "unit_attack", "unit_id": int(unit["id"]), "kind": str(unit["kind"]),
		"from": unit["pos"], "to": artem["pos"], "target_kind": "artem",
		"target_id": BattleState.ARTEM_TARGET_ID, "against_wall": false, "boosted": boosted,
	})
	_damage_artem(damage, unit)


func _face_building(unit: Dictionary, target: Dictionary) -> void:
	var direction := _building_center(target) - (unit["pos"] as Vector2)
	if direction.length_squared() > 0.0001:
		unit["facing"] = direction.normalized()


func _building_center(building: Dictionary) -> Vector2:
	var origin: Vector2i = building["origin"]
	var size: Vector2i = building["size"]
	return Vector2(origin.x + (size.x - 1) * 0.5, origin.y + (size.y - 1) * 0.5)


func _attack_range(unit: Dictionary) -> float:
	var attack_range := float(balance["fighters"][str(unit["kind"])]["range"])
	if str(unit["kind"]) == "egor" and int(unit.get("long_shots_left", 0)) > 0:
		attack_range = maxf(attack_range, float(_fighter_ability("egor").get("long_range", attack_range)))
	return attack_range


func _consume_long_shot(unit: Dictionary) -> void:
	## «Дальний залп» Егора расходуется только настоящим выстрелом, считая
	## выстрелы по постройкам, стенам и защищающемуся Артёму.
	if str(unit["kind"]) != "egor":
		return
	_ensure_unit_ability_fields(unit)
	if int(unit["long_shots_left"]) > 0:
		unit["long_shots_left"] = int(unit["long_shots_left"]) - 1


func _speed(unit: Dictionary) -> float:
	return float(balance["fighters"][str(unit["kind"])]["speed_cells_per_second"])


func _distance_to_building(position: Vector2, building: Dictionary) -> float:
	var origin: Vector2i = building["origin"]
	var size: Vector2i = building["size"]
	var max_x := float(origin.x + size.x - 1)
	var max_y := float(origin.y + size.y - 1)
	var dx := maxf(maxf(float(origin.x) - position.x, position.x - max_x), 0.0)
	var dy := maxf(maxf(float(origin.y) - position.y, position.y - max_y), 0.0)
	return sqrt(dx * dx + dy * dy)


func _distance_cell_to_building(cell: Vector2i, building: Dictionary) -> float:
	return _distance_to_building(Vector2(cell), building)


func _nearest_non_wall_target(unit: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	var best_id := 999999
	for building_id in buildings.keys():
		var building: Dictionary = buildings[building_id]
		if not bool(building["alive"]) or bool(building["is_wall"]):
			continue
		var distance := _distance_to_building(unit["pos"], building)
		if distance < best_distance - 0.0001 or (absf(distance - best_distance) <= 0.0001 and int(building_id) < best_id):
			best = building
			best_distance = distance
			best_id = int(building_id)
	return best


func _has_alive_non_wall_building() -> bool:
	for building in buildings.values():
		if bool(building["alive"]) and not bool(building["is_wall"]):
			return true
	return false


func _remove_from_occupancy(building: Dictionary) -> void:
	var origin: Vector2i = building["origin"]
	var size: Vector2i = building["size"]
	for dy in range(size.y):
		for dx in range(size.x):
			var cell := origin + Vector2i(dx, dy)
			if int(_occupancy.get(cell, -1)) == int(building["id"]):
				_occupancy.erase(cell)


# ---------------------------------------------------------------------------
# Свободные маршруты: A* по клеткам даёт опорные точки обхода построек,
# затем маршрут сглаживается в непрерывные отрезки. Конечная точка может быть
# произвольной точкой поля (место у цели или клетка приказа), а не центром клетки.
# ---------------------------------------------------------------------------

func _cells_to_points(cells: Array) -> Array:
	var points: Array = []
	for raw_cell in cells:
		var cell: Vector2i = raw_cell
		points.append(Vector2(cell))
	return points


func _point_route_goal_blocked(goal: Vector2) -> bool:
	return not _point_in_map(goal, UNIT_BODY_RADIUS) or _point_blocked_by_buildings(goal, UNIT_BODY_RADIUS)


func _segment_clear(from: Vector2, to: Vector2, margin: float = 0.18) -> bool:
	var distance := from.distance_to(to)
	if distance <= 0.0001:
		return true
	var steps := maxi(1, int(ceil(distance / 0.2)))
	for index in range(steps + 1):
		var point := from.lerp(to, float(index) / float(steps))
		if _point_blocked_by_buildings(point, margin):
			return false
	return true


func _route_crosses_wall(points: Array) -> bool:
	for raw_point in points:
		var point: Vector2 = raw_point
		var cell := Vector2i(roundi(point.x), roundi(point.y))
		var occupant_id := int(_occupancy.get(cell, -1))
		if occupant_id == -1:
			continue
		var occupant := building_by_id(occupant_id)
		if not occupant.is_empty() and bool(occupant["alive"]) and bool(occupant["is_wall"]):
			return true
	return false


func _smooth_route(start: Vector2, points: Array) -> Array:
	## Стягиваем ломаную: если прямой отрезок до дальней точки не задевает
	## постройки, промежуточные клетки не нужны. Воин идёт по диагонали и по
	## произвольным точкам, а не только по центрам клеток.
	if points.is_empty():
		return []
	var result: Array = []
	var anchor := start
	var index := 0
	while index < points.size():
		var farthest := points.size() - 1
		while farthest > index and not _segment_clear(anchor, points[farthest]):
			farthest -= 1
		result.append(points[farthest])
		anchor = points[farthest]
		index = farthest + 1
	return result


func _segment_in_artem_zone(from: Vector2, to: Vector2, center: Vector2, radius: float) -> bool:
	var distance := from.distance_to(to)
	var steps := maxi(1, int(ceil(distance / 0.2)))
	for index in range(steps + 1):
		var point := from.lerp(to, float(index) / float(steps))
		if point.distance_to(center) > radius + 0.0001:
			return false
	return true


func _smooth_artem_route(
	start: Vector2, points: Array, center: Vector2, radius: float
) -> Array:
	## Защитный Артём тоже идёт по непрерывным отрезкам, но каждый отрезок
	## обязан оставаться в зоне обороны алтаря.
	if points.is_empty():
		return []
	var result: Array = []
	var anchor := start
	var index := 0
	while index < points.size():
		var farthest := points.size() - 1
		while farthest > index and (
			not _segment_clear(anchor, points[farthest])
			or not _segment_in_artem_zone(anchor, points[farthest], center, radius)
		):
			farthest -= 1
		result.append(points[farthest])
		anchor = points[farthest]
		index = farthest + 1
	return result


func _find_route_to_point(
	unit: Dictionary, goal: Vector2, tolerance: float, skip_building_id: int = -1,
	allow_walls: bool = true
) -> Array:
	## A* находит свободную клетку рядом с произвольной целью. Последняя точка
	## маршрута — сама цель, если к ней есть прямой проход. Стены проходимы с
	## большим штрафом: при необходимости воин сначала разобьёт мешающую стену.
	var start_position: Vector2 = unit["pos"]
	var start := Vector2i(roundi(start_position.x), roundi(start_position.y))
	var width := grid_size.x
	var start_index := start.y * width + start.x
	var g_score := {start_index: 0.0}
	var came_from := {}
	var closed := {}
	var heap: Array = []
	var tie_counter := 0
	_heap_push(heap, [0.0, 0.0, start_index])
	var found_index := -1
	while not heap.is_empty():
		var current: Array = _heap_pop(heap)
		var current_index := int(current[2])
		if closed.has(current_index):
			continue
		closed[current_index] = true
		var current_cell := Vector2i(current_index % width, current_index / width)
		if (
			not _occupancy.has(current_cell)
			and Vector2(current_cell).distance_to(goal) <= tolerance + 0.0001
		):
			found_index = current_index
			break
		for direction in DIRECTIONS:
			var next_cell: Vector2i = current_cell + direction
			if not GridMath.in_bounds(next_cell, grid_size):
				continue
			var extra_cost := 0.0
			var occupant_id := int(_occupancy.get(next_cell, -1))
			if occupant_id != -1:
				var occupant := building_by_id(occupant_id)
				if occupant.is_empty() or not bool(occupant["alive"]):
					continue
				if not bool(occupant.get("is_wall", false)):
					continue
				if occupant_id == skip_building_id:
					continue
				extra_cost = WALL_PATH_COST if allow_walls else 1000000.0
			var next_index := next_cell.y * width + next_cell.x
			if closed.has(next_index):
				continue
			var tentative := float(g_score[current_index]) + 1.0 + extra_cost
			if tentative < float(g_score.get(next_index, INF)):
				g_score[next_index] = tentative
				came_from[next_index] = current_index
				tie_counter += 1
				var heuristic := maxf(
					0.0, ceilf(Vector2(next_cell).distance_to(goal) - tolerance - 0.0001)
				)
				_heap_push(heap, [tentative + heuristic, float(tie_counter), next_index])
	if found_index == -1:
		return []
	var cells := _reconstruct_path(came_from, start_index, found_index, width)
	var points := _cells_to_points(cells)
	var tail := start_position
	if not points.is_empty():
		tail = points[points.size() - 1]
	if tail.distance_to(goal) > 0.02 and not _point_route_goal_blocked(goal):
		if _segment_clear(tail, goal):
			points.append(goal)
	if points.is_empty():
		if (
			start_position.distance_to(goal) > 0.02
			and not _point_route_goal_blocked(goal)
			and _segment_clear(start_position, goal)
		):
			points.append(goal)
		return points
	if not _route_crosses_wall(points):
		points = _smooth_route(start_position, points)
	return points


func _ensure_building_route(unit: Dictionary, target: Dictionary, goal: Vector2) -> void:
	var target_id := int(target["id"])
	var cached_goal: Vector2 = unit.get("path_goal", NO_GOAL)
	if int(unit["path_target_id"]) == target_id and cached_goal.distance_to(goal) <= 0.3:
		return
	var target_is_wall := bool(target.get("is_wall", false))
	var route := _find_route_to_point(
		unit, goal, 0.55, target_id if target_is_wall else -1, true
	)
	var ends_in_range := false
	if not route.is_empty():
		var route_end: Vector2 = route[route.size() - 1]
		ends_in_range = _distance_to_building(route_end, target) <= _attack_range(unit) + 0.1
	if route.is_empty() or not ends_in_range:
		# Цель за сплошным кольцом стен: старый A* умеет закончить путь на
		# ближайшей стене, которую воин затем разобьёт.
		var fallback := _cells_to_points(_find_path(unit, target))
		if not fallback.is_empty() or route.is_empty():
			route = fallback
	unit["path"] = route
	unit["path_target_id"] = target_id
	unit["path_goal"] = goal


func _ensure_artem_route(unit: Dictionary, goal: Vector2) -> void:
	var cached_goal: Vector2 = unit.get("path_goal", NO_GOAL)
	if int(unit["path_target_id"]) == ARTEM_TARGET_ID and cached_goal.distance_to(goal) <= 0.3:
		return
	var route := _find_route_to_point(unit, goal, 0.55, -1, true)
	var ends_in_range := false
	if not route.is_empty():
		var route_end: Vector2 = route[route.size() - 1]
		ends_in_range = route_end.distance_to(artem["pos"] as Vector2) <= _attack_range(unit) + 0.1
	if route.is_empty() or not ends_in_range:
		var fallback := _cells_to_points(
			_find_path_to_point(unit, artem["pos"] as Vector2, _attack_range(unit))
		)
		if not fallback.is_empty() or route.is_empty():
			route = fallback
	unit["path"] = route
	unit["path_target_id"] = ARTEM_TARGET_ID
	unit["path_goal"] = goal


func _ensure_move_route(unit: Dictionary, goal: Vector2) -> void:
	var cached_goal: Vector2 = unit.get("path_goal", NO_GOAL)
	if int(unit["path_target_id"]) == MOVE_TARGET_ID and cached_goal.distance_to(goal) <= 0.12:
		return
	var route := _find_route_to_point(unit, goal, 0.08, -1, true)
	if route.is_empty():
		if (
			(unit["pos"] as Vector2).distance_to(goal) > MOVE_ARRIVAL_EPSILON
			and not _point_route_goal_blocked(goal)
			and _segment_clear(unit["pos"] as Vector2, goal)
		):
			route.append(goal)
	unit["path"] = route
	unit["path_target_id"] = MOVE_TARGET_ID
	unit["path_goal"] = goal


# ---------------------------------------------------------------------------
# A* по клеткам (4 направления). Клетки стен проходимы с большим штрафом:
# если путь нельзя обойти, воин дойдёт до первой стены и начнёт её ломать.
# ---------------------------------------------------------------------------

func _find_path(unit: Dictionary, target: Dictionary) -> Array:
	var start := Vector2i(roundi(unit["pos"].x), roundi(unit["pos"].y))
	var goal_range := _attack_range(unit)
	var target_id := int(target["id"])
	var width := grid_size.x
	var start_index := start.y * width + start.x
	var g_score := {start_index: 0.0}
	var came_from := {}
	var closed := {}
	var heap: Array = []
	var tie_counter := 0
	_heap_push(heap, [0.0, 0.0, start_index])
	var found_index := -1
	while not heap.is_empty():
		var current: Array = _heap_pop(heap)
		var current_index := int(current[2])
		if closed.has(current_index):
			continue
		closed[current_index] = true
		var current_cell := Vector2i(current_index % width, current_index / width)
		if current_index != start_index:
			var goal_occupant_id := int(_occupancy.get(current_cell, -1))
			if goal_occupant_id == -1:
				if _distance_cell_to_building(current_cell, target) <= goal_range + 0.0001:
					found_index = current_index
					break
			elif goal_occupant_id != target_id:
				# Цель за сплошным кольцом стен без свободной клетки внутри:
				# путь может закончиться на самой стене — воин подойдёт и сломает
				# её, после чего A* найдёт путь дальше. Обычный обход дешевле и
				# поэтому выбирается как раньше, если он возможен.
				var goal_occupant := building_by_id(goal_occupant_id)
				if (
					not goal_occupant.is_empty() and bool(goal_occupant["alive"])
					and bool(goal_occupant.get("is_wall", false))
					and _distance_cell_to_building(current_cell, target) <= goal_range + 0.0001
				):
					found_index = current_index
					break
		for direction in DIRECTIONS:
			var next_cell: Vector2i = current_cell + direction
			if not GridMath.in_bounds(next_cell, grid_size):
				continue
			var extra_cost := 0.0
			var occupant_id := int(_occupancy.get(next_cell, -1))
			if occupant_id != -1:
				var occupant := building_by_id(occupant_id)
				if occupant.is_empty() or not bool(occupant["alive"]):
					continue
				if not bool(occupant["is_wall"]):
					continue
				# В клетку самой цели-стены заходить не нужно: атака идёт с соседней.
				if occupant_id == target_id:
					continue
				extra_cost = WALL_PATH_COST
			var next_index := next_cell.y * width + next_cell.x
			if closed.has(next_index):
				continue
			var tentative := float(g_score[current_index]) + 1.0 + extra_cost
			if tentative < float(g_score.get(next_index, INF)):
				g_score[next_index] = tentative
				came_from[next_index] = current_index
				tie_counter += 1
				var heuristic := maxf(0.0, ceilf(_distance_cell_to_building(next_cell, target) - goal_range - 0.0001))
				_heap_push(heap, [tentative + heuristic, float(tie_counter), next_index])
	if found_index == -1:
		return []
	var path: Array = []
	var cursor := found_index
	while cursor != start_index and came_from.has(cursor):
		path.append(Vector2i(cursor % width, cursor / width))
		cursor = int(came_from[cursor])
	path.reverse()
	return path


func _find_path_to_point(unit: Dictionary, goal_position: Vector2, goal_range: float) -> Array:
	## A* от клетки воина до любой свободной клетки в радиусе goal_range от
	## движущейся цели (Артёма). Стены проходимы со штрафом, прочие здания — нет.
	var start := Vector2i(roundi(unit["pos"].x), roundi(unit["pos"].y))
	var width := grid_size.x
	var start_index := start.y * width + start.x
	var g_score := {start_index: 0.0}
	var came_from := {}
	var closed := {}
	var heap: Array = []
	var tie_counter := 0
	_heap_push(heap, [0.0, 0.0, start_index])
	var found_index := -1
	while not heap.is_empty():
		var current: Array = _heap_pop(heap)
		var current_index := int(current[2])
		if closed.has(current_index):
			continue
		closed[current_index] = true
		var current_cell := Vector2i(current_index % width, current_index / width)
		if (
			current_index != start_index and not _occupancy.has(current_cell)
			and (Vector2(current_cell) - goal_position).length() <= goal_range + 0.0001
		):
			found_index = current_index
			break
		for direction in DIRECTIONS:
			var next_cell: Vector2i = current_cell + direction
			if not GridMath.in_bounds(next_cell, grid_size):
				continue
			var extra_cost := 0.0
			var occupant_id := int(_occupancy.get(next_cell, -1))
			if occupant_id != -1:
				var occupant := building_by_id(occupant_id)
				if occupant.is_empty() or not bool(occupant["alive"]) or not bool(occupant["is_wall"]):
					continue
				extra_cost = WALL_PATH_COST
			var next_index := next_cell.y * width + next_cell.x
			if closed.has(next_index):
				continue
			var tentative := float(g_score[current_index]) + 1.0 + extra_cost
			if tentative < float(g_score.get(next_index, INF)):
				g_score[next_index] = tentative
				came_from[next_index] = current_index
				tie_counter += 1
				var heuristic := maxf(0.0, ceilf((Vector2(next_cell) - goal_position).length() - goal_range - 0.0001))
				_heap_push(heap, [tentative + heuristic, float(tie_counter), next_index])
	if found_index == -1:
		return []
	return _reconstruct_path(came_from, start_index, found_index, width)


func _find_artem_path(altar: Dictionary, start_position: Vector2, goal_position: Vector2, goal_range: float) -> Array:
	## A* для Артёма: только свободные клетки внутри зоны обороны алтаря.
	var start := Vector2i(roundi(start_position.x), roundi(start_position.y))
	var width := grid_size.x
	var start_index := start.y * width + start.x
	var zone_center := _building_center(altar)
	var zone_radius := defense_range_for(altar)
	var g_score := {start_index: 0.0}
	var came_from := {}
	var closed := {}
	var heap: Array = []
	var tie_counter := 0
	_heap_push(heap, [0.0, 0.0, start_index])
	var found_index := -1
	while not heap.is_empty():
		var current: Array = _heap_pop(heap)
		var current_index := int(current[2])
		if closed.has(current_index):
			continue
		closed[current_index] = true
		var current_cell := Vector2i(current_index % width, current_index / width)
		if (
			current_index != start_index and not _occupancy.has(current_cell)
			and (Vector2(current_cell) - goal_position).length() <= goal_range + 0.0001
		):
			found_index = current_index
			break
		for direction in DIRECTIONS:
			var next_cell: Vector2i = current_cell + direction
			if not GridMath.in_bounds(next_cell, grid_size):
				continue
			if _occupancy.has(next_cell):
				continue
			if (Vector2(next_cell) - zone_center).length() > zone_radius + 0.0001:
				continue
			var next_index := next_cell.y * width + next_cell.x
			if closed.has(next_index):
				continue
			var tentative := float(g_score[current_index]) + 1.0
			if tentative < float(g_score.get(next_index, INF)):
				g_score[next_index] = tentative
				came_from[next_index] = current_index
				tie_counter += 1
				var heuristic := maxf(0.0, ceilf((Vector2(next_cell) - goal_position).length() - goal_range - 0.0001))
				_heap_push(heap, [tentative + heuristic, float(tie_counter), next_index])
	if found_index == -1:
		return []
	return _reconstruct_path(came_from, start_index, found_index, width)


func _reconstruct_path(came_from: Dictionary, start_index: int, found_index: int, width: int) -> Array:
	var path: Array = []
	var cursor := found_index
	while cursor != start_index and came_from.has(cursor):
		path.append(Vector2i(cursor % width, cursor / width))
		cursor = int(came_from[cursor])
	path.reverse()
	return path


func _heap_push(heap: Array, item: Array) -> void:
	heap.append(item)
	var index := heap.size() - 1
	while index > 0:
		var parent := (index - 1) / 2
		if _heap_less(heap[index], heap[parent]):
			var swap = heap[index]
			heap[index] = heap[parent]
			heap[parent] = swap
			index = parent
		else:
			break


func _heap_pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var index := 0
		while true:
			var left := index * 2 + 1
			var right := left + 1
			var smallest := index
			if left < heap.size() and _heap_less(heap[left], heap[smallest]):
				smallest = left
			if right < heap.size() and _heap_less(heap[right], heap[smallest]):
				smallest = right
			if smallest == index:
				break
			var swap = heap[index]
			heap[index] = heap[smallest]
			heap[smallest] = swap
			index = smallest
	return top


func _heap_less(a: Array, b: Array) -> bool:
	if float(a[0]) < float(b[0]) - 0.000001:
		return true
	if float(a[0]) > float(b[0]) + 0.000001:
		return false
	return float(a[1]) < float(b[1])


# ---------------------------------------------------------------------------
# Этап 9: снимок боя для сети
# ---------------------------------------------------------------------------

func to_network_snapshot(events_from: int = 0) -> Dictionary:
	## Полный снимок динамического состояния боя. Клиент не симулирует бой, а
	## восстанавливает из снимка здания, воинов, Артёма, резерв, занятость
	## клеток и события-дельту для эффектов и звука. Статика (размеры карты,
	## баланс) передаётся один раз в снимке и может не меняться.
	var occupancy_entries: Array = []
	for cell in _occupancy.keys():
		occupancy_entries.append([cell, int(_occupancy[cell])])
	var event_list: Array = []
	if events_from < events.size():
		event_list = events.slice(maxi(0, events_from)).duplicate(true)
	return {
		"grid_size": grid_size,
		"tile_size": tile_size,
		"village_size": village_size,
		"village_origin": village_origin,
		"tick_rate": tick_rate,
		"tick_seconds": tick_seconds,
		"ticks": ticks,
		"outcome": outcome,
		"next_unit_id": next_unit_id,
		"buildings": buildings.duplicate(true),
		"units": units.duplicate(true),
		"artem": artem.duplicate(true),
		"attacker_artem_available": attacker_artem_available,
		"attacker_artem_deployed": attacker_artem_deployed,
		"attacker_brewery_level": attacker_brewery_level,
		"reserve": reserve.duplicate(true),
		"occupancy": occupancy_entries,
		"events": event_list,
	}


func apply_network_snapshot(snapshot: Dictionary, append_events: bool = true) -> void:
	## Применяет снимок к уже существующему объекту клиентского вида. Объект
	## сохраняет идентичность, поэтому сцена боя и её виды продолжают работать
	## без пересоздания. События по умолчанию добавляются в конец events, чтобы
	## сцена дошла до них своим _process_events.
	if snapshot.has("grid_size"):
		grid_size = snapshot["grid_size"]
	if snapshot.has("tile_size"):
		tile_size = snapshot["tile_size"]
	if snapshot.has("village_size"):
		village_size = snapshot["village_size"]
	if snapshot.has("village_origin"):
		village_origin = snapshot["village_origin"]
	if snapshot.has("tick_rate"):
		tick_rate = int(snapshot["tick_rate"])
	if snapshot.has("tick_seconds"):
		tick_seconds = float(snapshot["tick_seconds"])
	buildings = (snapshot.get("buildings", {}) as Dictionary).duplicate(true)
	units = (snapshot.get("units", {}) as Dictionary).duplicate(true)
	artem = (snapshot.get("artem", {}) as Dictionary).duplicate(true)
	attacker_artem_available = bool(snapshot.get("attacker_artem_available", attacker_artem_available))
	attacker_artem_deployed = bool(snapshot.get("attacker_artem_deployed", attacker_artem_deployed))
	attacker_brewery_level = int(snapshot.get("attacker_brewery_level", attacker_brewery_level))
	reserve = (snapshot.get("reserve", {}) as Dictionary).duplicate(true)
	ticks = int(snapshot.get("ticks", ticks))
	outcome = str(snapshot.get("outcome", outcome))
	next_unit_id = int(snapshot.get("next_unit_id", next_unit_id))
	_occupancy.clear()
	for entry in (snapshot.get("occupancy", []) as Array):
		if entry is Array and (entry as Array).size() >= 2:
			_occupancy[(entry as Array)[0] as Vector2i] = int((entry as Array)[1])
	var incoming_events: Array = (snapshot.get("events", []) as Array).duplicate(true)
	if append_events:
		for event in incoming_events:
			events.append((event as Dictionary).duplicate(true))
	else:
		events.clear()
		for event in incoming_events:
			events.append((event as Dictionary).duplicate(true))


static func create_network_view(balance_data: Dictionary, snapshot: Dictionary) -> BattleState:
	## Создаёт клиентский вид боя из первого/нового снимка сервера.
	var battle := BattleState.new()
	battle.balance = balance_data
	var world: Dictionary = balance_data["world"] as Dictionary
	battle.grid_size = Vector2i(int(world["width"]), int(world["height"]))
	battle.tile_size = Vector2i(int(world["tile_width"]), int(world["tile_height"]))
	var zone: Dictionary = world["building_zone"] as Dictionary
	battle.village_size = Vector2i(int(zone["width"]), int(zone["height"]))
	battle.village_origin = GridMath.building_origin(battle.grid_size, battle.village_size)
	battle.tick_rate = int((balance_data["time"] as Dictionary).get("ticks_per_second", 20))
	battle.tick_seconds = 1.0 / float(maxi(1, battle.tick_rate))
	battle.rng.seed = 1
	battle.apply_network_snapshot(snapshot, true)
	return battle
