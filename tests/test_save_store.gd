extends "res://tests/test_case.gd"
## Файловое хранилище: временный файл, резервная копия, повреждённый JSON.

const RELATIVE_TMP := "res://tests/.tmp/save_store_unit.json"


func _path() -> String:
	return ProjectSettings.globalize_path(RELATIVE_TMP)


func test_write_read_backup_and_corruption():
	var path := _path()
	SaveStore.delete_all(path)
	var first := {"version": 1, "value": 1, "name": "первое сохранение"}
	var write_first := SaveStore.write_json(path, first)
	check_true(bool(write_first["ok"]), "первое сохранение записано: %s" % str(write_first["error"]))
	check_true(FileAccess.file_exists(path), "основной файл существует")
	var read_first := SaveStore.read_json(path)
	check_true(bool(read_first["ok"]), "сохранение прочитано")
	check_eq(int((read_first["data"] as Dictionary)["value"]), 1, "значение первого сохранения")
	check_true(not FileAccess.file_exists(path + ".tmp"), "временный файл после записи убран")

	var second := {"version": 1, "value": 2, "name": "второе сохранение"}
	var write_second := SaveStore.write_json(path, second)
	check_true(bool(write_second["ok"]), "второе сохранение записано: %s" % str(write_second["error"]))
	var read_main := SaveStore.read_json(path)
	check_eq(int((read_main["data"] as Dictionary)["value"]), 2, "основной файл содержит новое сохранение")
	check_true(FileAccess.file_exists(path + ".bak"), "резервная копия создана")
	var read_backup := SaveStore.read_json(path + ".bak")
	check_true(bool(read_backup["ok"]), "резервная копия читается")
	check_eq(int((read_backup["data"] as Dictionary)["value"]), 1, "в резервной копии — предыдущее сохранение")

	# Имитируем обрыв записи: основной файл повреждён, .bak остался цел.
	var file := FileAccess.open(path, FileAccess.WRITE)
	check_true(file != null, "файл открыт для имитации повреждения")
	if file != null:
		file.store_string("{ это не JSON")
		file.close()
	var broken := SaveStore.read_json(path)
	check_true(not bool(broken["ok"]), "повреждённый JSON не читается")
	var backup_still_ok := SaveStore.read_json(path + ".bak")
	check_true(bool(backup_still_ok["ok"]), "резервная копия не пострадала")
	check_eq(int((backup_still_ok["data"] as Dictionary)["value"]), 1, "из резервной копии можно восстановиться")
	SaveStore.delete_all(path)
	check_true(not FileAccess.file_exists(path), "тестовый файл удалён")


func test_missing_file_is_not_an_error():
	var path := ProjectSettings.globalize_path("res://tests/.tmp/definitely_missing_save.json")
	SaveStore.delete_all(path)
	var result := SaveStore.read_json(path)
	check_true(not bool(result["ok"]), "отсутствующий файл не читается")
	check_true(not bool(result.get("data", "not null") is Dictionary), "данных нет")
