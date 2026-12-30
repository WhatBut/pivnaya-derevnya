extends Node
## Документационный кадр «Артём в атаке» в настоящем окне Godot 1280×720.
## Создаёт временную деревню с Алтарём, запускает тренировочный бой, высаживает
## атакующего Артёма и снимает боевой HUD с кнопкой героя и его способностью.
## Запуск:
##   godot --path . --quit-after 900 res://tests/capture_artem_attack.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const SAVE_PATH := "res://tests/.tmp/capture_artem_attack.json"
const SHOT_PATH := "res://docs/screenshots/artem_in_attack.png"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	state.resources = {"melnik": 500000, "badlight": 500000}
	var upgraded := state.upgrade_building(int(state.brewery()["id"]))
	print("CAPTURE_ARTEM_UPGRADE ", bool(upgraded.get("ok", false)))
	for item in [
		["altar", Vector2i(13, 20)], ["bar", Vector2i(24, 5)],
		["cannon", Vector2i(8, 20)], ["crane", Vector2i(10, 20)],
		["melnik_storage", Vector2i(23, 18)],
	]:
		var placed := state.place_building(str(item[0]), item[1])
		print("CAPTURE_ARTEM_BUILD ", str(item[0]), " ", bool(placed.get("ok", false)))
	for kind in ["kirill", "egor"]:
		state.train_unit(kind)
	VillageService.save_now()

	var battle: BattleState = BattleService.start_training(state.balance, state, 1)
	# Кадр демонстрирует способность героя вплотную к цели.
	battle.deploy_buffer_radius = 0.0
	for defense_id in battle.active_defense_ids():
		battle.toggle_defense(defense_id)
	var deployed := battle.deploy_unit("artem", Vector2i(4, 20))
	print("CAPTURE_ARTEM_DEPLOY ", bool(deployed.get("ok", false)), " ", deployed.get("message", ""))
	var artem_id := int(deployed.get("id", -1))
	battle.advance_ticks(36)
	var battle_scene: Node = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	for _index in range(4):
		await get_tree().process_frame
	battle_scene.set_process(false)
	battle_scene.camera.zoom = Vector2.ONE * 0.9
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(8, 20), battle.grid_size, battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._selected.clear()
	battle_scene._selected.append(artem_id)
	battle_scene._refresh_selection_ui()
	battle_scene._process(0.0)
	battle_scene.hud._message_serial += 1
	battle_scene.hud._message_panel.visible = false
	for _index in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(SHOT_PATH))
	print("CAPTURE_ARTEM_SHOT ", SHOT_PATH, " ", image.get_width(), "x", image.get_height(), " save_png=", error)
	print("CAPTURE_ARTEM_HUD buttons=", battle_scene.hud._deploy_buttons.size(),
		" hero_visible=", battle_scene.hud._hero_deploy_button.visible,
		" hero_disabled=", battle_scene.hud._hero_deploy_button.disabled,
		" hero_ability_visible=", battle_scene.hud._hero_ability_button.visible,
		" hero_ability_disabled=", battle_scene.hud._hero_ability_button.disabled)
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0 if error == OK else 1)
