extends Node
## Документационные снимки этапа 5 из настоящего окна игры (1280×720):
## Артём у алтаря, «Дальний залп» Егора, «Разгон бочки» Льва и круги
## перезарядки; «Удар о землю» с оглушением; «Пенный залп» пушки и
## «Полный напор» крана. Использует отдельный временный файл.
## Запуск: godot --path . res://tests/capture_abilities_screens.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_stage5.json"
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
		["cannon", Vector2i(10, 20)], ["crane", Vector2i(8, 20)], ["altar", Vector2i(5, 20)],
		["melnik_well", Vector2i(17, 14)], ["badlight_well", Vector2i(23, 17)],
		["melnik_well", Vector2i(17, 25)], ["badlight_well", Vector2i(23, 23)],
		["melnik_storage", Vector2i(25, 14)], ["badlight_storage", Vector2i(11, 17)],
	]
	for item in placements:
		_print_if_failed(state.place_building(str(item[0]), item[1]), "постройка %s в %s" % [str(item[0]), str(item[1])])
	for kind in ["kirill", "egor", "lev"]:
		_print_if_failed(state.train_unit(kind), "найм %s" % kind)
	var cannon_id := int(state.building_at(Vector2i(10, 20))["id"])
	var crane_id := int(state.building_at(Vector2i(8, 20))["id"])
	var altar_id := int(state.building_at(Vector2i(5, 20))["id"])
	VillageService.save_now()

	await _capture_artem_and_slam(state, cannon_id, crane_id, altar_id)
	await _capture_defense_abilities(state, cannon_id, crane_id)

	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	print("CAPTURE: деревня цела=%s" % str(state.buildings.size() > 0 and state.count_buildings("brewery") == 1))
	get_tree().quit(0)


# ---------------------------------------------------------------------------
# Кадры 1–2: Артём, способности воинов и «Удар о землю»
# ---------------------------------------------------------------------------

func _capture_artem_and_slam(state: VillageState, cannon_id: int, crane_id: int, altar_id: int) -> void:
	BattleService.start_training(state.balance, state, 11)
	var battle: BattleState = BattleService.battle
	if battle == null:
		print("CAPTURE: бой не создан")
		return
	# Кадры способностей: воины стоят вплотную к Алтарю и защитам служебно.
	battle.deploy_buffer_radius = 0.0
	# В бою активны первые две защиты (пушка и кран). Оставляем только алтарь.
	print("CAPTURE: автоактивны %s" % str(battle.active_defense_ids()))
	for defense_id in [cannon_id, crane_id]:
		_print_if_failed(battle.toggle_defense(defense_id), "выключение защиты %d" % defense_id)
	_print_if_failed(battle.toggle_defense(altar_id), "включение алтаря")
	battle.balance = _stationary_balance(battle.balance)
	var deployed: Dictionary = {}
	for order in [["kirill", Vector2i(4, 23)], ["egor", Vector2i(4, 24)], ["lev", Vector2i(4, 25)]]:
		var result := battle.deploy_unit(str(order[0]), order[1])
		_print_if_failed(result, "высадка %s" % str(order[0]))
		if bool(result.get("ok", false)):
			deployed[str(order[0])] = int(result["id"])
	print("CAPTURE: тик %d, активны защиты %s" % [battle.ticks, str(battle.active_defense_ids())])

	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	battle_scene.set_process(false)
	battle_scene.effects.set_process(false)
	battle_scene.camera.zoom = Vector2.ONE * 1.15
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(7, 22), battle.grid_size, battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene.update_pointer(Vector2(1250.0, 710.0))
	battle_scene._process(0.0)

	# Артём выходит после 3 секунд заряда, идёт к Кириллу и замахивается.
	# В момент замаха включаем способности Егора и Льва, чтобы к удару дальний
	# залп и разгон были активны, а на кнопках видны круги перезарядки.
	var abilities_activated := false
	var guard := 0
	while _event_count(battle, "artem_hit", "altar_id", altar_id) == 0 and guard < 500 and battle.outcome == "ongoing":
		battle_scene._process(0.05)
		if not abilities_activated and int(battle.artem.get("windup_ticks", 0)) > 0:
			for kind in ["egor", "lev"]:
				_print_if_failed(battle.activate_attack_ability(int(deployed[kind])), "способность %s" % kind)
			abilities_activated = true
		battle_scene.effects._process(0.05)
		guard += 1
	print("CAPTURE: Артём — тик %d, ударов %d, способности включены=%s" % [
		battle.ticks, _event_count(battle, "artem_hit", "altar_id", altar_id), str(abilities_activated)
	])
	battle_scene.effects._process(0.06)   # вспышка удара в выразительной фазе
	battle_scene._process(0.0)

	# Открываем панель алтаря: способность «Удар о землю» ещё готова.
	var altar_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(Vector2i(6, 21), battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(altar_screen, false)
	battle_scene._process(0.0)
	_hide_message()
	await _frames(2)
	await _save("stage5_artem.png")
	print("CAPTURE: кадр Артёма — дальних выстрелов у Егора=%d, разгон Льва=%s, HP %s" % [
		int(battle.unit_by_id(int(deployed["egor"]))["long_shots_left"]),
		str(battle.unit_by_id(int(deployed["lev"]))["boost_ready"]),
		str([int(battle.unit_by_id(int(deployed["kirill"]))["hp"]), int(battle.unit_by_id(int(deployed["egor"]))["hp"])]),
	])

	# --- Кадр 2: «Удар о землю» через настоящую кнопку панели защиты ---
	battle_scene.effects._process(1.0)   # убираем вспышку первого удара
	battle_scene.hud._defense_ability_button.pressed.emit()
	battle_scene._process(0.0)           # событие artem_slam → синий удар по области
	battle_scene.effects._process(0.16)
	battle_scene._process(0.0)
	await _frames(2)
	await _save("stage5_slam.png")
	print("CAPTURE: «Удар о землю» — тик %d, оглушены: Кирилл=%d, Егор=%d, Лев=%d" % [
		battle.ticks,
		int(battle.unit_by_id(int(deployed["kirill"]))["stun_ticks"]),
		int(battle.unit_by_id(int(deployed["egor"]))["stun_ticks"]),
		int(battle.unit_by_id(int(deployed["lev"]))["stun_ticks"]),
	])

	battle_scene.queue_free()
	battle_scene = null
	await _frames(1)
	BattleService.clear()


# ---------------------------------------------------------------------------
# Кадр 3: «Пенный залп» пушки и «Полный напор» крана
# ---------------------------------------------------------------------------

func _capture_defense_abilities(state: VillageState, cannon_id: int, crane_id: int) -> void:
	BattleService.start_training(state.balance, state, 22)
	var battle: BattleState = BattleService.battle
	if battle == null:
		print("CAPTURE: второй бой не создан")
		return
	battle.deploy_buffer_radius = 0.0
	battle.balance = _stationary_balance(battle.balance)
	# Автоактивны пушка и кран — обе способности будут видны одновременно.
	print("CAPTURE: активны защиты %s" % str(battle.active_defense_ids()))
	# Отряд в зоне и пушки, и крана, но вдали от алтаря, чтобы виден был бой защит.
	for order in [["egor", Vector2i(4, 17)], ["kirill", Vector2i(4, 18)], ["lev", Vector2i(4, 19)]]:
		_print_if_failed(battle.deploy_unit(str(order[0]), order[1]), "высадка %s" % str(order[0]))

	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	battle_scene.set_process(false)
	battle_scene.effects.set_process(false)
	battle_scene.camera.zoom = Vector2.ONE * 0.95
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(9, 19), battle.grid_size, battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene.update_pointer(Vector2(1250.0, 710.0))
	battle_scene._process(0.0)

	# 60 тиков заряда: на 60-м пушка делает первый обычный выстрел.
	var guard := 0
	while guard < 100 and (
		int(battle.building_by_id(cannon_id)["arm_ticks_left"]) > 0
		or int(battle.building_by_id(crane_id)["arm_ticks_left"]) > 0
	):
		battle_scene._process(0.05)
		battle_scene.effects._process(0.05)
		guard += 1
	print("CAPTURE: защиты заряжены на тике %d" % battle.ticks)
	_print_if_failed(battle.activate_defense_ability(cannon_id), "пенный залп")
	_print_if_failed(battle.activate_defense_ability(crane_id), "полный напор")

	# Ждём следующий выстрел пушки — он уже пенным залпом.
	guard = 0
	while not _has_salvo_fire(battle, cannon_id) and guard < 100 and battle.outcome == "ongoing":
		battle_scene._process(0.05)
		battle_scene.effects._process(0.05)
		guard += 1
	var salvo_tick := battle.ticks
	# Снаряд долетает и взрывается (событие уже породило salvo-снаряд).
	battle_scene.effects._process(0.24)
	# Ещё один тик крана: свежая усиленная струя рядом с пенным взрывом.
	battle_scene._process(0.05)
	battle_scene.effects._process(0.10)
	battle_scene._process(0.0)
	print("CAPTURE: пенный залп на тике %d, струй %d, напор=%d, перегрев=%d, снарядов %d, всплесков %d" % [
		salvo_tick, int(battle_scene.effects.sprays_spawned),
		int(battle.building_by_id(crane_id)["pressure_ticks"]),
		int(battle.building_by_id(crane_id)["overheat_ticks"]),
		int(battle_scene.effects.cannon_shots_spawned), int(battle_scene.effects.splashes_spawned),
	])

	# Открываем панель крана: «Включено · полный напор», способность на перезарядке.
	var crane_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(Vector2i(8, 20), battle.grid_size, battle.tile_size)
	)
	battle_scene._handle_click(crane_screen, false)
	battle_scene._process(0.0)
	_hide_message()
	await _frames(2)
	await _save("stage5_defense_abilities.png")

	battle_scene.queue_free()
	battle_scene = null
	await _frames(1)
	BattleService.clear()


# ---------------------------------------------------------------------------
# Вспомогательные методы
# ---------------------------------------------------------------------------

func _stationary_balance(source: Dictionary) -> Dictionary:
	## Воины атакующего стоят на месте, чтобы кадр и урон были предсказуемы.
	## Скорость Артёма не меняем — он должен подойти и ударить.
	var copy: Dictionary = source.duplicate(true)
	for kind in ["kirill", "egor", "lev"]:
		copy["fighters"][kind]["speed_cells_per_second"] = 0.0
	return copy


func _print_if_failed(result: Dictionary, what: String) -> void:
	if not bool(result.get("ok", false)):
		print("CAPTURE: не удалось: %s — %s" % [what, str(result.get("message", "нет причины"))])


func _event_count(battle: BattleState, event_type: String, key: String = "", key_value: int = -1) -> int:
	var count := 0
	for event in battle.events:
		if str(event.get("type", "")) != event_type:
			continue
		if key != "" and int(event.get(key, -1)) != key_value:
			continue
		count += 1
	return count


func _has_salvo_fire(battle: BattleState, defense_id: int) -> bool:
	for event in battle.events:
		if str(event.get("type", "")) == "defense_fire" and int(event.get("defense_id", -1)) == defense_id and bool(event.get("salvo", false)):
			return true
	return false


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
