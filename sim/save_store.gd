class_name SaveStore
extends RefCounted
## Надёжная запись/чтение JSON-сохранения деревни.
## Пишем во временный файл, прежнее сохранение оставляем как .bak.

const BACKUP_SUFFIX := ".bak"
const TEMP_SUFFIX := ".tmp"


static func absolute_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


static func read_json(path: String) -> Dictionary:
	## Возвращает {"ok": bool, "data": Variant, "error": String}.
	var file_path := absolute_path(path)
	if not FileAccess.file_exists(file_path):
		return {"ok": false, "data": null, "error": "файл не найден"}
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return {"ok": false, "data": null, "error": "не удалось открыть файл (код %d)" % FileAccess.get_open_error()}
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		return {"ok": false, "data": null, "error": "ошибка JSON, строка %d: %s" % [json.get_error_line(), json.get_error_message()]}
	if not (json.data is Dictionary):
		return {"ok": false, "data": null, "error": "корень сохранения не является объектом"}
	return {"ok": true, "data": json.data, "error": ""}


static func write_json(path: String, data: Dictionary) -> Dictionary:
	## Возвращает {"ok": bool, "error": String}.
	var final_path := absolute_path(path)
	var directory := final_path.get_base_dir()
	var dir_error := DirAccess.make_dir_recursive_absolute(directory)
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		return {"ok": false, "error": "не удалось создать каталог сохранений (код %d)" % dir_error}
	var temp_path := final_path + TEMP_SUFFIX
	var backup_path := final_path + BACKUP_SUFFIX
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "не удалось открыть временный файл (код %d)" % FileAccess.get_open_error()}
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	file.close()
	if not FileAccess.file_exists(temp_path):
		return {"ok": false, "error": "временный файл не создан"}

	# Прежнее сохранение становится резервной копией.
	if FileAccess.file_exists(final_path):
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_path)
		var copy_error := DirAccess.copy_absolute(final_path, backup_path)
		if copy_error != OK:
			return {"ok": false, "error": "не удалось сделать резервную копию (код %d)" % copy_error}
		var remove_error := DirAccess.remove_absolute(final_path)
		if remove_error != OK:
			return {"ok": false, "error": "не удалось заменить сохранение (код %d)" % remove_error}
	var rename_error := DirAccess.rename_absolute(temp_path, final_path)
	if rename_error != OK:
		return {"ok": false, "error": "не удалось переименовать временный файл (код %d)" % rename_error}
	return {"ok": true, "error": ""}


static func delete_all(path: String) -> void:
	## Удаляет сохранение и его резервные копии. Используется только тестами.
	var final_path := absolute_path(path)
	for suffix in ["", BACKUP_SUFFIX, TEMP_SUFFIX]:
		var candidate: String = final_path + str(suffix)
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)
