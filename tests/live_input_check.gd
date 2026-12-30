extends Node
## Проверка реального окна игры: события мыши и клавиатуры отправляются через
## Input.parse_input_event, то есть проходят обычный путь ввода движка.
## Запуск (нужно обычное, не headless, окно Godot):
##   godot --path . res://tests/live_input_check.tscn
## В конце сохраняется снимок docs/screenshots/stage3_live_window.png.

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const TEST_SAVE := "res://tests/.tmp/live_input_check.json"

var main: Node
var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	SaveStore.delete_all(TEST_SAVE)
	VillageService.use_save_path(TEST_SAVE)
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(4)
	await _run()
	print("ЖИВОЙ ВВОД: проверок %d, провалено %d" % [checks, failures.size()])
	for failure in failures:
		print("  [FAIL] %s" % failure)
	main.queue_free()
	await _frames(2)
	get_tree().quit(1 if failures.size() > 0 else 0)


func _run() -> void:
	check_eq(DisplayServer.get_name() != "headless", true, "тест запущен в настоящем окне, а не headless")
	check_eq(Vector2i(get_window().size), Vector2i(1280, 720), "окно 1280×720")
	check_eq(Vector2i(get_viewport().get_visible_rect().size), Vector2i(1280, 720), "логический вьюпорт 1280×720")

	# 1. Движение мыши: подсветка и координаты клетки.
	var cell := Vector2i(22, 21)
	var screen_pos: Vector2 = main.camera.world_to_screen(IsoMath.cell_to_world(cell, main.grid_size, main.tile_size))
	var motion := InputEventMouseMotion.new()
	motion.position = screen_pos
	motion.global_position = screen_pos
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	await _frames(3)
	check_eq(main.hovered_cell, cell, "движение мыши наводится на клетку 22:21")
	check_eq(main.hud.coord_label.text, "22 : 21", "HUD показывает координаты под курсором")
	check_eq(main.hud.zone_label.text, "Центральная зона", "HUD показывает центральную зону")

	# 2. Клик левой кнопкой через обычный путь ввода.
	_send_button(MOUSE_BUTTON_LEFT, true, screen_pos)
	_send_button(MOUSE_BUTTON_LEFT, false, screen_pos)
	await _frames(3)
	check_eq(main.selected_cell, cell, "клик мышью выбрал клетку 22:21")
	check_eq(main.hud.selected_label.text, "Выбрано: 22 : 21  ·  Центральная зона", "HUD обновил выбранную клетку")
	check_eq(main.markers.selected_cell, cell, "маркер выбранной клетки на месте")

	# 3. Колесо мыши: масштаб и HUD.
	var zoom_before: float = main.camera.zoom.x
	_send_button(MOUSE_BUTTON_WHEEL_UP, true, screen_pos)
	await _frames(3)
	check_true(main.camera.zoom.x > zoom_before + 0.01, "колесо мыши приближает карту")
	check_eq(main.hud.zoom_label.text, "0,69×", "индикатор масштаба обновился после колеса")

	# 4. Клавиша D физически нажимается и отпускается; камера едет вправо.
	var x_before: float = main.camera.position.x
	var key_down := InputEventKey.new()
	key_down.physical_keycode = KEY_D
	key_down.keycode = KEY_D
	key_down.pressed = true
	Input.parse_input_event(key_down)
	Input.flush_buffered_events()
	await get_tree().create_timer(0.16).timeout
	var x_after: float = main.camera.position.x
	check_true(x_after > x_before + 2.0, "удержание D сдвигает камеру вправо (%.2f → %.2f)" % [x_before, x_after])
	var key_up := InputEventKey.new()
	key_up.physical_keycode = KEY_D
	key_up.keycode = KEY_D
	key_up.pressed = false
	Input.parse_input_event(key_up)
	Input.flush_buffered_events()
	await _frames(2)
	var x_stopped: float = main.camera.position.x
	await get_tree().create_timer(0.1).timeout
	check_approx(main.camera.position.x, x_stopped, 0.01, "после отпускания D камера останавливается")

	# 5. Перетаскивание мышью сдвигает камеру и не меняет выбор.
	main.camera.zoom = Vector2.ONE
	main.camera.position = main.camera.map_bounds.get_center()
	main.camera.clamp_to_bounds()
	main.hud.set_zoom(1.0)
	await _frames(2)
	_send_button(MOUSE_BUTTON_LEFT, true, Vector2(600, 430))
	await _frames(1)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(660, 460)
	drag.global_position = Vector2(660, 460)
	drag.relative = Vector2(60, 30)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(drag)
	Input.flush_buffered_events()
	await _frames(2)
	check_true(main.camera.position.distance_to(Vector2(-60, -30)) < 1.0, "перетаскивание на (60, 30) сдвигает камеру на (−60, −30): %s" % str(main.camera.position))
	_send_button(MOUSE_BUTTON_LEFT, false, Vector2(660, 460))
	await _frames(2)
	check_eq(main.selected_cell, cell, "перетаскивание не сбивает выбранную клетку")

	# 6. Финальный кадр реального окна: возвращаем масштаб и выбираем клетку кликом.
	main.camera.zoom = Vector2.ONE * main.camera.initial_zoom
	main.camera.position = main.camera.map_bounds.get_center()
	main.camera.clamp_to_bounds()
	main.hud.set_zoom(main.camera.zoom.x)
	main.select_cell(GridMath.INVALID_CELL)
	await _frames(2)
	var shot_cell := Vector2i(23, 21)
	var shot_pos: Vector2 = main.camera.world_to_screen(IsoMath.cell_to_world(shot_cell, main.grid_size, main.tile_size))
	_send_mouse_move(shot_pos)
	await _frames(2)
	_send_button(MOUSE_BUTTON_LEFT, true, shot_pos)
	_send_button(MOUSE_BUTTON_LEFT, false, shot_pos)
	await _frames(3)
	check_eq(main.selected_cell, shot_cell, "финальный клик выбрал клетку 23:21")

	# 7. Реальные клики по кнопкам интерфейса через обычный путь ввода движка.
	main._deselect_all()
	await _frames(2)
	var profile_center: Vector2 = main.hud.profile_button.get_global_rect().get_center()
	_send_mouse_move(profile_center)
	await _frames(1)
	_send_button(MOUSE_BUTTON_LEFT, true, profile_center)
	_send_button(MOUSE_BUTTON_LEFT, false, profile_center)
	await _frames(3)
	check_true(main.hud.profile_panel.visible, "клик по профилю игрока раскрывает панель")
	check_true(main.hud._profile_stats_values.text.begins_with("ур. 1"), "в профиле видна дополнительная информация")
	_send_button(MOUSE_BUTTON_LEFT, true, profile_center)
	_send_button(MOUSE_BUTTON_LEFT, false, profile_center)
	await _frames(3)
	check_true(not main.hud.profile_panel.visible, "повторный клик сворачивает профиль")
	var build_center: Vector2 = main.hud._build_button.get_global_rect().get_center()
	_send_mouse_move(build_center)
	await _frames(1)
	_send_button(MOUSE_BUTTON_LEFT, true, build_center)
	_send_button(MOUSE_BUTTON_LEFT, false, build_center)
	await _frames(3)
	check_true(main.hud.catalogue.visible, "клик по кнопке «Строить» открыл каталог")
	check_eq(main.hud.catalogue.get_active_tab(), "economy", "открыта вкладка «Экономика»")
	var card = main.hud.catalogue._cards.get("badlight_well")
	check_true(card != null, "карточка скважины Бадлайта есть в каталоге")
	if card != null:
		var info_center: Vector2 = card._info_button.get_global_rect().get_center()
		_send_mouse_move(info_center)
		await _frames(1)
		_send_button(MOUSE_BUTTON_LEFT, true, info_center)
		_send_button(MOUSE_BUTTON_LEFT, false, info_center)
		await _frames(3)
		check_true(main.hud.info_popup.visible, "клик по маленькой кнопке «i» открыл описание")
		check_eq(main.get_mode_name(), "normal", "кнопка «i» не включила режим постройки")
		var popup_title: Label = main.hud.info_popup.find_child("Title", true, false)
		check_eq(popup_title.text, "Скважина Бадлайта", "окно «i» показывает описание скважины Бадлайта")
		_send_button(MOUSE_BUTTON_LEFT, true, info_center)
		_send_button(MOUSE_BUTTON_LEFT, false, info_center)
		await _frames(3)
		check_true(not main.hud.info_popup.visible, "повторный клик по «i» закрыл описание")
		var card_center: Vector2 = card.get_global_rect().get_center()
		_send_mouse_move(card_center)
		await _frames(1)
		_send_button(MOUSE_BUTTON_LEFT, true, card_center)
		_send_button(MOUSE_BUTTON_LEFT, false, card_center)
		await _frames(3)
		check_eq(main.get_mode_name(), "build", "клик по карточке включил режим постройки")
		check_eq(main.build_kind, "badlight_well", "выбрана скважина Бадлайта")
		var build_cell := Vector2i(12, 12)
		var build_pos: Vector2 = main.camera.world_to_screen(IsoMath.cell_to_world(build_cell, main.grid_size, main.tile_size))
		_send_mouse_move(build_pos)
		await _frames(2)
		check_true(main.markers.ghost_active and main.markers.ghost_valid, "призрак скважины зелёный на свободном месте")
		check_eq(main.ghost_origin, Vector2i(11, 11), "скважина 2×2 центрируется вокруг клетки 12:12")
		_send_button(MOUSE_BUTTON_LEFT, true, build_pos)
		_send_button(MOUSE_BUTTON_LEFT, false, build_pos)
		await _frames(4)
		check_eq(main.state.buildings.size(), 2, "клик по карте построил скважину")
		check_eq(main.state.count_buildings("badlight_well"), 1, "появилась одна скважина Бадлайта")
		check_eq(main.state.resources, {"melnik": 350, "badlight": 250}, "списано 150 Мельника")
		check_eq(main.hud._resource_value_labels["melnik"].text, "350", "HUD показывает 350 Мельника после покупки")
		check_eq(main.get_mode_name(), "build", "после постройки можно ставить следующую")
		check_true(main.buildings.view_for(int(main.state.building_at(Vector2i(11, 11))["id"])) != null, "новая скважина появилась на карте")
		# ПКМ по карте отменяет режим постройки через настоящий путь ввода.
		_send_button(MOUSE_BUTTON_RIGHT, true, build_pos)
		_send_button(MOUSE_BUTTON_RIGHT, false, build_pos)
		await _frames(4)
		check_eq(main.get_mode_name(), "normal", "ПКМ отменил режим постройки")
		check_true(not main.hud.catalogue.visible, "каталог закрылся после отмены")
		check_true(not main.markers.ghost_active, "призрак убран")
	check_true(FileAccess.file_exists(SaveStore.absolute_path(TEST_SAVE)), "действие игрока сохранилось в файл")

	# 8. Армия: настоящие клики по «Армия», «Нанять» и крестику окна.
	main.state.add_resources("melnik", 1000)
	main.state.add_resources("badlight", 1000)
	var bar_result: Dictionary = main.state.place_building("bar", Vector2i(5, 5))
	check_true(bool(bar_result["ok"]), "для проверки армии построен Бар")
	main._after_state_changed()
	await _frames(2)
	var army_center: Vector2 = main.hud._army_button.get_global_rect().get_center()
	_send_mouse_move(army_center)
	await _frames(1)
	_send_button(MOUSE_BUTTON_LEFT, true, army_center)
	_send_button(MOUSE_BUTTON_LEFT, false, army_center)
	await _frames(3)
	check_true(main.hud.army_panel.visible, "клик по кнопке «Армия» открыл окно найма")
	check_eq(main.hud.army_panel._slots_label.text, "Мест: 0 / 30", "окно армии показывает лимит мест от Бара")
	check_eq((main.hud.army_panel._cards["kirill"]["status"] as Label).text, "Готов к найму", "Кирилл доступен для найма")
	var train_button: Button = main.hud.army_panel._cards["kirill"]["button"]
	var train_center: Vector2 = train_button.get_global_rect().get_center()
	_send_mouse_move(train_center)
	await _frames(1)
	_send_button(MOUSE_BUTTON_LEFT, true, train_center)
	_send_button(MOUSE_BUTTON_LEFT, false, train_center)
	await _frames(3)
	check_eq(int(main.state.army["kirill"]), 1, "клик по «Нанять» нанял Кирилла")
	check_eq((main.hud.army_panel._cards["kirill"]["count"] as Label).text, "В армии: 1", "счётчик армии обновился после клика")
	check_eq(main.hud.army_panel._slots_label.text, "Мест: 5 / 30", "после найма занято 5 мест")
	check_eq(main.hud._message_label.text, "Нанят: Кирилл", "HUD сообщил о найме")
	var close_army_button := main.hud.army_panel.find_child("CloseArmy", true, false) as Button
	check_true(close_army_button != null, "в окне армии есть крестик")
	if close_army_button != null:
		var close_center: Vector2 = close_army_button.get_global_rect().get_center()
		_send_mouse_move(close_center)
		await _frames(1)
		_send_button(MOUSE_BUTTON_LEFT, true, close_center)
		_send_button(MOUSE_BUTTON_LEFT, false, close_center)
		await _frames(3)
		check_true(not main.hud.army_panel.visible, "крестик закрыл окно армии")
	main._deselect_all()

	# Убираем всплывающее сообщение, чтобы финальный снимок показывал чистую деревню.
	main.hud._message_serial += 1
	main.hud._message_panel.visible = false
	await _frames(2)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://docs/screenshots/stage3_live_window.png")
	var save_error := image.save_png(path)
	check_eq(save_error, OK, "снимок живого окна сохранён: %s" % path)
	check_eq(image.get_size(), Vector2i(1280, 720), "размер снимка 1280×720")
	print("Снимок живого окна: %s" % path)


func _send_mouse_move(pos: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	Input.parse_input_event(motion)
	Input.flush_buffered_events()


func _send_button(button_index: MouseButton, pressed: bool, pos: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	event.position = pos
	event.global_position = pos
	if button_index == MOUSE_BUTTON_LEFT:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame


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
