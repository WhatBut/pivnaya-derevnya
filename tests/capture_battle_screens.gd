extends Node
## Документационные снимки этапа 3 из настоящего окна игры (1280×720):
## тренировочный бой, высадка, приказ и итог. Использует отдельный временный
## файл сохранения и не трогает деревню игрока.
## Запуск: godot --path . res://tests/capture_battle_screens.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_stage3.json"
const SHOT_DIR := "res://docs/screenshots/"

var battle_scene: Node


func _ready() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 500000, "badlight": 500000}
	var brewery_up := state.upgrade_building(int(state.brewery()["id"]))
	_print_if_failed(brewery_up, "Пивоварня 2")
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
		_print_if_failed(state.place_building(str(item[0]), item[1]), "постройка %s в %s" % [str(item[0]), str(item[1])])
	for building in state.buildings.duplicate():
		if BuildingRules.is_storage(str(building["kind"])) and int(building["level"]) == 1:
			_print_if_failed(state.upgrade_building(int(building["id"])), "улучшение хранилища")
	# Ряд стен перед Пивоварней: южные жёлтые стены и две синие.
	for wall_cell in [Vector2i(16, 19), Vector2i(16, 20), Vector2i(16, 21), Vector2i(16, 22)]:
		_print_if_failed(state.place_building("wall", wall_cell), "стена %s" % str(wall_cell))
	for building in state.buildings.duplicate():
		if str(building["kind"]) == "wall" and building["origin"] in [Vector2i(16, 21), Vector2i(16, 22)]:
			_print_if_failed(state.upgrade_building(int(building["id"])), "синяя стена")
	var wall_ids := {}
	for building in state.buildings:
		if str(building["kind"]) == "wall":
			wall_ids[building["origin"]] = int(building["id"])
	# Армия: 2 Кирилла, 2 Егора, 1 Лев на поле и один Кирилл в резерве.
	for kind in ["kirill", "kirill", "kirill", "egor", "egor", "lev"]:
		_print_if_failed(state.train_unit(kind), "найм %s" % kind)
	VillageService.save_now()
	var army_before := state.army.duplicate()

	BattleService.start_training(state.balance, state, 1)
	var battle: BattleState = BattleService.battle
	if battle == null:
		print("CAPTURE: бой не создан")
		get_tree().quit(1)
		return
	# Это документация этапа 3 (чистый штурм): защиты выключаем, чтобы не
	# смешивать её с огнём этапа 4. Для кадров защиты есть capture_defense_screens.
	for defense_id in battle.active_defense_ids():
		battle.toggle_defense(defense_id)
	var deployed := []
	for order in [
		["kirill", Vector2i(4, 20)], ["kirill", Vector2i(3, 24)],
		["egor", Vector2i(3, 20)], ["egor", Vector2i(2, 23)],
		["lev", Vector2i(2, 26)],
	]:
		var result := battle.deploy_unit(str(order[0]), order[1])
		_print_if_failed(result, "высадка %s в %s" % [str(order[0]), str(order[1])])
		if bool(result["ok"]):
			deployed.append({"id": int(result["id"]), "kind": str(order[0])})
	# Приказы: Кириллы ломают стены, Егоры и Лев сосредоточены на стенах и Пивоварне.
	battle.order_attack(_ids_of(deployed, "kirill", 0, 1), int(wall_ids.get(Vector2i(16, 20), -1)))
	battle.order_attack(_ids_of(deployed, "kirill", 1, 2), int(wall_ids.get(Vector2i(16, 22), -1)))
	battle.order_attack(_ids_of(deployed, "egor", 0, 2), int(wall_ids.get(Vector2i(16, 19), -1)))
	battle.order_attack(_ids_of(deployed, "lev", 0, 1), int(wall_ids.get(Vector2i(16, 21), -1)))
	# Даём бою немного времени: часть стен уже разрушена, бой продолжается.
	battle.advance_ticks(330)
	print("CAPTURE: тик %d, исход %s, живо построек %d, событий %d" % [
		battle.ticks, battle.outcome,
		battle.buildings.values().filter(func(b: Dictionary) -> bool: return bool(b["alive"])).size(),
		battle.events.size(),
	])
	BattleService.battle = battle

	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	await _frames(4)
	battle_scene.set_process(false)
	battle_scene._process(0.0)
	await _frames(2)
	_hide_message()

	# Приближаем камеру к месту боя и выбираем двух воинов для колец и маршрутов.
	battle_scene.camera.zoom = Vector2.ONE * 0.86
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(13, 21), battle.grid_size, battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	var selected_ids: Array[int] = [int(deployed[0]["id"]), int(deployed[3]["id"])]
	battle_scene._selected = selected_ids
	battle_scene._refresh_selection_ui()
	battle_scene._process(0.0)
	var hover_cell := Vector2i(16, 20)
	var hover_pos: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(hover_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(hover_pos)
	battle_scene._process(0.0)
	await _frames(2)
	_hide_message()
	await _save("stage3_battle.png")

	# Режим высадки: зелёный маркер на допустимой клетке и подсвеченная кнопка резерва.
	battle_scene._selected.clear()
	battle_scene._refresh_selection_ui()
	battle_scene._on_deploy_type_selected("kirill")
	await _frames(1)
	# Клетка 4:25 — заведомо внешняя полоса.
	var deploy_pos: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(Vector2i(4, 25), battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(deploy_pos)
	battle_scene._process(0.0)
	await _frames(2)
	_hide_message()
	await _save("stage3_battle_deploy.png")
	battle_scene._set_deploy_kind("")

	# Доводим бой до победы и снимаем итоговый оверлей.
	var iterations := 0
	while battle.outcome == "ongoing" and iterations < 6000:
		battle_scene._process(0.25)
		iterations += 1
	battle_scene._process(0.0)
	await _frames(3)
	_hide_message()
	await _frames(1)
	print("CAPTURE: победа=%s, итераций=%d, тиков=%d" % [str(battle.outcome), iterations, battle.ticks])
	await _save("stage3_victory.png")

	# Чистим временные данные и проверяем, что деревня не пострадала.
	var village_ok := state.buildings.size() > 0 and state.count_buildings("brewery") == 1
	print("CAPTURE: деревня цела=%s, армия до боя=%s, после=%s" % [str(village_ok), str(army_before), str(state.army)])
	battle_scene.queue_free()
	await _frames(1)
	BattleService.clear()
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0)


func _ids_of(deployed: Array, kind: String, from_index: int, count: int) -> Array:
	var result: Array = []
	var seen := 0
	for entry in deployed:
		if str(entry["kind"]) != kind:
			continue
		if seen >= from_index and result.size() < count:
			result.append(int(entry["id"]))
		seen += 1
	return result


func _print_if_failed(result: Dictionary, what: String) -> void:
	if not bool(result.get("ok", false)):
		print("CAPTURE: не удалось: %s — %s" % [what, str(result.get("message", "нет причины"))])


func _hide_message() -> void:
	if battle_scene != null:
		var hud = battle_scene.hud
		hud._message_serial += 1
		hud._message_panel.visible = false


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _save(file_name: String) -> void:
	await _frames(2)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(SHOT_DIR + file_name)
	var error := image.save_png(path)
	print("СНИМОК %s — %dx%d, save_png=%d" % [path, image.get_width(), image.get_height(), error])
