extends Node
## Документационные кадры обновлений: соединяемые стены, приближение 2,2x,
## включённый и выключенный круг площади. Запуск в обычном окне Godot:
##   godot --path . --quit-after 2400 res://tests/capture_upgrade_details.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_upgrade_details.json"
const SHOT_WALLS := "res://docs/screenshots/upgrade_walls_closeup.png"
const SHOT_ZOOM := "res://docs/screenshots/upgrade_zoom_brewery.png"
const SHOT_CIRCLE_ON := "res://docs/screenshots/plaza_circle_on.png"
const SHOT_CIRCLE_OFF := "res://docs/screenshots/plaza_circle_off.png"
const SHOT_RUBBLE := "res://docs/screenshots/upgrade_rubble_closeup.png"
const RUBBLE_VIEW_SCRIPT: Script = preload("res://scenes/battle/rubble_view.gd")

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _shot(path: String) -> int:
	for _index in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(path))
	print("UPGRADE_SHOT %s %dx%d save_png=%d" % [path, image.get_width(), image.get_height(), error])
	return error


func _camera(zoom_value: float, world_center: Vector2) -> void:
	main.camera.zoom = Vector2(zoom_value, zoom_value)
	main.camera.position = world_center
	main.camera.call("clamp_to_bounds")
	main.buildings.call("set_view_zoom", zoom_value)
	main.hud.set_zoom(zoom_value)


func _hide_message() -> void:
	main.hud._message_serial += 1
	main.hud._message_panel.visible = false


var main: Node = null


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	GameData.plaza_circle_enabled = true
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 900000, "badlight": 900000}
	var brewery_id := int(state.brewery()["id"])
	var upgraded := state.upgrade_building(brewery_id)
	if not bool(upgraded.get("ok", false)):
		_failures += 1
		print("UPGRADE_FAILED ", upgraded.get("message", ""))

	# П-образная стена: левая колонна жёлтая, верх и правая колонна синие.
	# В углах и на стыках видны соединительные секции.
	for y in range(29, 38):
		for x in [22, 30]:
			_place_wall(state, Vector2i(x, y), (x == 30))
	for x in range(23, 30):
		_place_wall(state, Vector2i(x, 29), true)
	# Ветвь вверх от угла (22,29): Т-развилка с одной тумбой на узле.
	for y in range(25, 29):
		_place_wall(state, Vector2i(22, y), false)
	state.resources = {"melnik": 1200, "badlight": 800}
	VillageService.save_now()

	main = MAIN_SCENE.instantiate()
	add_child(main)
	for _index in range(8):
		await get_tree().process_frame
	main.set_process(false)
	_hide_message()
	print("UPGRADE_BUILDINGS ", state.buildings.size())

	# 1. Стены крупным планом без HUD.
	main.hud.visible = false
	_camera(1.25, IsoMath.cell_to_world(Vector2i(26, 33), main.grid_size, main.tile_size))
	var err_walls := await _shot(SHOT_WALLS)

	# 2. Максимальное приближение: проверка чёткости текстур.
	_camera(2.2, IsoMath.flat_to_world(Vector2(34.5, 35.0), main.grid_size, main.tile_size))
	var err_zoom := await _shot(SHOT_ZOOM)

	# 3. Круг площади включён.
	main.hud.visible = true
	_camera(0.62, Vector2.ZERO)
	_hide_message()
	var err_on := await _shot(SHOT_CIRCLE_ON)

	# 4. Круг выключен: кнопка в HUD и дорожки без центральной площади.
	main._toggle_plaza_circle()
	for _index in range(3):
		await get_tree().process_frame
	_hide_message()
	var circle_off_ok: bool = not bool(main.decor.get("circle_enabled"))
	if not circle_off_ok:
		_failures += 1
		print("CIRCLE_TOGGLE_FAILED")
	var err_off := await _shot(SHOT_CIRCLE_OFF)

	# 5. Круг снова включён; рядом показываем 3D-руины всех четырёх размеров.
	main._toggle_plaza_circle()
	await get_tree().process_frame
	main.hud.visible = false
	var rubles: Array = []
	for spec in [
		{"id": 101, "origin": Vector2i(23, 38), "size": Vector2i(4, 4)},
		{"id": 102, "origin": Vector2i(27, 38), "size": Vector2i(3, 3)},
		{"id": 103, "origin": Vector2i(24, 42), "size": Vector2i(2, 2)},
		{"id": 104, "origin": Vector2i(28, 42), "size": Vector2i(1, 1)},
	]:
		var rubble: Node2D = RUBBLE_VIEW_SCRIPT.new()
		rubble.call("setup", {
			"id": int(spec["id"]), "origin": spec["origin"], "size": spec["size"],
			"kind": "wall" if int(spec["size"].x) == 1 else "bar",
			"is_wall": int(spec["size"].x) == 1,
		}, main.grid_size, main.tile_size)
		main.get_node("World/Buildings").add_child(rubble)
		rubles.append(rubble)
	_camera(1.15, IsoMath.flat_to_world(Vector2(26.5, 36.0), main.grid_size, main.tile_size))
	var err_rubble := await _shot(SHOT_RUBBLE)
	for rubble in rubles:
		rubble.queue_free()

	GameData.plaza_circle_enabled = true
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0 if err_walls == OK and err_zoom == OK and err_on == OK and err_off == OK and err_rubble == OK and _failures == 0 else 1)


func _place_wall(state: VillageState, cell: Vector2i, blue: bool) -> void:
	var placed := state.place_building("wall", cell)
	if not bool(placed.get("ok", false)):
		_failures += 1
		print("UPGRADE_WALL_FAILED ", cell, " ", placed.get("message", ""))
		return
	if blue:
		var up := state.upgrade_building(int(placed["id"]))
		if not bool(up.get("ok", false)):
			_failures += 1
			print("UPGRADE_WALL_COLOR_FAILED ", cell, " ", up.get("message", ""))
