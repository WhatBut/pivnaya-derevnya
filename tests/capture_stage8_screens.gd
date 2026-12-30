extends Node
## Документационные снимки этапа 8 (1280×720):
## stage8_village.png    — финальная деревня: кипарисы, площадь, авеню, фонтаны;
## stage8_fighters.png   — все четыре бойца в четырёх диагональных направлениях;
## stage8_battle.png     — настоящий бой с эффектами и анимацией способности;
## stage8_silhouette.png — полупрозрачный силуэт воина за Пивоварней;
## stage8_rubble.png     — обломки с пивной лужей после разрушения постройки.
## Использует только временный файл сохранения.
## Запуск: godot --path . res://tests/capture_stage8_screens.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const UNIT_VIEW_SCRIPT: Script = preload("res://scenes/battle/unit_view.gd")
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")
const SAVE_PATH := "res://tests/.tmp/capture_stage8.json"
const SHOT_DIR := "res://docs/screenshots/"

const FIGHTER_KINDS: Array[String] = ["kirill", "egor", "lev", "artem"]
const FIGHTER_LABELS := {
	"kirill": "Кирилл · обычный атакующий",
	"egor": "Егор · стрелок",
	"lev": "Лев · бочкобой",
	"artem": "Артём · герой алтаря",
}
const FACINGS: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
const FACING_LABELS: Array[String] = ["ВНИЗ-ВПРАВО", "ВНИЗ-ВЛЕВО", "ВВЕРХ-ВЛЕВО", "ВВЕРХ-ВПРАВО"]

var main: Node = null
var battle_scene: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var reference: VillageState = REFERENCE_SCRIPT.build(GameData.balance)
	VillageService.state = reference

	await _capture_village()
	await _capture_fighters()
	await _capture_battle()
	await _capture_silhouette()
	await _capture_rubble()

	MatchService.clear()
	BattleService.clear()
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	print("CAPTURE: кадры этапа 8 готовы")
	get_tree().quit(0)


func _capture_village() -> void:
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(6)
	main.set_process(false)
	main.camera.zoom = Vector2.ONE * 0.96
	main.camera.position = Vector2(0.0, -30.0)
	main.camera.clamp_to_bounds()
	main.hud.set_zoom(main.camera.zoom.x)
	main.buildings.set_view_zoom(main.camera.zoom.x)
	_hide_main_message()
	await _frames(3)
	await _save("stage8_village.png")
	main.queue_free()
	main = null
	await _frames(2)


func _capture_fighters() -> void:
	battle_scene = await _new_battle(17)
	battle_scene.set_process(false)
	# Убираем постройки и тренировочный HUD — остаётся чистая арена для таблицы.
	for building_id in battle_scene._building_views.keys():
		var view = battle_scene._building_views[building_id]
		view.queue_free()
	battle_scene._building_views.clear()
	if battle_scene._artem_view != null and is_instance_valid(battle_scene._artem_view):
		battle_scene._artem_view.queue_free()
		battle_scene._artem_view = null
	battle_scene.occlusion.call("clear")
	battle_scene.hud.visible = false
	battle_scene.camera.zoom = Vector2.ONE * 0.95
	battle_scene.camera.position = Vector2(-80.0, 10.0)
	battle_scene.camera.clamp_to_bounds()
	await _frames(3)

	var overlay := CanvasLayer.new()
	overlay.layer = 30
	battle_scene.add_child(overlay)
	var strip := ColorRect.new()
	strip.color = Color(0.035, 0.055, 0.043, 0.9)
	strip.position = Vector2(0.0, 0.0)
	strip.size = Vector2(1280.0, 100.0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(strip)
	var gold_line := ColorRect.new()
	gold_line.color = Color(0.85, 0.69, 0.39, 0.75)
	gold_line.position = Vector2(0.0, 100.0)
	gold_line.size = Vector2(1280.0, 2.0)
	overlay.add_child(gold_line)
	_add_label(overlay, "БОЙЦЫ · ЧЕТЫРЕ ДИАГОНАЛЬНЫХ НАПРАВЛЕНИЯ", Vector2(40.0, 18.0), Vector2(1200.0, 40.0), UiKit.FONT_TITLE, 30, Color(1.0, 0.9, 0.68, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(overlay, "3D-модели Blender · анимации стояния, ходьбы, атаки, способности и гибели", Vector2(42.0, 62.0), Vector2(1200.0, 26.0), UiKit.FONT_BODY, 15, Color(0.85, 0.86, 0.78, 1.0), HORIZONTAL_ALIGNMENT_LEFT)

	var row_world_y := [-170.0, -50.0, 70.0, 190.0]
	var column_world_x := [-250.0, -83.0, 84.0, 250.0]
	var zoom := float(battle_scene.camera.zoom.x)
	var cam_pos: Vector2 = battle_scene.camera.position
	var viewport_size := get_viewport().get_visible_rect().size
	var to_screen := func(world_point: Vector2) -> Vector2:
		return viewport_size * 0.5 + (world_point - cam_pos) * zoom
	for column in range(4):
		var header_world := Vector2(column_world_x[column], -238.0)
		var screen_point: Vector2 = to_screen.call(header_world)
		_add_label(
			overlay, FACING_LABELS[column], screen_point + Vector2(-80.0, 0.0), Vector2(160.0, 24.0),
			UiKit.FONT_BOLD, 14, Color(1.0, 0.88, 0.62, 1.0), HORIZONTAL_ALIGNMENT_CENTER
		)
	for row in range(4):
		var kind := FIGHTER_KINDS[row]
		var row_screen: Vector2 = to_screen.call(Vector2(-330.0, row_world_y[row]))
		_add_label(
			overlay, FIGHTER_LABELS[kind], Vector2(38.0, row_screen.y - 8.0), Vector2(290.0, 26.0),
			UiKit.FONT_BOLD, 16, Color(1.0, 0.94, 0.8, 1.0), HORIZONTAL_ALIGNMENT_LEFT
		)
		for column in range(4):
			var view: Node2D = UNIT_VIEW_SCRIPT.new()
			battle_scene.actors.add_child(view)
			view.call("setup", battle_scene.battle.balance, _unit_dictionary(battle_scene.battle.balance, kind, FACINGS[column]))
			view.position = Vector2(column_world_x[column], row_world_y[row])
	await _frames(3)
	await _save("stage8_fighters.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()


func _capture_battle() -> void:
	battle_scene = await _new_battle(41)
	var cells := [
		["kirill", Vector2i(4, 18)], ["kirill", Vector2i(4, 19)], ["kirill", Vector2i(4, 20)],
		["egor", Vector2i(4, 21)], ["egor", Vector2i(4, 22)], ["egor", Vector2i(4, 23)],
		["lev", Vector2i(4, 24)], ["lev", Vector2i(4, 25)],
	]
	for item in cells:
		var deployed: Dictionary = battle_scene.battle.deploy_unit(str(item[0]), item[1])
		if not bool(deployed.get("ok", false)):
			print("CAPTURE: не удалось высадить %s в %s: %s" % [str(item[0]), str(item[1]), str(deployed.get("message", ""))])
	var captured := false
	for frame in range(1800):
		await get_tree().process_frame
		if battle_scene.battle.ticks > 220:
			break
		if battle_scene.battle.ticks >= 55 and battle_scene.effects.has_active_effects():
			captured = true
			break
	print("CAPTURE: бой — тик %d, эффекты найдены=%s, живых воинов %d" % [
		battle_scene.battle.ticks, str(captured), battle_scene.battle.alive_units().size(),
	])
	if not captured:
		# Страховка для кадра: показываем реальные эффекты, если бой успел их не дать.
		battle_scene.effects.spawn_cannon_shot(Vector2(10.0, 20.0), Vector2(4.0, 20.0), 1.0, true)
		battle_scene.effects.spawn_spray(Vector2(8.0, 20.0), Vector2(4.0, 21.0), true)
		battle_scene.effects.spawn_ground_slam(Vector2(4.0, 22.0), 1.5, "lev")
	# Показываем анимацию способности живого воина.
	for kind in ["egor", "lev"]:
		var used := false
		for unit in battle_scene.battle.alive_units():
			if str(unit["kind"]) != kind:
				continue
			var activated: Dictionary = battle_scene.battle.activate_attack_ability(int(unit["id"]))
			if bool(activated.get("ok", false)):
				battle_scene._process_events()
				battle_scene._sync_views(0.05)
				print("CAPTURE: способность в кадре — %s" % str(activated.get("ability", kind)))
				used = true
				break
		if used:
			break
	battle_scene.set_process(false)
	battle_scene.effects.set_process(false)
	battle_scene.camera.zoom = Vector2.ONE * 0.86
	battle_scene.camera.position = IsoMath.cell_to_world(Vector2i(12, 20), battle_scene.battle.grid_size, battle_scene.battle.tile_size)
	battle_scene.camera.clamp_to_bounds()
	battle_scene._process(0.0)
	await _frames(2)
	_hide_battle_message()
	await _frames(2)
	await _save("stage8_battle.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()


func _capture_silhouette() -> void:
	battle_scene = await _new_battle(23)
	battle_scene.set_process(false)
	var deployed: Dictionary = battle_scene.battle.deploy_unit("kirill", Vector2i(4, 20))
	var unit_id := int(deployed.get("id", -1))
	if unit_id != -1:
		# Ставим воина за Пивоварню: он остаётся жив, но перекрыт по Y-сортировке.
		battle_scene.battle.units[unit_id]["pos"] = Vector2(17.0, 17.0)
		battle_scene.battle.units[unit_id]["facing"] = Vector2(-1, 0)
		battle_scene.battle.units[unit_id]["state"] = "idle"
	battle_scene._selected.clear()
	var brewery_view: Node2D = null
	for building_id in battle_scene._building_views.keys():
		var view: Node2D = battle_scene._building_views[building_id]
		if str(view.get("kind")) == "brewery":
			brewery_view = view
			break
	if brewery_view != null:
		if is_nan(float(brewery_view.get("_last_art_top_y"))):
			brewery_view.set("_last_art_top_y", -205.0)
		battle_scene.camera.zoom = Vector2.ONE * 1.32
		battle_scene.camera.position = brewery_view.position + Vector2(0.0, -70.0)
		battle_scene.camera.clamp_to_bounds()
	battle_scene._sync_views(0.0)
	battle_scene._update_occlusion()
	battle_scene.hud.visible = false
	if battle_scene.match_hud != null:
		battle_scene.match_hud.visible = false
	await _frames(3)
	print("CAPTURE: силуэт — записей перекрытия %d" % int(battle_scene.occlusion.get("entries").size()))
	await _save("stage8_silhouette.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()


func _capture_rubble() -> void:
	battle_scene = await _new_battle(29)
	battle_scene.set_process(false)
	var target_view: Node2D = null
	var target_id := -1
	for building_id in battle_scene._building_views.keys():
		var view: Node2D = battle_scene._building_views[building_id]
		if str(view.get("kind")) == "melnik_storage":
			target_view = view
			target_id = int(building_id)
			break
	if target_id != -1:
		battle_scene._on_building_destroyed({"id": target_id, "kind": "melnik_storage"})
	battle_scene.hud.visible = false
	if battle_scene.match_hud != null:
		battle_scene.match_hud.visible = false
	await _frames(2)
	if target_id != -1:
		battle_scene.camera.zoom = Vector2.ONE * 1.34
		# Целимся в место обломков: последний добавленный Rubble в слое Actors.
		var rubble_center := Vector2.ZERO
		for child in battle_scene.actors.get_children():
			if child.has_method("setup") and child.get("has_beer_puddle") != null:
				rubble_center = child.position
		battle_scene.camera.position = rubble_center + Vector2(0.0, -45.0)
		battle_scene.camera.clamp_to_bounds()
	await _frames(4)
	await _save("stage8_rubble.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()


func _new_battle(seed_value: int) -> Node:
	var state: VillageState = VillageService.state
	BattleService.start_training(state.balance, state, seed_value)
	# Кадры этапа 8 показывают бой/силуэты на подготовленной сцене; ограничение
	# высадки у зданий не является предметом этих снимков.
	if BattleService.battle != null:
		BattleService.battle.deploy_buffer_radius = 0.0
	var scene: Node = BATTLE_SCENE.instantiate()
	add_child(scene)
	await _frames(4)
	return scene


func _unit_dictionary(balance_data: Dictionary, kind: String, facing: Vector2) -> Dictionary:
	var fighter: Dictionary = (balance_data["fighters"] as Dictionary)[kind] as Dictionary
	return {
		"id": 1, "kind": kind, "hp": int(fighter["hp"]), "max_hp": int(fighter["hp"]),
		"state": "idle", "facing": facing, "shield_ticks": 0, "volley_ticks": 0, "long_shots_left": 0,
		"boost_ready": false, "slow_ticks": 0, "stun_ticks": 0, "ability_cooldown": 0,
		"windup_ticks": 0,
	}


func _add_label(parent: Node, text_value: String, position_value: Vector2, size_value: Vector2, font: Font, font_size: int, color: Color, alignment: int) -> Label:
	var label := UiKit.label(text_value, font, font_size, color)
	label.position = position_value
	label.size = size_value
	label.horizontal_alignment = alignment
	label.add_theme_color_override("font_outline_color", Color(0.025, 0.04, 0.03, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	parent.add_child(label)
	return label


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
