extends Node
## Документационные кадры свободного движения и распределения отряда:
##   squad_move_order.png    — выбранные воины идут по непрерывным маршрутам
##                             к общей клетке, сохраняя интервалы;
##   squad_spread_attack.png — четыре бойца подошли с одной стороны,
##                             распределились вдоль фасада и сразу атакуют.
## Сцена собирает маленькую тренировочную арену поверх настоящего BattleState
## и настоящей боевой сцены. Запуск:
##   godot --path . res://tests/capture_movement_screens.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const SHOT_DIR := "res://docs/screenshots/"
const BAR_ID := 1
const BAR_ORIGIN := Vector2i(30, 30)

var data: Dictionary = {}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	data = GameData.balance
	var battle := _make_arena()
	BattleService.battle = battle
	var scene: Node = BATTLE_SCENE.instantiate()
	add_child(scene)
	await _frames(5)
	scene.set_process(false)
	scene.effects.set_process(false)
	scene._select_all()

	# --- Кадр 1: отряд идёт в клетку (22; 24), видны сглаженные маршруты ---
	scene._order_move_to_cell(Vector2i(22, 24))
	for index in range(40):
		scene._process(0.05)
	scene.camera.zoom = Vector2.ONE * 0.95
	scene.camera.position = IsoMath.flat_to_world(
		Vector2(16, 23), battle.grid_size, battle.tile_size
	)
	scene.camera.clamp_to_bounds()
	scene._process(0.0)
	await _frames(2)
	await _save("squad_move_order.png")

	# --- Кадр 2: четверо подходят с запада и сразу атакуют, не обходя Бар ---
	scene._select_all()
	scene._order_attack_on(BAR_ID)
	for index in range(440):
		scene._process(0.05)
		if battle.outcome != "ongoing":
			break
	scene.camera.zoom = Vector2.ONE * 1.05
	scene.camera.position = IsoMath.flat_to_world(
		Vector2(31, 31), battle.grid_size, battle.tile_size
	)
	scene.camera.clamp_to_bounds()
	scene._process(0.0)
	await _frames(2)
	await _save("squad_spread_attack.png")
	print("CAPTURE_MOVEMENT units=%d ticks=%d bar_hp=%d" % [
		battle.alive_units().size(), battle.ticks, int(battle.building_by_id(BAR_ID)["hp"])
	])
	scene.queue_free()
	await _frames(1)
	BattleService.clear()
	get_tree().quit(0)


func _make_arena() -> BattleState:
	var state := VillageState.create_new(data)
	var battle := BattleState.create_training(data, state, 71)
	battle.buildings.clear()
	battle._occupancy.clear()
	battle.units.clear()
	battle.artem.clear()
	battle.events.clear()
	battle.command_log.clear()
	battle.ticks = 0
	battle.outcome = "ongoing"
	battle.next_unit_id = 1
	battle.reserve = {"kirill": 4, "egor": 0, "lev": 0}
	var footprint := BuildingRules.footprint(data, "bar")
	var max_hp := 100000
	battle.buildings[BAR_ID] = {
		"id": BAR_ID, "kind": "bar", "origin": BAR_ORIGIN, "size": footprint,
		"level": 1, "hp": max_hp, "max_hp": max_hp, "alive": true, "is_wall": false,
	}
	for dy in range(footprint.y):
		for dx in range(footprint.x):
			battle._occupancy[BAR_ORIGIN + Vector2i(dx, dy)] = BAR_ID
	battle._ensure_defense_data()
	for cell in [Vector2i(2, 18), Vector2i(2, 20), Vector2i(2, 22), Vector2i(2, 24)]:
		battle.deploy_unit("kirill", cell)
	return battle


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
