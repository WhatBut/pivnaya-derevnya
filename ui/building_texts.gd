class_name BuildingTexts
extends RefCounted
## Короткие описания и характеристики построек для инспектора и окна «i».

const ROLE_TEXT := {
	"melnik_well": "Добывает Мельник",
	"badlight_well": "Добывает Бадлайт",
	"melnik_storage": "Расширяет запас Мельника",
	"badlight_storage": "Расширяет запас Бадлайта",
	"bar": "Армия и найм воинов",
	"cannon": "Огневая защита",
	"crane": "Непрерывный урон",
	"altar": "Герой атаки и защиты Артём",
	"wall": "Защитная стена",
	"brewery": "Сердце деревни и хранилище",
}


static func role(kind: String) -> String:
	return str(ROLE_TEXT.get(kind, ""))


static func describe_level(balance: Dictionary, kind: String, level: int) -> String:
	var entry := BuildingRules.level_entry(balance, kind, level)
	var lines: Array[String] = []
	var hp := VillageState.format_int(int(entry.get("hp", 0)))
	match kind:
		"brewery":
			var capacity: Dictionary = balance["brewery"]["capacity_per_resource"]
			lines.append("Здоровье: %s" % hp)
			lines.append("Хранит по %s Мельника и Бадлайта." % VillageState.format_int(int(capacity.get("melnik", 0))))
			if level < BuildingRules.max_level(balance, kind):
				lines.append("Второй уровень открывает алтарь, синие стены и новые улучшения.")
		"melnik_well", "badlight_well":
			var resource_id := BuildingRules.well_resource(balance, kind)
			var genitive := str(UiKit.RESOURCE_GENITIVE.get(resource_id, resource_id))
			var rate := BuildingRules.well_rate_per_minute(balance, kind, level)
			var multiplier := float(balance["wells"].get("test_production_multiplier", 1))
			lines.append("Здоровье: %s" % hp)
			lines.append("Добыча: %s %s в минуту." % [_format_rate(rate), genitive])
			lines.append("Тестовый режим ×%s: %s %s в минуту." % [_format_rate(multiplier), _format_rate(rate * multiplier), genitive])
			lines.append("Буфер скважины: %s. Добыча идёт автоматически; когда склад полон, излишек копится здесь." % VillageState.format_int(BuildingRules.well_capacity(balance, kind, level)))
		"melnik_storage", "badlight_storage":
			var storage_id := BuildingRules.storage_resource(balance, kind)
			var storage_genitive := str(UiKit.RESOURCE_GENITIVE.get(storage_id, storage_id))
			lines.append("Здоровье: %s" % hp)
			lines.append("Увеличивает запас %s на %s." % [storage_genitive, VillageState.format_int(int(entry.get("capacity", 0)))])
			lines.append("Дополнительный запас сверх вместимости Пивоварни.")
		"bar":
			lines.append("Здоровье: %s" % hp)
			lines.append("Мест в армии: %s." % VillageState.format_int(int(entry.get("army_slots", 0))))
		"wall":
			lines.append("Здоровье: %s" % hp)
			lines.append("Защитная стена %s, занимает одну клетку." % ("жёлтого типа" if level == 1 else "синего типа"))
			lines.append("Соседние стены соединяются в общую линию.")
		"cannon":
			lines.append("Здоровье: %s" % hp)
			lines.append("Выстрел: %s урона раз в %s тиков." % [VillageState.format_int(int(entry.get("damage_per_shot", 0))), VillageState.format_int(int(entry.get("shot_interval_ticks", 0)))])
			lines.append("В секунду: %s. Дальность: %s клеток." % [VillageState.format_int(int(entry.get("damage_per_second", 0))), VillageState.format_int(int(entry.get("range", 0)))])
			lines.append("Радиус взрыва: %s клетка." % VillageState.format_int(int(entry.get("splash_radius", 0))))
		"crane":
			lines.append("Здоровье: %s" % hp)
			lines.append("Урон: %s каждый тик, %s в секунду." % [VillageState.format_int(int(entry.get("damage_per_tick", 0))), VillageState.format_int(int(entry.get("damage_per_second", 0)))])
			lines.append("Дальность: %s клеток. Одна цель — непрерывная струя." % VillageState.format_int(int(entry.get("range", 0))))
		"altar":
			var artem: Dictionary = balance["fighters"]["artem"] as Dictionary
			lines.append("Здоровье алтаря: %s" % hp)
			lines.append("Зона героя: %s клеток." % VillageState.format_int(int(entry.get("range", 0))))
			lines.append("Артём: %s здоровья, %s урона раз в %s тиков." % [VillageState.format_int(int(artem["hp"])), VillageState.format_int(int(artem["damage"])), VillageState.format_int(int(artem["attack_interval_ticks"]))])
	return "\n".join(lines)


static func _format_rate(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return VillageState.format_int(int(roundf(value)))
	return ("%.1f" % value).replace(".", ",")
