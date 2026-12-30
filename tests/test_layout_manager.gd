extends "res://tests/test_case.gd"
## Layout Manager: временная копия деревни, палитра снятых построек,
## сохранение id/уровня/накоплений, массовый сдвиг и правила сохранения.

const LayoutManagerScript = preload("res://sim/layout_manager.gd")

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _fresh() -> VillageState:
	var state := VillageState.create_new(data)
	# Запас не выше вместимости: from_dict сохраняет корректные значения как есть.
	state.resources["melnik"] = 1000
	state.resources["badlight"] = 1000
	return state


func _free_origin(state: VillageState, kind: String) -> Vector2i:
	var footprint_size := BuildingRules.footprint(data, kind)
	for y in range(state.village_origin.y, state.village_origin.y + state.village_size.y - footprint_size.y + 1):
		for x in range(state.village_origin.x, state.village_origin.x + state.village_size.x - footprint_size.x + 1):
			var origin := Vector2i(x, y)
			if bool(state.check_new_build(kind, origin)["ok"]):
				return origin
	return GridMath.INVALID_CELL


func _place(state: VillageState, kind: String) -> Dictionary:
	var origin := _free_origin(state, kind)
	if origin == GridMath.INVALID_CELL:
		return {}
	var result := state.place_building(kind, origin)
	if not bool(result["ok"]):
		return {}
	return state.building_by_id(int(result["id"]))


func _sample_village() -> VillageState:
	## Небольшая, но разнообразная база: обычные постройки, защита, скважина
	## с запасом и несколько одинаковых стен для группировки палитры.
	var state := VillageState.from_dict(data, {
		"version": VillageState.SAVE_VERSION,
		"next_id": 7,
		"resources": {"melnik": 500, "badlight": 250},
		"army": {"kirill": 0, "egor": 0, "lev": 0},
		"buildings": [
			{"id": 1, "kind": "brewery", "origin": [33, 33], "level": 1, "stored": 0.0},
			{"id": 2, "kind": "bar", "origin": [5, 5], "level": 1, "stored": 0.0},
			{"id": 3, "kind": "cannon", "origin": [8, 5], "level": 1, "stored": 0.0},
			{"id": 4, "kind": "melnik_well", "origin": [10, 5], "level": 1, "stored": 0.0},
			{"id": 5, "kind": "wall", "origin": [12, 5], "level": 1, "stored": 0.0},
			{"id": 6, "kind": "wall", "origin": [13, 5], "level": 1, "stored": 0.0},
		],
		"world": [70, 70],
	})
	return state


func _first_of(state: VillageState, kind: String) -> Dictionary:
	for building in state.buildings:
		if str(building["kind"]) == kind:
			return building
	return {}


func _free_move_origin(state: VillageState, building_id: int, kind: String, avoid: Vector2i) -> Vector2i:
	var footprint_size := BuildingRules.footprint(data, kind)
	for y in range(state.village_origin.y, state.village_origin.y + state.village_size.y - footprint_size.y + 1):
		for x in range(state.village_origin.x, state.village_origin.x + state.village_size.x - footprint_size.x + 1):
			var origin := Vector2i(x, y)
			if origin == avoid:
				continue
			if bool(state.check_move(building_id, origin)["ok"]):
				return origin
	return GridMath.INVALID_CELL


func test_begin_uses_private_copy_and_keeps_original_intact():
	var state := _sample_village()
	var before := state.to_dict().duplicate(true)
	var before_count := state.buildings.size()
	check_true(before_count >= 6, "в тестовой деревне есть несколько разных построек")
	var manager = LayoutManagerScript.new()
	check_true(manager.begin(state), "редактор открывается на готовой деревне")
	check_true(manager.active, "редактор активен")
	check_true(manager.draft != null and manager.draft != state, "редактор работает с отдельной копией")
	check_eq(manager.draft.to_dict(), before, "копия совпадает с исходной деревней при открытии")
	check_eq(manager.inventory_count(), 0, "палитра при открытии пуста")
	check_true(manager.walls_visible, "стены по умолчанию видны")
	check_true(not manager.erase_enabled and not manager.scout_view and not manager.photo_mode, "режимы по умолчанию выключены")

	# Прямое изменение черновика не затрагивает исходную деревню.
	manager.draft.layout_translate_all(Vector2i(1, 1))
	check_eq(manager.draft.buildings.size(), before_count, "сдвиг не меняет число построек")
	check_eq(state.to_dict(), before, "исходная деревня после правок черновика не изменилась")
	check_true(bool(manager.validate_save()["ok"]), "целый черновик можно сохранить")
	manager.finish()
	check_true(not manager.active, "finish закрывает редактор")
	check_true(manager.draft == null and manager.original_state == null, "finish отпускает обе деревни")
	check_eq(state.to_dict(), before, "исходная деревня доступна после закрытия редактора")


func test_remove_and_restore_preserves_id_level_and_stored_resource():
	var state := _fresh()
	var well := _place(state, "melnik_well")
	check_true(not well.is_empty(), "скважина построена для проверки")
	var well_id := int(well["id"])
	var upgraded := state.upgrade_building(well_id)
	check_true(bool(upgraded["ok"]), "скважина улучшена до второго уровня")
	well["stored"] = 12.5
	var old_origin: Vector2i = well["origin"]
	var footprint_size: Vector2i = state.footprint_of(well)
	var cells: Array[Vector2i] = state.footprint_cells(well)
	var old_level := int(well["level"])
	var manager = LayoutManagerScript.new()
	check_true(manager.begin(state), "редактор открыт")

	var removed := manager.remove_at(old_origin)
	check_true(bool(removed["ok"]), "постройка снята кликом по клетке")
	check_eq(manager.inventory_count(), 1, "снятая постройка попала в палитру")
	check_true(manager.draft.building_by_id(well_id).is_empty(), "снятой постройки нет на поле")
	for cell in cells:
		check_true(manager.draft.building_at(cell).is_empty(), "клетка %s освободилась" % str(cell))
	check_eq(int(state.building_by_id(well_id).get("id", -1)), well_id, "в исходной деревне постройка осталась")
	var snapshot: Dictionary = manager.inventory[0]
	check_eq(int(snapshot["id"]), well_id, "палитра хранит прежний id")
	check_eq(int(snapshot["level"]), old_level, "палитра хранит уровень 2")
	check_approx(float(snapshot["stored"]), 12.5, 0.0001, "палитра хранит накопленные 12,5")

	var groups := manager.inventory_groups()
	check_eq(groups.size(), 1, "для одной скважины создана одна группа палитры")
	check_eq(int(groups[0]["count"]), 1, "в группе одна скважина")
	check_eq(int(groups[0]["level"]), old_level, "группа показывает уровень 2")
	var key := str(groups[0]["key"])
	check_eq(key, "melnik_well@%d" % old_level, "ключ группы — вид и уровень")
	check_true(bool(manager.pick_inventory(key)["ok"]), "группа выбирается для размещения")
	var placed := manager.place_inventory(old_origin + footprint_size / 2)
	check_true(bool(placed["ok"]), "скважина возвращена на прежнюю клетку")
	var restored: Dictionary = manager.draft.building_by_id(well_id)
	check_eq(int(restored.get("id", -1)), well_id, "после возврата сохранён id")
	check_eq(int(restored.get("level", 0)), old_level, "после возврата сохранён уровень")
	check_approx(float(restored.get("stored", 0.0)), 12.5, 0.0001, "после возврата сохранён запас")
	check_eq(restored["origin"], old_origin, "после возврата сохранён адрес")
	check_eq(manager.inventory_count(), 0, "палитра опустела")
	check_true(manager.place_key == "", "выбор группы сброшен после последней постройки")
	check_true(bool(manager.validate_save()["ok"]), "собранный заново layout можно сохранить")
	check_eq(state.count_buildings("melnik_well"), 1, "операции редактора не задели исходную деревню")


func test_remove_all_groups_palette_and_rebuilds_every_building():
	var state := _sample_village()
	var originals := {}
	for building in state.buildings:
		originals[int(building["id"])] = {
			"origin": building["origin"], "level": int(building["level"]),
		}
	var total := state.buildings.size()
	check_true(total >= 6, "для массового снятия есть несколько построек")
	var manager = LayoutManagerScript.new()
	check_true(manager.begin(state), "редактор открыт")
	var removed := manager.remove_all()
	check_true(bool(removed["ok"]), "«Убрать всё» сработало")
	check_eq(int(removed["count"]), total, "сняты все постройки")
	check_eq(manager.placed_count(), 0, "на поле не осталось построек")
	check_eq(manager.inventory_count(), total, "в палитре ровно столько же построек")
	var groups := manager.inventory_groups()
	var grouped_total := 0
	for group in groups:
		grouped_total += int(group["count"])
		check_true(str(group.get("label", "")) != "", "у группы палитры есть название")
	check_eq(grouped_total, total, "группы палитры содержат все снятые постройки")
	var walls_group: Dictionary = {}
	for group in groups:
		if str(group["kind"]) == "wall":
			walls_group = group
	check_true(not walls_group.is_empty(), "две одинаковые стены объединены в одну группу")
	if not walls_group.is_empty():
		check_eq(int(walls_group["count"]), 2, "в группе стен две штуки")
	var invalid := manager.validate_save()
	check_true(not bool(invalid["ok"]), "пустой layout с неразмещённой палитрой не сохраняется")
	check_eq(str(invalid["reason"]), "unplaced", "причина — остались неразмещённые постройки")

	# Возвращаем все постройки точно на их прежние адреса, беря из палитры ту,
	# что была снята раньше всех: так проверяется и порядок, и сохранение id.
	while not manager.inventory.is_empty():
		var item: Dictionary = manager.inventory[0]
		var item_id := int(item["id"])
		var expected: Dictionary = originals[item_id]
		var item_key := manager.inventory_key(item)
		check_true(bool(manager.pick_inventory(item_key)["ok"]), "постройка %d выбрана из палитры" % item_id)
		var footprint_size := BuildingRules.footprint(data, str(item["kind"]))
		var cursor: Vector2i = (expected["origin"] as Vector2i) + footprint_size / 2
		var placed := manager.place_inventory(cursor)
		check_true(bool(placed["ok"]), "постройка %d возвращена на поле" % item_id)
		var restored: Dictionary = manager.draft.building_by_id(item_id)
		check_eq(restored.get("origin"), expected["origin"], "постройка %d вернулась на прежнее место" % item_id)
		check_eq(int(restored.get("level", 0)), int(expected["level"]), "постройка %d сохранила уровень" % item_id)
	check_eq(manager.placed_count(), total, "на поле снова все постройки")
	check_eq(manager.inventory_count(), 0, "палитра снова пуста")
	check_true(bool(manager.validate_save()["ok"]), "восстановленный layout готов к сохранению")
	check_eq(manager.draft.buildings.size(), total, "число построек совпало с исходным")
	check_eq(manager.draft.next_id, state.next_id, "следующий id не изменился")


func test_editing_modes_are_mutually_exclusive():
	var state := _sample_village()
	var brewery := state.brewery()
	var wall := _first_of(state, "wall")
	var manager = LayoutManagerScript.new()
	check_true(manager.begin(state), "редактор открыт")

	check_true(manager.toggle_erase(), "стирание включено")
	check_true(manager.toggle_scout(), "разведка включена")
	check_true(manager.scout_view and not manager.erase_enabled, "разведка выключает стирание")
	check_true(manager.toggle_erase(), "стирание снова включено")
	check_true(manager.erase_enabled and not manager.scout_view, "стирание выключает разведку")
	var picked := manager.pickup_at(brewery["origin"])
	check_true(bool(picked["ok"]), "Пивоварня взята для переноса")
	check_eq(manager.pickup_id, int(brewery["id"]), "выбран id Пивоварни")
	check_true(not manager.erase_enabled, "начало переноса выключает стирание")
	check_true(manager.cancel_current_action(), "ПКМ/Esc отменяет перенос")
	check_eq(manager.pickup_id, -1, "перенос отменён")

	manager.toggle_walls()
	check_true(not manager.walls_visible, "перед разведкой стены можно скрыть")
	check_true(bool(manager.toggle_scout()), "разведка включена снова")
	check_true(manager.walls_visible, "включение разведки снова показывает стены")
	check_true(manager.cancel_current_action(), "отмена выключает разведку")
	check_true(not manager.scout_view, "разведка выключена")
	check_true(bool(manager.remove_at(wall["origin"])["ok"]), "стена снята в палитру")
	var key := manager.inventory_key(wall)
	check_true(bool(manager.pick_inventory(key)["ok"]), "стена выбрана из палитры")
	check_true(manager.place_key == key, "палитра выбрала стену")
	check_true(bool(manager.begin_move_all()["ok"]), "запущен перенос всей базы")
	check_true(manager.move_all_active and manager.place_key == "", "массовый перенос очищает выбор из палитры")
	manager.photo_mode = true
	check_true(manager.cancel_current_action(), "первая отмена выходит из фоторежима")
	check_true(not manager.photo_mode, "фоторежим выключен")
	check_true(manager.move_all_active, "фоторежим не отменил подготовленный перенос всей базы")
	check_true(manager.cancel_current_action(), "вторая отмена выключает перенос всей базы")
	check_true(not manager.move_all_active, "перенос всей базы выключен")
	check_true(not manager.cancel_current_action(), "когда отменять нечего, метод сообщает false")


func test_single_pickup_moves_whole_building_and_rejects_overlap():
	var state := _sample_village()
	var brewery := state.brewery()
	var brewery_id := int(brewery["id"])
	var old_origin: Vector2i = brewery["origin"]
	var footprint_size: Vector2i = state.footprint_of(brewery)
	var cannon := _first_of(state, "cannon")
	var manager = LayoutManagerScript.new()
	check_true(manager.begin(state), "редактор открыт")
	var picked := manager.pickup_at(old_origin)
	check_true(bool(picked["ok"]), "Пивоварня взята")
	check_eq(manager.pickup_id, brewery_id, "id переносимой сохранён")
	check_eq(str(manager.validate_save().get("reason", "")), "pickup_in_progress", "незавершённый перенос мешает сохранению")

	# Клик по месту, занятому пушкой: черновик обязан отказать, а перенос — остаться.
	var cannon_origin: Vector2i = cannon["origin"]
	var blocked_cursor := cannon_origin + footprint_size / 2
	check_eq(manager.draft.cursor_origin("brewery", blocked_cursor), cannon_origin, "курсор указывает на основание пушки")
	var overlap := manager.place_pickup(blocked_cursor)
	check_true(not bool(overlap["ok"]), "нельзя поставить Пивоварню поверх пушки")
	check_eq(str(overlap.get("reason", "")), "occupied", "причина отказа — клетка занята")
	check_eq(manager.pickup_id, brewery_id, "после отказа постройка всё ещё переносится")
	check_eq((manager.draft.building_by_id(brewery_id)["origin"] as Vector2i), old_origin, "после отказа адрес не изменился")

	var target := _free_move_origin(manager.draft, brewery_id, "brewery", old_origin)
	check_true(target != GridMath.INVALID_CELL, "найдено свободное место для Пивоварни")
	check_true(bool(manager.place_pickup(target + footprint_size / 2)["ok"]), "Пивоварня поставлена на свободное место")
	check_eq(manager.pickup_id, -1, "перенос завершён")
	var moved: Dictionary = manager.draft.building_by_id(brewery_id)
	check_eq(moved["origin"], target, "новая позиция Пивоварни")
	check_eq(int(moved["level"]), int(brewery["level"]), "уровень при переносе сохранён")
	check_eq(manager.draft.buildings.size(), state.buildings.size(), "число постройки не изменилось")
	check_eq(brewery["origin"], old_origin, "исходная деревня осталась на старом месте")
	check_true(bool(manager.validate_save()["ok"]), "после завершения переноса сохранение снова доступно")

	check_true(bool(manager.pickup_at(target)["ok"]), "Пивоварня снова взята")
	manager.cancel_pickup()
	check_eq(manager.pickup_id, -1, "cancel_pickup снимает перенос")
	check_eq((manager.draft.building_by_id(brewery_id)["origin"] as Vector2i), target, "cancel_pickup не двигает постройку")


func test_move_all_translates_every_building_and_rejects_out_of_zone():
	var state := _sample_village()
	var original_before := state.to_dict().duplicate(true)
	var originals := {}
	for building in state.buildings:
		originals[int(building["id"])] = building["origin"]
	var brewery := state.brewery()
	var brewery_id := int(brewery["id"])
	var footprint_size: Vector2i = state.footprint_of(brewery)
	var manager = LayoutManagerScript.new()
	check_true(manager.begin(state), "редактор открыт")
	check_true(bool(manager.begin_move_all()["ok"]), "режим «Переместить всё» включён")
	var first := manager.move_all_click(brewery["origin"])
	check_true(bool(first["ok"]), "опорная постройка выбрана кликом")
	check_eq(str(first.get("stage", "")), "anchor", "первый клик только выбирает опорную")
	check_eq(manager.move_all_anchor_id, brewery_id, "опорой стала Пивоварня")
	check_eq(str(manager.validate_save().get("reason", "")), "move_in_progress", "незавершённый массовый перенос мешает сохранению")

	var shift := Vector2i(1, 1)
	var moved := manager.move_all_click((brewery["origin"] as Vector2i) + shift + footprint_size / 2)
	check_true(bool(moved["ok"]), "вся база сдвинута на одну клетку")
	check_eq(str(moved.get("stage", "")), "moved", "второй клик завершает перенос")
	check_true(not manager.move_all_active, "режим массового переноса выключился")
	check_eq(manager.move_all_anchor_id, -1, "опорная постройка сброшена")
	for building in manager.draft.buildings:
		var id := int(building["id"])
		check_eq(building["origin"], (originals[id] as Vector2i) + shift, "постройка %d сдвинута вместе со всеми" % id)
	check_eq(state.to_dict(), original_before, "массовый перенос в черновике не изменил исходную деревню")
	check_true(bool(manager.validate_save()["ok"]), "после массового переноса layout можно сохранить")

	# Повторно начинаем перенос и пытаемся увести базу за границу зоны.
	check_true(bool(manager.begin_move_all()["ok"]), "массовый перенос запущен повторно")
	var current_brewery_origin: Vector2i = manager.draft.building_by_id(brewery_id)["origin"]
	check_true(bool(manager.move_all_click(current_brewery_origin)["ok"]), "опорная постройка выбрана повторно")
	var far_corner := Vector2i(
		manager.draft.village_origin.x + manager.draft.village_size.x - 1,
		manager.draft.village_origin.y + manager.draft.village_size.y - 1
	)
	var too_far := manager.move_all_click(far_corner)
	check_true(not bool(too_far["ok"]), "базу нельзя вывести за пределы зоны строительства")
	check_eq(str(too_far.get("reason", "")), "outside_zone", "причина — общий габарит выходит за зону")
	check_true(manager.move_all_active, "после отказа режим остаётся активным для новой попытки")
	check_eq(manager.move_all_anchor_id, brewery_id, "опорная постройка не сбрасывается при неудачном клике")
	for building in manager.draft.buildings:
		var id := int(building["id"])
		check_eq(building["origin"], (originals[id] as Vector2i) + shift, "неудачный сдвиг не переместил постройку %d" % id)
	check_eq(manager.cancel_current_action(), true, "отмена снимает незавершённый массовый перенос")
	check_true(not manager.move_all_active, "режим массового переноса отменён")


func test_validate_save_checks_every_unfinished_action():
	var state := _sample_village()
	var wall := _first_of(state, "wall")
	var manager = LayoutManagerScript.new()
	check_true(manager.begin(state), "редактор открыт")
	check_true(bool(manager.validate_save()["ok"]), "исходная расстановка готова к сохранению")
	check_true(bool(manager.pickup_at(state.brewery()["origin"])["ok"]), "Пивоварня взята")
	check_eq(str(manager.validate_save().get("reason", "")), "pickup_in_progress", "перенос постройки мешает сохранению")
	manager.cancel_pickup()
	check_true(bool(manager.begin_move_all()["ok"]), "начат перенос всей базы")
	check_eq(str(manager.validate_save().get("reason", "")), "move_in_progress", "массовый перенос мешает сохранению")
	manager.cancel_current_action()
	var removed := manager.remove_at(wall["origin"])
	check_true(bool(removed["ok"]), "стена снята")
	check_eq(str(manager.validate_save().get("reason", "")), "unplaced", "снятая постройка мешает сохранению")
	check_true(bool(manager.pick_inventory(manager.inventory_key(wall))["ok"]), "стена выбрана из палитры")
	var cursor: Vector2i = (wall["origin"] as Vector2i) + BuildingRules.footprint(data, "wall") / 2
	var placed := manager.place_inventory(cursor)
	check_true(bool(placed["ok"]), "стена возвращена обратно")
	check_true(bool(manager.validate_save()["ok"]), "после возврата стену снова можно сохранить")
	check_true(bool(manager.toggle_scout()), "включена разведка")
	check_true(bool(manager.validate_save()["ok"]), "режим просмотра не мешает сохранению расстановки")
	manager.finish()
	check_eq(str(manager.validate_save().get("reason", "")), "inactive", "закрытый редактор не сохраняет layout")
