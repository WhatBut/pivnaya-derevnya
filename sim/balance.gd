class_name Balance
extends RefCounted
## Загрузка и чтение data/balance.json. Все числа правил — только из JSON.


const DEFAULT_PATH := "res://data/balance.json"


static func load_file(path: String = DEFAULT_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Файл баланса не найден: %s" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("Ошибка JSON в %s, строка %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		push_error("Корень файла баланса должен быть объектом: %s" % path)
		return {}
	return _normalize_numbers(json.data) as Dictionary


static func _normalize_numbers(value: Variant) -> Variant:
	## JSON не различает целые и дробные числа и читает всё как float.
	## Возвращаем целым числам целый тип, чтобы стоимость, лимиты и здоровье
	## сравнивались и отображались как целые без «500.0».
	match typeof(value):
		TYPE_FLOAT:
			var number := float(value)
			if is_finite(number) and number == floorf(number) and absf(number) < 9.0e15:
				return int(number)
			return number
		TYPE_DICTIONARY:
			var normalized_dict := {}
			for key in (value as Dictionary).keys():
				normalized_dict[key] = _normalize_numbers((value as Dictionary)[key])
			return normalized_dict
		TYPE_ARRAY:
			var normalized_array := []
			for item in (value as Array):
				normalized_array.append(_normalize_numbers(item))
			return normalized_array
		_:
			return value


static func validate(data: Dictionary) -> PackedStringArray:
	## Быстрая проверка структуры: возвращает список найденных проблем.
	var errors := PackedStringArray()
	var required_sections := [
		"meta", "world", "time", "resources", "brewery", "storages", "wells", "bar",
		"walls", "availability", "defenses", "defense_rules", "fighters", "match",
		"rewards", "bots", "balance_targets",
	]
	for section in required_sections:
		if not data.has(section):
			errors.append("нет раздела «%s»" % section)
	if errors.size() > 0:
		return errors

	var world: Dictionary = data["world"]
	var grid_w: float = float(world.get("width", 0))
	var grid_h: float = float(world.get("height", 0))
	if grid_w <= 0 or grid_h <= 0:
		errors.append("world: ширина и высота поля должны быть положительными")
	var zone: Dictionary = world.get("building_zone", {})
	if float(zone.get("width", 0)) > grid_w or float(zone.get("height", 0)) > grid_h:
		errors.append("world: зона строительства больше поля")
	for resource_id in ["melnik", "badlight"]:
		if not data["resources"].has(resource_id):
			errors.append("resources: нет ресурса «%s»" % resource_id)
	if int(data["time"].get("ticks_per_second", 0)) <= 0:
		errors.append("time: ticks_per_second должен быть больше нуля")
	if int(data["brewery"]["levels"].size()) != 2:
		errors.append("brewery: ожидаются два уровня")
	if int(data["storages"]["levels"].size()) != 8:
		errors.append("storages: ожидаются восемь уровней")
	if int(data["wells"]["levels"].size()) != 4:
		errors.append("wells: ожидаются четыре уровня")
	if data["availability"]["by_brewery_level"].size() != 2:
		errors.append("availability: нужны уровни Пивоварни 1 и 2")
	for fighter_id in ["kirill", "egor", "lev", "artem"]:
		if not data["fighters"].has(fighter_id):
			errors.append("fighters: нет бойца «%s»" % fighter_id)
	for defense_id in ["cannon", "crane", "altar"]:
		if not data["defenses"].has(defense_id):
			errors.append("defenses: нет сооружения «%s»" % defense_id)
	return errors


static func level_entry(levels: Array, level: int) -> Dictionary:
	## Находит запись уровня по полю "level". Пустой словарь, если уровня нет.
	for entry in levels:
		if int((entry as Dictionary).get("level", -1)) == level:
			return entry as Dictionary
	return {}
