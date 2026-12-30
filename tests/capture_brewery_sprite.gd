extends Node
## Проверочный кадр спрайта пивоварни на настоящей карте: сзади слева стоит
## скважина (частично перекрыта зданием), спереди справа — вторая скважина.
## Запуск в обычном окне:
##   godot --path . --quit-after 900 res://tests/capture_brewery_sprite.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_brewery_sprite.json"
const SHOT_PATH := "res://docs/screenshots/brewery_lvl1_on_map.png"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 2000, "badlight": 2000}
	var behind = state.place_building("melnik_well", Vector2i(15, 19))
	var front = state.place_building("badlight_well", Vector2i(22, 19))
	print("CAPTURE_SPRITE_BUILD", bool(behind.get("ok", false)), bool(front.get("ok", false)))
	state.resources = {"melnik": 800, "badlight": 600}
	VillageService.save_now()
	var main = MAIN_SCENE.instantiate()
	add_child(main)
	for index in range(6):
		await get_tree().process_frame
	main.set_process(false)
	main.hud._message_serial += 1
	main.hud._message_panel.visible = false
	var brewery_view: Node2D = main.buildings.view_for(int(state.brewery()["id"]))
	var behind_view: Node2D = main.buildings.view_for(int(behind["id"]))
	var front_view: Node2D = main.buildings.view_for(int(front["id"]))
	var brewery_scene: Node2D = brewery_view.get("_brewery_visual")
	var sprite: Sprite2D = brewery_scene.get_node("Sprite2D")
	print("CAPTURE_SPRITE_VIEW", brewery_view.position, behind_view.position, front_view.position)
	print("CAPTURE_SPRITE_CHILD", brewery_scene.position, "Y_SORT", brewery_scene.y_sort_enabled)
	print("CAPTURE_SPRITE_TEXTURE", sprite.texture.get_size(), "OFFSET", sprite.offset, "TOP", brewery_view.get("_last_art_top_y"))
	print("CAPTURE_SPRITE_SORT", "behind<brewery<front", behind_view.position.y < brewery_view.position.y and brewery_view.position.y < front_view.position.y)
	for index in range(4):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(SHOT_PATH)
	var error := image.save_png(path)
	print("СНИМОК %s — %dx%d, save_png=%d" % [path, image.get_width(), image.get_height(), error])
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0 if error == OK else 1)
