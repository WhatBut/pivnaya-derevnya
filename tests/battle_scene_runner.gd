extends Node
## Раннер интеграционного теста этапа 3: настоящие сцены деревни и боя,
## кнопка «В бой», высадка через HUD, наведение, выделение рамкой, приказы,
## бой до победы, возврат в деревню и сохранение израсходованной армии.

const SAVE_PATH := "res://tests/.tmp/integration_battle.json"
const MAIN_SCENE := "res://scenes/main/main.tscn"
const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const KNOWN_KINDS := ["brewery", "bar", "melnik_well", "wall"]

var failures: Array[String] = []
var checks := 0
var _finished := false


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · интеграционный тест боя (этап 3) ===")
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	check_true(state != null, "деревня создана")
	if state == null:
		await _finish()
		return

	# Готовим деревню: Бар, скважина, стена, Пивоварня 2 и три разных воина.
	state.resources = {"melnik": 100000, "badlight": 100000}
	var bar := state.place_building("bar", Vector2i(5, 5))
	check_true(bool(bar["ok"]), "Бар построен")
	var well := state.place_building("melnik_well", Vector2i(9, 9))
	check_true(bool(well["ok"]), "скважина Мельника построена")
	var wall := state.place_building("wall", Vector2i(12, 12))
	check_true(bool(wall["ok"]), "жёлтая стена построена")
	var brewery_id := int(state.brewery()["id"])
	check_true(bool(state.upgrade_building(brewery_id)["ok"]), "Пивоварня улучшена до 2")
	check_true(bool(state.train_unit("kirill")["ok"]), "Кирилл нанят")
	check_true(bool(state.train_unit("egor")["ok"]), "Егор нанят")
	check_true(bool(state.train_unit("lev")["ok"]), "Лев нанят")
	check_eq(state.army, {"kirill": 1, "egor": 1, "lev": 1}, "в армии по одному воину каждого типа")
	VillageService.save_now()
	check_true(VillageService.last_save_ok, "подготовленная деревня сохранена")
	var village_ids: Array = []
	for building in state.buildings:
		village_ids.append(int(building["id"]))
	var buildings_before := state.buildings.size()
	var wall_id := int(wall["id"])
	var well_id := int(well["id"])
	var bar_id := int(bar["id"])
	check_eq(buildings_before, 4, "в деревне четыре постройки")

	# Деревня как текущая сцена, затем настоящая кнопка «В бой».
	get_tree().change_scene_to_file(MAIN_SCENE)
	var main: Node = await _wait_for_scene("Main")
	check_true(main != null, "сцена деревни загрузилась")
	if main == null:
		await _finish()
		return
	await _frames(2)
	check_true(not main.hud._battle_button.disabled, "кнопка «В бой» активна")
	main.hud._battle_button.pressed.emit()
	var battle_scene: Node = await _wait_for_scene("Battle")
	check_true(battle_scene != null, "кнопка «В бой» сменила сцену на бой")
	if battle_scene == null:
		await _finish()
		return
	await _frames(2)
	battle_scene.set_process(false)   # дальше двигаем бой только вручную
	var battle: BattleState = BattleService.battle
	check_true(battle != null, "BattleService хранит текущий бой")
	if battle == null:
		await _finish()
		return
	check_eq(battle.outcome, "ongoing", "бой только начался")
	check_eq(battle.reserve, {"kirill": 1, "egor": 1, "lev": 1}, "резерв боя совпадает с армией")
	check_eq(battle.buildings.size(), buildings_before, "в бою все постройки деревни")
	check_eq(battle.grid_size, Vector2i(70, 70), "поле боя 70 × 70")
	check_eq(battle.tick_rate, 20, "20 тиков в секунду")
	var roads = battle_scene.get_node_or_null("World/Roads")
	check_true(roads != null, "в бою есть слой дорожек")
	if roads != null:
		check_true(roads.road_cells.size() > 0, "дорожки боя проложены от дверей к площади")
		check_true(bool(roads.is_building_connected(bar_id)), "Бар подключён дорожкой в бою")
		check_true(bool(roads.is_building_connected(well_id)), "скважина подключена дорожкой в бою")
		check_true(bool(roads.is_building_connected(brewery_id)), "Пивоварня подключена дорожкой в бою")
		check_true(not bool(roads.is_building_connected(wall_id)), "стена не источник дорожки в бою")

	var hud = battle_scene.hud
	check_eq(battle_scene.camera.left_drag_pans, false, "в бою ЛКМ не панорамирует камеру")
	var battle_field = battle_scene.get_node_or_null("World/FieldBackdrop")
	check_true(battle_field != null and battle_field.texture != null, "в бою под полем тоже лежит оформленная фермерская округа")
	if battle_field != null:
		check_true(
			battle_field.world_bounds.encloses(IsoMath.grid_world_bounds(battle.grid_size, battle.tile_size)),
			"фон боя охватывает всё поле 70 × 70"
		)
	check_true(not battle_scene.camera.orbit_enabled, "в бою круговой обзор выключен: Q занята способностью")
	check_true(not battle_scene.camera.keep_view_inside_bounds, "фон боя не расширяет границы боевой камеры")
	check_approx(battle_scene.camera.zoom.x, 0.62, 0.001, "начальный масштаб боя")
	var badge_texts: Array[String] = []
	for label_node in hud.find_children("*", "Label", true, false):
		badge_texts.append((label_node as Label).text)
	check_true(badge_texts.has("ТРЕНИРОВОЧНЫЙ БОЙ"), "HUD боя показывает бейдж тренировочного боя")
	check_true(badge_texts.has("Штурм деревни"), "HUD боя называет штурм деревни")
	var all_badges := "\n".join(badge_texts)
	check_true(all_badges.contains("Атака и защита"), "HUD сообщает, что теперь работают и атака, и защита")
	check_true(all_badges.contains("Ctrl+A"), "подсказка объясняет выделение всех воинов")
	check_true(all_badges.contains("рамка — группа"), "подсказка объясняет рамку выделения")
	check_true(all_badges.contains("клик по зданию — атака"), "подсказка объясняет приказ атаки")
	check_true(all_badges.contains("клик по пустой клетке — идти и остановиться"), "подсказка объясняет приказ движения с остановкой")
	check_true(all_badges.contains("1–5 — вкл/выкл защиту"), "подсказка объясняет переключение защит клавишами 1–5")
	check_true(all_badges.contains("клик по защите — панель"), "подсказка объясняет панель защиты")
	check_true(all_badges.contains("не ближе 4 клеток к зданиям и стенам"), "подсказка объясняет запретную зону высадки")
	check_eq(hud._deploy_buttons.size(), 3, "в панели высадки три типа воинов")
	check_eq((hud._deploy_buttons["kirill"] as Button).text, "Кирилл  ×1", "кнопка Кирилла показывает резерв")
	check_eq((hud._deploy_buttons["egor"] as Button).text, "Егор  ×1", "кнопка Егора показывает резерв")
	check_eq((hud._deploy_buttons["lev"] as Button).text, "Лев  ×1", "кнопка Льва показывает резерв")
	check_true(not (hud._deploy_buttons["kirill"] as Button).disabled, "Кирилла можно высадить")
	check_eq(battle_scene._building_views.size(), buildings_before, "каждой постройке создан вид")
	check_eq(battle_scene._unit_views.size(), 0, "на старте воинов на поле нет")
	check_eq(battle_scene._rubble_count, 0, "обломков нет")
	var view_for_bar = battle_scene._building_views.get(bar_id)
	check_true(view_for_bar != null, "у Бара есть вид на поле боя")
	if view_for_bar != null:
		check_true(not bool(view_for_bar.get("show_label")), "в бою подписи построек выключены")
		check_eq(int(view_for_bar.get("hp_max")), 800, "вид знает максимальное здоровье Бара")

	# Выбираем Кирилла в HUD: зеленеть могут и клетки внутри зоны деревни.
	(hud._deploy_buttons["kirill"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "kirill", "кнопка Кирилла выбрала тип высадки")
	check_eq(hud.get_deploy_type(), "kirill", "HUD подсветил выбранный тип")
	var kirill_cell := Vector2i(4, 20)
	var kirill_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(kirill_cell, battle.grid_size, battle.tile_size)
	)
	var brewery_cell := Vector2i(34, 34)
	var brewery_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(brewery_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(kirill_screen)
	check_true(battle_scene.markers._deploy_active, "наведение показывает клетку высадки")
	check_true(battle_scene.markers._deploy_valid, "свободная внешняя клетка подсвечена зелёным")
	check_eq(battle_scene.markers._deploy_cell, kirill_cell, "маркер стоит на клетке под курсором")
	var central_cell := Vector2i(20, 40)
	check_eq(
		GridMath.zone_of(central_cell, battle.grid_size, battle.village_size),
		GridMath.Zone.VILLAGE, "проверяемая свободная клетка лежит внутри зоны деревни"
	)
	var central_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(central_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(central_screen)
	check_true(battle_scene.markers._deploy_active, "маркер показан и внутри зоны деревни")
	check_true(battle_scene.markers._deploy_valid, "вдали от построек клетка внутри зоны деревни зелёная")
	check_eq(battle_scene.markers._deploy_cell, central_cell, "маркер стоит на дальней клетке внутри зоны")
	var near_building_cell := Vector2i(37, 33)
	var near_building_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(near_building_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(near_building_screen)
	check_true(battle_scene.markers._deploy_active, "в запретной зоне у здания маркер всё равно показан")
	check_true(not battle_scene.markers._deploy_valid, "клетка ближе 4 клеток к Пивоварне подсвечена красным")
	check_eq(
		str(battle.check_deploy_cell(near_building_cell).get("reason", "")),
		"deploy_buffer", "подсветка соответствует запретной зоне здания"
	)
	battle_scene.update_pointer(kirill_screen)
	check_true(battle_scene.markers._deploy_valid, "возврат на внешнюю клетку снова зелёный")

	# Клик по внешней клетке высаживает Кирилла и расходует его из армии.
	battle_scene._handle_click(kirill_screen, false)
	check_eq(battle.units.size(), 1, "Кирилл высажен на поле боя")
	check_true(_has_unit_kind(battle, "kirill"), "на поле есть Кирилл")
	check_eq(int(battle.reserve["kirill"]), 0, "резерв Кирилла в бою исчерпан")
	check_eq(int(state.army["kirill"]), 0, "высадка списала Кирилла из постоянной армии")
	check_eq((hud._deploy_buttons["kirill"] as Button).text, "Кирилл  ×0", "HUD показывает пустой резерв Кирилла")
	check_true((hud._deploy_buttons["kirill"] as Button).disabled, "кнопка пустого резерва отключена")
	check_eq(battle_scene._deploy_kind, "", "когда резерв кончился, режим высадки сброшен")
	check_true(not battle_scene.markers._deploy_active, "маркер высадки убран")
	battle_scene._process(0.0)
	check_eq(battle_scene._unit_views.size(), 1, "для Кирилла создан вид")
	var kirill_unit_id := _first_unit_of_kind(battle, "kirill")
	var kirill_view = battle_scene._unit_views.get(kirill_unit_id)
	check_true(kirill_view != null, "вид Кирилла доступен по id")
	if kirill_view != null:
		check_vec(
			kirill_view.position,
			IsoMath.flat_to_world(battle.unit_by_id(kirill_unit_id)["pos"], battle.grid_size, battle.tile_size),
			0.01, "вид Кирилла стоит в мировых координатах его клетки"
		)
	check_true(FileAccess.file_exists(SaveStore.absolute_path(SAVE_PATH)), "высадка сохранила деревню")

	# Егор и Лев — через HUD и клики по зелёным клеткам.
	(hud._deploy_buttons["egor"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "egor", "выбран Егор")
	var egor_cell := Vector2i(3, 22)
	var egor_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(egor_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(egor_screen, false)
	check_eq(battle.units.size(), 2, "высажен второй воин")
	check_eq(int(state.army["egor"]), 0, "Егор списан из армии")
	(hud._deploy_buttons["lev"] as Button).pressed.emit()
	await _frames(1)
	check_eq(battle_scene._deploy_kind, "lev", "выбран Лев")
	var lev_cell := Vector2i(2, 24)
	var lev_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(lev_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(lev_screen, false)
	check_eq(battle.units.size(), 3, "высажены все три воина")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "вся армия израсходована на высадку")
	check_eq(battle.reserve_total(), 0, "резерв боя пуст")
	check_true((hud._deploy_buttons["lev"] as Button).disabled, "кнопка Льва отключена после высадки")
	battle_scene._process(0.0)
	check_eq(battle_scene._unit_views.size(), 3, "у всех трёх воинов есть виды")

	# Фиксируем позиции воинов на внешних клетках для детерминированного выбора.
	var kirill_id := _first_unit_of_kind(battle, "kirill")
	var egor_id := _first_unit_of_kind(battle, "egor")
	var lev_id := _first_unit_of_kind(battle, "lev")
	battle.unit_by_id(kirill_id)["pos"] = Vector2(4, 20)
	battle.unit_by_id(egor_id)["pos"] = Vector2(3, 22)
	battle.unit_by_id(lev_id)["pos"] = Vector2(2, 24)
	battle_scene._process(0.0)

	# Клик по воину выбирает его; Shift+клик добавляет второго.
	var kirill_screen_now: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(kirill_id)["pos"], battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(kirill_screen_now, false)
	check_eq(battle_scene._selected, [kirill_id], "клик по Кириллу выбрал его")
	check_eq(hud._selection_label.text, "Выбрано: 1", "HUD показывает одного выбранного")
	var egor_screen_now: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(egor_id)["pos"], battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(egor_screen_now, true)
	check_eq(battle_scene._selected.size(), 2, "Shift+клик добавил Егора")
	check_true(battle_scene._selected.has(kirill_id) and battle_scene._selected.has(egor_id), "выбраны Кирилл и Егор")
	check_eq(hud._selection_label.text, "Выбрано: 2", "HUD показывает двух выбранных")

	# Клик по Пивоварне отдаёт приказ атаковать её.
	battle_scene._handle_click(brewery_screen, false)
	check_eq(int(battle.unit_by_id(kirill_id)["target_id"]), brewery_id, "Кирилл получил приказ атаковать Пивоварню")
	check_eq(int(battle.unit_by_id(egor_id)["target_id"]), brewery_id, "Егор получил приказ атаковать Пивоварню")
	check_true(bool(battle.unit_by_id(kirill_id)["explicit"]), "цель Кирилла — явный приказ")
	check_true(bool(battle.unit_by_id(egor_id)["explicit"]), "цель Егора — явный приказ")
	check_eq(str(battle.command_log[battle.command_log.size() - 1]["type"]), "order", "приказ записан в журнал")
	check_eq(hud._message_label.text, "Приказ: атаковать — Пивоварня", "HUD подтвердил приказ")

	# Клик по пустой клетке с выбранным отрядом — приказ идти и остановиться.
	var move_cell := Vector2i(6, 22)
	check_true(battle.building_at(move_cell).is_empty(), "клетка для приказа движения свободна")
	var move_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(move_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(move_screen, false)
	for moved_id in [kirill_id, egor_id]:
		check_eq(str(battle.unit_by_id(moved_id)["target_kind"]), "move", "воин %d получил приказ движения" % moved_id)
		check_eq(int(battle.unit_by_id(moved_id)["target_id"]), -1, "приказ движения снял цель атаки")
		check_true(bool(battle.unit_by_id(moved_id)["explicit"]), "приказ движения явный")
	check_eq(str(battle.command_log[battle.command_log.size() - 1]["type"]), "move", "приказ движения записан в журнал")
	check_eq(hud._message_label.text, "Приказ: идти в клетку (6; 22)", "HUD подтвердил приказ движения")

	# Ctrl+A выбирает всех, Esc снимает выбор.
	battle_scene._unhandled_input(_key_event(KEY_A, true))
	check_eq(battle_scene._selected.size(), 3, "Ctrl+A выбрал всех живых воинов")
	check_eq(hud._selection_label.text, "Выбрано: 3", "HUD показывает трёх выбранных")
	battle_scene._unhandled_input(_key_event(KEY_ESCAPE, false))
	check_eq(battle_scene._selected.size(), 0, "Esc снял выбор")
	check_eq(hud._selection_label.text, "Выбрано: 0", "HUD показывает отсутствие выбора")

	# Рамка выделения: тянем ЛКМ от Кирилла с Егором, не задевая Льва.
	battle_scene._handle_click(kirill_screen_now, false)
	var body_1: Vector2 = kirill_screen_now - Vector2(0.0, 14.0 * battle_scene.camera.zoom.x)
	var body_2: Vector2 = egor_screen_now - Vector2(0.0, 14.0 * battle_scene.camera.zoom.x)
	var box_start := Vector2(minf(body_1.x, body_2.x) - 6.0, minf(body_1.y, body_2.y) - 8.0)
	var box_end := Vector2(maxf(body_1.x, body_2.x) + 6.0, maxf(body_1.y, body_2.y) + 8.0)
	battle_scene._unhandled_input(_mouse_event(MOUSE_BUTTON_LEFT, true, box_start))
	check_true(battle_scene._drag_active, "нажатие ЛКМ на карте начинает рамку")
	battle_scene._unhandled_input(_mouse_motion(box_start.lerp(box_end, 0.6)))
	check_true(battle_scene._drag_moved, "протягивание мыши включает выделение рамкой")
	check_true(hud._selection_box.visible, "рамка видна на экране")
	battle_scene._unhandled_input(_mouse_event(MOUSE_BUTTON_LEFT, false, box_end))
	check_true(not battle_scene._drag_active, "отпускание ЛКМ завершает рамку")
	check_true(not hud._selection_box.visible, "рамка скрыта после отпускания")
	check_eq(battle_scene._selected.size(), 2, "рамка выбрала двух воинов")
	check_true(battle_scene._selected.has(kirill_id) and battle_scene._selected.has(egor_id), "рамка выбрала именно Кирилла и Егора")
	check_true(not battle_scene._selected.has(lev_id), "Лев вне рамки не выбран")
	check_eq(hud._selection_label.text, "Выбрано: 2", "HUD обновил выбор после рамки")

	# ПКМ без перетаскивания снимает выбор через сигнал камеры.
	battle_scene._handle_click(lev_screen, false)
	check_true(battle_scene._selected.has(lev_id), "Лев выбран перед ПКМ")
	battle_scene.camera._unhandled_input(_mouse_event(MOUSE_BUTTON_RIGHT, true, Vector2(640, 360)))
	battle_scene.camera._unhandled_input(_mouse_event(MOUSE_BUTTON_RIGHT, false, Vector2(640, 360)))
	check_eq(battle_scene._selected.size(), 0, "ПКМ снял выбор")
	check_eq(hud._selection_label.text, "Выбрано: 0", "HUD обновил выбор после ПКМ")

	# ЛКМ-перетаскивание камеру не двигает, ПКМ-перетаскивание — двигает.
	var camera_pos_before: Vector2 = battle_scene.camera.position
	battle_scene.camera._unhandled_input(_mouse_event(MOUSE_BUTTON_LEFT, true, Vector2(640, 300)))
	battle_scene.camera._unhandled_input(_mouse_motion(Vector2(700, 330), Vector2(60, 30), MOUSE_BUTTON_MASK_LEFT))
	battle_scene.camera._unhandled_input(_mouse_event(MOUSE_BUTTON_LEFT, false, Vector2(700, 330)))
	check_vec(battle_scene.camera.position, camera_pos_before, 0.01, "ЛКМ-перетаскивание в бою не панорамирует камеру")
	battle_scene.camera._unhandled_input(_mouse_event(MOUSE_BUTTON_RIGHT, true, Vector2(640, 300)))
	battle_scene.camera._unhandled_input(_mouse_motion(Vector2(660, 310), Vector2(20, 10), MOUSE_BUTTON_MASK_RIGHT))
	battle_scene.camera._unhandled_input(_mouse_event(MOUSE_BUTTON_RIGHT, false, Vector2(660, 310)))
	check_true(battle_scene.camera.position.distance_to(camera_pos_before) > 1.0, "ПКМ-перетаскивание по-прежнему двигает камеру")
	var zoom_before: float = battle_scene.camera.zoom.x
	battle_scene.camera._handle_mouse_button(_wheel_event(MOUSE_BUTTON_WHEEL_UP, Vector2(640, 360)))
	check_true(battle_scene.camera.zoom.x > zoom_before + 0.01, "колесо в бою меняет масштаб")
	check_true(battle_scene._selected.is_empty(), "управление камерой не сбивает выбор")

	# После хода боя у выбранных и приказанных воинов появляются видимые маршруты.
	var kirill_screen_cam: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(kirill_id)["pos"], battle.grid_size, battle.tile_size)
	)
	var egor_screen_cam: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.flat_to_world(battle.unit_by_id(egor_id)["pos"], battle.grid_size, battle.tile_size)
	)
	var brewery_screen_cam: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(brewery_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(kirill_screen_cam, false)
	battle_scene._handle_click(egor_screen_cam, true)
	battle_scene._handle_click(brewery_screen_cam, false)
	check_eq(battle_scene._selected.size(), 2, "после движения камеры воины снова выбраны")
	check_eq(int(battle.unit_by_id(kirill_id)["target_id"]), brewery_id, "приказ по Пивоварне отдан после движения камеры")
	battle_scene._process(0.25)
	check_eq(battle_scene.markers._paths.size(), 2, "маршруты двух выбранных воинов показаны на карте")
	battle_scene._unhandled_input(_key_event(KEY_ESCAPE, false))
	check_eq(battle_scene.markers._paths.size(), 0, "после снятия выбора маршруты убраны")
	check_eq(battle_scene._selected.size(), 0, "выбор снят перед боем")

	# Бой до победы: двигаем время только через _process вручную.
	var iterations := 0
	while battle.outcome == "ongoing" and iterations < 6000:
		battle_scene._process(0.25)
		iterations += 1
	check_eq(battle.outcome, "victory", "три воина разрушили все не-стены (итераций: %d)" % iterations)
	check_true(iterations < 6000, "бой завершился, а не завис")
	check_true(battle.ticks > 100, "бой длился больше 5 секунд")
	check_true(battle_scene._finished, "сцена боя зафиксировала победу")
	check_true(hud.is_result_visible(), "показан итоговый оверлей")
	check_eq(hud._result_title.text, "Все постройки разрушены", "заголовок победы")
	check_true(hud._result_text.text.contains("Постройки деревни не пострадали"), "итог сообщает, что деревня не пострадала")
	check_true(hud.find_child("BattleResultExitButton", true, false) != null, "в оверлее есть кнопка возврата")
	check_eq(battle_scene._building_views.size(), 1, "на поле остался вид только стены")
	check_true(battle_scene._building_views.has(wall_id), "уцелевшая стена — та самая жёлтая стена")
	check_eq(battle_scene._rubble_count, 3, "у трёх разрушенных построек есть обломки")
	check_true(not bool(battle.building_by_id(brewery_id)["alive"]), "Пивоварня разрушена в бою")
	check_true(not bool(battle.building_by_id(bar_id)["alive"]), "Бар разрушен в бою")
	check_true(not bool(battle.building_by_id(well_id)["alive"]), "скважина разрушена в бою")
	if roads != null:
		check_true(battle_scene.roads.road_cells.is_empty(), "после разрушения всех не-стеновых построек дорожки убраны")
		check_true(not bool(battle_scene.roads.is_building_connected(brewery_id)), "разрушенная Пивоварня больше не подключена дорожкой")
	check_true(bool(battle.building_by_id(wall_id)["alive"]), "стена уцелела — автоцель её не выбирала")
	check_eq(int(battle.building_by_id(wall_id)["hp"]), 400, "стена не повреждена")
	check_true(battle.events.any(func(event: Dictionary) -> bool: return str(event.get("type", "")) == "outcome"), "есть событие исхода")
	check_eq(state.buildings.size(), buildings_before, "постройки деревни не пострадали")
	check_eq(state.brewery().get("kind", ""), "brewery", "Пивоварня деревни на месте")
	check_eq(state.count_buildings("bar"), 1, "Бар деревни на месте")
	check_eq(state.count_buildings("wall"), 1, "стена деревни на месте")
	check_eq(state.count_buildings("melnik_well"), 1, "скважина деревни на месте")
	check_eq(int(state.brewery()["level"]), 2, "уровень Пивоварни в деревне не изменился")
	check_eq(state.army, {"kirill": 0, "egor": 0, "lev": 0}, "высаженные воины не вернулись в армию")
	var save_read := SaveStore.read_json(SAVE_PATH)
	check_true(bool(save_read["ok"]), "файл сохранения после боя читается")
	if bool(save_read["ok"]):
		var saved: Dictionary = save_read["data"]
		check_eq(int(saved["version"]), 2, "в файле версия сохранения 2")
		check_eq(int(saved["army"]["kirill"]), 0, "в файле Кирилл израсходован")
		check_eq(int(saved["army"]["egor"]), 0, "в файле Егор израсходован")
		check_eq(int(saved["army"]["lev"]), 0, "в файле Лев израсходован")
		check_eq((saved["buildings"] as Array).size(), buildings_before, "в файле все постройки деревни целы")
		var saved_kinds: Array[String] = []
		for saved_building in saved["buildings"]:
			saved_kinds.append(str(saved_building["kind"]))
		for kind in KNOWN_KINDS:
			check_true(saved_kinds.has(kind), "в файле сохранена постройка «%s»" % kind)

	# Кнопка оверлея возвращает в деревню.
	hud._result_button.pressed.emit()
	var main_after: Node = await _wait_for_scene("Main")
	check_true(main_after != null, "кнопка возврата открыла деревню")
	if main_after != null:
		await _frames(2)
		check_true(BattleService.battle == null, "после выхода бой сброшен")
		check_true(main_after.state == state, "деревня использует то же состояние")
		check_eq(main_after.state.buildings.size(), buildings_before, "в деревне все постройки на месте")
		check_eq(main_after.state.army_total(), 0, "в деревне пустая армия после боя")
		check_eq(main_after.hud._army_button.text, "Армия", "в деревне снова доступна кнопка «Армия»")

		# Досрочный выход из боя верхней кнопкой не тратит невысаженных воинов.
		state.army["kirill"] = 1
		BattleService.start_training(GameData.balance, state)
		get_tree().change_scene_to_file(BATTLE_SCENE)
		var second_battle_scene: Node = await _wait_for_scene("Battle")
		check_true(second_battle_scene != null, "повторный бой открылся")
		if second_battle_scene != null:
			await _frames(2)
			second_battle_scene.set_process(false)
			check_eq(int(BattleService.battle.reserve["kirill"]), 1, "в новом бою снова доступен Кирилл")
			var exit_button := second_battle_scene.hud.find_child("ExitBattleButton", true, false) as Button
			check_true(exit_button != null, "в бою есть кнопка «В деревню»")
			if exit_button != null:
				exit_button.pressed.emit()
				var main_third: Node = await _wait_for_scene("Main")
				check_true(main_third != null, "«В деревню» возвращает в деревню")
				if main_third != null:
					await _frames(2)
					check_true(BattleService.battle == null, "досрочный выход сбрасывает бой")
					check_eq(state.army.get("kirill", 0), 1, "невысаженный Кирилл остался в армии")
					check_eq(state.buildings.size(), buildings_before, "деревня не изменилась от досрочного выхода")
					VillageService.save_now()
					var save_after_exit := SaveStore.read_json(SAVE_PATH)
					check_eq(int(save_after_exit["data"]["army"]["kirill"]), 1, "невысаженный воин сохранён в файле")
	await _finish()


# ---------------------------------------------------------------------------
# Вспомогательные методы
# ---------------------------------------------------------------------------

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _wait_for_scene(expected_name: String, max_frames: int = 900) -> Node:
	for index in range(max_frames):
		await get_tree().process_frame
		var current := get_tree().current_scene
		if current != null and current.name == expected_name:
			return current
	return null


func _has_unit_kind(battle: BattleState, kind: String) -> bool:
	for unit in battle.units.values():
		if bool(unit["alive"]) and str(unit["kind"]) == kind:
			return true
	return false


func _first_unit_of_kind(battle: BattleState, kind: String) -> int:
	var ids := battle.units.keys()
	ids.sort()
	for unit_id in ids:
		if str(battle.units[unit_id]["kind"]) == kind:
			return int(unit_id)
	return -1


func _key_event(keycode: Key, with_ctrl: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.ctrl_pressed = with_ctrl
	event.pressed = true
	return event


func _mouse_event(button: MouseButton, pressed: bool, position: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.position = position
	event.global_position = position
	if button == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	elif button == MOUSE_BUTTON_RIGHT:
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
	return event


func _mouse_motion(position: Vector2, relative: Vector2 = Vector2.ZERO, mask: int = 0) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = relative
	event.button_mask = mask
	return event


func _wheel_event(button: MouseButton, position: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.position = position
	event.global_position = position
	return event


func _finish() -> void:
	if _finished:
		return
	_finished = true
	print("\nИТОГ: проверок %d, провалено %d" % [checks, failures.size()])
	for failure in failures:
		print("  [FAIL] %s" % failure)
	if failures.is_empty():
		print("ALL STAGE 3 BATTLE INTEGRATION CHECKS PASSED.")
	if FileAccess.file_exists(SaveStore.absolute_path(SAVE_PATH)):
		SaveStore.delete_all(SAVE_PATH)
	await _frames(1)
	get_tree().quit(1 if failures.size() > 0 else 0)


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
		failures.append("%s: ожидалось «%s», получено «%s»" % [
			message if message != "" else "равенство", str(expected), str(actual)
		])


func check_approx(actual: float, expected: float, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if absf(actual - expected) > eps:
		failures.append("%s: ожидалось %.4f, получено %.4f" % [
			message if message != "" else "приближённое равенство", expected, actual
		])


func check_vec(actual: Vector2, expected: Vector2, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if actual.distance_to(expected) > eps:
		failures.append("%s: ожидалось %s, получено %s" % [
			message if message != "" else "вектор", str(expected), str(actual)
		])
