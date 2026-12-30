extends Node
## Документационные снимки этапа 7 из настоящего окна игры (1280×720):
## окно выбора сложности соперника в деревне и живой бой с ботом-защитником.
## Использует эталонную деревню и временный файл сохранения.
## Запуск: godot --path . res://tests/capture_bot_screens.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")
const SAVE_PATH := "res://tests/.tmp/capture_stage7.json"
const SHOT_DIR := "res://docs/screenshots/"

var main: Node
var battle_scene: Node


func _ready() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var reference: VillageState = REFERENCE_SCRIPT.build(GameData.balance)
	VillageService.state = reference

	# --- Окно выбора сложности на фоне эталонной деревни ---
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(6)
	main.set_process(false)
	_hide_main_message()
	main.hud._match_button.pressed.emit()
	await _frames(2)
	main.hud._match_setup_difficulty_buttons["hard"].pressed.emit()
	await _frames(2)
	_hide_main_message()
	print("CAPTURE: окно сложности — выбрано «%s», подпись: %s" % [
		str(main.hud._match_difficulty), str(main.hud._match_setup_note.text),
	])
	await _save("stage7_match_setup.png")
	main.queue_free()
	main = null
	await _frames(2)

	# --- Живой бой: игрок атакует, сторону соперника ведёт сложный бот ---
	var started := MatchService.start_match(GameData.balance, reference, 31, "hard")
	if not bool(started.get("ok", false)):
		print("CAPTURE: матч не создан — %s" % str(started.get("message", "")))
		get_tree().quit(1)
		return
	var match_state: MatchState = MatchService.match_state
	if not match_state.begin_battle():
		print("CAPTURE: не удалось начать бой")
		get_tree().quit(1)
		return
	var deploy_cells := [
		["kirill", Vector2i(4, 18)], ["kirill", Vector2i(4, 19)], ["kirill", Vector2i(4, 20)],
		["egor", Vector2i(4, 21)], ["egor", Vector2i(4, 22)], ["egor", Vector2i(4, 23)],
		["lev", Vector2i(4, 24)], ["lev", Vector2i(4, 25)],
	]
	for item in deploy_cells:
		var deployed := match_state.deploy_attacker_unit(str(item[0]), item[1])
		if not bool(deployed.get("ok", false)):
			print("CAPTURE: не удалось высадить %s в %s: %s" % [
				str(item[0]), str(item[1]), str(deployed.get("message", "")),
			])
	battle_scene = BATTLE_SCENE.instantiate()
	add_child(battle_scene)
	battle_scene.set_process(false)
	await _frames(2)
	battle_scene.camera.zoom = Vector2.ONE * 0.78
	battle_scene.camera.position = IsoMath.cell_to_world(
		Vector2i(13, 21), match_state.battle.grid_size, match_state.battle.tile_size
	)
	battle_scene.camera.clamp_to_bounds()
	for index in range(88):
		battle_scene._process(0.05)
	battle_scene._process(0.0)
	print("CAPTURE: бой с ботом — тик %d, фаза %s, воинов живых %d, активные защиты %s, бот %s" % [
		match_state.battle.ticks, match_state.phase, match_state.battle.alive_units().size(),
		str(match_state.battle.active_defense_ids()),
		str(match_state.bot_difficulty),
	])
	_hide_battle_message()
	await _frames(3)
	await _save("stage7_bot_battle.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(1)
	MatchService.clear()
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0)


func _hide_main_message() -> void:
	if main != null:
		main.hud._message_serial += 1
		main.hud._message_panel.visible = false


func _hide_battle_message() -> void:
	if battle_scene != null:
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
