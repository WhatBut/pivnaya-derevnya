extends SceneTree
## Запуск модульных тестов:
##   godot --headless --path . -s res://tests/run_tests.gd

const SUITES: Array[String] = [
	"res://tests/test_iso.gd",
	"res://tests/test_grid.gd",
	"res://tests/test_balance.gd",
	"res://tests/test_building_rules.gd",
	"res://tests/test_village_state.gd",
	"res://tests/test_reference_village.gd",
	"res://tests/test_army.gd",
	"res://tests/test_battle_state.gd",
	"res://tests/test_defense_state.gd",
	"res://tests/test_abilities.gd",
	"res://tests/test_attacker_artem.gd",
	"res://tests/test_match_state.gd",
	"res://tests/test_bot_ai.gd",
	"res://tests/test_self_play.gd",
	"res://tests/test_audio.gd",
	"res://tests/test_warriors.gd",
	"res://tests/test_building_animations.gd",
	"res://tests/test_graphics.gd",
	"res://tests/test_roads.gd",
	"res://tests/test_lan.gd",
	"res://tests/test_save_store.gd",
	"res://tests/test_layout_manager.gd",
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · модульные тесты этапов 1–9 ===")
	var total_tests := 0
	var failed_tests := 0
	var total_checks := 0
	for suite_path in SUITES:
		var suite_script := load(suite_path) as Script
		if suite_script == null:
			print("[FAIL] не загружается набор %s" % suite_path)
			failed_tests += 1
			continue
		print("\n%s" % suite_path.get_file())
		if not suite_script.can_instantiate():
			print("  [FAIL] файл тестов не скомпилировался, набор пропущен")
			failed_tests += 1
			continue
		var suite: RefCounted = suite_script.new()
		for method in suite.get_method_list():
			var method_name := str(method["name"])
			if not method_name.begins_with("test_"):
				continue
			total_tests += 1
			if suite.has_method("before_each"):
				suite.call("before_each")
			var failures_before: int = suite.failures.size()
			var checks_before: int = suite.checks
			suite.call(method_name)
			var checks_here: int = suite.checks - checks_before
			total_checks += checks_here
			if suite.failures.size() > failures_before:
				failed_tests += 1
				print("  [FAIL] %s" % method_name)
				for index in range(failures_before, suite.failures.size()):
					print("         %s" % suite.failures[index])
			else:
				print("  [ OK ] %s — проверок: %d" % [method_name, checks_here])
	print("\nИТОГ: тестов %d, провалено %d, проверок %d" % [total_tests, failed_tests, total_checks])
	quit(1 if failed_tests > 0 else 0)
