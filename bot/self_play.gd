extends SceneTree
## Отдельный режим без графики: «бот против бота». Запуск:
##   godot --headless --path . -s res://bot/self_play.gd
## или run_self_play.cmd. Аргументы после --:
##   --battles=1000  --difficulty=easy|medium|hard  --seed=1

const RUNNER_SCRIPT: Script = preload("res://bot/self_play_runner.gd")
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var balance := Balance.load_file()
	var bots_cfg: Dictionary = balance.get("bots", {}) as Dictionary
	var battles := int(bots_cfg.get("self_play_battles", 1000))
	var difficulty := "medium"
	var seed_base := 1
	for raw_arg in OS.get_cmdline_user_args():
		var argument := str(raw_arg)
		if argument.begins_with("--battles="):
			battles = maxi(1, int(argument.get_slice("=", 1)))
		elif argument.begins_with("--difficulty="):
			difficulty = argument.get_slice("=", 1)
		elif argument.begins_with("--seed="):
			seed_base = int(argument.get_slice("=", 1))
		elif argument == "--help":
			print("Запуск: run_self_play.cmd [--battles=1000] [--difficulty=easy|medium|hard] [--seed=1]")
			quit(0)
			return
	var delays: Dictionary = bots_cfg.get("reaction_delay_seconds", {}) as Dictionary
	if not delays.has(difficulty):
		print("Неизвестная сложность «%s» — используется medium." % difficulty)
		difficulty = "medium"
	var village: VillageState = REFERENCE_SCRIPT.build(balance)
	print("=== Пивная деревня · бот против бота (этап 7) ===")
	print("Эталонная деревня: " + str(REFERENCE_SCRIPT.summary(balance, village)))
	print("Боёв: %d; сложность обоих ботов: %s; seed %d–%d" % [
		battles, difficulty, seed_base, seed_base + battles - 1,
	])
	var started := Time.get_ticks_msec()
	var progress := func(done: int, total: int) -> void:
		if done == total or done % 100 == 0:
			print("  ... %d / %d" % [done, total])
	var report = RUNNER_SCRIPT.run_series(
		balance, village, battles, difficulty, difficulty, seed_base, progress
	)
	print("")
	print(RUNNER_SCRIPT.format_report(report))
	var elapsed := float(Time.get_ticks_msec() - started) / 1000.0
	print("")
	print("Время расчёта: %.1f с" % elapsed)
	var completed := int(report.get("completed", 0))
	var attacks: Dictionary = report.get("attacks", {}) as Dictionary
	var all_stats: Dictionary = attacks.get("all", {}) as Dictionary
	print("Отчёт готов: %d завершённых боёв, %d атак." % [completed, int(all_stats.get("count", 0))])
	quit(0 if completed == battles and int(report.get("unfinished", 0)) == 0 else 1)
