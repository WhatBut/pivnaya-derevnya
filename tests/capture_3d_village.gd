extends Node
## Парадная деревня в новой 3D-стилистике: все виды построек, разные уровни,
## 3D-площадь, авеню, кипарисы и кашпо. Запуск в обычном окне Godot:
##   godot --path . --quit-after 900 res://tests/capture_3d_village.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_3d_village.json"
const SHOT_WIDE := "res://docs/screenshots/3d_village.png"
const SHOT_CLOSE := "res://docs/screenshots/3d_village_closeup.png"
const SHOT_FULL := "res://docs/screenshots/3d_village_full.png"

var _failures := 0


func _ready() -> void:
	_run.call_deferred()


func _place(state: VillageState, kind: String, origin: Vector2i, upgrades: int = 0) -> int:
	var placed := state.place_building(kind, origin)
	if not bool(placed.get("ok", false)):
		_failures += 1
		print("SHOWCASE_PLACE_FAILED ", kind, " ", origin, " ", placed.get("message", ""))
		return -1
	var building_id := int(placed["id"])
	for _index in range(upgrades):
		var upgraded := state.upgrade_building(building_id)
		if not bool(upgraded.get("ok", false)):
			_failures += 1
			print("SHOWCASE_UPGRADE_FAILED ", kind, " ", building_id, " ", upgraded.get("message", ""))
			break
	return building_id


func _shot(path: String, preview := false) -> int:
	for _index in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if preview:
		image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
	var error := image.save_png(ProjectSettings.globalize_path(path))
	print("SHOWCASE_SHOT %s %dx%d save_png=%d" % [path, image.get_width(), image.get_height(), error])
	return error


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 900000, "badlight": 900000}
	var brewery_id := int(state.brewery()["id"])
	var brewery_upgrade := state.upgrade_building(brewery_id)
	if not bool(brewery_upgrade.get("ok", false)):
		_failures += 1
		print("SHOWCASE_BREWERY_UPGRADE_FAILED ", brewery_upgrade.get("message", ""))

	# A balanced village around the central brewery; each footprint is kept clear.
	_place(state, "bar", Vector2i(28, 33), 1)                       # 3 x 3, Bar 2
	_place(state, "badlight_storage", Vector2i(38, 33), 3)          # 3 x 3, tier 2 (level 4)
	_place(state, "melnik_storage", Vector2i(28, 28), 7)            # 3 x 3, tier 3 (level 8)
	_place(state, "cannon", Vector2i(37, 29), 1)                    # 2 x 2, Cannon 2
	_place(state, "crane", Vector2i(39, 37), 1)                     # 2 x 2, Crane 2
	_place(state, "altar", Vector2i(28, 38))                       # 3 x 3, Altar
	_place(state, "melnik_well", Vector2i(32, 29), 2)               # 2 x 2, well tier 2
	_place(state, "badlight_well", Vector2i(35, 38), 2)             # 2 x 2, well tier 2
	_place(state, "melnik_well", Vector2i(42, 33))                  # 2 x 2, well tier 1
	_place(state, "badlight_well", Vector2i(32, 41))                # 2 x 2, well tier 1
	for y in range(33, 37):
		_place(state, "wall", Vector2i(25, y))                      # yellow walls
	for x in range(41, 45):
		_place(state, "wall", Vector2i(x, 37))                      # still yellow
	# Upgrade a small blue section on the front avenue through wall upgrade edges.
	var blue_cells: Array[Vector2i] = [Vector2i(41, 40), Vector2i(42, 40), Vector2i(43, 40), Vector2i(44, 40)]
	for cell in blue_cells:
		var wall_id := _place(state, "wall", cell)
		if wall_id >= 0:
			var wall_upgrade := state.upgrade_building(wall_id)
			if not bool(wall_upgrade.get("ok", false)):
				_failures += 1
				print("SHOWCASE_WALL_UPGRADE_FAILED ", cell, " ", wall_upgrade.get("message", ""))
	state.resources = {"melnik": 1250, "badlight": 860}
	VillageService.save_now()
	print("SHOWCASE_BUILDINGS ", state.buildings.size(), " FAILURES ", _failures)
	var main = MAIN_SCENE.instantiate()
	add_child(main)
	for _index in range(8):
		await get_tree().process_frame
	main.set_process(false)
	main.hud._message_serial += 1
	main.hud._message_panel.visible = false
	var view_count: int = main.buildings.get_view_count()
	print("SHOWCASE_VIEWS ", view_count, " SPRITES ", _count_sprites(main.buildings))
	main.camera.zoom = Vector2(0.62, 0.62)
	main.camera.position = Vector2.ZERO
	main.camera.call("clamp_to_bounds")
	main.buildings.call("set_view_zoom", 0.62)
	var err_wide := await _shot(SHOT_WIDE)
	main.camera.zoom = Vector2(0.88, 0.88)
	main.camera.position = Vector2(0.0, 30.0)
	main.camera.call("clamp_to_bounds")
	main.buildings.call("set_view_zoom", 0.88)
	var err_close := await _shot(SHOT_CLOSE)
	# Вся карта 70 × 70 на минимальном масштабе: площадь в центре, дорожки,
	# деревья и оливковые рощи по внешней полосе.
	main.camera.zoom = Vector2(0.27, 0.27)
	main.camera.position = Vector2.ZERO
	main.camera.call("clamp_to_bounds")
	main.buildings.call("set_view_zoom", 0.27)
	var err_full := await _shot(SHOT_FULL)
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0 if err_wide == OK and err_close == OK and err_full == OK and _failures == 0 else 1)


func _count_sprites(buildings: Node) -> int:
	var count := 0
	for view in buildings.get("_views").values():
		if view.get("_brewery_visual") != null or view.get("_building_sprite") != null:
			count += 1
	return count
