class_name BotAI
extends RefCounted
## Бот этапа 7. Управляет одной стороной матча только через публичные команды
## BattleState / MatchState: высадка, приказ, способность, переключение защит и
## смена режима. Никаких прямых изменений состояния боя.
##
## Атакующий: группы с одной стороны (Кирилл первым в каждой группе), приказ
## Льву бить первую стену на A*-пути к Пивоварне, способности при здоровье ниже
## порога или при нескольких целях рядом.
## Защитник: две активные защиты, ближайшие к врагам, режим «Ближайший»,
## способности по готовности при наличии цели.
## Задержка реакции — bots.reaction_delay_seconds[difficulty] из balance.json.

const SIDE_PLAYER := "player"
const SIDE_OPPONENT := "opponent"
const KIND_ORDER: Array[String] = ["kirill", "egor", "lev"]
const DEPLOY_SIDES: Array[String] = ["left", "right", "top", "bottom"]

var balance: Dictionary = {}
var side := SIDE_OPPONENT
var difficulty := "medium"
var reaction_delay_seconds := 1.0
var reaction_ticks := 20
var deploy_side := "left"
var next_action_tick := -1
var rng := RandomNumberGenerator.new()

var _prepared_round := -1
var _battle_started_round := -1


func _init(
	balance_data: Dictionary = {}, side_value: String = SIDE_OPPONENT,
	difficulty_value: String = "medium"
) -> void:
	balance = balance_data
	side = side_value if side_value == SIDE_PLAYER or side_value == SIDE_OPPONENT else SIDE_OPPONENT
	_resolve_difficulty(difficulty_value)


func _resolve_difficulty(value: String) -> void:
	var bots_cfg: Dictionary = balance.get("bots", {}) as Dictionary
	var delays: Dictionary = bots_cfg.get("reaction_delay_seconds", {}) as Dictionary
	difficulty = value
	if not delays.has(difficulty):
		difficulty = "medium"
	reaction_delay_seconds = float(delays.get(difficulty, 1.0))


func _ticks_per_second() -> float:
	return float((balance.get("time", {}) as Dictionary).get("ticks_per_second", 20))


# ---------------------------------------------------------------------------
# Жизненный цикл раунда
# ---------------------------------------------------------------------------

func on_round_started(match_state) -> void:
	var battle: BattleState = match_state.battle
	if battle == null:
		return
	_prepared_round = int(match_state.round_index)
	_battle_started_round = -1
	next_action_tick = -1
	reaction_ticks = maxi(1, int(round(reaction_delay_seconds * float(battle.tick_rate))))
	# Детерминированный seed: сторона и раунд дают разным ботам разные решения.
	var side_offset := 0 if side == SIDE_PLAYER else 100003
	rng.seed = int(match_state.seed_value) * 7919 + int(match_state.round_index) * 1009 + side_offset + 17
	if match_state.defender_side == side:
		_prepare_defender(battle)
	elif match_state.attacker_side == side:
		deploy_side = str(DEPLOY_SIDES[rng.randi_range(0, DEPLOY_SIDES.size() - 1)])


func on_battle_started(match_state) -> void:
	var battle: BattleState = match_state.battle
	if battle == null:
		return
	_battle_started_round = int(match_state.round_index)
	next_action_tick = int(battle.ticks) + reaction_ticks


func update(match_state) -> void:
	if match_state == null or match_state.phase != "battle":
		return
	var battle: BattleState = match_state.battle
	if battle == null or battle.outcome != "ongoing":
		return
	if _battle_started_round != int(match_state.round_index):
		on_battle_started(match_state)
	if next_action_tick < 0:
		next_action_tick = int(battle.ticks) + reaction_ticks
	if int(battle.ticks) < next_action_tick:
		return
	next_action_tick = int(battle.ticks) + reaction_ticks
	if match_state.attacker_side == side:
		_act_attacker(match_state)
	elif match_state.defender_side == side:
		_act_defender(battle)


# ---------------------------------------------------------------------------
# Атакующий бот
# ---------------------------------------------------------------------------

func _act_attacker(match_state) -> void:
	var battle: BattleState = match_state.battle
	_deploy_group(match_state)
	_order_lev_walls(battle)
	_use_unit_abilities(battle)


func _deploy_group(match_state) -> int:
	var battle: BattleState = match_state.battle
	var group: Array[String] = []
	for kind in KIND_ORDER:
		if int(battle.reserve.get(kind, 0)) > 0:
			group.append(kind)
	if battle.attacker_artem_pending():
		group.append(BattleState.ATTACK_HERO_KIND)
	if group.is_empty():
		return 0
	var cells := _deploy_cells_for_side(battle, deploy_side, group.size())
	if cells.size() < group.size():
		for candidate in DEPLOY_SIDES:
			if candidate == deploy_side:
				continue
			var alternative := _deploy_cells_for_side(battle, candidate, group.size())
			if alternative.size() >= group.size():
				deploy_side = candidate
				cells = alternative
				break
	if cells.size() < group.size():
		return 0
	var deployed := 0
	for index in range(group.size()):
		var result: Dictionary = match_state.deploy_attacker_unit(group[index], cells[index])
		if bool(result.get("ok", false)):
			deployed += 1
	return deployed


func _deploy_cells_for_side(battle: BattleState, side_name: String, count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if count <= 0:
		return cells
	var grid := battle.grid_size
	var origin := battle.village_origin
	var village := battle.village_size
	var center_x := grid.x / 2
	var center_y := grid.y / 2
	match side_name:
		"left":
			for x in range(origin.x - 1, -1, -1):
				for step in range(grid.y):
					var y := (center_y + step) % grid.y
					if _collect_cell(cells, battle, Vector2i(x, y), count):
						return cells
		"right":
			for x in range(origin.x + village.x, grid.x):
				for step in range(grid.y):
					var y := (center_y + step) % grid.y
					if _collect_cell(cells, battle, Vector2i(x, y), count):
						return cells
		"top":
			for y in range(origin.y - 1, -1, -1):
				for step in range(grid.x):
					var x := (center_x + step) % grid.x
					if _collect_cell(cells, battle, Vector2i(x, y), count):
						return cells
		"bottom":
			for y in range(origin.y + village.y, grid.y):
				for step in range(grid.x):
					var x := (center_x + step) % grid.x
					if _collect_cell(cells, battle, Vector2i(x, y), count):
						return cells
	return cells


func _collect_cell(
	cells: Array[Vector2i], battle: BattleState, cell: Vector2i, count: int
) -> bool:
	if cells.size() >= count:
		return true
	if GridMath.zone_of(cell, battle.grid_size, battle.village_size) != GridMath.Zone.OUTER:
		return false
	if not bool(battle.check_deploy_cell(cell)["ok"]):
		return false
	if not battle.unit_at_cell(cell).is_empty():
		return false
	cells.append(cell)
	return cells.size() >= count


func _order_lev_walls(battle: BattleState) -> void:
	var brewery_id := -1
	for building in battle.buildings.values():
		if bool(building["alive"]) and str(building["kind"]) == "brewery":
			brewery_id = int(building["id"])
			break
	if brewery_id == -1:
		return
	var ids: Array = battle.units.keys()
	ids.sort()
	for raw_id in ids:
		var unit_id := int(raw_id)
		var unit := battle.unit_by_id(unit_id)
		if unit.is_empty() or not bool(unit["alive"]) or str(unit["kind"]) != "lev":
			continue
		var walls := battle.wall_ids_on_path(unit_id, brewery_id)
		if walls.is_empty():
			continue
		var wall_id := int(walls[0])
		if (
			int(unit.get("target_id", -1)) == wall_id
			and str(unit.get("target_kind", "building")) == "building"
			and bool(unit.get("explicit", false))
		):
			continue
		battle.order_attack([unit_id], wall_id)


func _use_unit_abilities(battle: BattleState) -> void:
	var bots_cfg: Dictionary = balance.get("bots", {}) as Dictionary
	var health_below := clampf(
		float(bots_cfg.get("attack_ability_health_below_percent", 50.0)) / 100.0, 0.0, 1.0
	)
	var min_nearby := maxi(1, int(bots_cfg.get("attack_ability_min_nearby_targets", 2)))
	var ids: Array = battle.units.keys()
	ids.sort()
	for raw_id in ids:
		var unit_id := int(raw_id)
		var unit := battle.unit_by_id(unit_id)
		if unit.is_empty() or not bool(unit["alive"]):
			continue
		if int(unit.get("stun_ticks", 0)) > 0 or not battle.unit_ability_ready(unit_id):
			continue
		var kind := str(unit["kind"])
		var fighter: Dictionary = (balance.get("fighters", {}) as Dictionary).get(kind, {}) as Dictionary
		var ability: Dictionary = fighter.get("ability", {}) as Dictionary
		var max_hp := float(unit.get("max_hp", 0))
		var low_health := max_hp > 0.0 and float(unit["hp"]) / max_hp < health_below
		# «Рядом» — в пределах дальности атаки или радиуса способности (что больше).
		var radius := maxf(
			float(fighter.get("range", 1.0)), float(ability.get("radius", 0.0))
		)
		var nearby := battle.targets_near(unit["pos"], radius, true)
		if low_health or nearby >= min_nearby:
			battle.activate_attack_ability(unit_id)


# ---------------------------------------------------------------------------
# Защищающийся бот
# ---------------------------------------------------------------------------

func _prepare_defender(battle: BattleState) -> void:
	_set_modes_nearest(battle)
	_activate_nearest_pair(battle)


func _act_defender(battle: BattleState) -> void:
	_set_modes_nearest(battle)
	_activate_nearest_pair(battle)
	_use_defense_abilities(battle)


func _set_modes_nearest(battle: BattleState) -> void:
	for raw_id in battle.defense_ids():
		var building := battle.building_by_id(int(raw_id))
		if building.is_empty() or not bool(building["alive"]):
			continue
		if str(building.get("aim_mode", "nearest")) != "nearest":
			battle.set_defense_aim_mode(int(raw_id), "nearest")


func _activate_nearest_pair(battle: BattleState) -> void:
	var alive_defenses: Array[int] = []
	for raw_id in battle.defense_ids():
		var building := battle.building_by_id(int(raw_id))
		if building.is_empty() or not bool(building["alive"]):
			continue
		if str(building["kind"]) == "altar" and bool(building.get("artem_dead", false)):
			continue
		alive_defenses.append(int(raw_id))
	if alive_defenses.is_empty():
		return
	var limit := battle.max_active_defenses()
	var desired: Array[int] = []
	var enemies := battle.alive_units()
	if enemies.is_empty():
		for index in range(mini(limit, alive_defenses.size())):
			desired.append(alive_defenses[index])
	else:
		var scored: Array[Dictionary] = []
		for defense_id in alive_defenses:
			var building := battle.building_by_id(defense_id)
			var center := battle.defense_center(building)
			var nearest := INF
			for unit in enemies:
				if not bool(unit["alive"]):
					continue
				nearest = minf(nearest, (center - (unit["pos"] as Vector2)).length())
			scored.append({"id": defense_id, "distance": nearest})
		scored.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
			var first_distance := float(first["distance"])
			var second_distance := float(second["distance"])
			if not is_equal_approx(first_distance, second_distance):
				return first_distance < second_distance
			return int(first["id"]) < int(second["id"])
		)
		for index in range(mini(limit, scored.size())):
			desired.append(int(scored[index]["id"]))
	# Сначала освобождаем лишние слоты, затем включаем нужные — иначе лимит двух.
	for raw_id in battle.active_defense_ids():
		if not desired.has(int(raw_id)):
			battle.toggle_defense(int(raw_id))
	for defense_id in desired:
		if not battle.active_defense_ids().has(defense_id):
			battle.toggle_defense(defense_id)


func _use_defense_abilities(battle: BattleState) -> void:
	for raw_id in battle.active_defense_ids():
		var defense_id := int(raw_id)
		var building := battle.building_by_id(defense_id)
		if building.is_empty() or not bool(building["alive"]):
			continue
		if int(building.get("target_unit_id", -1)) == -1:
			continue
		var kind := str(building["kind"])
		if kind == "altar":
			if battle.artem.is_empty() or not bool(battle.artem.get("alive", false)):
				continue
			var ability: Dictionary = (
				((balance.get("defenses", {}) as Dictionary).get("altar", {}) as Dictionary)
				.get("ability", {}) as Dictionary
			)
			var radius := float(ability.get("radius", 2.0))
			var center: Vector2 = battle.artem["pos"]
			var in_radius := false
			for unit in battle.alive_units():
				if ((unit["pos"] as Vector2) - center).length() <= radius + 0.0001:
					in_radius = true
					break
			if not in_radius:
				continue
		var state := battle.defense_ability_state(defense_id)
		if bool(state.get("ok", false)):
			battle.activate_defense_ability(defense_id)
