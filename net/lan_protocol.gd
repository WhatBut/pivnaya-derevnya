class_name LanProtocol
extends RefCounted
## Этап 9: чистые правила сетевого протокола локальной игры. Хост авторитетно
## играет сторону SIDE_PLAYER (его деревня), гость — SIDE_OPPONENT. Внутри
## клиентского вида роли разворачиваются: гость видит свою сторону как
## SIDE_PLAYER, чтобы весь существующий UI матча работал без отдельной ветки.
##
## Здесь нет сети и состояния — только константы и преобразование снимков,
## поэтому правила разворота проверяются модульными тестами.

const PROTOCOL_VERSION := 1
const DEFAULT_PORT := 24567
const MAX_CLIENTS := 1
const HOST_LABEL := "Хозяин"
const GUEST_LABEL := "Гость"


static func swap_side(side: String) -> String:
	if side == MatchState.SIDE_PLAYER:
		return MatchState.SIDE_OPPONENT
	if side == MatchState.SIDE_OPPONENT:
		return MatchState.SIDE_PLAYER
	return side


static func orient_round_result(result: Dictionary) -> Dictionary:
	if result.is_empty():
		return {}
	var copy: Dictionary = result.duplicate(true)
	copy["attacker"] = swap_side(str(copy.get("attacker", "")))
	copy["defender"] = swap_side(str(copy.get("defender", "")))
	return copy


static func orient_match_result(result: Dictionary) -> Dictionary:
	if result.is_empty():
		return {}
	var copy: Dictionary = result.duplicate(true)
	copy["winner"] = swap_side(str(copy.get("winner", "")))
	var player_attack: Dictionary = copy.get("player_attack", {}) as Dictionary
	var opponent_attack: Dictionary = copy.get("opponent_attack", {}) as Dictionary
	copy["player_attack"] = orient_round_result(opponent_attack)
	copy["opponent_attack"] = orient_round_result(player_attack)
	return copy


static func orient_rewards(rewards: Dictionary) -> Dictionary:
	if rewards.is_empty():
		return {}
	var copy: Dictionary = rewards.duplicate(true)
	var player_report: Dictionary = copy.get("player", {}) as Dictionary
	var opponent_report: Dictionary = copy.get("opponent", {}) as Dictionary
	copy["player"] = opponent_report
	copy["opponent"] = player_report
	return copy


static func orient_snapshot_for_guest(
	snapshot: Dictionary, guest_fallback_granted: bool, guest_fallback_grant: Dictionary
) -> Dictionary:
	## Разворачивает канонический снимок хоста для гостя: его деревня и его
	## атака становятся «player», атака и деревня хоста — «opponent».
	var copy: Dictionary = snapshot.duplicate(true)
	copy["attacker_side"] = swap_side(str(copy.get("attacker_side", "")))
	copy["defender_side"] = swap_side(str(copy.get("defender_side", "")))
	var rounds: Array = []
	for raw_round in (copy.get("rounds", []) as Array):
		rounds.append(orient_round_result(raw_round as Dictionary))
	copy["rounds"] = rounds
	copy["round_result"] = orient_round_result(copy.get("round_result", {}) as Dictionary)
	copy["match_result"] = orient_match_result(copy.get("match_result", {}) as Dictionary)
	copy["rewards"] = orient_rewards(copy.get("rewards", {}) as Dictionary)
	copy["fallback_granted"] = guest_fallback_granted
	copy["fallback_grant"] = guest_fallback_grant.duplicate(true)
	copy["network_role"] = "guest"
	return copy
