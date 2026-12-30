extends Node
## Документационные снимки этапа 4 из настоящего окна игры (1280×720):
## огонь пушки и крана с открытой панелью защиты, отказ третьему активному
## сооружению и итоговый экран поражения. Использует отдельный временный файл.
## Запуск: godot --path . res://tests/capture_defense_screens.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_stage4.json"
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
		["cannon", Vector2i(5, 20)], ["cannon", Vector2i(7, 20)],
		["crane", Vector2i(9, 20)], ["crane", Vector2i(11, 20)],
		["altar", Vector2i(13, 20)],
		["melnik_well", Vector2i(17, 14)], ["badlight_well", Vector2i(23, 17)],
		["melnik_well", Vector2i(17, 25)], ["badlight_well", Vector2i(23, 23)],
		["melnik_storage", Vector2i(25, 14)], ["badlight_storage", Vector2i(11, 17)],
	]
	for item in placements:
		_print_if_failed(state.place_building(str(item[0]), item[1]), "постройка %s в %s" % [str(item[0]), str(item[1])])
	for kind in ["kirill", "egor", "lev"]:
		_print_if_failed(state.train_unit(kind), "найм %s" % kind)
	var cannon1_id := int(state.building_at(Vector2i(5, 20))["id"])
	var cannon2_id := int(state.building_at(Vector2i(7, 20))["id"])
	var crane1_id := int(state.building_at(Vector2i(9, 20))["id"])
	var crane2_id := int(state.building_at(Vector2i(11, 20))["id"])
	VillageService.save_now()

	# --- Кадр 1–2: огонь пушки и крана, открытая панель крана, лимит ---
	BattleService.start_training(state.balance, state, 1)
	var battle: BattleState = BattleService.battle
	if battle == null:
		print("CAPTURE: бой не создан")
		get_tree().quit(1)
		return
	# Документационный кадр обороны: воины ставятся вплотную к защитам служебно.
	battle.deploy_buffer_radius = 0.0
	# Автоактивны первые две пушки; включаем вместо второй пушки первый кран.
	battle.toggle_defense(cannon2_id)
	battle.toggle_defense(crane1_id)
	battle.set_defense_aim_mode(crane1_id, "until_end")
	for order in [["kirill", Vector2i(4, 20)], ["egor", Vector2i(4, 21)], ["lev", Vector2i(4, 22)]]:
		var deploy_result := battle.deploy_unit(str(order[0]), order[1])
		_print_if_failed(deploy_result, "высадка %s" % str(order[0]))
	# 59 тиков: бойцы уже бьют пушку, но защиты ещё заряжаются (60-й тик — первый залп).
	battle.advance_ticks(59)
	print("CAPTURE: тик %d, исход %s, активны защиты %s" % [battle.ticks, battle.outcome, str(battle.active_defense_ids())])

	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	battle_scene.set_process(false)   # дальше двигаем бой только вручную
	battle_scene.camera.zoom = Vector2.ONE * 0.95
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(10, 20), battle.grid_size, battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._process(0.0)
	# Выбираем кран (панель защиты) и наводимся на повреждённую пушку (её HP-бар).
	var crane1_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(Vector2i(9, 20), battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(crane1_screen, false)
	var cannon1_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(Vector2i(5, 20), battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(cannon1_screen)
	battle_scene._process(0.05)      # ровно 60-й тик: первый выстрел пушки и струя крана
	battle_scene.effects._process(0.04)
	battle_scene.effects.set_process(false)   # замораживаем эффекты в выразительной фазе
	battle_scene._process(0.0)
	await _frames(1)
	_hide_message()
	await _frames(1)
	await _save("stage4_defense.png")
	print("CAPTURE: огонь — выстрелов %d, струй %d" % [
		int(battle_scene.effects.cannon_shots_spawned), int(battle_scene.effects.sprays_spawned)
	])

	# Кадр 2: пытаемся включить четвёртый слот (третий активный) — отказ с сообщением.
	var crane2_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(Vector2i(11, 20), battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(crane2_screen, false)
	battle_scene.hud._defense_toggle.pressed.emit()
	battle_scene._process(0.0)
	await _frames(2)
	await _save("stage4_limit.png")

	battle_scene.queue_free()
	battle_scene = null
	BattleService.clear()
	await _frames(1)

	# --- Кадр 3: поражение, когда весь отряд погиб и резерв пуст ---
	BattleService.start_training(state.balance, state, 2)
	var losing: BattleState = BattleService.battle
	losing.deploy_buffer_radius = 0.0
	losing.balance = _stationary_balance(losing.balance)
	for building in losing.buildings.values():
		if losing.is_defense_kind(str(building["kind"])):
			building["hp"] = 100000
			building["max_hp"] = 100000
	for order in [["kirill", Vector2i(4, 20)], ["egor", Vector2i(4, 21)], ["lev", Vector2i(4, 22)]]:
		losing.deploy_unit(str(order[0]), order[1])
	# Обе пушки активны по умолчанию и расстреливают неподвижный отряд.
	var guard := 0
	while losing.outcome == "ongoing" and guard < 3000:
		losing.tick()
		guard += 1
	print("CAPTURE: поражение — тик %d, исход %s, живых воинов %d" % [
		losing.ticks, losing.outcome, losing.alive_units().size()
	])
	# Для чистого кадра оставляем только событие исхода (без старых снарядов).
	losing.events.clear()
	losing.events.append({"type": "outcome", "outcome": losing.outcome})
	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	battle_scene.set_process(false)
	battle_scene.camera.zoom = Vector2.ONE * 0.72
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(12, 20), losing.grid_size, losing.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._process(0.0)
	await _frames(3)
	_hide_message()
	await _frames(1)
	await _save("stage4_defeat.png")
	print("CAPTURE: деревня цела=%s" % str(state.buildings.size() > 0 and state.count_buildings("brewery") == 1))

	battle_scene.queue_free()
	await _frames(1)
	BattleService.clear()
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0)


func _stationary_balance(source: Dictionary) -> Dictionary:
	var copy: Dictionary = source.duplicate(true)
	for kind in ["kirill", "egor", "lev"]:
		copy["fighters"][kind]["speed_cells_per_second"] = 0.0
	return copy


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
