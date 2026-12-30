extends Node
## Документационные кадры новой зоны высадки (1280×720):
## battle_deploy_allowed.png — зелёная клетка внутри зоны деревни, но дальше
##                              4 клеток от всех зданий;
## battle_deploy_blocked.png — красная клетка рядом с Пивоварней и сообщение HUD.
## Запуск в обычном окне Godot:
##   godot --path . --quit-after 2400 res://tests/capture_deploy_buffer_screens.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_deploy_buffer.json"
const SHOT_DIR := "res://docs/screenshots/"

var state: VillageState = null
var battle_scene: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	state = VillageService.state
	state.resources = {"melnik": 900000, "badlight": 900000}
	_place("bar", Vector2i(27, 29))
	_place("cannon", Vector2i(30, 35))
	_place("melnik_storage", Vector2i(38, 31))
	_place("melnik_well", Vector2i(38, 35))
	var trained := state.train_unit("kirill")
	print("CAPTURE_DEPLOY army=%s train_ok=%s" % [str(state.army), str(trained.get("ok", false))])

	var battle: BattleState = BattleService.start_training(state.balance, state, 1)
	if battle == null:
		get_tree().quit(1)
		return
	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	await _frames(5)
	battle_scene.set_process(false)
	battle_scene._process(0.0)
	battle_scene.camera.zoom = Vector2.ONE * 0.85
	battle_scene.camera.position = IsoMath.cell_to_world(
		Vector2i(32, 35), battle.grid_size, battle.tile_size
	)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._process(0.0)
	_hide_message()

	battle_scene._on_deploy_type_selected("kirill")
	await _frames(1)
	var allowed_cell := Vector2i(25, 40)
	var allowed_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(allowed_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(allowed_screen)
	battle_scene._process(0.0)
	_hide_message()
	await _frames(2)
	print("CAPTURE_DEPLOY allowed zone=%d valid=%s" % [
		GridMath.zone_of(allowed_cell, battle.grid_size, battle.village_size),
		str(battle_scene.markers._deploy_valid),
	])
	await _save("battle_deploy_allowed.png")

	# Клетка перед Пивоварней: хорошо видна на переднем плане и находится
	# в полутора клетках от её следа.
	var blocked_cell := Vector2i(32, 37)
	var blocked_screen: Vector2 = battle_scene.camera.world_to_screen(
		IsoMath.cell_to_world(blocked_cell, battle.grid_size, battle.tile_size)
	)
	battle_scene.update_pointer(blocked_screen)
	battle_scene._handle_click(blocked_screen, false)
	battle_scene._process(0.0)
	await _frames(2)
	print("CAPTURE_DEPLOY blocked reason=%s valid=%s message=%s" % [
		str(battle.check_deploy_cell(blocked_cell).get("reason", "")),
		str(battle_scene.markers._deploy_valid),
		battle_scene.hud._message_label.text,
	])
	await _save("battle_deploy_blocked.png")

	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0)


func _place(kind: String, origin: Vector2i) -> int:
	if not bool(state.check_new_build(kind, origin)["ok"]):
		print("CAPTURE_DEPLOY_PLACE_FAILED %s %s" % [kind, str(origin)])
		return -1
	var placed := state.place_building(kind, origin)
	if not bool(placed.get("ok", false)):
		print("CAPTURE_DEPLOY_PLACE_FAILED %s %s" % [kind, str(placed.get("message", ""))])
		return -1
	return int(placed["id"])


func _hide_message() -> void:
	if battle_scene == null:
		return
	battle_scene.hud._message_serial += 1
	battle_scene.hud._message_panel.visible = false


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
