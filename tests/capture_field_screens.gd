extends Node
## Парадная деревня на фоне оформленной фермерской округи: широкий кадр с
## минимальным масштабом, круговой обзор вокруг центра и подсказка профиля.
## Запуск в обычном окне Godot:
##   godot --path . --quit-after 1200 res://tests/capture_field_screens.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_field.json"
const SHOT_WIDE := "res://docs/screenshots/field_village_wide.png"
const SHOT_ORBIT := "res://docs/screenshots/field_village_orbit.png"
const SHOT_CONTROLS := "res://docs/screenshots/field_controls_profile.png"

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _place(state: VillageState, kind: String, origin: Vector2i, upgrades: int = 0) -> int:
	var placed := state.place_building(kind, origin)
	if not bool(placed.get("ok", false)):
		_failures += 1
		print("FIELD_CAPTURE_PLACE_FAILED ", kind, " ", origin, " ", placed.get("message", ""))
		return -1
	var building_id := int(placed["id"])
	for _index in range(upgrades):
		var upgraded := state.upgrade_building(building_id)
		if not bool(upgraded.get("ok", false)):
			_failures += 1
			print("FIELD_CAPTURE_UPGRADE_FAILED ", kind, " ", building_id, " ", upgraded.get("message", ""))
			break
	return building_id


func _shot(path: String) -> int:
	for _index in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(path))
	print("FIELD_CAPTURE_SHOT %s %dx%d save_png=%d" % [path, image.get_width(), image.get_height(), error])
	return error


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 900000, "badlight": 900000}
	var brewery_id := int(state.brewery()["id"])
	state.upgrade_building(brewery_id)
	_place(state, "bar", Vector2i(28, 33), 1)
	_place(state, "badlight_storage", Vector2i(38, 33), 3)
	_place(state, "melnik_storage", Vector2i(28, 28), 7)
	_place(state, "cannon", Vector2i(37, 29), 1)
	_place(state, "crane", Vector2i(39, 37), 1)
	_place(state, "altar", Vector2i(28, 38))
	_place(state, "melnik_well", Vector2i(32, 29), 2)
	_place(state, "badlight_well", Vector2i(35, 38), 2)
	_place(state, "melnik_well", Vector2i(42, 33))
	_place(state, "badlight_well", Vector2i(32, 41))
	for y in range(33, 37):
		_place(state, "wall", Vector2i(25, y))
	for x in range(41, 45):
		_place(state, "wall", Vector2i(x, 37))
	state.resources = {"melnik": 1250, "badlight": 860}
	VillageService.save_now()
	print("FIELD_CAPTURE_BUILDINGS ", state.buildings.size(), " FAILURES ", _failures)

	var main: Node = MAIN_SCENE.instantiate()
	add_child(main)
	for _index in range(10):
		await get_tree().process_frame
	main.set_process(false)
	main.hud._message_serial += 1
	main.hud._message_panel.visible = false
	var field = main.get_node("World/FieldBackdrop")
	print(
		"FIELD_CAPTURE_BACKGROUND ", field.texture.get_width(), "x", field.texture.get_height(),
		" camera_min_zoom=", main.camera.min_zoom,
		" map_bounds=", main.camera.map_bounds
	)

	# Широкий кадр: минимальный масштаб 0,18× и обзор, сдвинутый на 270°:
	# камера уходит к дальней реке, и она попадает в верхнюю часть кадра.
	# Игровое поле 70 × 70 целиком остаётся в кадре, а вокруг — округа.
	main.camera.zoom = Vector2.ONE * 0.18
	main.camera.position = main.camera.map_bounds.get_center()
	main.buildings.set_view_zoom(0.18)
	main.camera.orbit_by(deg_to_rad(270.0))
	main.buildings.set_view_zoom(0.18)
	var err_wide := await _shot(SHOT_WIDE)

	# Приближенный обзор: тот же круговой сдвиг на 160°, масштаб 0,62×.
	main.camera.zoom = Vector2.ONE * 0.62
	main.camera.position = main.camera.map_bounds.get_center()
	main.camera.clamp_to_bounds()
	main.buildings.set_view_zoom(0.62)
	main.camera.orbit_by(deg_to_rad(160.0))
	main.buildings.set_view_zoom(0.62)
	var err_orbit := await _shot(SHOT_ORBIT)

	# Подсказка профиля с Q / E и СКМ-перетаскиванием.
	main.camera.zoom = Vector2.ONE * 0.62
	main.camera.position = main.camera.map_bounds.get_center()
	main.camera.clamp_to_bounds()
	main.buildings.set_view_zoom(0.62)
	if not main.hud._profile_open:
		main.hud.profile_button.pressed.emit()
	await get_tree().process_frame
	var err_controls := await _shot(SHOT_CONTROLS)

	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0 if err_wide == OK and err_orbit == OK and err_controls == OK and _failures == 0 else 1)
