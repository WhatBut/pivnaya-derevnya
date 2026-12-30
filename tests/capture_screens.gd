extends Node
## Документационные снимки этапа 2 из настоящего окна игры (1280×720).
## Сценарий использует отдельный временный файл сохранения и не трогает деревню игрока.
## Запуск: godot --path . res://tests/capture_screens.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_stage2.json"

var main: Node


func _ready() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(5)
	main.set_process(false)
	_clear_message()

	# Чистый старт: только Пивоварня 1 в центре.
	main._deselect_all()
	main.update_hover_at(_screen_for_cell(Vector2i(20, 20)))
	await _save("stage2_start.png")

	# Показательная деревня (отдельный временный сохранённый файл).
	var state: VillageState = main.state
	state.resources = {"melnik": 500000, "badlight": 500000}
	var brewery_up := state.upgrade_building(int(state.brewery()["id"]))
	if not bool(brewery_up["ok"]):
		print("CAPTURE: не удалось улучшить Пивоварню: ", brewery_up.get("message", ""))
	var placements := [
		["bar", Vector2i(24, 11)],
		["melnik_storage", Vector2i(25, 14)],
		["melnik_storage", Vector2i(13, 25)],
		["badlight_storage", Vector2i(11, 17)],
		["badlight_storage", Vector2i(25, 26)],
		["melnik_well", Vector2i(17, 14)],
		["melnik_well", Vector2i(17, 25)],
		["badlight_well", Vector2i(23, 17)],
		["badlight_well", Vector2i(23, 23)],
		["cannon", Vector2i(21, 14)],
		["crane", Vector2i(8, 18)],
		["altar", Vector2i(20, 29)],
	]
	for item in placements:
		var result := state.place_building(str(item[0]), item[1])
		if not bool(result["ok"]):
			print("CAPTURE: не удалось поставить %s в %s: %s" % [str(item[0]), str(item[1]), str(result.get("message", ""))])
	for building in state.buildings.duplicate():
		if BuildingRules.is_storage(str(building["kind"])) and int(building["level"]) == 1:
			var up := state.upgrade_building(int(building["id"]))
			if not bool(up["ok"]):
				print("CAPTURE: не удалось улучшить хранилище: ", up.get("message", ""))
	for wall_cell in [Vector2i(27, 20), Vector2i(27, 21), Vector2i(27, 22), Vector2i(28, 22)]:
		var wall_result := state.place_building("wall", wall_cell)
		if not bool(wall_result["ok"]):
			print("CAPTURE: стена не встала в %s: %s" % [str(wall_cell), str(wall_result.get("message", ""))])
	for building in state.buildings:
		if str(building["kind"]) == "wall" and (building["origin"] == Vector2i(27, 22) or building["origin"] == Vector2i(28, 22)):
			var wall_up := state.upgrade_building(int(building["id"]))
			if not bool(wall_up["ok"]):
				print("CAPTURE: не удалось сделать синюю стену: ", wall_up.get("message", ""))
	state.advance(90.0)
	# Показываем правдоподобные остатки в пределах новой вместимости 4000/4000.
	state.resources = {"melnik": 3260, "badlight": 1890}
	main._after_state_changed()
	_clear_message()
	await _frames(2)

	# Главный кадр: обжитая деревня, наведение на скважину Бадлайта.
	main.update_hover_at(_screen_for_cell(Vector2i(23, 17)))
	await _save("stage2_village.png")

	# Профиль игрока со всей дополнительной информацией.
	main.hud.profile_button.pressed.emit()
	await _frames(2)
	await _save("stage2_profile.png")
	main.hud.profile_button.pressed.emit()
	await _frames(1)

	# Окно армии этапа 3: в показательной деревне есть Бар, все трое доступны.
	main.hud._army_button.pressed.emit()
	await _frames(2)
	main.hud.army_panel._cards["egor"]["button"].pressed.emit()
	await _frames(1)
	_clear_message()
	await _save("stage3_army.png")
	main.hud._army_button.pressed.emit()
	await _frames(1)

	# Каталог строительства: выбранная карточка и зелёный призрак на свободной клетке.
	main._deselect_all()
	main.hud._build_button.pressed.emit()
	await _frames(2)
	main.hud.catalogue._cards["melnik_well"].chosen.emit("melnik_well")
	await _frames(1)
	main.update_hover_at(_screen_for_cell(Vector2i(15, 20)))
	await _save("stage2_catalogue.png")
	main._cancel_active_mode()
	await _frames(2)
	_clear_message()

	# Кнопка «i» на карточке открывает отдельное описание постройки.
	main.hud._build_button.pressed.emit()
	await _frames(1)
	main.hud.catalogue._cards["melnik_well"]._info_button.pressed.emit()
	await _frames(2)
	await _save("stage2_info.png")
	main._handle_escape_or_cancel()
	main._handle_escape_or_cancel()
	await _frames(2)

	# Инспектор скважины: добыча идёт сама. Заполняем склад почти до предела,
	# чтобы на кадре был виден излишек, оставшийся в буфере скважины.
	main._handle_normal_click(Vector2i(17, 25))
	await _frames(2)
	_clear_message()
	state.resources["melnik"] = 3900
	state.advance(75.0)
	main._after_state_changed()
	main.update_hover_at(_screen_for_cell(Vector2i(17, 25)))
	await _frames(2)
	await _save("stage2_inspector.png")

	# Крупный план: масштаб 1,15×, подписи остаются компактными.
	main._deselect_all()
	_clear_message()
	main.camera.zoom = Vector2.ONE * 1.15
	main.camera.position = Vector2(0.0, -70.0)
	main.camera.clamp_to_bounds()
	main.hud.set_zoom(main.camera.zoom.x)
	main.buildings.set_view_zoom(main.camera.zoom.x)
	main.update_hover_at((main.hud._resources_row.get_child(0) as Control).get_global_rect().get_center())
	await _save("stage2_closeup.png")

	get_tree().quit(0)


func _clear_message() -> void:
	main.hud._message_serial += 1
	main.hud._message_panel.visible = false


func _screen_for_cell(cell: Vector2i) -> Vector2:
	return main.camera.world_to_screen(IsoMath.cell_to_world(cell, main.grid_size, main.tile_size))


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _save(file_name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://docs/screenshots/" + file_name)
	var error := image.save_png(path)
	print("СНИМОК %s — %dx%d, save_png=%d" % [path, image.get_width(), image.get_height(), error])
	await _frames(1)
