class_name MatchState
extends RefCounted
## Матч этапа 6: две деревни, два раунда со сменой ролей, подготовка 30 с,
## бой 180 с, звёзды, процент разрушения, время до результата и награды.
## Числа правил берутся из data/balance.json (match и rewards).
## Соперник — отдельная деревня. В Low-level вызове без opponent это зеркальная
## копия (для простых тестов), а игровой MatchService всегда передаёт сюда
## свежую копию выбранной эталонной деревни. Без бота роль соперника исполняет
## простая заглушка (первые две защиты, вся армия без приказов и способностей).

const SIDE_PLAYER := "player"
const SIDE_OPPONENT := "opponent"
const TRAINABLE_KINDS: Array[String] = ["kirill", "egor", "lev"]

var balance: Dictionary = {}
var player_village: VillageState = null
var opponent_village: VillageState = null
var rounds: Array[Dictionary] = []
var round_index := 0
var phase := "preparation"          ## preparation | battle | round_over | match_over
var battle: BattleState = null
var attacker_village: VillageState = null
var defender_village: VillageState = null
var attacker_side := SIDE_PLAYER
var defender_side := SIDE_OPPONENT
var prep_seconds_left := 0.0
var battle_seconds_left := 0.0
var battle_seconds_total := 0.0
var seed_value := 1
var round_result: Dictionary = {}
var match_result: Dictionary = {}
var rewards: Dictionary = {}
var fallback_granted := false
var fallback_grant: Dictionary = {}
var bots: Dictionary = {}
var bot_difficulty := ""
var network_role := ""              ## "" | "host" | "guest" — для подписи LAN-матча
var auto_deploy_placeholder := true  ## false в LAN: сторону гостя ведёт человек, не заглушка
var opponent_preset := ""           ## "" | "easy" | "medium" | "strong" — локальный матч
var opponent_label := ""            ## название выбранной эталонной деревни для интерфейса

var _round_defender_stock: Dictionary = {}
var _last_destroyed_count := 0
var _last_destruction_tick := 0
var _rewards_applied := false


static func create_match(
	balance_data: Dictionary, player: VillageState, opponent: VillageState = null, seed_value: int = 1
) -> MatchState:
	var state := MatchState.new()
	state.balance = balance_data
	state.player_village = player
	if opponent != null:
		state.opponent_village = opponent
	else:
		state.opponent_village = VillageState.from_dict(balance_data, player.to_dict())
	state.seed_value = seed_value
	state._start_round()
	return state


# ---------------------------------------------------------------------------
# Правила матча (чистые функции — их же проверяют модульные тесты)
# ---------------------------------------------------------------------------

static func stars_for(percent: float, brewery_destroyed: bool, stars_cfg: Dictionary) -> int:
	var three := float(stars_cfg.get("three_stars_destroyed_percent", 100))
	var one := float(stars_cfg.get("one_star_min_destroyed_percent", 50))
	var brewery_min := int(stars_cfg.get("brewery_destroyed_min_stars", 1))
	var requires_brewery := bool(stars_cfg.get("two_stars_requires_brewery", true))
	if percent + 0.0001 >= three:
		return 3
	if percent + 0.0001 >= one and (brewery_destroyed or not requires_brewery):
		return 2
	if percent + 0.0001 >= one:
		return 1
	if brewery_destroyed:
		return maxi(1, brewery_min)
	return 0


static func compare_attacks(player_attack: Dictionary, opponent_attack: Dictionary) -> String:
	## Тай-брейки: звёзды, затем процент разрушения, затем меньшее время до
	## результата. Полное равенство — ничья.
	var player_stars := int(player_attack.get("stars", 0))
	var opponent_stars := int(opponent_attack.get("stars", 0))
	if player_stars > opponent_stars:
		return SIDE_PLAYER
	if player_stars < opponent_stars:
		return SIDE_OPPONENT
	var player_percent := float(player_attack.get("destruction_percent", 0.0))
	var opponent_percent := float(opponent_attack.get("destruction_percent", 0.0))
	if player_percent > opponent_percent + 0.0001:
		return SIDE_PLAYER
	if opponent_percent > player_percent + 0.0001:
		return SIDE_OPPONENT
	var player_time := float(player_attack.get("time_to_score_seconds", 0.0))
	var opponent_time := float(opponent_attack.get("time_to_score_seconds", 0.0))
	if player_time < opponent_time - 0.0001:
		return SIDE_PLAYER
	if opponent_time < player_time - 0.0001:
		return SIDE_OPPONENT
	return "draw"


static func needs_fallback(village: VillageState) -> bool:
	## «Ресурсов и воинов не хватает»: армии нет и нанять хотя бы одного
	## воина нельзя (нет Бара, мест, ресурсов или уровня Пивоварни).
	if village == null or village.army_total() > 0:
		return false
	for kind in TRAINABLE_KINDS:
		if bool(village.check_train(kind).get("ok", false)):
			return false
	return true


static func grant_fallback(village: VillageState, balance_data: Dictionary) -> Dictionary:
	var match_cfg: Dictionary = balance_data.get("match", {}) as Dictionary
	var fallback: Dictionary = match_cfg.get("fallback_army", {}) as Dictionary
	var grants: Dictionary = fallback.get("grant", {}) as Dictionary
	var applied := {}
	for kind in grants.keys():
		var count := int(grants[kind])
		if count > 0:
			applied[str(kind)] = village.grant_army_units(str(kind), count)
	return applied


# ---------------------------------------------------------------------------
# Раунды и состояние
# ---------------------------------------------------------------------------

func total_rounds() -> int:
	return int((balance.get("match", {}) as Dictionary).get("rounds", 2))


func player_role() -> String:
	return "attacker" if attacker_side == SIDE_PLAYER else "defender"


func player_is_attacker() -> bool:
	return attacker_side == SIDE_PLAYER


func _stars_config() -> Dictionary:
	var match_cfg: Dictionary = balance.get("match", {}) as Dictionary
	return match_cfg.get("stars", {}) as Dictionary


func _start_round() -> void:
	round_result = {}
	if round_index % 2 == 0:
		attacker_side = SIDE_PLAYER
		defender_side = SIDE_OPPONENT
	else:
		attacker_side = SIDE_OPPONENT
		defender_side = SIDE_PLAYER
	attacker_village = player_village if attacker_side == SIDE_PLAYER else opponent_village
	defender_village = player_village if defender_side == SIDE_PLAYER else opponent_village
	var match_cfg: Dictionary = balance.get("match", {}) as Dictionary
	prep_seconds_left = float(match_cfg.get("preparation_seconds", 0.0))
	battle_seconds_total = float(match_cfg.get("battle_seconds", 0.0))
	battle_seconds_left = battle_seconds_total
	phase = "preparation"
	battle = BattleState.create_versus(balance, attacker_village, defender_village, seed_value + round_index)
	_round_defender_stock = (defender_village.resources as Dictionary).duplicate(true)
	_last_destroyed_count = 0
	_last_destruction_tick = 0
	_notify_bots_round_started()


func advance_preparation(delta: float) -> bool:
	if phase != "preparation":
		return false
	prep_seconds_left = maxf(0.0, prep_seconds_left - maxf(0.0, delta))
	if prep_seconds_left <= 0.0001:
		return begin_battle()
	return false


func begin_battle() -> bool:
	if phase != "preparation" or battle == null:
		return false
	phase = "battle"
	battle_seconds_left = battle_seconds_total
	for side_name in [SIDE_PLAYER, SIDE_OPPONENT]:
		if bots.has(side_name) and bots[side_name] != null:
			bots[side_name].on_battle_started(self)
	# Заглушка высаживает армию только тогда, когда сторону не ведёт бот.
	if attacker_side == SIDE_OPPONENT and not bots.has(SIDE_OPPONENT) and auto_deploy_placeholder:
		_auto_deploy_opponent()
	return true


func _battle_total_ticks() -> int:
	if battle == null:
		return 0
	return int(round(battle_seconds_total * float(battle.tick_rate)))


func tick() -> void:
	if phase != "battle" or battle == null:
		return
	battle.tick()
	battle_seconds_left = maxf(0.0, battle_seconds_total - float(battle.ticks) * battle.tick_seconds)
	var stats: Dictionary = battle.destruction_stats()
	var destroyed := int(stats["destroyed"])
	if destroyed > _last_destroyed_count:
		_last_destroyed_count = destroyed
		_last_destruction_tick = battle.ticks
	if battle.outcome != "ongoing":
		_finish_round("victory" if battle.outcome == "victory" else "attackers_dead")
	elif battle.ticks >= _battle_total_ticks():
		_finish_round("timeout")
	else:
		_update_bots()


func _finish_round(end_reason: String) -> void:
	round_result = _evaluate_attack(end_reason)
	rounds.append(round_result)
	if round_index + 1 < total_rounds():
		phase = "round_over"
	else:
		_finalize_match()


func attach_bot(side_name: String, bot) -> void:
	## Бот управляет только своей стороной через публичные команды боя.
	if bot == null or (side_name != SIDE_PLAYER and side_name != SIDE_OPPONENT):
		return
	bots[side_name] = bot
	if battle != null and (phase == "preparation" or phase == "battle"):
		bot.on_round_started(self)
		if phase == "battle":
			bot.on_battle_started(self)


func _notify_bots_round_started() -> void:
	for side_name in [SIDE_PLAYER, SIDE_OPPONENT]:
		if bots.has(side_name) and bots[side_name] != null:
			bots[side_name].on_round_started(self)


func _update_bots() -> void:
	for side_name in [SIDE_PLAYER, SIDE_OPPONENT]:
		if bots.has(side_name) and bots[side_name] != null:
			bots[side_name].update(self)


func start_next_round() -> bool:
	if phase != "round_over" or round_index + 1 >= total_rounds():
		return false
	round_index += 1
	_start_round()
	return true


# ---------------------------------------------------------------------------
# Текущие показатели и результат атаки
# ---------------------------------------------------------------------------

func current_stats() -> Dictionary:
	if battle == null:
		return {"total": 0, "destroyed": 0, "percent": 0.0, "brewery_destroyed": false}
	return battle.destruction_stats()


func current_destruction_percent() -> float:
	return float(current_stats()["percent"])


func current_stars() -> int:
	var stats := current_stats()
	return stars_for(float(stats["percent"]), bool(stats["brewery_destroyed"]), _stars_config())


func current_time_to_score_seconds() -> float:
	if battle == null:
		return 0.0
	return float(_last_destruction_tick) * battle.tick_seconds


func _evaluate_attack(end_reason: String) -> Dictionary:
	var stats := current_stats()
	var percent := float(stats["percent"])
	var brewery_destroyed := bool(stats["brewery_destroyed"])
	return {
		"round": round_index + 1,
		"attacker": attacker_side, "defender": defender_side,
		"stars": stars_for(percent, brewery_destroyed, _stars_config()),
		"destruction_percent": percent,
		"buildings_total": int(stats["total"]),
		"buildings_destroyed": int(stats["destroyed"]),
		"brewery_destroyed": brewery_destroyed,
		"time_to_score_seconds": current_time_to_score_seconds(),
		"battle_ticks": battle.ticks,
		"duration_seconds": float(battle.ticks) * battle.tick_seconds,
		"end_reason": end_reason,
		"defender_stock": _round_defender_stock.duplicate(true),
	}


func _attack_of(side: String) -> Dictionary:
	for result in rounds:
		if str(result.get("attacker", "")) == side:
			return result
	return {}


# ---------------------------------------------------------------------------
# Высадка атакующей стороны (общая для игрока и заглушки соперника)
# ---------------------------------------------------------------------------

func deploy_attacker_unit(kind: String, cell: Vector2i) -> Dictionary:
	if phase != "battle" or battle == null or battle.outcome != "ongoing":
		return {"ok": false, "reason": "not_battle", "message": "Сейчас нельзя высаживать воинов"}
	var result := battle.deploy_unit(kind, cell)
	if bool(result.get("ok", false)) and kind in BattleState.TRAINABLE_KINDS:
		attacker_village.consume_army_unit(kind)
	return result


func opponent_deploy_cells(count: int) -> Array[Vector2i]:
	## Детерминированные клетки внешней полосы у левого края деревни.
	var cells: Array[Vector2i] = []
	if battle == null or count <= 0:
		return cells
	var base_x := clampi(battle.village_origin.x - 1, 0, battle.grid_size.x - 1)
	var start_y := battle.grid_size.y / 2
	for offset in range(0, battle.village_origin.x):
		var x := base_x - offset
		if x < 0:
			break
		for step in range(0, battle.grid_size.y):
			var y := (start_y + step) % battle.grid_size.y
			var cell := Vector2i(x, y)
			if GridMath.zone_of(cell, battle.grid_size, battle.village_size) != GridMath.Zone.OUTER:
				continue
			if not bool(battle.check_deploy_cell(cell)["ok"]):
				continue
			if not battle.unit_at_cell(cell).is_empty():
				continue
			cells.append(cell)
			if cells.size() >= count:
				return cells
	return cells


func _auto_deploy_opponent() -> int:
	## Заглушка соперника до этапа 7: вся армия высаживается одной группой,
	## Кирилл первым, без приказов и способностей. Это не бот из раздела 11 ТЗ.
	if attacker_side != SIDE_OPPONENT or battle == null or attacker_village == null:
		return 0
	var plan: Array[String] = []
	for kind in TRAINABLE_KINDS:
		for index in range(int(attacker_village.army.get(kind, 0))):
			plan.append(kind)
	if battle.attacker_artem_available:
		plan.append(BattleState.ATTACK_HERO_KIND)
	var cells := opponent_deploy_cells(plan.size())
	var deployed := 0
	for index in range(plan.size()):
		if index >= cells.size():
			break
		var kind := plan[index]
		var result := battle.deploy_unit(kind, cells[index])
		if bool(result.get("ok", false)):
			if kind in TRAINABLE_KINDS:
				attacker_village.consume_army_unit(kind)
			deployed += 1
	return deployed


# ---------------------------------------------------------------------------
# Итог матча и награды
# ---------------------------------------------------------------------------

func _finalize_match() -> void:
	var player_attack := _attack_of(SIDE_PLAYER)
	var opponent_attack := _attack_of(SIDE_OPPONENT)
	match_result = {
		"winner": compare_attacks(player_attack, opponent_attack),
		"player_attack": player_attack,
		"opponent_attack": opponent_attack,
	}
	_apply_rewards()
	phase = "match_over"


func _apply_rewards() -> void:
	if _rewards_applied:
		return
	_rewards_applied = true
	var rewards_cfg: Dictionary = balance.get("rewards", {}) as Dictionary
	var participation_cfg: Dictionary = rewards_cfg.get("participation", {}) as Dictionary
	var loot_max_percent := float(rewards_cfg.get("loot_max_percent_of_defender_stock", 0.0))
	var scaled := bool(rewards_cfg.get("loot_scaled_by_destruction_percent", true))
	var defender_loses := bool(rewards_cfg.get("defender_loses_same_loot", true))
	var villages := {"player": player_village, "opponent": opponent_village}
	var attacks := {"player": _attack_of(SIDE_PLAYER), "opponent": _attack_of(SIDE_OPPONENT)}
	var credits := {}
	var offered := {}
	for side in ["player", "opponent"]:
		var village: VillageState = villages[side]
		var attack: Dictionary = attacks[side]
		var stock_before: Dictionary = (village.resources as Dictionary).duplicate(true)
		var participation_offered := {}
		for resource_id in participation_cfg.keys():
			participation_offered[str(resource_id)] = int(participation_cfg[resource_id])
		var loot_offered := {}
		if not attack.is_empty():
			var defender_stock: Dictionary = attack.get("defender_stock", {}) as Dictionary
			var factor := float(attack.get("destruction_percent", 0.0)) / 100.0
			if not scaled:
				factor = 1.0
			for resource_id in defender_stock.keys():
				var raw := float(defender_stock[resource_id]) * loot_max_percent / 100.0 * factor
				loot_offered[str(resource_id)] = int(floor(maxf(0.0, raw)))
		# Сначала начисляется участие, затем добыча — каждая в пределах склада.
		var participation_credit := {}
		for resource_id in participation_offered.keys():
			var capacity := int(village.capacity_for(str(resource_id)))
			var current := int(stock_before.get(resource_id, 0))
			participation_credit[resource_id] = mini(int(participation_offered[resource_id]), maxi(0, capacity - current))
		var after_participation := {}
		for resource_id in stock_before.keys():
			after_participation[resource_id] = int(stock_before[resource_id]) + int(participation_credit.get(resource_id, 0))
		var loot_credit := {}
		for resource_id in loot_offered.keys():
			var capacity := int(village.capacity_for(str(resource_id)))
			var room := maxi(0, capacity - int(after_participation.get(resource_id, 0)))
			loot_credit[resource_id] = mini(int(loot_offered[resource_id]), room)
		credits[side] = {"participation": participation_credit, "loot": loot_credit}
		offered[side] = {
			"participation": participation_offered, "loot": loot_offered,
			"before": stock_before,
		}
	# Начисляем обеим сторонам; защитник теряет столько, сколько фактически взято.
	var report := {}
	for side in ["player", "opponent"]:
		var village: VillageState = villages[side]
		var other: String = "opponent" if side == "player" else "player"
		for resource_id in (credits[side]["participation"] as Dictionary).keys():
			village.add_resources(str(resource_id), int(credits[side]["participation"][resource_id]))
		for resource_id in (credits[side]["loot"] as Dictionary).keys():
			village.add_resources(str(resource_id), int(credits[side]["loot"][resource_id]))
		report[side] = {
			"participation": (credits[side]["participation"] as Dictionary).duplicate(true),
			"loot_won": (credits[side]["loot"] as Dictionary).duplicate(true),
			"loot_lost": (credits[other]["loot"] as Dictionary).duplicate(true),
			"participation_offered": (offered[side]["participation"] as Dictionary).duplicate(true),
			"loot_offered": (offered[side]["loot"] as Dictionary).duplicate(true),
			"before": (offered[side]["before"] as Dictionary).duplicate(true),
		}
	if defender_loses:
		for side in ["player", "opponent"]:
			var village: VillageState = villages[side]
			var other: String = "opponent" if side == "player" else "player"
			for resource_id in (credits[other]["loot"] as Dictionary).keys():
				village.remove_resources(str(resource_id), int(credits[other]["loot"][resource_id]))
	for side in ["player", "opponent"]:
		var village: VillageState = villages[side]
		report[side]["after"] = (village.resources as Dictionary).duplicate(true)
	rewards = report
