extends Node
## Документационные кадры Layout Manager (1280×720):
## layout_manager_button.png  — обычная деревня и маленькая кнопка Layout справа;
## layout_manager.png         — боковая панель редактора над деревней;
## layout_manager_palette.png — стены сняты в палитру, видна палитра;
## layout_manager_scout.png   — разведка: только стены и защита.
## Использует временный файл сохранения. Запуск в обычном окне Godot:
##   godot --path . res://tests/capture_layout_screens.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_layout.json"
const SHOT_DIR := "res://docs/screenshots/"

var main: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 900000, "badlight": 900000}
	var brewery_id := int(state.brewery()["id"])
	state.upgrade_building(brewery_id)

	_place(state, "bar", Vector2i(27, 31), 1)
	_place(state, "melnik_storage", Vector2i(38, 31), 2)
	_place(state, "badlight_storage", Vector2i(38, 35), 2)
	_place(state, "cannon", Vector2i(29, 35), 1)
	_place(state, "crane", Vector2i(31, 35), 1)
	_place(state, "altar", Vector2i(28, 38), 0)
	_place(state, "melnik_well", Vector2i(27, 36), 2)
	_place(state, "badlight_well", Vector2i(31, 38), 2)
	_place(state, "melnik_well", Vector2i(37, 38), 1)
	_place(state, "badlight_well", Vector2i(40, 39), 1)
	# Полное кольцо стен вокруг базы: 58 плит при лимите 60 у Пивоварни 2.
	for x in range(25, 43):
		_place(state, "wall", Vector2i(x, 30))
		_place(state, "wall", Vector2i(x, 42))
	for y in range(31, 42):
		_place(state, "wall", Vector2i(25, y))
		_place(state, "wall", Vector2i(42, y))
	state.resources = {"melnik": 850, "badlight": 620}
	VillageService.save_now()
	print("CAPTURE_LAYOUT buildings=%d walls=%d" % [
		state.buildings.size(), state.count_buildings("wall")
	])

	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(8)
	main.set_process(false)
	main.camera.zoom = Vector2.ONE * 0.72
	main.camera.position = IsoMath.flat_to_world(Vector2(33.2, 36.0), main.grid_size, main.tile_size)
	# Сдвигаем базу левее, чтобы боковая панель не закрывала правую часть стен.
	main.camera.position.x += 230.0
	main.camera.clamp_to_bounds()
	main.buildings.set_view_zoom(0.72)
	main.hud.set_zoom(0.72)
	_hide_message()
	await _save("layout_manager_button.png")
	main.hud._layout_button.pressed.emit()
	await _frames(2)
	_hide_message()
	await _save("layout_manager.png")

	# Снимаем несколько верхних стен в палитру и включаем «Стереть».
	main._on_layout_action(&"layout_erase", null)
	for x in range(28, 38):
		main.layout.remove_at(Vector2i(x, 30))
	main._layout_apply_state()
	_hide_message()
	await _save("layout_manager_palette.png")

	# Разведка: стены и защита остаются, остальные постройки, декор и дорожки скрыты.
	main._on_layout_action(&"layout_erase", null)
	main._on_layout_action(&"layout_scout", null)
	_hide_message()
	await _save("layout_manager_scout.png")

	main._on_layout_action(&"layout_cancel", null)
	await _frames(2)
	main.queue_free()
	main = null
	await _frames(2)
	SaveStore.delete_all(SAVE_PATH)
	print("CAPTURE_LAYOUT готово")
	get_tree().quit(0)


func _place(state: VillageState, kind: String, origin: Vector2i, upgrades: int = 0) -> int:
	if not bool(state.check_new_build(kind, origin)["ok"]):
		print("CAPTURE_LAYOUT_PLACE_FAILED %s %s" % [kind, str(origin)])
		return -1
	var placed := state.place_building(kind, origin)
	if not bool(placed.get("ok", false)):
		print("CAPTURE_LAYOUT_PLACE_FAILED %s %s %s" % [kind, str(origin), str(placed.get("message", ""))])
		return -1
	var building_id := int(placed["id"])
	for _index in range(upgrades):
		var upgraded := state.upgrade_building(building_id)
		if not bool(upgraded.get("ok", false)):
			print("CAPTURE_LAYOUT_UPGRADE_FAILED %s %s" % [kind, str(origin)])
			break
	return building_id


func _hide_message() -> void:
	if main == null:
		return
	main.hud._message_serial += 1
	main.hud._message_panel.visible = false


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
