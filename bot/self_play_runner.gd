extends RefCounted
## Серия боёв «бот против бота» без сцен и графики. Каждый бой идёт на свежих
## копиях переданной деревни; после двух раундов собирается статистика.
## Боты используют те же публичные команды, что игрок в интерфейсе.

const BOT_AI_SCRIPT: Script = preload("res://bot/bot_ai.gd")
const SIDES: Array[String] = ["player", "opponent"]


static func run_series(
	balance_data: Dictionary, base_village: VillageState, battles: int,
	difficulty_a: String = "medium", difficulty_b: String = "medium",
	seed_base: int = 1, progress: Callable = Callable()
) -> Dictionary:
	var report := {
		"battles": battles, "completed": 0, "unfinished": 0,
		"difficulty_player": difficulty_a, "difficulty_opponent": difficulty_b,
		"seed_base": seed_base,
		"wins": {"player": 0, "opponent": 0, "draw": 0},
		"attacks": {
			"player": _empty_attack_stats(),
			"opponent": _empty_attack_stats(),
			"all": _empty_attack_stats(),
		},
	}
	for battle_index in range(maxi(0, battles)):
		var player_village := _copy_village(balance_data, base_village)
		if player_village == null:
			report["unfinished"] = int(report["unfinished"]) + 1
			continue
		if MatchState.needs_fallback(player_village):
			MatchState.grant_fallback(player_village, balance_data)
		var opponent_village := _copy_village(balance_data, player_village)
		if opponent_village == null:
			report["unfinished"] = int(report["unfinished"]) + 1
			continue
		var seed_value := seed_base + battle_index
		var match_state := MatchState.create_match(
			balance_data, player_village, opponent_village, seed_value
		)
		if match_state == null:
			report["unfinished"] = int(report["unfinished"]) + 1
			continue
		match_state.attach_bot(
			MatchState.SIDE_PLAYER,
			BOT_AI_SCRIPT.new(balance_data, MatchState.SIDE_PLAYER, difficulty_a)
		)
		match_state.attach_bot(
			MatchState.SIDE_OPPONENT,
			BOT_AI_SCRIPT.new(balance_data, MatchState.SIDE_OPPONENT, difficulty_b)
		)
		if not _play_match(match_state):
			report["unfinished"] = int(report["unfinished"]) + 1
			continue
		report["completed"] = int(report["completed"]) + 1
		var winner := str(match_state.match_result.get("winner", "draw"))
		if not (report["wins"] as Dictionary).has(winner):
			winner = "draw"
		report["wins"][winner] = int(report["wins"][winner]) + 1
		for round_result in match_state.rounds:
			var side := str(round_result.get("attacker", MatchState.SIDE_PLAYER))
			if not (report["attacks"] as Dictionary).has(side):
				side = MatchState.SIDE_PLAYER
			_add_attack(report["attacks"][side], round_result)
			_add_attack(report["attacks"]["all"], round_result)
		if progress.is_valid():
			progress.call(battle_index + 1, battles)
	_finalize(report, balance_data)
	return report


static func _copy_village(balance_data: Dictionary, source: VillageState) -> VillageState:
	if source == null:
		return null
	return VillageState.from_dict(balance_data, source.to_dict())


static func _empty_attack_stats() -> Dictionary:
	return {
		"count": 0, "star_counts": [0, 0, 0, 0],
		"sum_stars": 0.0, "sum_destruction_percent": 0.0,
		"sum_time_to_score_seconds": 0.0, "sum_duration_seconds": 0.0,
	}


static func _add_attack(stats: Dictionary, round_result: Dictionary) -> void:
	stats["count"] = int(stats["count"]) + 1
	var stars := clampi(int(round_result.get("stars", 0)), 0, 3)
	var star_counts: Array = stats["star_counts"]
	star_counts[stars] = int(star_counts[stars]) + 1
	stats["sum_stars"] = float(stats["sum_stars"]) + float(stars)
	stats["sum_destruction_percent"] = (
		float(stats["sum_destruction_percent"]) + float(round_result.get("destruction_percent", 0.0))
	)
	stats["sum_time_to_score_seconds"] = (
		float(stats["sum_time_to_score_seconds"]) + float(round_result.get("time_to_score_seconds", 0.0))
	)
	stats["sum_duration_seconds"] = (
		float(stats["sum_duration_seconds"]) + float(round_result.get("duration_seconds", 0.0))
	)


static func _play_match(match_state: MatchState) -> bool:
	var safety := 0
	while match_state.phase != "match_over" and safety < 20000:
		match match_state.phase:
			"preparation":
				match_state.advance_preparation(match_state.prep_seconds_left + 1.0)
			"battle":
				match_state.tick()
			"round_over":
				if not match_state.start_next_round():
					return false
			_:
				return false
		safety += 1
	return match_state.phase == "match_over"


static func _finalize(report: Dictionary, balance_data: Dictionary) -> void:
	var completed := int(report["completed"])
	var attacks: Dictionary = report["attacks"] as Dictionary
	for side in ["player", "opponent", "all"]:
		var stats: Dictionary = attacks[side] as Dictionary
		var count := int(stats["count"])
		var stars_sum := float(stats.get("sum_stars", 0.0))
		var destruction_sum := float(stats.get("sum_destruction_percent", 0.0))
		var time_sum := float(stats.get("sum_time_to_score_seconds", 0.0))
		var duration_sum := float(stats.get("sum_duration_seconds", 0.0))
		stats["average_stars"] = stars_sum / float(count) if count > 0 else 0.0
		stats["average_destruction_percent"] = destruction_sum / float(count) if count > 0 else 0.0
		stats["average_time_to_score_seconds"] = time_sum / float(count) if count > 0 else 0.0
		stats["average_duration_seconds"] = duration_sum / float(count) if count > 0 else 0.0
		stats["three_star_rate_percent"] = (
			float((stats["star_counts"] as Array)[3]) * 100.0 / float(count) if count > 0 else 0.0
		)
		for key in [
			"sum_stars", "sum_destruction_percent", "sum_time_to_score_seconds", "sum_duration_seconds",
		]:
			stats.erase(key)
	var wins: Dictionary = report["wins"] as Dictionary
	report["win_share_percent"] = {
		"player": float(wins["player"]) * 100.0 / float(completed) if completed > 0 else 0.0,
		"opponent": float(wins["opponent"]) * 100.0 / float(completed) if completed > 0 else 0.0,
		"draw": float(wins["draw"]) * 100.0 / float(completed) if completed > 0 else 0.0,
	}
	var all_stats: Dictionary = attacks["all"] as Dictionary
	var targets_cfg: Dictionary = balance_data.get("balance_targets", {}) as Dictionary
	var destruction_target: Dictionary = targets_cfg.get("target_average_destruction_percent", {}) as Dictionary
	var min_destruction := float(destruction_target.get("min", 0.0))
	var max_destruction := float(destruction_target.get("max", 100.0))
	var max_three_star := float(targets_cfg.get("max_three_star_rate_percent", 100.0))
	var avg_destruction := float(all_stats.get("average_destruction_percent", 0.0))
	var three_star_rate := float(all_stats.get("three_star_rate_percent", 0.0))
	report["targets"] = {
		"min_average_destruction_percent": min_destruction,
		"max_average_destruction_percent": max_destruction,
		"max_three_star_rate_percent": max_three_star,
		"average_destruction_ok": avg_destruction >= min_destruction and avg_destruction <= max_destruction,
		"three_star_rate_ok": three_star_rate <= max_three_star,
		"all_ok": (
			avg_destruction >= min_destruction and avg_destruction <= max_destruction
			and three_star_rate <= max_three_star
		),
	}


static func format_report(report: Dictionary) -> String:
	var completed := int(report.get("completed", 0))
	var wins: Dictionary = report.get("wins", {}) as Dictionary
	var shares: Dictionary = report.get("win_share_percent", {}) as Dictionary
	var attacks: Dictionary = report.get("attacks", {}) as Dictionary
	var lines: Array[String] = []
	lines.append("Боёв запущено: %d, завершено: %d, незавершённых: %d" % [
		int(report.get("battles", 0)), completed, int(report.get("unfinished", 0)),
	])
	lines.append("Сложность: сторона A — %s, сторона B — %s; seed %d–%d" % [
		str(report.get("difficulty_player", "")), str(report.get("difficulty_opponent", "")),
		int(report.get("seed_base", 1)), int(report.get("seed_base", 1)) + int(report.get("battles", 0)) - 1,
	])
	lines.append("")
	lines.append("ДОЛЯ ПОБЕД:")
	lines.append("  сторона A: %d (%.1f%%)" % [int(wins.get("player", 0)), float(shares.get("player", 0.0))])
	lines.append("  сторона B: %d (%.1f%%)" % [int(wins.get("opponent", 0)), float(shares.get("opponent", 0.0))])
	lines.append("  ничьи:    %d (%.1f%%)" % [int(wins.get("draw", 0)), float(shares.get("draw", 0.0))])
	lines.append("")
	lines.append("АТАКИ (у каждой стороны по одной атаке в бою):")
	for item in [["player", "сторона A"], ["opponent", "сторона B"], ["all", "все атаки"]]:
		var stats: Dictionary = attacks.get(str(item[0]), {}) as Dictionary
		var counts: Array = stats.get("star_counts", [0, 0, 0, 0]) as Array
		lines.append(
			"  %s: атак %d, средние звёзды %.2f, среднее разрушение %.1f%%, 3 звезды %.1f%% (звёзды 0/1/2/3: %d/%d/%d/%d), среднее время до результата %.1f с" % [
				str(item[1]), int(stats.get("count", 0)),
				float(stats.get("average_stars", 0.0)),
				float(stats.get("average_destruction_percent", 0.0)),
				float(stats.get("three_star_rate_percent", 0.0)),
				int(counts[0]), int(counts[1]), int(counts[2]), int(counts[3]),
				float(stats.get("average_time_to_score_seconds", 0.0)),
			]
		)
	lines.append("")
	var targets: Dictionary = report.get("targets", {}) as Dictionary
	var all_stats: Dictionary = attacks.get("all", {}) as Dictionary
	var average_destruction := float(all_stats.get("average_destruction_percent", 0.0))
	var three_star_rate := float(all_stats.get("three_star_rate_percent", 0.0))
	lines.append("ЦЕЛИ БАЛАНСА (balance_targets):")
	lines.append(
		"  среднее разрушение атакующего %.1f%% при цели %.0f–%.0f%% — %s" % [
			average_destruction, float(targets.get("min_average_destruction_percent", 0.0)),
			float(targets.get("max_average_destruction_percent", 100.0)),
			"выполнено" if bool(targets.get("average_destruction_ok", false)) else "не выполнено",
		]
	)
	lines.append(
		"  доля трёх звёзд %.2f%% при пределе %.0f%% — %s" % [
			three_star_rate, float(targets.get("max_three_star_rate_percent", 100.0)),
			"выполнено" if bool(targets.get("three_star_rate_ok", false)) else "не выполнено",
		]
	)
	lines.append(
		"  итог: %s" % ("обе цели выполнены" if bool(targets.get("all_ok", false)) else "есть отклонение от цели")
	)
	return "\n".join(lines)
