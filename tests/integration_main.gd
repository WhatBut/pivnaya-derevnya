extends Node
## Интеграционный тест этапа 2: настоящая сцена main.tscn в движке.
## Запуск:
##   godot --headless --path . --quit-after 1200 res://tests/integration_main.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const DEFAULT_SAVE := "res://tests/.tmp/integration_main.json"
const PERSIST_SAVE := "res://tests/.tmp/integration_persist.json"

var main: Node
var failures: Array[String] = []
var checks := 0
var _click_records: Array[Vector2] = []


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		# Заглушка headless-окна 64×64 при aspect=expand дала бы вьюпорт 1280×1280.
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
	await _reset_scene(DEFAULT_SAVE)
	await _run()


func _run() -> void:
	print("=== Пивная деревня · интеграционный тест этапа 2 ===")
	var names: Array[String] = []
	for method in get_method_list():
		var method_name := str(method["name"])
		if method_name.begins_with("test_"):
			names.append(method_name)
	names.sort()
	var failed_tests := 0
	for method_name in names:
		var before := failures.size()
		var checks_before := checks
		await call(method_name)
		if failures.size() > before:
			failed_tests += 1
			print("  [FAIL] %s" % method_name)
			for index in range(before, failures.size()):
				print("         %s" % failures[index])
		else:
			print("  [ OK ] %s — проверок: %d" % [method_name, checks - checks_before])
	print("\nИТОГ: тестов %d, провалено %d, проверок %d" % [names.size(), failed_tests, checks])
	if main != null and is_instance_valid(main):
		main.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures.size() > 0 else 0)


# ---------------------------------------------------------------------------
# Вспомогательные методы сцены
# ---------------------------------------------------------------------------

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _reset_scene(save_path: String = DEFAULT_SAVE, starter_wells: bool = false) -> void:
	if main != null and is_instance_valid(main):
		main.queue_free()
		await _frames(1)
		main = null
	SaveStore.delete_all(save_path)
	# Большинство тестов проверяют механику на чистом холсте; тест новой игры
	# явно запрашивает боевой старт со скважинами.
	VillageService.use_save_path(save_path, starter_wells)
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(2)
	# Время в тестах двигаем только явными вызовами main._process(dt).
	main.set_process(false)


func _move_pointer(screen_pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = screen_pos
	motion.global_position = screen_pos
	main._input(motion)
	main.update_hover_at(screen_pos)


func _screen_for_cell(cell: Vector2i) -> Vector2:
	return main.camera.world_to_screen(IsoMath.cell_to_world(cell, main.grid_size, main.tile_size))


func _click_screen(screen_pos: Vector2) -> void:
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, true, screen_pos))
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, false, screen_pos))


func _right_click_screen(screen_pos: Vector2) -> void:
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_RIGHT, true, screen_pos))
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_RIGHT, false, screen_pos))


func _click_cell(cell: Vector2i) -> void:
	_click_screen(_screen_for_cell(cell))


func _send_escape() -> void:
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	main._unhandled_input(escape)


func _free_origin(state: VillageState, kind: String) -> Vector2i:
	for y in range(state.village_origin.y, state.village_origin.y + state.village_size.y):
		for x in range(state.village_origin.x, state.village_origin.x + state.village_size.x):
			var origin := Vector2i(x, y)
			if bool(state.check_new_build(kind, origin)["ok"]):
				return origin
	return GridMath.INVALID_CELL


func _mouse_button(button_index: MouseButton, pressed: bool, screen_pos: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	event.position = screen_pos
	event.global_position = screen_pos
	return event


func _reset_camera(zoom_value: float) -> void:
	main.camera.zoom = Vector2.ONE * zoom_value
	main.camera.position = main.camera.map_bounds.get_center()
	main.camera.clamp_to_bounds()
	main.hud.set_zoom(zoom_value)


# ---------------------------------------------------------------------------
# Тесты
# ---------------------------------------------------------------------------

func test_01_scene_and_new_village():
	await _reset_scene(DEFAULT_SAVE, true)
	var state: VillageState = main.state
	check_eq(VillageService.load_status, "new", "новая деревня при отсутствии сохранения")
	check_eq(state.resources, {"melnik": 500, "badlight": 250}, "стартовые ресурсы из JSON")
	check_eq(state.buildings.size(), 3, "в новой деревне Пивоварня и две стартовые скважины")
	var brewery := state.brewery()
	check_eq(str(brewery["kind"]), "brewery", "это Пивоварня")
	check_eq(int(brewery["level"]), 1, "уровень 1")
	check_eq(brewery["origin"], Vector2i(33, 33), "Пивоварня по центру зоны 60×60")
	check_eq(int(state.building_at(Vector2i(36, 36)).get("id", -1)), int(brewery["id"]), "клетка 36:36 занята Пивоварней")
	var starter_melnik := state.building_at(VillageState.STARTER_MELNIK_WELL_ORIGIN)
	var starter_badlight := state.building_at(VillageState.STARTER_BADLIGHT_WELL_ORIGIN)
	check_eq(str(starter_melnik.get("kind", "")), "melnik_well", "на старте есть скважина Мельника")
	check_eq(str(starter_badlight.get("kind", "")), "badlight_well", "на старте есть скважина Бадлайта")
	check_eq(int(starter_melnik.get("level", 0)), 1, "стартовая скважина Мельника 1-го уровня")
	check_eq(int(starter_badlight.get("level", 0)), 1, "стартовая скважина Бадлайта 1-го уровня")
	check_eq(state.count_buildings("melnik_well"), 1, "скважина Мельника на старте одна")
	check_eq(state.count_buildings("badlight_well"), 1, "скважина Бадлайта на старте одна")
	check_eq(state.capacity_for("melnik"), 1000, "вместимость Мельника 1000")
	check_eq(state.capacity_for("badlight"), 1000, "вместимость Бадлайта 1000")
	check_eq(main.hud._resource_value_labels["melnik"].text, "500", "HUD: Мельник 500")
	check_eq(main.hud._resource_value_labels["badlight"].text, "250", "HUD: Бадлайт 250")
	check_eq(main.hud._resource_cap_labels["melnik"].text, "/ 1 000", "HUD: вместимость Мельника")
	check_eq(main.hud._resource_cap_labels["badlight"].text, "/ 1 000", "HUD: вместимость Бадлайта")
	check_eq(main.hud._profile_stats_values.text, "ур. 1\n3\n0 / 30", "профиль: уровень Пивоварни, число построек и стен")
	check_eq(main.hud.profile_button.text, "Пивовар  ·  ур. 1", "кнопка профиля показывает уровень Пивоварни")
	check_eq(main.hud._resources_row.get_child_count(), 2, "сверху только две плашки ресурсов")
	check_true(not main.hud._hints_panel.visible, "подсказка режима не занимает место в обычном режиме")
	check_approx(float((main.hud._resource_bars["melnik"] as Control).get("_ratio")), 0.5, 0.001, "полоска Мельника заполнена наполовину")
	check_approx(float((main.hud._resource_bars["badlight"] as Control).get("_ratio")), 0.25, 0.001, "полоска Бадлайта заполнена на четверть")

	check_eq(main.grid_size, Vector2i(70, 70), "сетка 70×70 из JSON")
	check_eq(main.tile_size, Vector2i(64, 32), "ромб 64×32 из JSON")
	check_eq(main.village_size, Vector2i(60, 60), "зона строительства 60×60")
	check_true(main.terrain.tile_set != null, "у TileMapLayer есть TileSet")
	check_eq(main.terrain.tile_set.tile_shape, TileSet.TILE_SHAPE_ISOMETRIC, "изометрическая форма плиток")
	check_eq(main.terrain.tile_set.tile_layout, TileSet.TILE_LAYOUT_DIAMOND_DOWN, "раскладка diamond down")
	var atlas_source := main.terrain.tile_set.get_source(0) as TileSetAtlasSource
	check_true(atlas_source != null, "у земли есть источник атласа")
	if atlas_source != null:
		check_eq(atlas_source.texture_region_size, Vector2i(512, 256), "регион атласа высокого разрешения 512 × 256")
		check_true(atlas_source.texture != null, "текстура атласа загружена")
		if atlas_source.texture != null:
			check_eq(atlas_source.texture.get_size(), Vector2(2048.0, 512.0), "атлас земли 2048 × 512")
	check_eq(main.terrain.tile_set.tile_size, Vector2i(64, 32), "размер клетки TileSet остался 64 × 32")
	var used_cells: Array[Vector2i] = main.terrain.get_used_cells()
	check_eq(used_cells.size(), 4900, "4900 клеток поля")
	var centre_mismatches := 0
	for cell in used_cells:
		var expected_center := IsoMath.cell_to_world(cell, main.grid_size, main.tile_size)
		var engine_center: Vector2 = main.terrain.map_to_local(cell) + main.terrain.position
		if engine_center.distance_to(expected_center) > 0.01:
			centre_mismatches += 1
	check_eq(centre_mismatches, 0, "TileMapLayer и IsoMath совпадают для всех 4900 клеток")
	check_true(main.get_node("World").y_sort_enabled, "Y-сортировка включена у мира")
	check_true(main.buildings.y_sort_enabled, "Y-сортировка включена у слоя построек")
	var decor_layer = main.get_node("World/Decor")
	check_true(
		main.buildings.z_index > main.terrain.z_index and main.buildings.z_index > int(decor_layer.z_index),
		"постройки рисуются над землёй и слоем декораций"
	)
	var roads_layer = main.get_node_or_null("World/Roads")
	check_true(roads_layer != null, "в главной сцене есть слой динамических дорожек")
	if roads_layer != null:
		check_true(
			roads_layer.z_index >= main.terrain.z_index and roads_layer.z_index < int(decor_layer.z_index),
			"дорожки лежат над землёй, но под площадью, деревьями и постройками"
		)
	check_eq(main.buildings.get_view_count(), 3, "три представления построек")
	var melnik_view: Node2D = main.buildings.view_for(int(starter_melnik["id"]))
	var badlight_view: Node2D = main.buildings.view_for(int(starter_badlight["id"]))
	check_true(melnik_view != null and str(melnik_view.get("kind")) == "melnik_well", "у стартовой скважины Мельника есть 3D-вид")
	check_true(badlight_view != null and str(badlight_view.get("kind")) == "badlight_well", "у стартовой скважины Бадлайта есть 3D-вид")
	var view: Node2D = main.buildings.view_for(int(brewery["id"]))
	check_true(view != null, "представление Пивоварни создано")
	if view != null:
		check_eq(str(view.get("kind")), "brewery", "представление знает вид постройки")
		var bottom_anchor: Vector2 = IsoMath.cell_to_world(Vector2i(36, 36), main.grid_size, main.tile_size) + Vector2(0.0, 16.0)
		check_vec(view.position, bottom_anchor, 0.01, "опорная точка Пивоварни — нижний угол основания")
		check_true(view.position.y > IsoMath.cell_to_world(Vector2i(33, 33), main.grid_size, main.tile_size).y, "опорная точка внизу следа, а не в центре")


func test_02_hud_layout_and_texts():
	await _reset_scene()
	await _frames(1)
	var hud = main.hud
	var texts: Array[String] = []
	for node in hud.find_children("*", "Label", true, false):
		texts.append((node as Label).text)
	for required in [
		"Мельник", "Бадлайт", "Пивовар", "Хозяин Пивной деревни",
		"Масштаб", "0,62×", "КАРТА И УПРАВЛЕНИЕ",
	]:
		check_true(texts.has(required), "в HUD есть надпись «%s»" % required)
	var all_text := "\n".join(texts)
	check_true(all_text.contains("Пивоварня\nПостроек\nСтены"), "в профиле есть строки Пивоварня, Построек, Стены")
	check_true(all_text.contains("WASD / стрелки — камера · колесо — масштаб"), "управление камерой описано в профиле")
	check_true(all_text.contains("Q / E или СКМ-перетаскивание — круговой обзор вокруг центра деревни"), "круговой обзор описан в профиле")
	check_true(all_text.contains("ЛКМ — выбрать / поставить · ПКМ или Esc — отмена"), "управление мышью описано в профиле")
	check_true(all_text.contains("Скважины добывают сами · клик — забрать излишек"), "подсказка об автоматической добыче в профиле")
	check_true(all_text.contains("Центральная зона 60 × 60 — строительство"), "легенда карты в профиле соответствует полю 70 × 70")
	check_true(all_text.contains("не ближе 4 клеток к зданиям и стенам"), "легенда профиля объясняет запретную зону высадки")
	check_eq(hud._build_button.text, "Строить", "кнопка «Строить»")
	check_eq(hud._army_button.text, "Армия", "кнопка «Армия»")
	check_eq(hud._battle_button.text, "В бой", "кнопка «В бой»")
	check_true(not hud._build_button.disabled, "«Строить» уже работает")
	check_true(not hud._army_button.disabled, "«Армия» открывает окно найма")
	check_true(not hud._battle_button.disabled, "«В бой» запускает тренировочный бой")
	# Верхней полосы с названием и легендой больше нет; сверху только ресурсы.
	check_eq(hud._resource_value_labels["melnik"].text, "500", "в плашке Мельника только количество")
	check_eq(hud._resource_value_labels["badlight"].text, "250", "в плашке Бадлайта только количество")
	var pill_texts: Array[String] = []
	for node in hud._resources_row.find_children("*", "Label", true, false):
		pill_texts.append((node as Label).text)
	check_true(pill_texts.has("Мельник") and pill_texts.has("500"), "плашка Мельника: название и число")
	check_true(pill_texts.has("Бадлайт") and pill_texts.has("250"), "плашка Бадлайта: название и число")
	check_true(not pill_texts.has("/ 1 000"), "вместимость убрана из верхних плашек в профиль")
	check_true(not main.hud.find_children("TopBar", "PanelContainer", true, false).size(), "широкой верхней полосы нет")
	check_true(not main.hud.find_children("Legend", "PanelContainer", true, false).size(), "старая громоздкая легенда убрана")
	check_true(not main.hud.find_children("ZoomBadge", "PanelContainer", true, false).size(), "старый отдельный индикатор масштаба убран")
	# Профиль игрока в левом верхнем углу.
	var profile_rect: Rect2 = hud.profile_button.get_global_rect()
	check_true(profile_rect.position.x < 40.0 and profile_rect.position.y < 30.0, "профиль закреплён в левом верхнем углу")
	check_true(profile_rect.size.x <= 220.0 and profile_rect.size.y <= 50.0, "кнопка профиля компактна")
	check_eq(hud.profile_button.text, "Пивовар  ·  ур. 1", "кнопка профиля: имя и уровень")
	check_true(hud.profile_button.icon != null, "у профиля есть аватар")
	check_true(not hud.profile_panel.visible, "панель профиля изначально свёрнута")
	check_true(not hud.catalogue.visible, "каталог изначально закрыт")
	check_true(not hud.inspector.visible, "инспектор изначально скрыт")
	check_eq(main.get_mode_name(), "normal", "стартовый режим — обычный")
	check_true(hud.is_pointer_over_ui(profile_rect.get_center()), "кнопка профиля перехватывает мышь")
	check_true(hud.is_pointer_over_ui((hud._resources_row.get_child(0) as Control).get_global_rect().get_center()), "плашка Мельника перехватывает мышь")
	check_true(hud.is_pointer_over_ui(hud._info_panel.get_global_rect().get_center()), "компактная карточка клетки перехватывает мышь")
	check_true(hud.is_pointer_over_ui(hud._build_button.get_global_rect().get_center()), "кнопка «Строить» перехватывает мышь")
	check_true(not hud.is_pointer_over_ui(Vector2(540, 300)), "свободная карта не занята HUD")
	check_true(not hud.is_pointer_over_ui(Vector2(100, 150)), "на месте прежней легенды теперь свободная карта")
	check_true(not hud.is_pointer_over_ui(Vector2(1160, 300)), "скрытый инспектор не перехватывает мышь")
	check_true(not hud.is_pointer_over_ui(Vector2(640, 500)), "скрытый каталог не перехватывает мышь")
	check_true(hud.CATALOGUE_HEIGHT <= 190.0, "каталог стал компактным (не выше 190 px)")
	check_true(hud._info_panel.get_global_rect().size.y <= 66.0, "карточка клетки стала компактной")
	check_true(hud._action_bar.get_global_rect().size.y <= 62.0, "панель действий стала ниже")
	# Раскрываем профиль — вся дополнительная информация внутри.
	hud.profile_button.pressed.emit()
	await _frames(1)
	check_true(hud.profile_panel.visible and hud._profile_open, "клик по профилю раскрывает панель")
	check_true(hud.is_pointer_over_ui(hud.profile_panel.get_global_rect().get_center()), "раскрытый профиль перехватывает мышь")
	check_eq(hud._profile_stats_values.text, "ур. 1\n1\n0 / 30", "профиль показывает Пивоварню, постройки и стены")
	check_eq(hud._profile_amount_labels["melnik"].text, "500", "в профиле количество Мельника")
	check_eq(hud._resource_cap_labels["melnik"].text, "/ 1 000", "в профиле вместимость Мельника")
	check_eq(hud._profile_amount_labels["badlight"].text, "250", "в профиле количество Бадлайта")
	check_eq(hud._resource_cap_labels["badlight"].text, "/ 1 000", "в профиле вместимость Бадлайта")
	check_eq(hud.zoom_label.text, "0,62×", "в профиле текущий масштаб")
	check_true(hud.profile_panel.get_global_rect().size.y <= 420.0, "панель профиля не перекрывает каталог")
	hud.profile_button.pressed.emit()
	await _frames(1)
	check_true(not hud.profile_panel.visible, "повторный клик сворачивает профиль")
	hud.profile_button.pressed.emit()
	await _frames(1)
	_send_escape()
	check_true(not hud.profile_panel.visible, "Esc закрывает профиль")


func test_03_hover_and_cell_selection():
	await _reset_scene()
	_reset_camera(0.62)
	var state: VillageState = main.state
	var empty_cell := Vector2i(30, 35)
	var empty_pos := _screen_for_cell(empty_cell)
	check_true(not main.hud.is_pointer_over_ui(empty_pos), "свободная клетка не закрыта HUD")
	_move_pointer(empty_pos)
	check_eq(main.hovered_cell, empty_cell, "наведение на свободную клетку 30:35")
	check_eq(main.hud.coord_label.text, "30 : 35", "координаты под курсором")
	check_eq(main.hud.zone_label.text, "Центральная зона", "зона под курсором")
	check_eq(main.markers.hover_cell, empty_cell, "подсветка клетки под курсором")
	check_eq(main.buildings._hovered_id, -1, "постройка не наведена")

	var brewery_pos := _screen_for_cell(Vector2i(34, 34))
	_move_pointer(brewery_pos)
	check_eq(main.hovered_cell, Vector2i(34, 34), "курсор над клеткой Пивоварни")
	check_eq(main.hud.zone_label.text, "Пивоварня · ур. 1", "HUD называет постройку под курсором")
	check_eq(main.buildings._hovered_id, int(state.brewery()["id"]), "подсвечена Пивоварня")
	check_eq(main.markers.hover_cell, GridMath.INVALID_CELL, "подсветка отдельной клетки не дублируется")

	# На масштабе 0,62 поле 70×70 больше окна, поэтому «фон вне карты»
	# проверяем на минимальном масштабе, где видна вся карта целиком.
	_reset_camera(0.27)
	_move_pointer(Vector2(380, 88))
	check_eq(main.hovered_cell, GridMath.INVALID_CELL, "вне карты клетка не наводится")
	check_eq(main.hud.zone_label.text, "вне карты", "подпись вне карты")
	check_eq(main.markers.hover_cell, GridMath.INVALID_CELL, "подсветка вне карты снята")
	check_eq(main.buildings._hovered_id, -1, "наведение постройки снято")
	_reset_camera(0.62)

	_move_pointer(main.hud.profile_button.get_global_rect().get_center())
	check_eq(main.hovered_cell, GridMath.INVALID_CELL, "над HUD клетка не наводится")
	check_eq(main.hud.zone_label.text, "наведите курсор на карту", "подсказка над панелью")

	# Выбор пустой клетки.
	_move_pointer(empty_pos)
	_click_screen(empty_pos)
	check_eq(main.selected_cell, empty_cell, "клик выбрал клетку 30:35")
	check_eq(main.selected_building_id, -1, "постройка не выбрана")
	check_eq(main.markers.selected_cell, empty_cell, "маркер выбранной клетки")
	check_eq(main.hud.selected_label.text, "Выбрано: 30 : 35  ·  Центральная зона", "строка выбора в HUD")
	check_true(not main.hud.inspector.visible, "инспектор для пустой клетки не показывается")
	var adjacent := Vector2i(31, 35)
	_click_cell(adjacent)
	check_eq(main.selected_cell, adjacent, "соседняя клетка 31:35")
	check_eq(main.hud.selected_label.text, "Выбрано: 31 : 35  ·  Центральная зона", "HUD обновился на 31:35")

	# Клик по постройке выбирает её и открывает инспектор.
	_move_pointer(brewery_pos)
	_click_screen(brewery_pos)
	await _frames(2)
	check_eq(main.selected_building_id, int(state.brewery()["id"]), "клик выбрал Пивоварню")
	check_eq(main.selected_cell, GridMath.INVALID_CELL, "выбор клетки сменился выбором постройки")
	check_eq(main.markers.selected_cell, GridMath.INVALID_CELL, "рамка клетки снята")
	check_true(main.hud.inspector.visible, "инспектор постройки открыт")
	check_eq(main.hud.inspector._title.text, "Пивоварня", "инспектор показывает название")
	check_eq(main.hud.inspector._level_label.text, "УРОВЕНЬ 1 из 2", "инспектор показывает уровень")
	check_eq(main.hud.selected_label.text, "Выбрано: Пивоварня · ур. 1", "HUD: выбранная постройка")
	check_true(bool(main.buildings.view_for(int(state.brewery()["id"])).get("selected")), "представление Пивоварни выделено")
	check_true(main.hud.inspector.get_global_rect().position.x > 900.0, "инспектор закреплён справа, а не в углу экрана")
	check_true(main.hud.inspector.get_global_rect().size.y < 500.0, "инспектор подогнан по высоте содержимого")

	# Клик по пустой клетке снимает выбор постройки.
	_click_cell(empty_cell)
	check_eq(main.selected_cell, empty_cell, "клик по пустой клетке снова выбирает её")
	check_eq(main.selected_building_id, -1, "выбор постройки снят")
	check_true(not main.hud.inspector.visible, "инспектор скрыт")
	check_true(not bool(main.buildings.view_for(int(state.brewery()["id"])).get("selected")), "подсветка постройки снята")

	# Клик по фону вне карты снимает выбор.
	_reset_camera(0.27)
	_click_screen(Vector2(380, 88))
	check_eq(main.selected_cell, GridMath.INVALID_CELL, "клик вне карты снимает выбор")
	check_eq(main.hud.selected_label.text, "Выбрано: —", "HUD без выбора")
	check_eq(main.markers.selected_cell, GridMath.INVALID_CELL, "маркер клетки снят")
	_reset_camera(0.62)

	# Esc тоже снимает выбор.
	_click_cell(empty_cell)
	check_eq(main.selected_cell, empty_cell, "клетка выбрана перед Esc")
	_send_escape()
	check_eq(main.selected_cell, GridMath.INVALID_CELL, "Esc снимает выбор клетки")
	check_eq(main.hud.selected_label.text, "Выбрано: —", "HUD после Esc")


func test_04_build_catalogue_tabs_and_closing():
	await _reset_scene()
	var hud = main.hud
	hud._build_button.pressed.emit()
	await _frames(2)
	check_true(hud.catalogue.visible, "кнопка «Строить» открыла каталог")
	check_true(hud._catalogue_open, "HUD помнит, что каталог открыт")
	check_true(not hud._info_panel.visible, "карточка клетки уступает место каталогу")
	check_true(not hud._hints_panel.visible, "старые подсказки уступают место каталогу")
	check_eq(main.get_mode_name(), "normal", "пока идёт только просмотр каталога")
	check_eq(hud.catalogue.get_active_tab(), "economy", "открыта вкладка «Экономика»")
	var cards: Dictionary = hud.catalogue._cards
	check_eq(cards.keys().size(), 5, "на вкладке «Экономика» пять карточек")
	for kind in ["melnik_well", "badlight_well", "melnik_storage", "badlight_storage", "bar"]:
		check_true(cards.has(kind), "есть карточка %s" % kind)
	if cards.has("melnik_well"):
		check_eq(cards["melnik_well"]._title.text, "Скважина Мельника", "название карточки скважины")
		check_eq(cards["melnik_well"]._status_label.text, "Построено 0 / 2", "лимит виден на карточке")
		check_true(cards["melnik_well"]._available, "скважина Мельника доступна")
		var preview_node := cards["melnik_well"].find_child("Preview", true, false) as TextureRect
		check_true(preview_node != null and preview_node.texture != null, "рядом с названием показана миниатюра будущего вида")
		var card_texts: Array[String] = []
		for label_node in cards["melnik_well"].find_children("*", "Label", true, false):
			card_texts.append((label_node as Label).text)
		check_true(not card_texts.has("Добывает Мельник"), "описание не занимает карточку — оно за кнопкой «i»")
		# Кнопка «i» открывает отдельное описание и не запускает режим постройки.
		cards["melnik_well"]._info_button.pressed.emit()
		await _frames(2)
		check_true(hud.info_popup.visible, "кнопка «i» открыла описание постройки")
		check_eq(main.get_mode_name(), "normal", "кнопка «i» не включает режим постройки")
		check_true(hud.catalogue.visible, "каталог остался открыт")
		check_eq(str(hud.info_popup.get_meta("kind", "")), "melnik_well", "описание относится к выбранной постройке")
		var popup_title: Label = hud.info_popup.find_child("Title", true, false)
		var popup_stats: Label = hud.info_popup.find_child("Stats", true, false)
		check_eq(popup_title.text, "Скважина Мельника", "заголовок описания")
		check_true(popup_stats.text.contains("Добыча: 10 Мельника в минуту"), "описание содержит характеристики")
		check_true(popup_stats.text.contains("Буфер скважины: 200"), "описание содержит буфер скважины")
		check_true(hud.is_pointer_over_ui(hud.info_popup.get_global_rect().get_center()), "окно описания перехватывает мышь")
		cards["melnik_well"]._info_button.pressed.emit()
		await _frames(1)
		check_true(not hud.info_popup.visible, "повторная кнопка «i» закрывает описание")
		cards["melnik_well"]._info_button.pressed.emit()
		await _frames(1)
		check_true(hud.info_popup.visible, "описание открыто снова")
		_send_escape()
		check_true(not hud.info_popup.visible, "Esc закрывает описание")
		check_true(hud.catalogue.visible, "Esc закрыл только описание, каталог остался")
	if cards.has("melnik_storage"):
		check_true(cards["melnik_storage"]._status_label.text.contains("не хватает ресурсов"), "хранилище за 300 Бадлайта не по карману на старте")
		check_true(not cards["melnik_storage"]._status_label.text.contains("Откроется"), "дело именно в ресурсах, а не в блокировке")
		check_true(cards["melnik_storage"]._status_label.text.contains("0 / 2"), "лимит хранилища показан")
	if cards.has("bar"):
		check_eq(cards["bar"]._status_label.text, "Построено 0 / 1", "Бар доступен со старта")

	hud.catalogue._tab_buttons["defense"].pressed.emit()
	await _frames(1)
	check_eq(hud.catalogue.get_active_tab(), "defense", "вкладка «Защита»")
	cards = hud.catalogue._cards
	check_eq(cards.keys().size(), 3, "на вкладке «Защита» три карточки")
	check_true(cards.has("cannon") and cards.has("crane") and cards.has("altar"), "пушка, кран, алтарь")
	if cards.has("altar"):
		check_eq(cards["altar"]._title.text, "Алтарь Артёма", "название алтаря")
		check_eq(cards["altar"]._status_label.text, "Откроется на Пивоварне 2", "алтарь закрыт до Пивоварни 2")
		check_true(not cards["altar"]._available, "алтарь недоступен")
	if cards.has("cannon"):
		check_eq(cards["cannon"]._status_label.text, "Построено 0 / 2", "пушка доступна на старте")

	hud.catalogue._tab_buttons["walls"].pressed.emit()
	await _frames(1)
	check_eq(hud.catalogue.get_active_tab(), "walls", "вкладка «Стены»")
	cards = hud.catalogue._cards
	check_eq(cards.keys().size(), 1, "на вкладке «Стены» одна карточка")
	if cards.has("wall"):
		check_eq(cards["wall"]._title.text, "Жёлтая стена", "название жёлтой стены")
		check_eq(cards["wall"]._status_label.text, "Построено 0 / 30", "лимит 30 стен на Пивоварне 1")
		check_eq(cards["wall"]._price_groups["melnik"]["amount"].text, "50", "цена стены 50")
		check_true((cards["wall"].find_child("Preview", true, false) as TextureRect).texture != null, "у стены тоже есть миниатюра")

	hud._build_button.pressed.emit()
	await _frames(1)
	check_true(not hud.catalogue.visible, "повторная кнопка «Строить» закрывает каталог")
	check_true(hud._info_panel.visible, "карточка клетки вернулась")
	check_true(not hud._hints_panel.visible, "в обычном режиме лишняя подсказка не занимает экран")
	check_eq(main.get_mode_name(), "normal", "режим остался обычным")

	# Открыть и закрыть Esc.
	hud._build_button.pressed.emit()
	await _frames(1)
	check_true(hud.catalogue.visible, "каталог открыт повторно")
	_send_escape()
	check_true(not hud.catalogue.visible, "Esc закрывает каталог в режиме просмотра")
	check_eq(main.get_mode_name(), "normal", "после Esc режим обычный")


func test_05_placement_flow_and_limits():
	await _reset_scene()
	_reset_camera(0.62)
	var hud = main.hud
	var state: VillageState = main.state
	hud._build_button.pressed.emit()
	await _frames(1)
	hud.catalogue._cards["badlight_well"].chosen.emit("badlight_well")
	await _frames(1)
	check_eq(main.get_mode_name(), "build", "выбор карточки включает режим размещения")
	check_eq(main.build_kind, "badlight_well", "выбрана скважина Бадлайта")
	check_eq(hud.catalogue.get_selected_kind(), "badlight_well", "карточка отмечена выбранной")
	check_true(hud.catalogue._cards["badlight_well"]._selected, "рамка выбранной карточки")
	check_true(hud.catalogue.visible, "каталог остаётся открытым при размещении")
	check_eq(hud._hints_primary.text, "ЛКМ — поставить · ПКМ / Esc — отмена", "подсказка режима постройки")

	var first_cell := Vector2i(25, 25)
	var first_pos := _screen_for_cell(first_cell)
	_move_pointer(first_pos)
	check_true(main.ghost_active, "призрак появился над картой")
	check_true(main.markers.ghost_active, "призрак рисуется на слое маркеров")
	check_eq(main.ghost_origin, Vector2i(24, 24), "скважина 2×2 центрируется по курсору: origin 24:24")
	check_eq(main.markers.ghost_origin, Vector2i(24, 24), "маркер получил origin призрака")
	check_eq(main.markers.ghost_size, Vector2i(2, 2), "размер призрака 2×2")
	check_true(main.markers.ghost_valid, "призрак зелёный — место свободно")
	check_true(bool(main.last_ghost_result.get("ok", false)), "проверка размещения успешна")
	check_eq(main.hovered_cell, first_cell, "hovered_cell указывает на клетку под курсором")

	_click_screen(first_pos)
	check_eq(state.buildings.size(), 2, "скважина построена")
	check_eq(state.count_buildings("badlight_well"), 1, "появилась одна скважина Бадлайта")
	check_eq(state.resources, {"melnik": 350, "badlight": 250}, "списано 150 Мельника")
	var new_id := int(state.building_at(Vector2i(24, 24)).get("id", -1))
	check_true(new_id > 0, "новая постройка находится по клетке 24:24")
	var new_building := state.building_by_id(new_id)
	check_eq(str(new_building.get("kind", "")), "badlight_well", "вид новой постройки")
	check_eq(int(new_building.get("level", 0)), 1, "новостройка первого уровня")
	check_eq(new_building.get("origin", Vector2i.ZERO), Vector2i(24, 24), "позиция новой постройки")
	check_eq(main.buildings.get_view_count(), 2, "у постройки появилось представление")
	check_true(main.buildings.view_for(new_id) != null, "представление новой скважины")
	check_eq(main.get_mode_name(), "build", "после постройки режим остаётся активным")
	check_true(hud.catalogue.visible, "каталог не закрылся после постройки")
	check_eq(hud._resource_value_labels["melnik"].text, "350", "HUD: ресурс уменьшился до 350")
	check_eq(hud._message_label.text, "Построено: Скважина Бадлайта", "уведомление о постройке")
	check_true(main.markers.ghost_active and not main.markers.ghost_valid, "на занятой теперь клетке призрак красный")
	check_eq(str(main.last_ghost_result.get("reason", "")), "occupied", "причина — место занято")
	check_eq(hud.catalogue._cards["badlight_well"]._status_label.text, "Построено 1 / 2", "карточка обновила счётчик")

	# Вторая скважина: на новом месте призрак снова зелёный.
	var second_cell := Vector2i(29, 25)
	var second_pos := _screen_for_cell(second_cell)
	_move_pointer(second_pos)
	check_true(main.markers.ghost_valid, "на соседнем свободном месте призрак зелёный")
	check_eq(main.ghost_origin, Vector2i(28, 24), "origin второй скважины 28:24")
	_click_screen(second_pos)
	check_eq(state.count_buildings("badlight_well"), 2, "построена вторая скважина Бадлайта")
	check_eq(state.resources, {"melnik": 200, "badlight": 250}, "списано ещё 150 Мельника")
	check_eq(hud.catalogue._cards["badlight_well"]._status_label.text, "Лимит исчерпан · 2 / 2", "карточка показывает исчерпанный лимит")

	# Третья скважина на Пивоварне 1 запрещена — и призрак красный.
	var third_pos := _screen_for_cell(Vector2i(33, 25))
	_move_pointer(third_pos)
	check_true(main.markers.ghost_active and not main.markers.ghost_valid, "призрак третьей скважины красный")
	check_eq(str(main.last_ghost_result.get("reason", "")), "limit", "причина — лимит")
	check_eq(str(main.last_ghost_result.get("message", "")), "Достигнут лимит: 2 из 2", "сообщение о лимите")
	_click_screen(third_pos)
	check_eq(state.count_buildings("badlight_well"), 2, "третья скважина не построена")
	check_eq(state.resources, {"melnik": 200, "badlight": 250}, "неудачная попытка не списала ресурсы")
	check_eq(hud._message_label.text, "Достигнут лимит: 2 из 2", "HUD объясняет отказ")
	check_eq(main.get_mode_name(), "build", "после отказа режим постройки сохранён")

	# Нехватка ресурсов: выбирать недоступную карточку нельзя, появляется причина.
	hud.catalogue._cards["melnik_storage"].chosen.emit("melnik_storage")
	check_eq(main.get_mode_name(), "build", "недоступная карточка не меняет режим")
	check_eq(main.build_kind, "badlight_well", "вид размещения остался прежним")
	check_true(hud._message_label.text.contains("Бадлайт"), "сообщение называет нехватку Бадлайта")
	check_true(hud._message_label.text.contains("50"), "не хватает 50 Бадлайта")

	# ПКМ без перетаскивания отменяет режим и закрывает каталог.
	_right_click_screen(third_pos)
	check_eq(main.get_mode_name(), "normal", "ПКМ отменил размещение")
	check_true(not hud.catalogue.visible, "каталог закрылся")
	check_true(not main.markers.ghost_active, "призрак убран")
	check_eq(main.ghost_active, false, "флаг призрака сброшен")
	check_true(hud._info_panel.visible and not hud._hints_panel.visible, "обычный компактный HUD вернулся")
	check_eq(hud._hints_primary.text, "ЛКМ — выбрать · ПКМ — отмена", "подсказки обычного режима")

	# Esc во время размещения тоже отменяет режим.
	hud._build_button.pressed.emit()
	await _frames(1)
	hud.catalogue._cards["melnik_well"].chosen.emit("melnik_well")
	await _frames(1)
	check_eq(main.get_mode_name(), "build", "режим постройки второй скважины Мельника")
	_send_escape()
	check_eq(main.get_mode_name(), "normal", "Esc отменил постройку")
	check_true(not hud.catalogue.visible, "Esc закрыл каталог")

	# Переключение вкладки во время размещения отменяет только размещение.
	hud._build_button.pressed.emit()
	await _frames(1)
	hud.catalogue._cards["melnik_well"].chosen.emit("melnik_well")
	await _frames(1)
	check_eq(main.get_mode_name(), "build", "снова режим постройки")
	hud.catalogue._tab_buttons["defense"].pressed.emit()
	await _frames(1)
	check_eq(main.get_mode_name(), "normal", "смена вкладки отменяет размещение")
	check_true(hud.catalogue.visible, "каталог остаётся открытым")
	check_eq(hud.catalogue.get_active_tab(), "defense", "активна вкладка «Защита»")
	check_true(not main.markers.ghost_active, "призрак убран при смене вкладки")


func test_06_auto_production_and_storage():
	await _reset_scene()
	_reset_camera(0.62)
	var state: VillageState = main.state
	var placed := state.place_building("badlight_well", Vector2i(24, 24))
	check_true(bool(placed["ok"]), "скважина Бадлайта построена для проверки добычи")
	main._after_state_changed()
	var well_id := int(placed["id"])
	check_true(bool(main.roads.is_building_connected(well_id)), "построенная скважина сразу подключена дорожкой")
	check_eq(main.roads.connection_for(well_id)[0], Vector2i(25, 26), "дорожка выходит из клетки 25:26 под дверью скважины")
	check_true(bool(main.roads.has_road(Vector2i(25, 26))), "первая плита маршрута лежит у входа")
	check_eq(state.resources, {"melnik": 350, "badlight": 250}, "постройка списала 150 Мельника")
	main._process(60.0)
	check_eq(int(state.resources["badlight"]), 300, "за минуту добыча сама пополнила запас: 250 → 300")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.01, "без клика добыча ушла на склад, буфер пуст")
	check_eq(main.hud._resource_value_labels["badlight"].text, "300", "HUD сам показывает 300 без сбора")

	# Инспектор показывает буфер скважины; при свободном складе он пуст.
	main.hud.show_inspector(state, well_id)
	await _frames(2)
	main.hud.inspector.refresh()
	await _frames(1)
	check_eq(main.hud.inspector._stored_label.text, "Буфер скважины: 0 / 200", "инспектор показывает пустой буфер")
	check_eq(main.hud.inspector._collect_button.text, "Собрать 0", "кнопка сбора показывает 0")
	check_true(main.hud.inspector._collect_button.disabled, "пустой буфер вручную не собрать")
	main.hud.hide_inspector()
	await _frames(1)

	# Клик по скважине только выбирает её: добыча уже на складе, повторно её не начисляем.
	var well_pos := _screen_for_cell(Vector2i(24, 24))
	_move_pointer(well_pos)
	_click_screen(well_pos)
	await _frames(2)
	check_eq(main.selected_building_id, well_id, "клик выбрал скважину")
	check_true(main.hud.inspector.visible, "открылся инспектор скважины")
	check_eq(main.hud.inspector._title.text, "Скважина Бадлайта", "заголовок инспектора")
	check_eq(main.hud.inspector._level_label.text, "УРОВЕНЬ 1 из 4", "уровень скважины")
	check_eq(int(state.resources["badlight"]), 300, "клик не начислил добычу повторно")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.02, "буфер скважины опустел")
	check_eq(main.hud.selected_label.text, "Выбрано: Скважина Бадлайта · ур. 1", "HUD: выбрана скважина")
	check_eq(main.hud.inspector._stored_label.text, "Буфер скважины: 0 / 200", "инспектор показывает пустой буфер")
	check_true(main.hud.inspector._collect_button.disabled, "пустой буфер вручную не собрать")
	check_eq(main.hud.inspector._collect_button.text, "Собрать 0", "кнопка показывает 0")

	# Полное хранилище: добыча останавливается в буфере и ничего не пропадает.
	state.resources["badlight"] = 1000
	main._process(12.0)
	await _frames(2)
	check_eq(state.capacity_for("badlight"), 1000, "вместимость Бадлайта 1000 до хранилища")
	check_eq(int(state.resources["badlight"]), 1000, "полный запас не превышен")
	check_approx(float(state.building_by_id(well_id)["stored"]), 10.0, 0.01, "за 12 секунд в буфере осталось 10")
	check_true(main.hud.inspector._collect_button.disabled, "при полном хранилище кнопка сбора недоступна")
	check_true(main.hud.inspector._collect_button.text.contains("нет места"), "кнопка объясняет причину")
	check_eq(main.hud.inspector._stored_label.text, "Буфер скважины: 10 / 200", "излишек виден в инспекторе")
	_click_screen(well_pos)
	await _frames(1)
	check_eq(int(state.resources["badlight"]), 1000, "запас не превысил 1000")
	check_approx(float(state.building_by_id(well_id)["stored"]), 10.0, 0.01, "10 Бадлайта остались в скважине")
	check_eq(main.hud._message_label.text, "Хранилища полны: ресурс «Бадлайт» не помещается", "HUD объясняет, что хранилище полно")

	# Строим хранилище Бадлайта — место появилось, и излишек уходит сам, без клика.
	var storage_origin := _free_origin(state, "badlight_storage")
	check_true(storage_origin.x >= 0, "найдено место для хранилища")
	var storage_result := state.place_building("badlight_storage", storage_origin)
	check_true(bool(storage_result["ok"]), "хранилище Бадлайта построено: %s" % str(storage_result.get("message", "")))
	main._after_state_changed()
	check_eq(state.capacity_for("badlight"), 2000, "вместимость Бадлайта выросла до 2000")
	check_eq(state.capacity_for("melnik"), 1000, "вместимость Мельника не изменилась")
	check_eq(main.hud._resource_cap_labels["badlight"].text, "/ 2 000", "HUD показывает новую вместимость")
	await _frames(2)
	check_true(not main.hud.inspector._collect_button.disabled, "после расширения ручной сбор тоже доступен")
	check_eq(main.hud.inspector._collect_button.text, "Собрать 10", "кнопка предлагает забрать излишек 10")
	main._process(0.1)
	await _frames(2)
	check_eq(int(state.resources["badlight"]), 1010, "излишек 10 сам ушёл в новое хранилище")
	check_true(float(state.building_by_id(well_id)["stored"]) < 0.1, "буфер снова почти пуст")
	check_eq(main.hud._resource_value_labels["badlight"].text, "1 010", "HUD показывает 1 010 после автоматического пополнения")

	# Ручной сбор излишка остаётся страховкой: например, если игрок сразу открыл скважину.
	state.building_by_id(well_id)["stored"] = 5.0
	main.hud.inspector.refresh()
	await _frames(1)
	check_eq(main.hud.inspector._collect_button.text, "Собрать 5", "кнопка предлагает собрать излишек 5")
	main.hud.inspector._collect_button.pressed.emit()
	await _frames(1)
	check_eq(int(state.resources["badlight"]), 1015, "ручной сбор излишка зачисляет 5")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.02, "буфер скважины опустел")
	check_eq(main.hud._resource_value_labels["badlight"].text, "1 015", "HUD показывает 1 015")
	check_eq(main.hud._message_label.text, "+5 Бадлайта", "сообщение о ручном сборе излишка")


func test_07_inspector_upgrade_and_move():
	await _reset_scene()
	_reset_camera(0.62)
	var state: VillageState = main.state
	var hud = main.hud
	state.add_resources("badlight", 500)
	main._after_state_changed()
	var placed := state.place_building("melnik_well", Vector2i(25, 27))
	check_true(bool(placed["ok"]), "скважина Мельника построена")
	main._after_state_changed()
	var well_id := int(placed["id"])
	check_eq(state.resources, {"melnik": 500, "badlight": 600}, "после постройки осталось 600 Бадлайта")
	var well_pos := _screen_for_cell(Vector2i(25, 27))
	_move_pointer(well_pos)
	_click_screen(well_pos)
	await _frames(2)
	check_eq(main.selected_building_id, well_id, "скважина выбрана")
	check_eq(hud.inspector._title.text, "Скважина Мельника", "инспектор: скважина Мельника")
	check_eq(hud.inspector._level_label.text, "УРОВЕНЬ 1 из 4", "инспектор: уровень 1 из 4")
	check_true(not hud.inspector._upgrade_button.disabled, "улучшение до ур. 2 доступно")
	check_eq(hud.inspector._upgrade_button.text, "Улучшить до ур. 2", "кнопка улучшения")
	check_true(hud.inspector._upgrade_hint.text.contains("300 Бадлайта"), "цена улучшения 300 Бадлайта")
	check_true(hud.inspector._stats_label.text.contains("10 Мельника в минуту"), "характеристики показывают добычу")
	check_true(hud.inspector._stats_label.text.contains("Тестовый режим ×10"), "виден множитель тестового режима")

	hud.inspector._upgrade_button.pressed.emit()
	await _frames(2)
	check_eq(int(state.building_by_id(well_id)["level"]), 2, "уровень скважины стал 2")
	check_eq(state.resources, {"melnik": 500, "badlight": 300}, "списано 300 Бадлайта за улучшение")
	check_eq(hud.inspector._level_label.text, "УРОВЕНЬ 2 из 4", "инспектор обновил уровень")
	check_eq(int(main.buildings.view_for(well_id).get("level")), 2, "представление перерисовано на уровень 2")
	check_eq(hud._resource_value_labels["badlight"].text, "300", "HUD обновил баланс после улучшения")
	check_eq(hud.selected_label.text, "Выбрано: Скважина Мельника · ур. 2", "HUD: уровень выбранной скважины")
	check_true(hud._message_label.text.begins_with("Улучшено: Скважина Мельника"), "сообщение об улучшении")
	check_true(hud.inspector._upgrade_button.disabled, "на Пивоварне 1 ур. 3 закрыт")
	check_eq(hud.inspector._upgrade_button.text, "Улучшить до ур. 3", "кнопка всё ещё называет следующий уровень")
	check_true(hud.inspector._upgrade_hint.text.contains("Пивоварне 2"), "подсказка про Пивоварню 2")
	check_true(hud.inspector._stats_label.text.contains("Тестовый режим ×10: 150 Мельника в минуту"), "характеристики обновились на ур. 2")

	# Нехватка ресурсов на Пивоварне: кнопка заблокирована, причина названа.
	var brewery_pos := _screen_for_cell(Vector2i(34, 34))
	_move_pointer(brewery_pos)
	_click_screen(brewery_pos)
	await _frames(2)
	check_eq(main.selected_building_id, int(state.brewery()["id"]), "выбрана Пивоварня")
	check_eq(hud.inspector._title.text, "Пивоварня", "инспектор: Пивоварня")
	check_eq(hud.inspector._level_label.text, "УРОВЕНЬ 1 из 2", "Пивоварня ещё первого уровня")
	check_true(hud.inspector._upgrade_button.disabled, "Пивоварня 2 недоступна без 5000/2000")
	check_true(hud.inspector._upgrade_hint.text.contains("Не хватает"), "подсказка называет нехватку")
	check_true(hud.inspector._stats_label.text.contains("Хранит по 1 000"), "инспектор показывает вместимость Пивоварни")
	check_true(hud.inspector._move_button.visible and not hud.inspector._move_button.disabled, "кнопка «Переместить» доступна")

	# Перемещение: неверная цель, отмена, затем успех.
	_click_screen(well_pos)
	await _frames(2)
	check_eq(main.selected_building_id, well_id, "перед переносом снова выбрана скважина")

	hud.inspector._move_button.pressed.emit()
	await _frames(1)
	check_eq(main.get_mode_name(), "move", "режим переноса включён")
	check_eq(main.moving_id, well_id, "переносится выбранная скважина")
	check_true(not main.buildings.view_for(well_id).visible, "исходная скважина временно скрыта")
	check_true(not hud.inspector.visible, "инспектор скрыт на время переноса")
	check_eq(hud._hints_primary.text, "ЛКМ — перенести · ПКМ / Esc — отмена", "подсказка переноса")

	_move_pointer(brewery_pos)
	check_true(main.markers.ghost_active and not main.markers.ghost_valid, "на Пивоварне призрак переноса красный")
	check_eq(str(main.last_ghost_result.get("reason", "")), "occupied", "причина — Пивоварня занята")
	check_eq(main.ghost_origin, Vector2i(33, 33), "origin для клетки 34:34")
	var resources_before := state.resources.duplicate()
	_click_screen(brewery_pos)
	check_eq(main.get_mode_name(), "move", "неудачный перенос оставляет режим")
	check_eq(state.building_by_id(well_id)["origin"], Vector2i(25, 27), "позиция не изменилась")
	check_eq(state.resources, resources_before, "неудачный перенос не списал ресурсы")
	check_eq(hud._message_label.text, "Место уже занято другой постройкой", "сообщение об отказе")
	check_true(not main.buildings.view_for(well_id).visible, "скважина всё ещё скрыта до отмены")

	_send_escape()
	await _frames(1)
	check_eq(main.get_mode_name(), "normal", "Esc отменил перенос")
	check_true(main.buildings.view_for(well_id).visible, "скважина снова видна")
	check_eq(state.building_by_id(well_id)["origin"], Vector2i(25, 27), "после отмены позиция прежняя")
	check_true(hud.inspector.visible, "инспектор вернулся после отмены")
	check_eq(main.selected_building_id, well_id, "выбор скважины сохранён после отмены")

	hud.inspector._move_button.pressed.emit()
	await _frames(1)
	var target_pos := _screen_for_cell(Vector2i(40, 40))
	_move_pointer(target_pos)
	check_true(main.markers.ghost_valid, "на свободном месте 39:39 призрак зелёный")
	check_eq(main.ghost_origin, Vector2i(39, 39), "origin переноса 39:39")
	resources_before = state.resources.duplicate()
	_click_screen(target_pos)
	await _frames(2)
	check_eq(main.get_mode_name(), "normal", "успешный перенос завершает режим")
	check_eq(state.building_by_id(well_id)["origin"], Vector2i(39, 39), "скважина перенесена в 39:39")
	check_eq(main.roads.connection_for(well_id)[0], Vector2i(40, 41), "после переноса дорожка перестроена к новому входу 40:41")
	check_true(state.building_at(Vector2i(25, 27)).is_empty(), "старая клетка 25:27 освобождена")
	check_eq(int(state.building_at(Vector2i(40, 40)).get("id", -1)), well_id, "новая клетка 40:40 занята скважиной")
	check_eq(state.resources, resources_before, "перемещение бесплатно")
	check_true(main.buildings.view_for(well_id).visible, "скважина видна на новом месте")
	var expected_anchor: Vector2 = IsoMath.cell_to_world(Vector2i(40, 40), main.grid_size, main.tile_size) + Vector2(0.0, 16.0)
	check_vec(main.buildings.view_for(well_id).position, expected_anchor, 0.01, "представление переехало на новый якорь")
	check_true(hud.inspector.visible, "инспектор открыт после переноса")
	check_eq(main.selected_building_id, well_id, "скважина остаётся выбранной")
	check_eq(hud._message_label.text, "Постройка перенесена", "сообщение об успешном переносе")
	check_eq(hud.selected_label.text, "Выбрано: Скважина Мельника · ур. 2", "HUD сохранил выбранную скважину")


func test_08_save_autosave_and_reload():
	await _reset_scene(PERSIST_SAVE)
	_reset_camera(0.62)
	var state: VillageState = main.state
	check_true(not FileAccess.file_exists(SaveStore.absolute_path(PERSIST_SAVE)), "до действий файла сохранения нет")

	main.hud._build_button.pressed.emit()
	await _frames(1)
	main.hud.catalogue._cards["badlight_well"].chosen.emit("badlight_well")
	await _frames(1)
	var pos := _screen_for_cell(Vector2i(25, 25))
	_move_pointer(pos)
	_click_screen(pos)
	check_eq(state.buildings.size(), 2, "скважина построена")
	check_true(FileAccess.file_exists(SaveStore.absolute_path(PERSIST_SAVE)), "файл сохранения создан сразу после действия")
	var first_read := SaveStore.read_json(PERSIST_SAVE)
	check_true(bool(first_read["ok"]), "сохранение читается как JSON")
	if bool(first_read["ok"]):
		var saved_data: Dictionary = first_read["data"]
		check_eq(int(saved_data["version"]), 2, "версия сохранения 2")
		check_eq(int(saved_data["resources"]["melnik"]), 350, "в файле ресурс 350 Мельника")
		check_eq((saved_data["buildings"] as Array).size(), 2, "в файле две постройки")
		var saved_well: Dictionary = saved_data["buildings"][1]
		check_eq(str(saved_well["kind"]), "badlight_well", "вид сохранённой скважины")
		check_eq(int(saved_well["origin"][0]), 24, "origin.x сохранён")
		check_eq(int(saved_well["origin"][1]), 24, "origin.y сохранён")
	var well_id := int(state.building_at(Vector2i(24, 24))["id"])

	# 30 секунд добычи: 25 Бадлайта сами уходят на склад; автосохранение раз в 3 секунды.
	main._process(30.0)
	check_eq(int(state.resources["badlight"]), 275, "за 30 секунд на склад пришло 25 Бадлайта")
	check_approx(float(state.building_by_id(well_id)["stored"]), 0.0, 0.01, "буфер после автоматической добычи пуст")
	check_true(VillageService.last_save_ok, "автосохранение прошло без ошибки")
	var after_tick := SaveStore.read_json(PERSIST_SAVE)
	check_true(bool(after_tick["ok"]), "файл после автосохранения читается")
	if bool(after_tick["ok"]):
		var saved_well_after: Dictionary = (after_tick["data"]["buildings"] as Array)[1]
		check_approx(float(saved_well_after["stored"]), 0.0, 0.01, "буфер скважины попал в файл")
		check_eq(int(after_tick["data"]["resources"]["badlight"]), 275, "автодобыча попала в файл")

	# Перемещение тоже немедленно сохраняется.
	state.move_building(well_id, Vector2i(27, 27))
	main._after_state_changed()
	var after_move := SaveStore.read_json(PERSIST_SAVE)
	check_eq(int(after_move["data"]["buildings"][1]["origin"][0]), 27, "новый origin.x в файле")
	check_eq(int(after_move["data"]["buildings"][1]["origin"][1]), 27, "новый origin.y в файле")

	# Имитируем перезапуск: освобождаем сцену и загружаем состояние с диска.
	main.queue_free()
	await _frames(1)
	main = null
	VillageService.use_save_path(PERSIST_SAVE)
	check_eq(VillageService.load_status, "loaded", "после перезапуска деревня загружена из файла")
	var reloaded: VillageState = VillageService.state
	check_eq(reloaded.resources, {"melnik": 350, "badlight": 275}, "ресурсы восстановлены вместе с автодобычей")
	check_eq(reloaded.buildings.size(), 2, "постройки восстановлены")
	var restored_well := reloaded.building_at(Vector2i(27, 27))
	check_eq(str(restored_well.get("kind", "")), "badlight_well", "скважина на сохранённом месте")
	check_eq(restored_well.get("origin", Vector2i.ZERO), Vector2i(27, 27), "origin после загрузки")
	check_eq(int(restored_well.get("id", -1)), well_id, "id постройки сохранён")
	check_approx(float(restored_well.get("stored", 0.0)), 0.0, 0.01, "буфер скважины пережил перезапуск")
	check_true(reloaded.building_at(Vector2i(24, 24)).is_empty(), "старое место после сохранения пусто")
	check_eq(reloaded.brewery_level(), 1, "Пивоварня осталась на месте и первого уровня")

	# Новая сцена показывает именно загруженную деревню.
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(2)
	main.set_process(false)
	check_eq(main.buildings.get_view_count(), 2, "после загрузки два представления построек")
	check_eq(main.hud._resource_value_labels["melnik"].text, "350", "HUD после загрузки: 350 Мельника")
	var loaded_view: Node2D = main.buildings.view_for(well_id)
	check_true(loaded_view != null, "представление загруженной скважины существует")
	if loaded_view != null:
		var expected_anchor: Vector2 = IsoMath.cell_to_world(Vector2i(28, 28), main.grid_size, main.tile_size) + Vector2(0.0, 16.0)
		check_vec(loaded_view.position, expected_anchor, 0.01, "загруженная скважина нарисована на сохранённом месте")
	check_eq(main.get_mode_name(), "normal", "после загрузки обычный режим")


func test_09_zoom_wheel_anchor_limits_and_hud():
	await _reset_scene()
	_reset_camera(0.62)
	check_approx(main.camera.zoom.x, 0.62, 0.0001, "начальный масштаб 0,62")
	check_approx(main.camera.position.x, 0.0, 0.001, "начальный центр камеры X")
	check_approx(main.camera.position.y, 0.0, 0.001, "начальный центр камеры Y")
	check_eq(main.hud.zoom_label.text, "0,62×", "HUD показывает начальный масштаб")

	var cursor := Vector2(900, 420)
	var world_before: Vector2 = main.camera.screen_to_world(cursor)
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_WHEEL_UP, true, cursor))
	var expected_after_one_step: float = 0.62 * main.camera.zoom_step
	check_approx(main.camera.zoom.x, expected_after_one_step, 0.0001, "колесо вверх увеличивает масштаб на шаг")
	check_true(world_before.distance_to(main.camera.screen_to_world(cursor)) < 0.05, "точка под курсором остаётся на месте при приближении")
	check_true(main.camera.position.x > 0.0 or main.camera.position.y > 0.0, "камера сместилась к курсору")
	main._process(0.0)
	check_eq(main.hud.zoom_label.text, "0,69×", "HUD показывает масштаб после шага приближения")

	for index in range(40):
		main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_WHEEL_DOWN, true, cursor))
	check_approx(main.camera.zoom.x, main.camera.effective_min_zoom(), 0.0001, "колесо вниз упирается в минимальный масштаб")
	check_approx(main.camera.zoom.x, 0.18, 0.0001, "минимальный масштаб стал 0,18× — сильнее прежнего 0,27×")
	var bounds: Rect2 = IsoMath.grid_world_bounds(main.grid_size, main.tile_size)
	var top_left: Vector2 = main.camera.world_to_screen(bounds.position)
	var bottom_right: Vector2 = main.camera.world_to_screen(bounds.end)
	var view_size: Vector2 = main.get_viewport_rect().size
	check_true(top_left.x >= 0.0 and top_left.y >= 0.0, "на минимальном масштабе карта целиком в окне (левый верх)")
	check_true(bottom_right.x <= view_size.x + 0.01 and bottom_right.y <= view_size.y + 0.01, "на минимальном масштабе карта целиком в окне (правый низ)")
	var field_bounds: Rect2 = main.field_backdrop.world_bounds
	var half_view_world: Vector2 = view_size / (2.0 * main.camera.zoom.x)
	var view_world := Rect2(main.camera.position - half_view_world, half_view_world * 2.0)
	check_true(field_bounds.encloses(view_world), "на минимальном масштабе видимая область не выходит за оформленный фон")
	check_true(field_bounds.encloses(bounds), "оформленный фон охватывает всё игровое поле 70 × 70")
	main._process(0.0)
	check_eq(main.hud.zoom_label.text, "0,18×", "HUD показывает минимальный масштаб")

	for index in range(80):
		main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 360)))
	check_approx(main.camera.zoom.x, main.camera.max_zoom, 0.0001, "колесо вверх упирается в максимальный масштаб")
	main._process(0.0)
	check_eq(main.hud.zoom_label.text, "2,2×", "HUD показывает максимальный масштаб")


func test_10_drag_pan_and_click_threshold():
	await _reset_scene()
	_reset_camera(1.0)
	main.camera.pan_by_screen_delta(Vector2(-100, 0))
	check_vec(main.camera.position, Vector2(100, 0), 0.01, "потянули карту влево на 100 px — камера ушла вправо")
	main.camera.pan_by_screen_delta(Vector2(0, -50))
	check_vec(main.camera.position, Vector2(100, 50), 0.01, "потянули карту вверх на 50 px — камера ушла вниз")
	main.camera.position = Vector2(99999, 99999)
	main.camera.clamp_to_bounds()
	check_vec(main.camera.position, Vector2(5760, 2840), 0.01, "камера не уходит за правый нижний край оформленного поля")
	main.camera.position = Vector2(-99999, -99999)
	main.camera.clamp_to_bounds()
	check_vec(main.camera.position, Vector2(-5760, -2840), 0.01, "камера не уходит за левый верхний край оформленного поля")

	_reset_camera(1.0)
	main._deselect_all()
	_click_records.clear()
	var collector := func(pos: Vector2) -> void: _click_records.append(pos)
	main.camera.camera_clicked.connect(collector)

	var press := _mouse_button(MOUSE_BUTTON_LEFT, true, Vector2(500, 400))
	main.camera._unhandled_input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(530, 400)
	motion.relative = Vector2(30, 0)
	main.camera._unhandled_input(motion)
	check_vec(main.camera.position, Vector2(-30, 0), 0.01, "перетаскивание вправо на 30 px сдвигает камеру влево на 30")
	var motion2 := InputEventMouseMotion.new()
	motion2.position = Vector2(560, 430)
	motion2.relative = Vector2(30, 30)
	main.camera._unhandled_input(motion2)
	check_vec(main.camera.position, Vector2(-60, -30), 0.01, "второй шаг перетаскивания")
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, false, Vector2(560, 430)))
	check_eq(_click_records.size(), 0, "после перетаскивания клик не засчитывается")
	check_eq(main.selected_cell, GridMath.INVALID_CELL, "перетаскивание не меняет выбранную клетку")

	# Дрожание мыши меньше порога 6 px — это клик по свободной клетке 39:35.
	_reset_camera(1.0)
	var click_cell := Vector2i(39, 35)
	var click_pos: Vector2 = _screen_for_cell(click_cell)
	check_true(not main.hud.is_pointer_over_ui(click_pos), "точка клика не перекрыта HUD")
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, true, click_pos))
	var jitter := InputEventMouseMotion.new()
	jitter.position = click_pos + Vector2(2, 1)
	jitter.relative = Vector2(2, 1)
	main.camera._unhandled_input(jitter)
	check_approx(main.camera.position.x, 0.0, 0.001, "дрожание меньше 6 px не двигает камеру")
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_LEFT, false, click_pos + Vector2(2, 1)))
	check_eq(_click_records.size(), 1, "короткий клик с дрожанием засчитан один раз")
	check_eq(main.selected_cell, click_cell, "короткий клик выбрал свободную клетку 39:35")

	# Перетаскивание правой кнопкой сдвигает карту и не выбирает клетку.
	_reset_camera(1.0)
	main._deselect_all()
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_RIGHT, true, Vector2(600, 400)))
	var right_motion := InputEventMouseMotion.new()
	right_motion.position = Vector2(630, 400)
	right_motion.relative = Vector2(30, 0)
	main.camera._unhandled_input(right_motion)
	check_vec(main.camera.position, Vector2(-30, 0), 0.01, "перетаскивание правой кнопкой сдвигает камеру")
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_RIGHT, false, Vector2(630, 400)))
	check_eq(_click_records.size(), 1, "правая кнопка не создаёт клик выбора клетки")
	check_eq(main.selected_cell, GridMath.INVALID_CELL, "правая кнопка не выбирает клетку")
	main.camera.camera_clicked.disconnect(collector)


func test_11_wasd_and_arrows_move_camera():
	await _reset_scene()
	var mapping_cases := [
		["camera_right", KEY_D], ["camera_right", KEY_RIGHT],
		["camera_left", KEY_A], ["camera_left", KEY_LEFT],
		["camera_down", KEY_S], ["camera_down", KEY_DOWN],
		["camera_up", KEY_W], ["camera_up", KEY_UP],
	]
	for mapping_case in mapping_cases:
		var mapped := false
		for input_event in InputMap.action_get_events(mapping_case[0]):
			if input_event is InputEventKey and (input_event as InputEventKey).physical_keycode == mapping_case[1]:
				mapped = true
				break
		check_true(mapped, "действие %s привязано к физической клавише %s" % [mapping_case[0], OS.get_keycode_string(mapping_case[1])])

	var key_cases := [
		["camera_right", Vector2(64, 0), "D / вправо"],
		["camera_left", Vector2(-64, 0), "A / влево"],
		["camera_down", Vector2(0, 64), "S / вниз"],
		["camera_up", Vector2(0, -64), "W / вверх"],
	]
	for key_case in key_cases:
		_reset_camera(1.0)
		var action_name: String = key_case[0]
		var expected_delta: Vector2 = key_case[1]
		Input.action_press(action_name)
		check_true(Input.is_action_pressed(action_name), "действие %s нажато" % key_case[2])
		var before: Vector2 = main.camera.position
		main.camera._process(0.1)
		var moved: Vector2 = main.camera.position - before
		check_vec(moved, expected_delta, 0.5, "клавиша %s двигает камеру за 0,1 с" % key_case[2])
		Input.action_release(action_name)
		check_true(not Input.is_action_pressed(action_name), "действие %s отпущено" % key_case[2])
		var after_release: Vector2 = main.camera.position
		main.camera._process(0.1)
		check_vec(main.camera.position, after_release, 0.001, "после отпускания %s камера стоит" % key_case[2])

	_reset_camera(1.0)
	Input.action_press("camera_up")
	Input.action_press("camera_right")
	main.camera._process(0.1)
	check_approx(main.camera.position.length(), 64.0, 0.5, "диагональ не быстрее одиночного направления")
	check_approx(main.camera.position.x, -main.camera.position.y, 0.001, "диагональное движение симметрично")
	Input.action_release("camera_up")
	Input.action_release("camera_right")
	_reset_camera(0.62)


func test_12_army_panel_and_training():
	await _reset_scene()
	var hud = main.hud
	var state: VillageState = main.state

	# Без армии кнопка «В бой» не уводит в бой, а подсказывает, что делать.
	main._on_hud_action(&"start_battle", null)
	check_eq(hud._message_label.text, "Сначала наймите воинов в разделе «Армия»", "«В бой» без армии показывает подсказку")
	check_true(main != null and is_instance_valid(main) and main.state == state, "сцена деревни не сменилась без армии")

	# «Армия» открывает панель найма; без Бара найм недоступен с понятной причиной.
	hud._army_button.pressed.emit()
	await _frames(2)
	check_true(hud.army_panel.visible, "кнопка «Армия» открыла окно найма")
	check_eq(hud.army_panel._slots_label.text, "Мест: 0 / 0", "без Бара мест в армии нет")
	check_true(hud.army_panel.find_child("ArmyCard_kirill", true, false) != null, "в окне есть карточка Кирилла")
	check_true(hud.army_panel.find_child("ArmyCard_egor", true, false) != null, "в окне есть карточка Егора")
	check_true(hud.army_panel.find_child("ArmyCard_lev", true, false) != null, "в окне есть карточка Льва")
	var kirill_card: Dictionary = hud.army_panel._cards["kirill"]
	var egor_card: Dictionary = hud.army_panel._cards["egor"]
	var lev_card: Dictionary = hud.army_panel._cards["lev"]
	check_eq((kirill_card["status"] as Label).text, "Сначала постройте Бар", "Кириллу нужен Бар")
	check_true((kirill_card["button"] as Button).disabled, "без Бара кнопка найма Кирилла недоступна")
	check_eq((lev_card["status"] as Label).text, "Нужна Пивоварня 2", "Льву нужна Пивоварня 2")
	check_true((lev_card["button"] as Button).disabled, "Льва нельзя нанять на Пивоварне 1")
	check_eq((kirill_card["count"] as Label).text, "В армии: 0", "в армии пока никого")
	var card_texts: Array[String] = []
	for label_node in hud.army_panel.find_children("*", "Label", true, false):
		card_texts.append((label_node as Label).text)
	check_true(card_texts.has("Кирилл") and card_texts.has("Егор") and card_texts.has("Лев"), "в окне названы все три воина")
	check_true(
		card_texts.has(str(state.balance["fighters"]["kirill"]["role"]))
		and card_texts.has(str(state.balance["fighters"]["egor"]["role"]))
		and card_texts.has(str(state.balance["fighters"]["lev"]["role"])),
		"роли воинов взяты из JSON"
	)

	# Строим Бар и выдаём ресурсы — кнопки найма оживают.
	state.resources = {"melnik": 10000, "badlight": 10000}
	var bar := state.place_building("bar", Vector2i(5, 5))
	check_true(bool(bar["ok"]), "Бар построен для проверки найма")
	main._after_state_changed()
	await _frames(1)
	check_eq(hud.army_panel._slots_label.text, "Мест: 0 / 30", "Бар ур. 1 даёт 30 мест")
	check_true(not (kirill_card["button"] as Button).disabled, "после постройки Бара Кирилла можно нанять")
	check_eq((kirill_card["status"] as Label).text, "Готов к найму", "Кирилл готов к найму")
	check_true(not (egor_card["button"] as Button).disabled, "Егор тоже доступен")
	check_true((lev_card["button"] as Button).disabled, "Лев по-прежнему закрыт на Пивоварне 1")

	var melnik_before := int(state.resources["melnik"])
	(kirill_card["button"] as Button).pressed.emit()
	await _frames(1)
	check_eq(int(state.army["kirill"]), 1, "кнопка «Нанять» добавила Кирилла в армию")
	check_eq(int(state.resources["melnik"]), melnik_before - 80, "найм списал 80 Мельника")
	check_eq((kirill_card["count"] as Label).text, "В армии: 1", "счётчик в карточке обновился")
	check_eq(hud.army_panel._slots_label.text, "Мест: 5 / 30", "занято 5 мест")
	check_eq(hud._message_label.text, "Нанят: Кирилл", "сообщение о найме")
	check_true(FileAccess.file_exists(SaveStore.absolute_path(DEFAULT_SAVE)), "найм сразу сохранён в файл")
	(egor_card["button"] as Button).pressed.emit()
	await _frames(1)
	check_eq(int(state.army["egor"]), 1, "нанят и Егор")
	check_eq(hud.army_panel._slots_label.text, "Мест: 9 / 30", "занято 5 + 4 = 9 мест")
	check_eq(state.army_slots_used(), 9, "модель считает те же 9 мест")

	# Закрытие: крестик, Esc, повторная кнопка, открытие каталога.
	var close_button := hud.army_panel.find_child("CloseArmy", true, false) as Button
	check_true(close_button != null, "у окна армии есть крестик")
	if close_button != null:
		close_button.pressed.emit()
		await _frames(1)
	check_true(not hud.army_panel.visible, "крестик закрывает окно армии")
	hud._army_button.pressed.emit()
	await _frames(1)
	check_true(hud.army_panel.visible, "окно армии открылось снова")
	_send_escape()
	check_true(not hud.army_panel.visible, "Esc закрывает окно армии")
	check_true(main.get_mode_name() == "normal", "Esc не меняет обычный режим")
	hud._army_button.pressed.emit()
	await _frames(1)
	hud._army_button.pressed.emit()
	await _frames(1)
	check_true(not hud.army_panel.visible, "повторное нажатие «Армия» сворачивает окно")

	# Каталог и окно армии не открываются одновременно.
	hud._build_button.pressed.emit()
	await _frames(1)
	check_true(hud.catalogue.visible, "каталог открыт")
	hud._army_button.pressed.emit()
	await _frames(1)
	check_true(hud.army_panel.visible and not hud.catalogue.visible, "«Армия» закрывает каталог и открывает найм")
	hud._build_button.pressed.emit()
	await _frames(1)
	check_true(hud.catalogue.visible and not hud.army_panel.visible, "«Строить» закрывает окно армии и открывает каталог")
	_send_escape()
	check_true(not hud.catalogue.visible, "Esc закрыл каталог")

	# Профиль и окно армии тоже взаимоисключающие.
	hud._army_button.pressed.emit()
	await _frames(1)
	hud.profile_button.pressed.emit()
	await _frames(1)
	check_true(hud.profile_panel.visible and not hud.army_panel.visible, "профиль закрывает окно армии")
	hud.profile_button.pressed.emit()
	await _frames(1)
	check_true(not hud.profile_panel.visible, "профиль свёрнут")


func test_13_debug_key_p_grants_resources():
	await _reset_scene()
	var hud = main.hud
	var state: VillageState = main.state
	check_eq(state.resources, {"melnik": 500, "badlight": 250}, "до нажатия P стартовые ресурсы")

	# P — временная кнопка для проверки: +500 Мельника и +500 Бадлайта.
	main._unhandled_input(_key_pressed(KEY_P))
	check_eq(state.resources, {"melnik": 1000, "badlight": 750}, "P добавил 500 Мельника и 500 Бадлайта")
	check_eq(hud._message_label.text, "Добавлено: +500 Мельника · +500 Бадлайта", "HUD сообщил о добавлении")
	check_eq(hud._resource_value_labels["melnik"].text, "1 000", "плашка Мельника обновилась")
	check_true(FileAccess.file_exists(SaveStore.absolute_path(DEFAULT_SAVE)), "добавление сразу сохранено в файл")
	var saved := SaveStore.read_json(DEFAULT_SAVE)
	check_true(bool(saved["ok"]), "сохранение после P читается")
	if bool(saved["ok"]):
		check_eq(int(saved["data"]["resources"]["melnik"]), 1000, "в файле 1000 Мельника")
		check_eq(int(saved["data"]["resources"]["badlight"]), 750, "в файле 750 Бадлайта")

	# Вместимость 1000 на старте: второе нажатие добавляет только свободные 250 Бадлайта.
	main._unhandled_input(_key_pressed(KEY_P))
	check_eq(state.resources, {"melnik": 1000, "badlight": 1000}, "при полном хранилище ресурс не превышает вместимость")
	check_eq(hud._message_label.text, "Добавлено: +250 Бадлайта", "сообщение показывает только добавленную часть")

	# Когда хранилища полны, P ничего не меняет и объясняет причину.
	main._unhandled_input(_key_pressed(KEY_P))
	check_eq(state.resources, {"melnik": 1000, "badlight": 1000}, "при полных хранилищах запас не меняется")
	check_eq(hud._message_label.text, "Хранилища полны: добавлять некуда", "причина отказа при полном хранилище")

	# Отпускание клавиши и автоповтор ничего не добавляют.
	var release := _key_pressed(KEY_P)
	release.pressed = false
	main._unhandled_input(release)
	var echo := _key_pressed(KEY_P)
	echo.echo = true
	main._unhandled_input(echo)
	check_eq(state.resources, {"melnik": 1000, "badlight": 1000}, "отпускание и автоповтор P ничего не добавили")
	check_true(hud._message_label.text == "Хранилища полны: добавлять некуда", "отпускание и автоповтор не меняют сообщение")

	# Клавиша работает и в режиме постройки, обновляя интерфейс и не сбивая режим.
	await _reset_scene()
	hud = main.hud
	state = main.state
	hud._build_button.pressed.emit()
	await _frames(1)
	hud.catalogue._cards["badlight_well"].chosen.emit("badlight_well")
	await _frames(1)
	check_eq(main.get_mode_name(), "build", "включён режим постройки")
	main._unhandled_input(_key_pressed(KEY_P))
	check_eq(state.resources, {"melnik": 1000, "badlight": 750}, "P работает и в режиме постройки")
	check_eq(main.get_mode_name(), "build", "P не отменяет режим постройки")
	check_true(hud.catalogue._cards["badlight_well"]._available, "карточка каталога обновилась после добавления ресурсов")
	check_true(hud.profile_panel.find_children("*", "Label", true, false).any(
		func(node: Node) -> bool: return (node as Label).text.contains("P — временно добавить 500 Мельника и 500 Бадлайта")
	), "в профиле есть подсказка о временной клавише P")


func test_14_brewery_sprite_on_map_four_by_four_click_and_y_sort():
	await _reset_scene()
	_reset_camera(0.62)
	var state: VillageState = main.state
	var brewery: Dictionary = state.brewery()
	var brewery_id := int(brewery["id"])
	var footprint := BuildingRules.footprint(state.balance, "brewery")
	check_eq(footprint, Vector2i(4, 4), "логический след Пивоварни — 4 × 4 клетки")
	var view: Node2D = main.buildings.view_for(brewery_id)
	check_true(view != null, "на карте есть вид Пивоварни")
	if view == null:
		return
	var visual: Node2D = view.get("_brewery_visual")
	check_true(visual != null, "вид Пивоварни содержит сцену Brewery")
	if visual == null:
		return
	check_eq(str(visual.name), "Brewery", "используется сцена Brewery")
	check_true(visual.y_sort_enabled, "у сцены Brewery включена Y-сортировка")
	var sprite: Sprite2D = visual.get_node_or_null("Sprite2D") as Sprite2D
	check_true(sprite != null, "в Brewery есть Sprite2D")
	if sprite != null:
		check_true(sprite.texture != null, "Sprite2D использует импортированный brewery_lvl1.png")
		if sprite.texture != null:
			check_eq(sprite.texture.get_size(), Vector2(512.0, 512.0), "текстура спрайта высокого разрешения 512 × 512")
		var anchor_px: Vector2 = visual.get_meta("base_anchor_px", Vector2.ZERO)
		check_vec(
			sprite.get_rect().position + anchor_px, Vector2.ZERO, 0.01,
			"центр основания спрайта совпадает с опорной точкой Brewery"
		)
	check_vec(visual.position, view.get("_c"), 0.01, "Brewery стоит в центре основания следа")
	var origin: Vector2i = brewery["origin"]
	var footprint_center := IsoMath.flat_to_world(
		Vector2(float(origin.x) + 1.5, float(origin.y) + 1.5), main.grid_size, main.tile_size
	)
	check_vec(
		view.position + visual.position, footprint_center, 0.01,
		"центр основания Brewery совпадает с центром следа 4 × 4"
	)
	check_true(main.buildings.y_sort_enabled, "слой построек сортирует здания по Y")
	check_true(view.position.y > visual.position.y, "сортировка вида идёт по нижнему краю следа, а не по центру основания")
	check_eq(str((view.get_parent() as Node).name), "Buildings", "Brewery встроена в Y-сортируемый слой построек")

	# Все 16 клеток следа принадлежат Пивоварне и кликом выбирают именно её.
	var click_cells := 0
	for dy in range(footprint.y):
		for dx in range(footprint.x):
			var cell := origin + Vector2i(dx, dy)
			check_eq(int(state.building_at(cell).get("id", -1)), brewery_id, "клетка %s принадлежит Пивоварне" % str(cell))
			var screen_pos := _screen_for_cell(cell)
			_move_pointer(screen_pos)
			_click_screen(screen_pos)
			await _frames(1)
			if main.selected_building_id == brewery_id:
				click_cells += 1
	check_eq(click_cells, 16, "клик по центру каждой из 16 клеток выбирает Пивоварню")
	check_true(main.hud.inspector.visible, "после клика по Пивоварне открыт инспектор")


func test_15_plaza_circle_toggle_and_roads():
	GameData.plaza_circle_enabled = true
	await _reset_scene()
	_reset_camera(0.62)
	var state: VillageState = main.state
	var brewery_id := int(state.brewery()["id"])
	check_true(main.plaza_circle_enabled, "круг площади включён по умолчанию")
	check_true(bool(main.decor.get("circle_enabled")), "слой декора рисует круг")
	check_true((main.roads.primary_cells as Dictionary).has(Vector2i(34, 34)), "центр круга входит в дорожную сеть")
	check_eq(main.roads.connection_for(brewery_id), [], "Пивоварня на круге не требует отдельной дорожки")
	check_true(main.hud._plaza_circle_button != null, "в HUD есть кнопка круга площади")
	if main.hud._plaza_circle_button != null:
		check_true(main.hud._plaza_circle_button.text.contains("вкл"), "кнопка показывает, что круг включён")
		check_true(main.hud.is_pointer_over_ui(main.hud._plaza_circle_button.get_global_rect().get_center()), "кнопка перехватывает мышь над картой")
		main.hud._plaza_circle_button.pressed.emit()
		await _frames(1)
		check_true(not main.plaza_circle_enabled, "кнопка выключила круг")
		check_true(not bool(main.decor.get("circle_enabled")), "слой декора скрыл круг")
		check_true(not GameData.plaza_circle_enabled, "состояние круга сохранено для боя и матча")
		check_true(main.hud._plaza_circle_button.text.contains("выкл"), "кнопка показывает, что круг выключен")
		check_true(main.hud._message_label.text == "Круг площади выключен", "HUD сообщает о выключении круга")
		check_true(not (main.roads.primary_cells as Dictionary).has(Vector2i(34, 34)), "центр без круга исключён из сети")
		check_true((main.roads.primary_cells as Dictionary).has(Vector2i(34, 20)), "авеню остаются частью сети")
		check_true(bool(main.roads.is_building_connected(brewery_id)), "Пивоварня подключена к авеню")
		check_true(not main.roads.connection_for(brewery_id).is_empty(), "у Пивоварни появился маршрут")
		check_eq(state.buildings.size(), 1, "переключение круга не меняет постройки")
		main.hud._plaza_circle_button.pressed.emit()
		await _frames(1)
		check_true(main.plaza_circle_enabled, "повторное нажатие включает круг")
		check_true(bool(main.decor.get("circle_enabled")), "круг снова виден")
		check_true(GameData.plaza_circle_enabled, "состояние круга снова включено")
		check_true((main.roads.primary_cells as Dictionary).has(Vector2i(34, 34)), "центр снова входит в сеть")
		check_eq(main.roads.connection_for(brewery_id), [], "отдельный маршрут Пивоварни снова не нужен")
	main.hud.set_plaza_circle_enabled(true)
	GameData.plaza_circle_enabled = true


func _prepare_layout_village() -> Dictionary:
	## Тестовая деревня для Layout Manager: все постройки рядом с центром,
	## чтобы кнопки, панель, палитра и карта были видны при масштабе 0,62.
	await _reset_scene()
	_reset_camera(0.62)
	main._debug_grant_resources()
	main._debug_grant_resources()
	var state: VillageState = main.state
	var specs := [
		["bar", Vector2i(26, 26)],
		["cannon", Vector2i(29, 33)],
		["wall", Vector2i(31, 33)],
		["wall", Vector2i(31, 34)],
	]
	for spec in specs:
		var kind := str(spec[0])
		var origin: Vector2i = spec[1]
		check_true(bool(state.check_new_build(kind, origin)["ok"]), "место для %s свободно" % kind)
		var result := state.place_building(kind, origin)
		check_true(bool(result["ok"]), "%s построен для теста Layout Manager" % kind)
	main._after_state_changed()
	var cannon: Dictionary = {}
	var walls: Array[Dictionary] = []
	for building in state.buildings:
		if str(building["kind"]) == "cannon":
			cannon = building
		elif str(building["kind"]) == "wall":
			walls.append(building)
	return {
		"state": state,
		"brewery": state.brewery(),
		"cannon": cannon,
		"walls": walls,
	}


func test_16_layout_manager_button_erase_walls_scout_photo_and_save():
	var fixture := await _prepare_layout_village()
	var state: VillageState = fixture["state"] as VillageState
	var brewery: Dictionary = fixture["brewery"] as Dictionary
	var cannon: Dictionary = fixture["cannon"] as Dictionary
	var wall: Dictionary = (fixture["walls"] as Array)[0] as Dictionary
	var original_dict := state.to_dict().duplicate(true)
	var original_state_ref := state
	var brewery_id := int(brewery["id"])
	var brewery_origin: Vector2i = brewery["origin"]
	var wall_id := int(wall["id"])
	var wall_origin: Vector2i = wall["origin"]
	var cannon_id := int(cannon["id"])
	var hud = main.hud

	check_true(hud._layout_button != null, "в HUD есть отдельная кнопка Layout")
	check_eq(hud._layout_button.text, "Layout", "кнопка Layout подписана")
	check_true(hud._layout_button.visible, "кнопка Layout видна в обычной деревне")
	var layout_button_rect: Rect2 = hud._layout_button.get_global_rect()
	check_true(layout_button_rect.size.x <= 120.0 and layout_button_rect.size.y <= 40.0, "кнопка Layout небольшая")
	check_true(hud.is_pointer_over_ui(layout_button_rect.get_center()), "кнопка Layout перехватывает мышь")
	check_true(hud._layout_button.pressed.is_connected(hud._on_layout_button_pressed), "кнопка Layout подключена к открытию редактора")
	hud._layout_button.pressed.emit()
	await _frames(1)

	check_true(main.layout.active, "нажатие кнопки открыло Layout Manager")
	check_eq(main.get_mode_name(), "layout", "главная сцена сообщает режим layout")
	check_true(main.state == main.layout.draft, "главная сцена редактирует черновик")
	check_true(main.state != VillageService.state, "основная деревня не подменена черновиком")
	check_true(main.state != original_state_ref, "главная сцена больше не указывает на исходную деревню")
	check_eq(VillageService.state.to_dict(), original_dict, "основная деревня и её автосохранение не изменились до сохранения")
	var panel = hud.layout_panel
	check_true(hud._layout_active, "HUD знает об активном Layout Manager")
	check_true(panel.visible and panel.side_panel.visible, "боковая панель Layout Manager показана")
	check_true(not panel.palette_panel.visible, "пустая палитра скрыта")
	check_true(not hud._layout_button.visible, "кнопка Layout скрыта внутри режима")
	check_true(not hud.profile_button.visible, "кнопка профиля скрыта внутри режима")
	check_true(not hud._resources_row.visible, "обычные плашки ресурсов скрыты")
	check_true(not hud._action_bar.visible, "обычная панель действий скрыта")
	check_true(not hud._info_panel.visible, "карточка клетки скрыта")
	check_true(hud._root.visible, "HudRoot остаётся видимым без фоторежима")
	check_true(hud.is_pointer_over_ui(panel.side_panel.get_global_rect().get_center()), "боковая панель перехватывает мышь")
	check_true(not hud.is_pointer_over_ui(Vector2(540, 300)), "скрытые обычные панели не мешают кликам по карте")
	var reference_buttons := {
		&"layout_erase": "Стереть: выкл",
		&"layout_remove_all": "Убрать всё",
		&"layout_move_all": "Переместить всё",
		&"layout_walls": "Скрыть стены",
		&"layout_scout": "Разведка: выкл",
		&"layout_photo": "Фоторежим",
		&"layout_save": "Сохранить",
		&"layout_cancel": "Отмена",
	}
	for action in reference_buttons.keys():
		check_true(panel._buttons.has(action), "в панели есть кнопка %s" % str(action))
		if panel._buttons.has(action):
			check_eq((panel._buttons[action] as Button).text, reference_buttons[action], "подпись кнопки %s" % str(action))

	# --- Перенос Пивоварни кликом: взять и поставить в свободное место ---
	_click_cell(brewery_origin)
	check_eq(main.layout.pickup_id, brewery_id, "клик по Пивоварне взял её для переноса")
	check_true(not main.buildings.view_for(brewery_id).visible, "переносимая Пивоварня временно скрыта")
	check_true(panel._status_label.text.contains("Перенос постройки"), "панель подсказывает следующий клик")
	var brewery_target := Vector2i(25, 30)
	_click_cell(brewery_target + Vector2i(2, 2))
	check_eq(main.layout.pickup_id, -1, "второй клик завершил перенос")
	check_eq(main.layout.draft.building_by_id(brewery_id)["origin"], brewery_target, "Пивоварня стоит на новом месте в черновике")
	check_true(main.buildings.view_for(brewery_id).visible, "Пивоварня снова видна после переноса")
	check_true(hud._message_label.text.contains("Постройка перенесена"), "HUD сообщает о переносе")
	check_eq(original_state_ref.building_by_id(brewery_id)["origin"], brewery_origin, "исходная Пивоварня всё ещё на старом месте")

	# --- Стереть стену в палитру и вернуть её оттуда ---
	var erase_button: Button = panel._buttons[&"layout_erase"] as Button
	erase_button.pressed.emit()
	check_true(main.layout.erase_enabled, "кнопка включила стирание")
	check_eq(erase_button.text, "Стереть: вкл", "кнопка показывает включённое стирание")
	_click_cell(wall_origin)
	check_eq(main.layout.inventory_count(), 1, "стена снята в палитру")
	check_true(main.layout.draft.building_by_id(wall_id).is_empty(), "снятая стена исчезла с поля")
	check_true(panel.palette_panel.visible, "палитра показалась после снятия стены")
	check_eq(panel._palette_grid.get_child_count(), 1, "в палитре одна группа — стена")
	check_true(hud._message_label.text.contains("Снято в палитру"), "HUD сообщает о снятии в палитру")
	(panel._palette_grid.get_child(0) as Button).pressed.emit()
	await _frames(1)
	check_eq(main.layout.place_key, "wall@1", "кнопка палитры выбрала стену первого уровня")
	check_true(not main.layout.erase_enabled, "выбор из палитры выключил стирание")
	check_true(panel.palette_panel.visible, "палитра ещё показывает выбранную стену")
	_click_cell(wall_origin)
	check_eq(main.layout.inventory_count(), 0, "стена возвращена из палитры на поле")
	check_true(not main.layout.draft.building_by_id(wall_id).is_empty(), "стена снова стоит в черновике")
	check_eq(main.layout.draft.building_by_id(wall_id)["origin"], wall_origin, "стена вернулась на прежнее место")
	check_true(not panel.palette_panel.visible, "опустевшая палитра скрылась")

	# --- Стены, разведка и фоторежим ---
	var wall_view: Node2D = main.buildings.view_for(wall_id)
	var cannon_view: Node2D = main.buildings.view_for(cannon_id)
	var brewery_view: Node2D = main.buildings.view_for(brewery_id)
	panel._buttons[&"layout_walls"].pressed.emit()
	check_true(not main.layout.walls_visible, "стены скрыты для обзора")
	check_true(not wall_view.visible, "скрытая стена не рисуется")
	check_eq((panel._buttons[&"layout_walls"] as Button).text, "Показать стены", "кнопка предлагает показать стены")
	panel._buttons[&"layout_move_all"].pressed.emit()
	check_true(main.layout.move_all_active, "массовый перенос можно готовить при скрытых стенах")
	_click_cell(wall_origin)
	check_eq(main.layout.move_all_anchor_id, -1, "скрытая стена не выбирается опорой массового переноса")
	check_true(hud._message_label.text.contains("Эта стена скрыта"), "HUD объясняет, что стена скрыта")
	_send_escape()
	check_true(not main.layout.move_all_active and main.layout.active, "Esc отменяет только подготовленный массовый перенос")
	panel._buttons[&"layout_walls"].pressed.emit()
	check_true(main.layout.walls_visible and wall_view.visible, "стены возвращены на экран")
	panel._buttons[&"layout_scout"].pressed.emit()
	check_true(main.layout.scout_view, "разведка включена")
	check_true(wall_view.visible and cannon_view.visible, "в разведке видны стена и пушка")
	check_true(not brewery_view.visible, "в разведке Пивоварня скрыта")
	check_true(not main.decor.visible and not main.roads.visible, "в разведке скрыты декор и дорожки")
	check_true(erase_button.disabled, "в разведке стирание недоступно")
	panel._buttons[&"layout_scout"].pressed.emit()
	check_true(not main.layout.scout_view, "разведка выключена")
	check_true(brewery_view.visible and main.decor.visible and main.roads.visible, "обычный вид восстановлен")
	panel._buttons[&"layout_photo"].pressed.emit()
	check_true(main.layout.photo_mode, "фоторежим включён")
	check_true(not hud._root.visible, "фоторежим скрывает весь обычный и layout-интерфейс")
	check_true(hud._layout_photo_exit_button.visible, "в фоторежиме остаётся кнопка выхода")
	check_true(hud.is_pointer_over_ui(hud._layout_photo_exit_button.get_global_rect().get_center()), "кнопка выхода из фоторежима перехватывает мышь")
	check_true(not hud.is_pointer_over_ui(Vector2(640, 300)), "скрытый HUD не мешает фоторежиму")
	_click_cell(wall_origin)
	check_eq(main.layout.pickup_id, -1, "клик по карте в фоторежиме не начинает перенос")
	hud._layout_photo_exit_button.pressed.emit()
	check_true(not main.layout.photo_mode and layout_ui_restored(hud), "кнопка выхода возвращает интерфейс Layout Manager")
	check_true(main.layout.active, "выход из фоторежима не закрывает Layout Manager")
	panel._buttons[&"layout_photo"].pressed.emit()
	_send_escape()
	check_true(not main.layout.photo_mode, "Esc выходит из фоторежима")
	check_true(main.layout.active and hud._root.visible, "Esc в фоторежиме не закрывает редактор")

	# --- Сохранение: черновик становится деревней и пишется в файл ---
	panel._buttons[&"layout_save"].pressed.emit()
	await _frames(1)
	check_true(not main.layout.active, "после сохранения редактор закрыт")
	check_true(main.state == VillageService.state, "главная сцена снова работает с деревней сервиса")
	check_true(main.state != original_state_ref, "сохранение создало новое состояние деревни")
	check_eq(int(VillageService.state.building_by_id(brewery_id).get("id", -1)), brewery_id, "id Пивоварни сохранён в деревне")
	check_eq(VillageService.state.building_by_id(brewery_id)["origin"], brewery_target, "Пивоварня сохранена на новом месте")
	check_eq(int(VillageService.state.building_by_id(wall_id).get("level", 0)), int(wall["level"]), "уровень стены сохранён")
	check_eq(main.get_mode_name(), "normal", "после сохранения снова обычный режим")
	check_true(not hud._layout_active, "HUD вышел из режима Layout")
	check_true(not panel.visible and not panel.side_panel.visible, "панель Layout скрыта")
	check_true(hud._layout_button.visible, "кнопка Layout снова доступна")
	check_true(hud.profile_button.visible and hud._resources_row.visible and hud._action_bar.visible, "обычный HUD восстановлен")
	check_true(hud._info_panel.visible and hud._root.visible, "карточка клетки и HudRoot видимы")
	check_true(main.decor.visible and main.roads.visible, "декор и дорожки снова видны")
	check_true(main.buildings._hidden_ids.is_empty(), "после выхода из редактора нет временно скрытых построек")
	for building in VillageService.state.buildings:
		var id := int(building["id"])
		check_true(main.buildings.view_for(id) != null and main.buildings.view_for(id).visible, "постройка %d видна после сохранения" % id)
	check_true(hud._message_label.text.contains("Layout сохранён"), "HUD подтверждает сохранение layout")
	var saved_file := SaveStore.read_json(VillageService.save_path)
	check_true(bool(saved_file["ok"]), "файл сохранения читается после layout")
	if bool(saved_file["ok"]):
		var saved_brewery: Dictionary = {}
		for raw_building in (saved_file["data"].get("buildings", []) as Array):
			var saved_building: Dictionary = raw_building as Dictionary
			if int(saved_building.get("id", -1)) == brewery_id:
				saved_brewery = saved_building
		var saved_origin: Array = saved_brewery.get("origin", []) as Array
		check_eq(saved_origin.size(), 2, "в файле у Пивоварни две координаты")
		if saved_origin.size() == 2:
			check_eq(int(saved_origin[0]), brewery_target.x, "новая координата X записана в файл")
			check_eq(int(saved_origin[1]), brewery_target.y, "новая координата Y записана в файл")


func test_17_layout_manager_move_all_remove_all_palette_validation_and_cancel():
	var fixture := await _prepare_layout_village()
	var state: VillageState = fixture["state"] as VillageState
	var cannon: Dictionary = fixture["cannon"] as Dictionary
	var originals := {}
	for building in state.buildings:
		originals[int(building["id"])] = (building["origin"] as Vector2i)
	var original_count := state.buildings.size()
	var original_dict := state.to_dict().duplicate(true)
	var original_state_ref := state
	var hud = main.hud
	hud._layout_button.pressed.emit()
	await _frames(1)
	check_true(main.layout.active, "редактор открыт для массовых операций")
	var panel = hud.layout_panel

	# --- «Переместить всё»: опорная постройка и общий сдвиг на 2 клетки вправо ---
	panel._buttons[&"layout_move_all"].pressed.emit()
	check_true(main.layout.move_all_active, "режим «Переместить всё» включён")
	var cannon_id := int(cannon["id"])
	var cannon_origin: Vector2i = cannon["origin"]
	_click_cell(cannon_origin)
	check_eq(main.layout.move_all_anchor_id, cannon_id, "опорой выбрана пушка")
	check_true(panel._status_label.text.contains("Теперь кликните новое место"), "панель просит указать новое место опоры")
	var shift := Vector2i(2, 0)
	var cannon_footprint: Vector2i = main.layout.draft.footprint_of(cannon)
	_click_cell(cannon_origin + shift + cannon_footprint / 2)
	check_true(not main.layout.move_all_active, "второй клик завершил массовый перенос")
	for building in main.layout.draft.buildings:
		var id := int(building["id"])
		check_eq(building["origin"], (originals[id] as Vector2i) + shift, "постройка %d сдвинулась вместе со всей базой" % id)
	check_true(hud._message_label.text.contains("Вся база сдвинута"), "HUD сообщает о массовом сдвиге")
	check_true(main.state == main.layout.draft, "после сдвига главная сцена всё ещё в черновике")
	check_eq(original_state_ref.to_dict(), original_dict, "массовый сдвиг не изменил основную деревню")

	# --- «Убрать всё» и палитра ---
	var placed_before_removing: int = main.layout.placed_count()
	check_eq(placed_before_removing, original_count, "перед «Убрать всё» на поле все постройки")
	panel._buttons[&"layout_remove_all"].pressed.emit()
	check_eq(main.layout.placed_count(), 0, "«Убрать всё» очистило поле")
	check_eq(main.layout.inventory_count(), original_count, "все постройки оказались в палитре")
	check_true(panel.palette_panel.visible, "палитра показана после «Убрать всё»")
	check_true((panel._buttons[&"layout_remove_all"] as Button).disabled, "при пустом поле «Убрать всё» недоступно")
	check_true(hud._message_label.text.contains("Все постройки сняты в палитру"), "HUD сообщает о переносе всех построек в палитру")
	var palette_groups: Array = main.layout.inventory_groups()
	check_eq(panel._palette_grid.get_child_count(), palette_groups.size(), "палитра показывает все группы снятых построек")
	var grouped_count := 0
	for group in palette_groups:
		grouped_count += int(group["count"])
	check_eq(grouped_count, original_count, "группы палитры покрывают все снятые постройки")
	var first_group: Dictionary = palette_groups[0] as Dictionary
	(panel._palette_grid.get_child(0) as Button).pressed.emit()
	await _frames(1)
	check_eq(main.layout.place_key, str(first_group["key"]), "первая группа палитры выбрана для установки")
	_click_cell(Vector2i(40, 35))
	check_eq(main.layout.placed_count(), 1, "одна постройка возвращена на поле из палитры")
	check_eq(main.layout.inventory_count(), original_count - 1, "палитра уменьшилась на одну постройку")
	check_true(hud._message_label.text.contains("Поставлено из палитры"), "HUD сообщает об установке из палитры")

	# --- Сохранение с неразмещённой палитрой обязано отказать без потери правок ---
	var draft_before_refusal: Dictionary = main.layout.draft.to_dict().duplicate(true)
	panel._buttons[&"layout_save"].pressed.emit()
	check_true(main.layout.active, "отказ сохранения оставляет редактор открытым")
	check_true(hud._message_label.text.contains("Осталось разместить построек"), "HUD объясняет, почему сохранение невозможно")
	check_eq(main.layout.draft.to_dict(), draft_before_refusal, "отказ сохранения не меняет черновик")
	check_true(VillageService.state == original_state_ref, "основная деревня не заменена при отказе")
	check_eq(VillageService.state.to_dict(), original_dict, "данные основной деревни не изменились при отказе")

	# --- «Отмена» возвращает исходную деревню, даже если поле было полностью снято ---
	panel._buttons[&"layout_cancel"].pressed.emit()
	await _frames(1)
	check_true(not main.layout.active, "«Отмена» закрыла Layout Manager")
	check_true(main.state == VillageService.state and main.state == original_state_ref, "после отмены восстановлена исходная деревня")
	check_eq(main.state.to_dict(), original_dict, "отмена вернула исходную расстановку байт-в-байт по данным")
	check_eq(main.get_mode_name(), "normal", "после отмены обычный режим")
	check_true(not hud._layout_active, "HUD вышел из Layout Manager")
	check_true(not panel.visible and not panel.side_panel.visible and not panel.palette_panel.visible, "все панели редактора скрыты")
	check_true(hud._layout_button.visible and hud.profile_button.visible and hud._resources_row.visible and hud._action_bar.visible, "обычный HUD восстановлен после отмены")
	check_true(main.decor.visible and main.roads.visible and main.buildings._hidden_ids.is_empty(), "видимость мира восстановлена после отмены")
	for building in original_state_ref.buildings:
		var id := int(building["id"])
		check_eq(main.state.building_by_id(id).get("origin"), originals[id], "постройка %d вернулась на исходный адрес" % id)
		check_true(main.buildings.view_for(id) != null and main.buildings.view_for(id).visible, "постройка %d снова видна после отмены" % id)
	check_true(hud._message_label.text.contains("Layout отменён"), "HUD подтверждает отмену layout")


func test_18_field_backdrop_zoom_limits_and_orbit_camera():
	await _reset_scene()
	var field = main.get_node_or_null("World/FieldBackdrop")
	check_true(field != null, "в главной сцене есть слой поля вокруг деревни")
	if field == null:
		return
	check_true(field.texture != null, "фон поля вокруг деревни загружен")
	check_true(field.texture.get_width() >= 2048, "фон поля высокого разрешения")
	check_eq(field.z_index, -10, "оформленное поле лежит под игровым миром")
	check_true(field.z_index < main.backdrop.z_index, "фермерская округа нарисована под клеточным фоном")
	var field_bounds: Rect2 = field.world_bounds
	var grid_bounds: Rect2 = IsoMath.grid_world_bounds(main.grid_size, main.tile_size)
	check_true(field_bounds.encloses(grid_bounds), "оформленное поле охватывает всё игровое поле 70 × 70")
	check_true(
		field_bounds.size.x >= grid_bounds.size.x * 2.0 and field_bounds.size.y >= grid_bounds.size.y * 2.0,
		"оформленное поле минимум вдвое больше игрового"
	)
	check_eq(main.camera.map_bounds, field_bounds, "границы камеры совпадают с границами оформленного поля")
	check_true(main.camera.keep_view_inside_bounds, "камера не выпускает кадр за оформленное поле")
	check_true(main.camera.orbit_enabled, "круговой обзор включён в деревне")
	check_approx(main.camera.min_zoom, 0.18, 0.0001, "минимальный масштаб деревни 0,18×")
	check_true(main.camera.min_zoom < 0.27, "минимальный масштаб стал меньше прежнего 0,27×")
	check_true(main.camera.effective_min_zoom() >= main.camera.min_zoom, "эффективный минимум не ниже номинального")
	check_approx(
		float(field.texture.get_width()) / float(field.texture.get_height()),
		field_bounds.size.x / field_bounds.size.y, 0.01,
		"пропорции фона совпадают с пропорциями его мирового прямоугольника"
	)

	# На минимальном масштабе камера может смещаться, но только внутри фона.
	_reset_camera(0.18)
	main.camera.pan_by_screen_delta(Vector2(-100000.0, -100000.0))
	var view_size: Vector2 = main.get_viewport_rect().size
	var half_view_world: Vector2 = view_size / (2.0 * main.camera.zoom.x)
	var view_world := Rect2(main.camera.position - half_view_world, half_view_world * 2.0)
	check_true(field_bounds.encloses(view_world), "даже на краю обзора кадр целиком лежит на оформленном поле")
	check_true(main.camera.position.x > main.camera.map_bounds.get_center().x, "на минимальном масштабе камера может отъехать от центра к краю поля")

	for mapping_case in [["camera_orbit_left", KEY_Q], ["camera_orbit_right", KEY_E]]:
		var mapped := false
		for input_event in InputMap.action_get_events(mapping_case[0]):
			if input_event is InputEventKey and (input_event as InputEventKey).physical_keycode == mapping_case[1]:
				mapped = true
				break
		check_true(mapped, "действие %s привязано к клавише %s" % [mapping_case[0], OS.get_keycode_string(mapping_case[1])])

	# Орбита: четыре четверти оборота и полный оборот 2π замыкают окружность.
	_reset_camera(0.62)
	var center: Vector2 = main.camera.map_bounds.get_center()
	check_true(main.camera.position.is_equal_approx(center), "камера стартует в центре деревни")
	main.camera.orbit_by(0.0)
	check_approx(main.camera.orbit_radius(), main.camera.orbit_default_radius, 0.01, "обзор из центра выводит камеру на радиус по умолчанию")
	check_approx(main.camera.orbit_angle_degrees(), 0.0, 0.01, "стартовый угол орбиты — 0°")
	var orbit_start: Vector2 = main.camera.position
	for quarter in range(1, 5):
		main.camera.orbit_by(PI / 2.0)
		check_approx(main.camera.orbit_radius(), main.camera.orbit_default_radius, 0.01, "радиус орбиты сохраняется на шаге %d/4" % quarter)
		var angle_delta := wrapf(main.camera.orbit_angle_degrees() - quarter * 90.0, -180.0, 180.0)
		check_approx(angle_delta, 0.0, 0.01, "орбита прошла %d°" % (quarter * 90))
	check_vec(main.camera.position, orbit_start, 0.05, "четыре шага по 90° возвращают камеру на место")
	main.camera.orbit_by(TAU)
	check_vec(main.camera.position, orbit_start, 0.05, "полный оборот 360° замыкает окружность")
	check_approx(main.camera.zoom.x, 0.62, 0.0001, "круговой обзор не меняет изометрический масштаб")

	Input.action_press("camera_orbit_right")
	main.camera._process(0.5)
	Input.action_release("camera_orbit_right")
	check_approx(
		wrapf(main.camera.orbit_angle_degrees(), -180.0, 180.0),
		main.camera.orbit_speed_deg * 0.5, 0.05,
		"E вращает камеру вокруг центра с заданной скоростью"
	)
	check_approx(main.camera.orbit_radius(), main.camera.orbit_default_radius, 0.01, "E сохраняет радиус орбиты")
	var angle_before: float = main.camera.orbit_angle_degrees()
	Input.action_press("camera_orbit_left")
	main.camera._process(0.25)
	Input.action_release("camera_orbit_left")
	check_approx(
		wrapf(main.camera.orbit_angle_degrees() - angle_before, -180.0, 180.0),
		-main.camera.orbit_speed_deg * 0.25, 0.05,
		"Q вращает камеру в обратную сторону"
	)
	check_vec(main.camera.position, main.camera.map_bounds.get_center() + Vector2(
		cos(deg_to_rad(main.camera.orbit_angle_degrees())),
		sin(deg_to_rad(main.camera.orbit_angle_degrees()))
	) * main.camera.orbit_radius(), 0.05, "камера остаётся на окружности вокруг центра")

	# СКМ-перетаскивание: горизонталь вращает, вертикаль ничего не делает.
	_reset_camera(0.62)
	main.camera.orbit_by(0.0)
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_MIDDLE, true, Vector2(600, 400)))
	var mmb_motion := InputEventMouseMotion.new()
	mmb_motion.position = Vector2(700, 400)
	mmb_motion.relative = Vector2(100, 0)
	main.camera._unhandled_input(mmb_motion)
	check_approx(
		main.camera.orbit_angle_degrees(), 100.0 * main.camera.orbit_drag_degrees_per_pixel, 0.01,
		"СКМ-перетаскивание вращает камеру вокруг центра"
	)
	check_approx(main.camera.orbit_radius(), main.camera.orbit_default_radius, 0.01, "СКМ-обзор сохраняет радиус")
	var orbit_position: Vector2 = main.camera.position
	var mmb_vertical := InputEventMouseMotion.new()
	mmb_vertical.position = Vector2(700, 500)
	mmb_vertical.relative = Vector2(0, 100)
	main.camera._unhandled_input(mmb_vertical)
	check_vec(main.camera.position, orbit_position, 0.01, "вертикальное движение СКМ не сдвигает камеру с орбиты")
	main.camera._unhandled_input(_mouse_button(MOUSE_BUTTON_MIDDLE, false, Vector2(700, 500)))


func layout_ui_restored(hud) -> bool:
	## После выхода из фоторежима возвращается именно интерфейс Layout Manager,
	## а обычные кнопки деревни остаются скрытыми.
	return (
		hud._root.visible
		and not hud._layout_photo_exit_button.visible
		and hud.layout_panel.visible
		and not hud._layout_button.visible
		and not hud._action_bar.visible
	)


func _key_pressed(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


# ---------------------------------------------------------------------------
# Проверки
# ---------------------------------------------------------------------------

func check_true(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	checks += 1
	if actual != expected:
		failures.append("%s: ожидалось «%s», получено «%s»" % [message, str(expected), str(actual)])


func check_approx(actual: float, expected: float, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if absf(actual - expected) > eps:
		failures.append("%s: ожидалось %.4f, получено %.4f" % [message, expected, actual])


func check_vec(actual: Vector2, expected: Vector2, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if actual.distance_to(expected) > eps:
		failures.append("%s: ожидалось %s, получено %s" % [message, str(expected), str(actual)])
