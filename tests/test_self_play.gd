extends "res://tests/test_case.gd"
## Этап 7: серия «бот против бота» без графики и сборка отчёта.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _base_village() -> VillageState:
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 500, "badlight": 250}
	state.army = {"kirill": 2, "egor": 2, "lev": 0}
	return state


func test_self_play_series_builds_report_and_keeps_base_village():
	var base := _base_village()
	var buildings_before := base.buildings.size()
	var army_before := base.army.duplicate(true)
	var resources_before := base.resources.duplicate(true)
	var report := preload("res://bot/self_play_runner.gd").run_series(
		data, base, 3, "hard", "hard", 1
	)
	check_eq(report["battles"], 3, "запрошено три боя")
	check_eq(report["completed"], 3, "все три боя завершены")
	check_eq(report["unfinished"], 0, "незавершённых боёв нет")
	var wins: Dictionary = report["wins"] as Dictionary
	check_eq(int(wins["player"]) + int(wins["opponent"]) + int(wins["draw"]), 3, "сумма побед и ничьих равна числу боёв")
	var attacks: Dictionary = report["attacks"] as Dictionary
	check_eq(int((attacks["all"] as Dictionary)["count"]), 6, "в трёх боях шесть атак — по одной на сторону")
	check_eq(int((attacks["player"] as Dictionary)["count"]), 3, "сторона A атаковала трижды")
	check_eq(int((attacks["opponent"] as Dictionary)["count"]), 3, "сторона B атаковала трижды")
	var all_stats: Dictionary = attacks["all"] as Dictionary
	var star_counts: Array = all_stats["star_counts"] as Array
	check_eq(int(star_counts[0]) + int(star_counts[1]) + int(star_counts[2]) + int(star_counts[3]), 6, "распределение звёзд покрывает все атаки")
	check_true(float(all_stats["average_destruction_percent"]) >= 0.0 and float(all_stats["average_destruction_percent"]) <= 100.0, "средний процент разрушения в диапазоне 0–100")
	check_true(float(all_stats["three_star_rate_percent"]) >= 0.0 and float(all_stats["three_star_rate_percent"]) <= 100.0, "доля трёх звёзд в диапазоне 0–100")
	check_true((report["win_share_percent"] as Dictionary).has("player"), "отчёт содержит долю побед стороны A")
	check_true((report["targets"] as Dictionary).has("all_ok"), "отчёт сверяется с balance_targets")
	check_eq(float((report["targets"] as Dictionary)["min_average_destruction_percent"]), 50.0, "нижняя цель разрушения из JSON")
	check_eq(float((report["targets"] as Dictionary)["max_average_destruction_percent"]), 70.0, "верхняя цель разрушения из JSON")
	check_eq(float((report["targets"] as Dictionary)["max_three_star_rate_percent"]), 15.0, "предел доли трёх звёзд из JSON")
	check_eq(base.buildings.size(), buildings_before, "базовая деревня не изменилась по постройкам")
	check_eq(base.army, army_before, "базовая деревня не изменилась по армии")
	check_eq(base.resources, resources_before, "базовая деревня не изменилась по ресурсам")
	var text: String = preload("res://bot/self_play_runner.gd").format_report(report)
	check_true(text.contains("ДОЛЯ ПОБЕД"), "текстовый отчёт содержит долю побед")
	check_true(text.contains("среднее разрушение"), "текстовый отчёт содержит среднее разрушение")
	check_true(text.contains("ЦЕЛИ БАЛАНСА"), "текстовый отчёт содержит проверку целей баланса")
	check_true(text.contains("завершено: 3"), "текстовый отчёт содержит число завершённых боёв")


func test_self_play_with_different_bot_difficulties():
	var base := _base_village()
	var report := preload("res://bot/self_play_runner.gd").run_series(
		data, base, 1, "easy", "hard", 7
	)
	check_eq(report["difficulty_player"], "easy", "сложность стороны A записана")
	check_eq(report["difficulty_opponent"], "hard", "сложность стороны B записана")
	check_eq(report["completed"], 1, "один бой с разными сложностями завершён")
	check_eq(report["seed_base"], 7, "базовый seed записан")
