extends Node
## Автозагрузка «MatchService»: текущий матч этапа 6 (два раунда, награды).
## Бой раунда хранится в match_state.battle и дублируется в BattleService.battle,
## чтобы сцена боя и старые проверки работали без отдельной ветки загрузки.
## Соперник — свежая копия выбранной эталонной деревни (легкая/средняя/сильная),
## а не копия деревни игрока: в первом раунде игрок атакует чужую деревню,
## во втором — защищает собственную.

const REFERENCE_VILLAGE_SCRIPT: Script = preload("res://bot/reference_village.gd")

var match_state: MatchState = null
var matches_started := 0
var last_fallback: Dictionary = {}


func has_match() -> bool:
	return match_state != null


func start_match(
	balance_data: Dictionary, player_village: VillageState, seed_value: int = 1,
	difficulty: String = "medium", with_opponent_bot: bool = true,
	opponent_preset: String = "medium"
) -> Dictionary:
	if match_state != null:
		return {"ok": false, "message": "Матч уже идёт", "fallback_granted": false}
	if player_village == null:
		return {"ok": false, "message": "Деревня не создана", "fallback_granted": false}
	if not REFERENCE_VILLAGE_SCRIPT.is_preset(opponent_preset):
		return {"ok": false, "message": "Неизвестная деревня-соперник", "fallback_granted": false}
	# §8.3 ТЗ: если воинов нет и нанять их не на что — бесплатно 2 Кирилла и 2 Егора.
	var fallback_granted := false
	var fallback_grant := {}
	if MatchState.needs_fallback(player_village):
		fallback_grant = MatchState.grant_fallback(player_village, balance_data)
		fallback_granted = not fallback_grant.is_empty()
	if player_village.army_total() <= 0:
		return {
			"ok": false, "fallback_granted": fallback_granted,
			"message": "Сначала наймите воинов в разделе «Армия»",
		}
	# Свежая копия эталона на каждый матч: бой не меняет шаблон и не трогает
	# деревню игрока в первом раунде. Во втором раунде защищается именно
	# player_village, а эталонная деревня выступает атакующей стороной.
	var opponent_village: VillageState = REFERENCE_VILLAGE_SCRIPT.build_preset(
		balance_data, opponent_preset
	)
	var created := MatchState.create_match(balance_data, player_village, opponent_village, seed_value)
	if created == null or created.opponent_village == null:
		return {"ok": false, "message": "Не удалось собрать матч", "fallback_granted": fallback_granted}
	created.fallback_granted = fallback_granted
	created.fallback_grant = fallback_grant.duplicate(true)
	created.bot_difficulty = difficulty if with_opponent_bot else ""
	created.opponent_preset = opponent_preset
	created.opponent_label = str(REFERENCE_VILLAGE_SCRIPT.preset_label(opponent_preset))
	if with_opponent_bot:
		created.attach_bot(
			MatchState.SIDE_OPPONENT, BotAI.new(balance_data, MatchState.SIDE_OPPONENT, difficulty)
		)
	match_state = created
	matches_started += 1
	last_fallback = fallback_grant.duplicate(true)
	BattleService.battle = match_state.battle
	if player_village == VillageService.state:
		VillageService.save_now()
	return {
		"ok": true, "message": "", "match": match_state,
		"fallback_granted": fallback_granted, "fallback_grant": fallback_grant,
	}


func start_next_round() -> Dictionary:
	if match_state == null:
		return {"ok": false, "message": "Матч не начат"}
	if not match_state.start_next_round():
		return {"ok": false, "message": "Следующий раунд сейчас недоступен"}
	BattleService.battle = match_state.battle
	if match_state.player_village == VillageService.state:
		VillageService.save_now()
	return {"ok": true, "match": match_state}


func finish_match() -> void:
	## Награды уже применены в MatchState при завершении второго раунда.
	if match_state != null and match_state.phase == "match_over":
		if match_state.player_village == VillageService.state:
			VillageService.save_now()
	match_state = null
	BattleService.clear()


func clear() -> void:
	match_state = null
	last_fallback = {}
	BattleService.clear()
