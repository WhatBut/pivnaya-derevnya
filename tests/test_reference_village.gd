extends "res://tests/test_case.gd"
## Эталонные деревни для локального матча: лёгкая, средняя и сильная.
## Средняя должна остаться точно такой же, как в отчёте self-play этапа 7.

const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _defense_count(state: VillageState) -> int:
	var count := 0
	for building in state.buildings:
		if str(building["kind"]) in ["cannon", "crane", "altar"]:
			count += 1
	return count


func _building_level(state: VillageState, kind: String) -> int:
	for building in state.buildings:
		if str(building["kind"]) == kind:
			return int(building["level"])
	return 0


func test_three_reference_presets_are_valid_and_distinct():
	check_eq(REFERENCE_SCRIPT.preset_ids(), ["easy", "medium", "strong"], "три эталонные деревни в порядке уровней")
	check_eq(REFERENCE_SCRIPT.preset_label("easy"), "Лёгкая", "подпись лёгкой деревни")
	check_eq(REFERENCE_SCRIPT.preset_label("medium"), "Средняя", "подпись средней деревни")
	check_eq(REFERENCE_SCRIPT.preset_label("strong"), "Сильная", "подпись сильной деревни")
	check_true(REFERENCE_SCRIPT.is_preset("medium"), "средняя — известный образец")
	check_true(not REFERENCE_SCRIPT.is_preset("nightmare"), "неизвестный образец отвергается")

	var expected := {
		"easy": {
			"brewery": 1, "bar": 1, "buildings": 8, "defenses": 2,
			"wells": 2, "storages": 2, "walls": 0, "army_total": 3,
			"resources": {"melnik": 250, "badlight": 150}, "well_level": 1,
		},
		"medium": {
			"brewery": 2, "bar": 2, "buildings": 13, "defenses": 5,
			"wells": 4, "storages": 2, "walls": 0, "army_total": 8,
			"resources": {"melnik": 800, "badlight": 600}, "well_level": 1,
		},
		"strong": {
			"brewery": 2, "bar": 2, "buildings": 21, "defenses": 5,
			"wells": 4, "storages": 2, "walls": 8, "army_total": 9,
			"resources": {"melnik": 1200, "badlight": 900}, "well_level": 3,
		},
	}
	for preset_id in REFERENCE_SCRIPT.preset_ids():
		var state: VillageState = REFERENCE_SCRIPT.build_preset(data, preset_id)
		check_true(state != null, "%s: деревня собирается" % preset_id)
		if state == null:
			continue
		var spec: Dictionary = expected[preset_id] as Dictionary
		check_eq(state.brewery_level(), int(spec["brewery"]), "%s: уровень Пивоварни" % preset_id)
		check_eq(_building_level(state, "bar"), int(spec["bar"]), "%s: уровень Бара" % preset_id)
		check_eq(state.buildings.size(), int(spec["buildings"]), "%s: всего построек" % preset_id)
		check_eq(_defense_count(state), int(spec["defenses"]), "%s: защитных сооружений" % preset_id)
		check_eq(
			state.count_buildings("melnik_well") + state.count_buildings("badlight_well"),
			int(spec["wells"]), "%s: скважин" % preset_id
		)
		check_eq(
			state.count_buildings("melnik_storage") + state.count_buildings("badlight_storage"),
			int(spec["storages"]), "%s: хранилищ" % preset_id
		)
		check_eq(state.count_buildings("wall"), int(spec["walls"]), "%s: стен" % preset_id)
		check_eq(state.army_total(), int(spec["army_total"]), "%s: воинов в армии" % preset_id)
		check_true(state.army_slots_used() <= state.army_slots_total(), "%s: армия помещается в Бар" % preset_id)
		check_eq(state.resources, spec["resources"], "%s: стартовый запас" % preset_id)
		check_eq(_building_level(state, "melnik_well"), int(spec["well_level"]), "%s: уровень скважины" % preset_id)
		check_true(
			REFERENCE_SCRIPT.preset_summary(data, preset_id).contains("защит %d" % int(spec["defenses"])),
			"%s: подпись для окна матча содержит число защит" % preset_id
		)
		# Сериализация проверяет лимиты, зону, занятость клеток и корректность данных.
		var restored := VillageState.from_dict(data, state.to_dict())
		check_true(restored != null, "%s: сохранение эталона читается моделью" % preset_id)
		if restored != null:
			check_eq(restored.army, state.army, "%s: армия переживает сериализацию" % preset_id)
			check_eq(restored.resources, state.resources, "%s: запас переживает сериализацию" % preset_id)


func test_medium_reference_matches_self_play_baseline():
	var state: VillageState = REFERENCE_SCRIPT.build(data)
	check_eq(state.army, {"kirill": 3, "egor": 3, "lev": 2}, "средняя армия: 3 Кирилла, 3 Егора, 2 Льва")
	check_eq(state.resources, {"melnik": 800, "badlight": 600}, "средний старт: 800/600")
	check_eq(state.brewery_level(), 2, "средняя Пивоварня 2")
	check_eq(_building_level(state, "bar"), 2, "средний Бар 2")
	check_eq(state.count_buildings("cannon"), 2, "средние две пушки")
	check_eq(state.count_buildings("crane"), 2, "средние два крана")
	check_eq(state.count_buildings("altar"), 1, "средний алтарь")
	check_eq(state.count_buildings("melnik_well"), 2, "средние две скважины Мельника")
	check_eq(state.count_buildings("badlight_well"), 2, "средние две скважины Бадлайта")
	check_eq(state.count_buildings("wall"), 0, "в средней деревне стен нет")
	check_eq(state.buildings.size(), 13, "в средней деревне 13 построек")
	check_eq(_building_level(state, "melnik_well"), 1, "средние скважины первого уровня")


func test_presets_are_fresh_copies_and_grow_by_level():
	var easy: VillageState = REFERENCE_SCRIPT.build_preset(data, "easy")
	var medium: VillageState = REFERENCE_SCRIPT.build_preset(data, "medium")
	var strong: VillageState = REFERENCE_SCRIPT.build_preset(data, "strong")
	check_true(easy.army_total() < medium.army_total(), "у сильной армии больше, чем у лёгкой")
	check_true(medium.army_total() < strong.army_total(), "у сильной армии больше, чем у средней")
	check_true(easy.buildings.size() < medium.buildings.size(), "у средней больше построек")
	check_true(medium.buildings.size() < strong.buildings.size(), "у сильной больше построек")
	check_true(
		int(strong.resources["melnik"]) + int(strong.resources["badlight"])
		> int(medium.resources["melnik"]) + int(medium.resources["badlight"]),
		"у сильной деревни больше стартового запаса"
	)

	var first: VillageState = REFERENCE_SCRIPT.build_preset(data, "medium")
	var second: VillageState = REFERENCE_SCRIPT.build_preset(data, "medium")
	check_true(first != second, "каждый вызов возвращает новый объект")
	first.army["kirill"] = 0
	first.buildings[0]["level"] = 1
	first.resources["melnik"] = 1
	check_eq(second.army["kirill"], 3, "изменение одной копии не меняет другую армию")
	check_eq(second.brewery_level(), 2, "изменение одной копии не меняет другую деревню")
	check_eq(second.resources["melnik"], 800, "изменение одной копии не меняет другой запас")
