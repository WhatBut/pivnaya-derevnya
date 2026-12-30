extends Node
## Документационные снимки этапа 6 из настоящего окна игры (1280×720):
## итог первого раунда со звёздами, подготовка защитника с выбором защит и
## режимов, экран победителя матча с наградами. Использует временный файл.
## Запуск: godot --path . res://tests/capture_match_screens.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_stage6.json"
const SHOT_DIR := "res://docs/screenshots/"

var battle_scene: Node


func _ready() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 500000, "badlight": 500000}
	_print_if_failed(state.upgrade_building(int(state.brewery()["id"])), "Пивоварня 2")
	var placements := [
		["bar", Vector2i(24, 5)],
		["cannon", Vector2i(10, 20)], ["crane", Vector2i(8, 20)], ["cannon", Vector2i(6, 20)],
		["melnik_well", Vector2i(17, 14)], ["badlight_well", Vector2i(23, 17)],
		["melnik_well", Vector2i(17, 25)], ["badlight_well", Vector2i(23, 23)],
		["melnik_storage", Vector2i(25, 14)], ["badlight_storage", Vector2i(11, 17)],
	]
	for item in placements:
		_print_if_failed(state.place_building(str(item[0]), item[1]), "постройка %s" % str(item[0]))
	for kind in ["kirill", "egor", "lev"]:
		_print_if_failed(state.train_unit(kind), "найм %s" % kind)
	state.resources = {"melnik": 600, "badlight": 400}
	VillageService.save_now()

	var started := MatchService.start_match(state.balance, state, 17)
	if not bool(started.get("ok", false)):
		print("CAPTURE: матч не создан — %s" % str(started.get("message", "")))
		get_tree().quit(1)
		return
	var match_state: MatchState = MatchService.match_state
	match_state.bots.clear()   # кадры этапа 6 сняты с предсказуемой заглушкой
	match_state.bot_difficulty = ""
	print("CAPTURE: матч — %d раунда, стартовая армия %s, ресурсы %s" % [
		match_state.total_rounds(), str(state.army), str(state.resources)
	])

	# --- Первый раунд играем моделью: игрок атакует чужую эталонную деревню ---
	if not match_state.begin_battle():
		print("CAPTURE: не удалось начать первый бой")
		get_tree().quit(1)
		return
	for defense_id in match_state.battle.active_defense_ids():
		match_state.battle.toggle_defense(int(defense_id))
	for building in match_state.battle.buildings.values():
		if not bool(building.get("is_wall", false)):
			building["hp"] = 1
	for order in [["kirill", Vector2i(4, 20)], ["egor", Vector2i(4, 21)], ["lev", Vector2i(4, 22)]]:
		_print_if_failed(match_state.deploy_attacker_unit(str(order[0]), order[1]), "высадка %s" % str(order[0]))
	var guard := 0
	while match_state.phase == "battle" and guard < 4000:
		match_state.tick()
		guard += 1
	var first: Dictionary = match_state.round_result
	print("CAPTURE: раунд 1 — тик %d, звёзд %d, разрушено %d%%, причина %s" % [
		match_state.battle.ticks, int(first.get("stars", 0)),
		int(first.get("destruction_percent", 0.0)), str(first.get("end_reason", "")),
	])
	await _capture_round_result(match_state)

	# --- Второй раунд: игрок защищает свою деревню ---
	var round_result := MatchService.start_next_round()
	if not bool(round_result.get("ok", false)):
		print("CAPTURE: не удалось перейти ко второму раунду")
		get_tree().quit(1)
		return
	match_state = MatchService.match_state
	await _capture_preparation(match_state)

	# --- Бой защитника: пушки быстро снимают слабых врагов ---
	if battle_scene.match_hud._start_button.visible:
		battle_scene.match_hud._start_button.pressed.emit()
		battle_scene._process(0.0)
	for building in match_state.battle.buildings.values():
		building["hp"] = 1000000
		building["max_hp"] = 1000000
	for unit in match_state.battle.units.values():
		unit["hp"] = 1
	guard = 0
	while match_state.phase == "battle" and guard < 3950:
		battle_scene._process(0.05)
		guard += 1
	var second: Dictionary = match_state.round_result
	print("CAPTURE: раунд 2 — тик %d, звёзд %d, разрушено %d%%, причина %s" % [
		match_state.battle.ticks, int(second.get("stars", 0)),
		int(second.get("destruction_percent", 0.0)), str(second.get("end_reason", "")),
	])
	print("CAPTURE: итог матча — победитель %s, ресурсы игрока %s, армия %s" % [
		str(match_state.match_result.get("winner", "")), str(state.resources), str(state.army)
	])
	battle_scene.camera.zoom = Vector2.ONE * 0.75
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(18, 18), battle_scene.grid_size, battle_scene.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._process(0.0)
	await _frames(2)
	await _save("stage6_winner.png")
	if state.resources != {"melnik": 780, "badlight": 500}:
		print("CAPTURE: ВНИМАНИЕ, неожиданные ресурсы после матча: %s" % str(state.resources))

	battle_scene.queue_free()
	battle_scene = null
	await _frames(1)
	MatchService.finish_match()
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	print("CAPTURE: деревня цела=%s" % str(state.buildings.size() > 0 and state.count_buildings("brewery") == 1))
	get_tree().quit(0)


func _capture_round_result(match_state: MatchState) -> void:
	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	battle_scene.set_process(false)
	battle_scene.camera.zoom = Vector2.ONE * 0.75
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(18, 18), match_state.battle.grid_size, match_state.battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._process(0.0)
	await _frames(2)
	_hide_message()
	await _frames(1)
	await _save("stage6_round_result.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(1)


func _capture_preparation(match_state: MatchState) -> void:
	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	battle_scene.set_process(false)
	battle_scene.camera.zoom = Vector2.ONE * 0.9
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(9, 20), match_state.battle.grid_size, match_state.battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._process(0.0)
	# Выбираем активный кран: панель показывает подготовку и запрет способности.
	battle_scene._handle_click(_screen_for_cell(Vector2i(8, 20)), false)
	battle_scene._process(0.0)
	_hide_message()
	await _frames(2)
	await _save("stage6_preparation.png")


func _screen_for_cell(cell: Vector2i) -> Vector2:
	return battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(cell, battle_scene.grid_size, battle_scene.tile_size)
	)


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
