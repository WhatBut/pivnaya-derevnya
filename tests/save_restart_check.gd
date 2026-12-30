extends Node
## Проверка сохранения между двумя отдельными запусками Godot.
## Первый процесс:  godot --headless --path . res://tests/save_restart_check.tscn -- --phase=write --save-path=<файл>
## Второй процесс:  godot --headless --path . res://tests/save_restart_check.tscn -- --phase=verify --save-path=<файл>

var _failures: Array[String] = []
var _checks := 0


func _ready() -> void:
	var phase := ""
	var save_path := "res://tests/.tmp/restart_village.json"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--phase="):
			phase = argument.substr("--phase=".length())
		elif argument.begins_with("--save-path="):
			save_path = argument.substr("--save-path=".length())
	if phase == "write":
		_phase_write(save_path)
	elif phase == "verify":
		_phase_verify(save_path)
	else:
		_fail("неизвестная фаза «%s» (нужно --phase=write или --phase=verify)" % phase)
	_report(phase)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _phase_write(save_path: String) -> void:
	SaveStore.delete_all(save_path)
	VillageService.use_save_path(save_path)
	_check(VillageService.load_status == "new", "запись: старт с новой деревни")
	var state: VillageState = VillageService.state
	_check(state.resources == {"melnik": 500, "badlight": 250}, "запись: стартовые ресурсы 500/250")
	var placed := state.place_building("badlight_well", Vector2i(9, 9))
	_check(bool(placed.get("ok", false)), "запись: скважина Бадлайта построена")
	var well_id := int(placed.get("id", -1))
	VillageService.advance(30.0)
	var stored_30 := float(state.building_by_id(well_id).get("stored", 0.0))
	_check(absf(stored_30) < 0.01, "запись: за 30 с добыча ушла на склад, буфер пуст (получено %.3f)" % stored_30)
	_check(int(state.resources["badlight"]) == 275, "запись: за 30 с на склад пришло 25 Бадлайта")
	state.add_resources("melnik", 100)
	state.add_resources("badlight", 200)
	var upgraded := state.upgrade_building(well_id)
	_check(bool(upgraded.get("ok", false)), "запись: скважина Бадлайта улучшена до 2-го уровня за 300 Мельника")
	# Заполняем склад Бадлайта под завязку: следующая добыча останется в буфере.
	state.add_resources("badlight", 525)
	VillageService.advance(15.0)
	var stored_45 := float(state.building_by_id(well_id).get("stored", 0.0))
	_check(absf(stored_45 - 20.0) < 0.02, "запись: при полном складе за 15 с в буфере осталось 20,0 (8/мин ×10; получено %.3f)" % stored_45)
	var saved := VillageService.save_now()
	_check(saved, "запись: save_now() успешен")
	_check(state.resources == {"melnik": 150, "badlight": 1000}, "запись: ожидаемые ресурсы 150 Мельника / 1000 Бадлайта")
	_check(state.buildings.size() == 2, "запись: в деревне две постройки")
	print("ЗАПИСЬ: ресурсы=%s, скважина id=%d ур.=%d, накоплено=%.2f, файл=%s" % [
		str(state.resources), well_id, int(state.building_by_id(well_id)["level"]), stored_45, save_path,
	])


func _phase_verify(save_path: String) -> void:
	_check(FileAccess.file_exists(SaveStore.absolute_path(save_path)), "проверка: файл сохранения существует после первого процесса")
	VillageService.use_save_path(save_path)
	_check(VillageService.load_status == "loaded", "проверка: второй процесс загрузил сохранение (статус %s)" % VillageService.load_status)
	var state: VillageState = VillageService.state
	_check(state != null, "проверка: состояние деревни создано")
	if state == null:
		return
	_check(state.resources == {"melnik": 150, "badlight": 1000}, "проверка: ресурсы восстановлены 150/1000 (получено %s)" % str(state.resources))
	_check(state.buildings.size() == 2, "проверка: восстановлены обе постройки (получено %d)" % state.buildings.size())
	_check(state.brewery().get("origin", Vector2i.ZERO) == Vector2i(33, 33), "проверка: Пивоварня на месте 33:33")
	var well := state.building_at(Vector2i(9, 9))
	_check(str(well.get("kind", "")) == "badlight_well", "проверка: скважина Бадлайта на клетке 9:9")
	_check(int(well.get("level", 0)) == 2, "проверка: сохранён 2-й уровень скважины")
	_check(absf(float(well.get("stored", 0.0)) - 20.0) < 0.02, "проверка: сохранён буфер 20,0 (получено %.3f)" % float(well.get("stored", 0.0)))
	_check(state.brewery_level() == 1, "проверка: уровень Пивоварни 1 восстановлен")
	_check(state.capacity_for("melnik") == 1000 and state.capacity_for("badlight") == 1000, "проверка: вместимость 1000/1000 восстановлена")
	# Деревня продолжает жить после загрузки: освобождаем склад, и буфер сам
	# перечисляется в запас — без ручного сбора.
	var well_id := int(well.get("id", -1))
	state.resources["badlight"] = 900
	VillageService.advance(0.6)
	_check(int(state.resources["badlight"]) == 920, "проверка: после освобождения места буфер 20 сам ушёл на склад")
	_check(absf(float(state.building_by_id(well_id)["stored"]) - 0.8) < 0.05, "проверка: в буфере остался дробный остаток 0,8")
	_check(VillageService.save_now(), "проверка: состояние после автоматического пополнения сохранено")
	var reread := SaveStore.read_json(save_path)
	_check(bool(reread.get("ok", false)), "проверка: обновлённый файл читается")
	if bool(reread.get("ok", false)):
		_check(int(reread["data"]["resources"]["badlight"]) == 920, "проверка: в файле Бадлайт 920 после автопополнения")
	print("ПРОВЕРКА: ресурсы=%s, скважина id=%d ур.=%d, накоплено=%.2f, статус=%s" % [
		str(state.resources), well_id, int(state.building_by_id(well_id)["level"]),
		float(state.building_by_id(well_id)["stored"]), VillageService.load_status,
	])


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _fail(message: String) -> void:
	_checks += 1
	_failures.append(message)


func _report(phase: String) -> void:
	print("СОХРАНЕНИЕ МЕЖДУ ЗАПУСКАМИ (%s): проверок %d, провалено %d" % [phase, _checks, _failures.size()])
	for failure in _failures:
		print("  [FAIL] %s" % failure)
