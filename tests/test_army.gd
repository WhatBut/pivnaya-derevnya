extends "res://tests/test_case.gd"
## Армия деревни этапа 3: найм в Баре, лимит мест, цены и требования из
## balance.json, расход при высадке, сохранение v2 и совместимость со старым v1.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _rich() -> VillageState:
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 100000, "badlight": 100000}
	return state


func _place(state: VillageState, kind: String) -> int:
	var fp := BuildingRules.footprint(data, kind)
	for y in range(state.village_origin.y, state.village_origin.y + state.village_size.y - fp.y + 1):
		for x in range(state.village_origin.x, state.village_origin.x + state.village_size.x - fp.x + 1):
			var result := state.place_building(kind, Vector2i(x, y))
			if bool(result["ok"]):
				return int(result["id"])
	return -1


func test_no_bar_no_army():
	var state := VillageState.create_new(data)
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "новая деревня без армии")
	check_eq(state.army_slots_total(), 0, "без Бара мест нет")
	check_eq(state.army_slots_used(), 0, "занятых мест нет")
	var kirill := state.check_train("kirill")
	check_true(not bool(kirill["ok"]), "без Бара Кирилла не нанять")
	check_eq(str(kirill["reason"]), "no_bar", "причина: нет Бара")
	check_eq(str(kirill["message"]), "Сначала постройте Бар", "понятное сообщение об отсутствии Бара")
	var lev := state.check_train("lev")
	check_eq(str(lev["reason"]), "locked", "Лев требует Пивоварню 2")
	check_eq(str(lev["message"]), "Нужна Пивоварня 2", "сообщение о требуемой Пивоварне")
	check_eq(str(state.check_train("artem")["reason"]), "unknown", "Артём не нанимается в Баре на этапе 3")
	var before := state.to_dict()
	var result := state.train_unit("kirill")
	check_true(not bool(result["ok"]), "найм без Бара отклонён")
	check_eq(state.to_dict(), before, "неудачный найм не меняет деревню")


func test_bar_levels_give_slots():
	var state := _rich()
	var bar_id := _place(state, "bar")
	check_true(bar_id != -1, "Бар построен")
	check_eq(state.army_slots_total(), 30, "Бар ур. 1 даёт 30 мест")
	check_eq(int(state.building_by_id(bar_id)["level"]), 1, "Бар первого уровня")
	state.army["kirill"] = 6
	check_eq(state.army_slots_used(), 30, "6 Кириллов занимают 6 × 5 = 30 мест")
	check_eq(str(state.check_train("egor")["reason"]), "no_slots", "при занятых местах найм отклонён")
	check_eq(str(state.check_train("kirill")["message"]), "Нет свободных мест в армии", "сообщение о нехватке мест")
	state.army["kirill"] = 0

	# Улучшаем Пивоварню до 2, затем Бар до 2 — мест становится 45.
	var brewery_id := int(state.brewery()["id"])
	check_true(bool(state.upgrade_building(brewery_id)["ok"]), "Пивоварня улучшена до 2")
	check_true(bool(state.upgrade_building(bar_id)["ok"]), "Бар улучшен до 2")
	check_eq(state.army_slots_total(), 45, "Бар ур. 2 даёт 45 мест")
	check_eq(int(state.army.get("kirill", 0)), 0, "улучшение не трогает армию")


func test_kirill_training_spends_and_respects_slots():
	var state := _rich()
	check_true(_place(state, "bar") != -1, "Бар построен")
	var events := [0]
	state.mutated.connect(func() -> void: events[0] += 1)
	var check := state.check_train("kirill")
	check_true(bool(check["ok"]), "Кирилл доступен")
	check_eq(check["cost"], {"melnik": 80}, "цена Кирилла — 80 Мельника из JSON")
	check_eq(int(check["slots"]), 5, "Кирилл занимает 5 мест")
	var melnik_before := int(state.resources["melnik"])
	for index in range(6):
		var trained := state.train_unit("kirill")
		check_true(bool(trained["ok"]), "найм Кирилла №%d" % (index + 1))
	check_eq(int(state.army["kirill"]), 6, "в армии шесть Кириллов")
	check_eq(state.army_slots_used(), 30, "занято 30 мест")
	check_eq(int(state.resources["melnik"]), melnik_before - 6 * 80, "списано 6 × 80 Мельника")
	check_eq(int(state.resources["badlight"]), 100000, "Бадлайт не тратится")
	check_eq(events[0], 6, "каждый найм сообщает об изменении состояния")
	var overflow := state.train_unit("kirill")
	check_true(not bool(overflow["ok"]), "седьмой Кирилл не помещается в 30 мест")
	check_eq(str(overflow["reason"]), "no_slots", "причина — нет мест")
	check_eq(int(state.army["kirill"]), 6, "армия не выросла")
	check_eq(int(state.resources["melnik"]), melnik_before - 480, "неудачный найм не списал ресурсы")
	check_eq(events[0], 6, "неудачный найм не шлёт сигнал")


func test_egor_and_lev_requirements_and_costs():
	var state := _rich()
	check_true(_place(state, "bar") != -1, "Бар построен")
	var egor := state.check_train("egor")
	check_true(bool(egor["ok"]), "Егор доступен на Пивоварне 1")
	check_eq(egor["cost"], {"melnik": 60}, "цена Егора — 60 Мельника")
	check_eq(int(egor["slots"]), 4, "Егор занимает 4 места")
	check_true(bool(state.train_unit("egor")["ok"]), "Егор нанят")
	check_eq(int(state.army["egor"]), 1, "в армии один Егор")
	check_eq(state.army_slots_used(), 4, "занято 4 места")

	var lev_locked := state.check_train("lev")
	check_true(not bool(lev_locked["ok"]), "Лев закрыт на Пивоварне 1")
	check_eq(str(lev_locked["reason"]), "locked", "причина — уровень Пивоварни")
	var brewery_id := int(state.brewery()["id"])
	check_true(bool(state.upgrade_building(brewery_id)["ok"]), "Пивоварня улучшена до 2")
	var lev := state.check_train("lev")
	check_true(bool(lev["ok"]), "Лев открыт на Пивоварне 2")
	check_eq(lev["cost"], {"melnik": 100, "badlight": 40}, "цена Льва — 100 Мельника и 40 Бадлайта")
	check_eq(int(lev["slots"]), 6, "Лев занимает 6 мест")
	var melnik_before := int(state.resources["melnik"])
	var badlight_before := int(state.resources["badlight"])
	check_true(bool(state.train_unit("lev")["ok"]), "Лев нанят")
	check_eq(int(state.army["lev"]), 1, "в армии один Лев")
	check_eq(int(state.resources["melnik"]), melnik_before - 100, "списан Мельник за Льва")
	check_eq(int(state.resources["badlight"]), badlight_before - 40, "списан Бадлайт за Льва")
	check_eq(state.army_slots_used(), 10, "Егор и Лев занимают 4 + 6 мест")


func test_shortage_of_resources_blocks_training():
	var state := _rich()
	check_true(_place(state, "bar") != -1, "Бар построен")
	state.resources["melnik"] = 50
	var check := state.check_train("kirill")
	check_true(not bool(check["ok"]), "при 50 Мельника Кирилл недоступен")
	check_eq(str(check["reason"]), "resources", "причина — нехватка ресурсов")
	check_eq(str(check["message"]), state.missing_cost_message({"melnik": 80}), "сообщение о нехватке")
	check_true(str(check["message"]).contains("Мельник"), "в сообщении назван ресурс")
	var before := state.to_dict()
	check_true(not bool(state.train_unit("kirill")["ok"]), "найм при нехватке отклонён")
	check_eq(state.to_dict(), before, "деревня не изменилась")

	# Льву нужен и Бадлайт: при достаточном Мельнике и нехватке Бадлайта — отказ.
	state.resources["melnik"] = 100000
	state.resources["badlight"] = 100000
	check_true(bool(state.upgrade_building(int(state.brewery()["id"]))["ok"]), "Пивоварня до 2")
	state.resources["badlight"] = 10
	var lev := state.check_train("lev")
	check_eq(str(lev["reason"]), "resources", "Льву не хватает Бадлайта")
	check_true(str(lev["message"]).contains("Бадлайт"), "сообщение называет Бадлайт")


func test_consume_army_unit():
	var state := _rich()
	check_true(_place(state, "bar") != -1, "Бар построен")
	check_true(bool(state.train_unit("egor")["ok"]), "первый Егор нанят")
	check_true(bool(state.train_unit("egor")["ok"]), "второй Егор нанят")
	var events := [0]
	state.mutated.connect(func() -> void: events[0] += 1)
	check_true(state.consume_army_unit("egor"), "высадка списывает первого Егора")
	check_eq(int(state.army["egor"]), 1, "остался один Егор")
	check_eq(events[0], 1, "расход воина сообщает об изменении")
	check_true(state.consume_army_unit("egor"), "высадка списывает второго Егора")
	check_eq(int(state.army["egor"]), 0, "Егоров в армии не осталось")
	check_eq(events[0], 2, "второй расход тоже сообщает об изменении")
	check_true(not state.consume_army_unit("egor"), "нельзя списать воина, которого нет")
	check_true(not state.consume_army_unit("artem"), "неизвестный тип не списывается")
	check_eq(events[0], 2, "неудачный расход не шлёт сигнал")
	check_eq(state.army_total(), 0, "армия пуста")


func test_save_version_two_and_legacy_v1():
	var state := _rich()
	check_true(_place(state, "bar") != -1, "Бар построен")
	check_true(bool(state.train_unit("kirill")["ok"]), "Кирилл нанят")
	check_true(bool(state.train_unit("egor")["ok"]), "Егор нанят")
	var saved := state.to_dict()
	check_eq(int(saved["version"]), 2, "версия сохранения 2")
	check_eq(saved["army"], {"kirill": 1, "egor": 1, "lev": 0}, "армия записана в сохранение")
	var restored := VillageState.from_dict(data, saved)
	check_true(restored != null, "сохранение v2 читается")
	if restored != null:
		check_eq(restored.army, state.army, "армия восстановлена")
		check_eq(restored.army_total(), 2, "в восстановленной армии два воина")
		check_eq(restored.buildings.size(), state.buildings.size(), "постройки восстановлены")
		check_eq(restored.army_slots_used(), 9, "после загрузки занятые места учитывают армию: 5 + 4")
		restored.army["kirill"] = 6
		check_eq(str(restored.check_train("egor")["reason"]), "no_slots", "после загрузки лимит 30 мест продолжает действовать")

	# Старое сохранение версии 1 без поля army загружается с пустой армией.
	var legacy := saved.duplicate(true)
	legacy["version"] = 1
	legacy.erase("army")
	var loaded_legacy := VillageState.from_dict(data, legacy)
	check_true(loaded_legacy != null, "старое сохранение v1 без армии загружается")
	if loaded_legacy != null:
		check_eq(loaded_legacy.army, {"kirill": 0, "egor": 0, "lev": 0}, "в старом сохранении армия пустая")
		check_eq(loaded_legacy.resources, restored.resources, "ресурсы старого сохранения читаются так же, как v2 (с ограничением вместимостью)")
		check_eq(loaded_legacy.buildings.size(), state.buildings.size(), "постройки старого сохранения сохранены")

	var without_army := saved.duplicate(true)
	without_army.erase("army")
	var loaded_without := VillageState.from_dict(data, without_army)
	check_true(loaded_without != null and loaded_without.army_total() == 0, "v2 без поля армии читается как пустая армия")

	for case_name in ["negative", "text", "array"]:
		var bad := saved.duplicate(true)
		match case_name:
			"negative":
				bad["army"]["kirill"] = -1
			"text":
				bad["army"]["egor"] = "много"
			"array":
				bad["army"] = []
		check_true(VillageState.from_dict(data, bad) == null, "повреждённая армия отвергается (%s)" % case_name)
