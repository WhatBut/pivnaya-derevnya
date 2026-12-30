extends "res://tests/test_case.gd"
## Правила построек: размеры, цены, валюты оплаты, доступность по уровням Пивоварни.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func test_footprints():
	check_eq(BuildingRules.footprint(data, "brewery"), Vector2i(4, 4), "Пивоварня 4×4")
	check_eq(BuildingRules.footprint(data, "bar"), Vector2i(3, 3), "Бар 3×3")
	check_eq(BuildingRules.footprint(data, "altar"), Vector2i(3, 3), "Алтарь 3×3")
	check_eq(BuildingRules.footprint(data, "melnik_storage"), Vector2i(3, 3), "хранилище 3×3")
	check_eq(BuildingRules.footprint(data, "badlight_storage"), Vector2i(3, 3), "хранилище 3×3")
	check_eq(BuildingRules.footprint(data, "melnik_well"), Vector2i(2, 2), "скважина 2×2")
	check_eq(BuildingRules.footprint(data, "badlight_well"), Vector2i(2, 2), "скважина 2×2")
	check_eq(BuildingRules.footprint(data, "cannon"), Vector2i(2, 2), "пушка 2×2")
	check_eq(BuildingRules.footprint(data, "crane"), Vector2i(2, 2), "кран 2×2")
	check_eq(BuildingRules.footprint(data, "wall"), Vector2i(1, 1), "стена 1×1")
	check_true(BuildingRules.is_buildable("wall"), "стену можно строить")
	check_true(not BuildingRules.is_buildable("brewery"), "вторую Пивоварню строить нельзя")
	check_true(not BuildingRules.is_buildable("unknown"), "неизвестный вид не строится")


func test_build_costs_and_currencies():
	check_eq(BuildingRules.build_cost(data, "melnik_well"), {"badlight": 150}, "скважина Мельника за Бадлайт")
	check_eq(BuildingRules.build_cost(data, "badlight_well"), {"melnik": 150}, "скважина Бадлайта за Мельник")
	check_eq(BuildingRules.build_cost(data, "melnik_storage"), {"badlight": 300}, "хранилище Мельника за Бадлайт")
	check_eq(BuildingRules.build_cost(data, "badlight_storage"), {"melnik": 300}, "хранилище Бадлайта за Мельник")
	check_eq(BuildingRules.build_cost(data, "bar"), {"melnik": 400}, "Бар за 400 Мельника")
	check_eq(BuildingRules.build_cost(data, "wall"), {"melnik": 50}, "жёлтая стена за 50 Мельника")
	check_eq(BuildingRules.build_cost(data, "cannon"), {"melnik": 500}, "пушка за 500 Мельника")
	check_eq(BuildingRules.build_cost(data, "crane"), {"melnik": 600}, "кран за 600 Мельника")
	check_eq(BuildingRules.build_cost(data, "altar"), {"badlight": 1500}, "алтарь за 1500 Бадлайта")
	check_eq(BuildingRules.build_cost(data, "brewery"), {}, "Пивоварня не строится заново")


func test_upgrade_costs_follow_tables():
	check_eq(BuildingRules.upgrade_cost(data, "brewery", 1), {"melnik": 5000, "badlight": 2000}, "Пивоварня 2")
	check_eq(BuildingRules.upgrade_cost(data, "brewery", 2), {}, "выше второго уровня Пивоварни нет")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_well", 1), {"badlight": 300}, "скважина Мельника ур. 2")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_well", 2), {"badlight": 700}, "скважина Мельника ур. 3")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_well", 3), {"badlight": 1400}, "скважина Мельника ур. 4")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_well", 4), {}, "выше четвёртого уровня скважины нет")
	check_eq(BuildingRules.upgrade_cost(data, "badlight_well", 1), {"melnik": 300}, "скважина Бадлайта ур. 2 — за Мельник")
	check_eq(BuildingRules.upgrade_cost(data, "badlight_well", 3), {"melnik": 1400}, "скважина Бадлайта ур. 4 — за Мельник")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_storage", 1), {"badlight": 500}, "хранилище Мельника ур. 2")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_storage", 3), {"badlight": 1200}, "хранилище Мельника ур. 4")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_storage", 4), {"badlight": 1800}, "хранилище Мельника ур. 5")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_storage", 7), {"badlight": 5000}, "хранилище Мельника ур. 8")
	check_eq(BuildingRules.upgrade_cost(data, "melnik_storage", 8), {}, "выше восьмого уровня хранилища нет")
	check_eq(BuildingRules.upgrade_cost(data, "badlight_storage", 1), {"melnik": 500}, "хранилище Бадлайта ур. 2 — за Мельник")
	check_eq(BuildingRules.upgrade_cost(data, "bar", 1), {"melnik": 2000, "badlight": 800}, "Бар 2")
	check_eq(BuildingRules.upgrade_cost(data, "bar", 2), {}, "выше второго уровня Бара нет")
	check_eq(BuildingRules.upgrade_cost(data, "wall", 1), {"badlight": 100}, "улучшение стены до синей")
	check_eq(BuildingRules.upgrade_cost(data, "wall", 2), {}, "выше синей стены улучшения нет")
	check_eq(BuildingRules.upgrade_cost(data, "cannon", 1), {"melnik": 1500}, "пушка 2")
	check_eq(BuildingRules.upgrade_cost(data, "crane", 1), {"melnik": 1800}, "кран 2")
	check_eq(BuildingRules.upgrade_cost(data, "cannon", 2), {}, "выше второй пушки нет")
	check_eq(BuildingRules.upgrade_cost(data, "crane", 2), {}, "выше второго крана нет")
	check_eq(BuildingRules.upgrade_cost(data, "altar", 1), {}, "алтарь не улучшается")


func test_availability_helpers():
	var expected_limits_one := {
		"wall": 30, "melnik_well": 2, "badlight_well": 2, "melnik_storage": 2,
		"badlight_storage": 2, "cannon": 2, "crane": 1, "bar": 1, "altar": 0,
	}
	var expected_limits_two := {
		"wall": 60, "melnik_well": 4, "badlight_well": 4, "melnik_storage": 2,
		"badlight_storage": 2, "cannon": 2, "crane": 2, "bar": 1, "altar": 1,
	}
	for kind in expected_limits_one.keys():
		check_eq(BuildingRules.limit_at_brewery(data, kind, 1), expected_limits_one[kind], "лимит %s на Пивоварне 1" % kind)
		check_eq(BuildingRules.limit_at_brewery(data, kind, 2), expected_limits_two[kind], "лимит %s на Пивоварне 2" % kind)

	var max_one := {
		"wall": 1, "melnik_well": 2, "badlight_well": 2, "melnik_storage": 4,
		"badlight_storage": 4, "cannon": 1, "crane": 1, "bar": 1, "altar": 0,
	}
	var max_two := {
		"wall": 2, "melnik_well": 4, "badlight_well": 4, "melnik_storage": 8,
		"badlight_storage": 8, "cannon": 2, "crane": 2, "bar": 2, "altar": 1,
	}
	for kind in max_one.keys():
		check_eq(BuildingRules.max_level_at_brewery(data, kind, 1), max_one[kind], "макс. уровень %s на Пивоварне 1" % kind)
		check_eq(BuildingRules.max_level_at_brewery(data, kind, 2), max_two[kind], "макс. уровень %s на Пивоварне 2" % kind)

	check_eq(BuildingRules.required_brewery_level(data, "altar", 1), 2, "алтарь требует Пивоварню 2")
	check_eq(BuildingRules.required_brewery_level(data, "cannon", 2), 2, "пушка 2 требует Пивоварню 2")
	check_eq(BuildingRules.required_brewery_level(data, "crane", 2), 2, "кран 2 требует Пивоварню 2")
	check_eq(BuildingRules.required_brewery_level(data, "bar", 2), 2, "Бар 2 требует Пивоварню 2")
	check_eq(BuildingRules.required_brewery_level(data, "wall", 2), 2, "синяя стена требует Пивоварню 2")
	check_eq(BuildingRules.required_brewery_level(data, "melnik_well", 2), 1, "скважина ур. 2 доступна на Пивоварне 1")
	check_eq(BuildingRules.required_brewery_level(data, "melnik_well", 3), 2, "скважина ур. 3 требует Пивоварню 2")
	check_eq(BuildingRules.required_brewery_level(data, "melnik_storage", 4), 1, "хранилище ур. 4 доступно на Пивоварне 1")
	check_eq(BuildingRules.required_brewery_level(data, "melnik_storage", 5), 2, "хранилище ур. 5 требует Пивоварню 2")
	check_eq(BuildingRules.required_brewery_level(data, "bar", 1), 1, "Бар 1 доступен на Пивоварне 1")


func test_names_levels_and_well_helpers():
	check_eq(BuildingRules.display_name(data, "brewery"), "Пивоварня", "название Пивоварни")
	check_eq(BuildingRules.display_name(data, "wall", 1), "Жёлтая стена", "название жёлтой стены")
	check_eq(BuildingRules.display_name(data, "wall", 2), "Синяя стена", "название синей стены")
	check_eq(BuildingRules.display_name(data, "melnik_well"), "Скважина Мельника", "название скважины Мельника")
	check_eq(BuildingRules.display_name(data, "badlight_storage"), "Хранилище Бадлайта", "название хранилища Бадлайта")
	check_eq(BuildingRules.display_name(data, "altar"), "Алтарь Артёма", "название алтаря")
	check_eq(BuildingRules.display_name(data, "crane"), "Пивной кран", "название крана")

	check_eq(BuildingRules.max_level(data, "brewery"), 2, "у Пивоварни 2 уровня")
	check_eq(BuildingRules.max_level(data, "melnik_well"), 4, "у скважины 4 уровня")
	check_eq(BuildingRules.max_level(data, "melnik_storage"), 8, "у хранилища 8 уровней")
	check_eq(BuildingRules.max_level(data, "cannon"), 2, "у пушки 2 уровня")
	check_eq(BuildingRules.max_level(data, "altar"), 1, "у алтаря 1 уровень")
	check_eq(int(BuildingRules.level_entry(data, "wall", 2)["hp"]), 700, "здоровье синей стены")
	check_eq(int(BuildingRules.level_entry(data, "melnik_well", 3)["capacity"]), 500, "буфер скважины ур. 3")
	check_eq(int(BuildingRules.level_entry(data, "brewery", 2)["hp"]), 3500, "здоровье Пивоварни 2")

	check_eq(BuildingRules.well_resource(data, "melnik_well"), "melnik", "скважина Мельника даёт Мельник")
	check_eq(BuildingRules.well_resource(data, "badlight_well"), "badlight", "скважина Бадлайта даёт Бадлайт")
	var melnik_rates := [10.0, 15.0, 22.0, 30.0]
	var badlight_rates := [5.0, 8.0, 11.0, 15.0]
	var capacities := [200, 200, 500, 500]
	for level in range(1, 5):
		check_approx(BuildingRules.well_rate_per_minute(data, "melnik_well", level), melnik_rates[level - 1], 0.001, "добыча Мельника, ур. %d" % level)
		check_approx(BuildingRules.well_rate_per_minute(data, "badlight_well", level), badlight_rates[level - 1], 0.001, "добыча Бадлайта, ур. %d" % level)
		check_eq(BuildingRules.well_capacity(data, "badlight_well", level), capacities[level - 1], "буфер скважины, ур. %d" % level)
	check_eq(BuildingRules.storage_resource(data, "melnik_storage"), "melnik", "хранилище Мельника увеличивает запас Мельника")
	check_eq(BuildingRules.storage_resource(data, "badlight_storage"), "badlight", "хранилище Бадлайта увеличивает запас Бадлайта")
