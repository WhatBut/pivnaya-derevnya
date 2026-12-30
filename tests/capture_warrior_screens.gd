extends Node
## Документационные кадры новых 3D-воинов (1280 × 720):
##   warriors_lineup.png    — четыре героя в четырёх направлениях;
##   warriors_abilities.png — визуализация актуальных способностей и обычного Кирилла;
##   warriors_attacks.png   — визуализация всех атак воинов.
## Использует временный файл сохранения и настоящую боевую сцену.
## Запуск: godot --path . res://tests/capture_warrior_screens.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const UNIT_VIEW_SCRIPT: Script = preload("res://scenes/battle/unit_view.gd")
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")
const SAVE_PATH := "res://tests/.tmp/capture_warriors.json"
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
const ABILITY_LABELS := {
	"kirill": "Кирилл · обычный атакующий",
	"egor": "Егор · Дальний залп",
	"lev": "Лев · Разгон бочки",
	"artem": "Артём · Удар о землю",
}
const ATTACK_LABELS := {
	"kirill": "Кирилл · удар щитом",
	"egor": "Егор · выстрел пробкой",
	"lev": "Лев · удар молотом",
	"artem": "Артём · молот-кружка",
}

var battle_scene: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var reference: VillageState = REFERENCE_SCRIPT.build(GameData.balance)
	VillageService.state = reference
	await _capture_lineup()
	await _capture_abilities()
	await _capture_attacks()
	MatchService.clear()
	BattleService.clear()
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	print("CAPTURE: кадры новых воинов готовы")
	get_tree().quit(0)


func _new_battle(seed_value: int) -> Node:
	var state: VillageState = VillageService.state
	BattleService.start_training(state.balance, state, seed_value)
	var scene: Node = BATTLE_SCENE.instantiate()
	add_child(scene)
	await _frames(4)
	return scene


func _clean_arena(seed_value: int) -> Node:
	## Боевая сцена без построек и HUD — чистая площадь для показа моделей.
	var scene: Node = await _new_battle(seed_value)
	scene.set_process(false)
	scene.effects.set_process(false)
	for building_id in scene._building_views.keys():
		var view = scene._building_views[building_id]
		view.queue_free()
	scene._building_views.clear()
	if scene._artem_view != null and is_instance_valid(scene._artem_view):
		scene._artem_view.queue_free()
		scene._artem_view = null
	scene.occlusion.call("clear")
	scene.hud.visible = false
	if scene.match_hud != null:
		scene.match_hud.visible = false
	await _frames(2)
	return scene


func _unit_dictionary(kind: String, facing: Vector2, state: String = "idle") -> Dictionary:
	var fighter: Dictionary = (GameData.balance["fighters"] as Dictionary)[kind] as Dictionary
	return {
		"id": 1, "kind": kind, "hp": int(fighter["hp"]), "max_hp": int(fighter["hp"]),
		"state": state, "facing": facing, "shield_ticks": 0, "volley_ticks": 0, "long_shots_left": 0,
		"boost_ready": false, "slow_ticks": 0, "stun_ticks": 0, "ability_cooldown": 0,
		"windup_ticks": 0,
	}


func _capture_lineup() -> void:
	battle_scene = await _clean_arena(17)
	battle_scene.camera.zoom = Vector2.ONE * 0.95
	battle_scene.camera.position = Vector2(-80.0, 10.0)
	battle_scene.camera.clamp_to_bounds()
	await _frames(3)

	var overlay := CanvasLayer.new()
	overlay.layer = 30
	battle_scene.add_child(overlay)
	var strip := ColorRect.new()
	strip.color = Color(0.035, 0.055, 0.043, 0.9)
	strip.size = Vector2(1280.0, 102.0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(strip)
	var gold_line := ColorRect.new()
	gold_line.color = Color(0.85, 0.69, 0.39, 0.75)
	gold_line.position = Vector2(0.0, 102.0)
	gold_line.size = Vector2(1280.0, 2.0)
	overlay.add_child(gold_line)
	_add_label(overlay, "ВОИНЫ · НОВЫЕ 3D-МОДЕЛИ И ЧЕТЫРЕ НАПРАВЛЕНИЯ", Vector2(40.0, 16.0), Vector2(1200.0, 40.0), UiKit.FONT_TITLE, 30, Color(1.0, 0.9, 0.68, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(overlay, "Blender: блокинг → детали → PBR → свет · анимации покоя, ходьбы, атаки, способности и гибели", Vector2(42.0, 62.0), Vector2(1200.0, 26.0), UiKit.FONT_BODY, 15, Color(0.85, 0.86, 0.78, 1.0), HORIZONTAL_ALIGNMENT_LEFT)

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
		_add_label(overlay, FACING_LABELS[column], screen_point + Vector2(-80.0, 0.0), Vector2(160.0, 24.0), UiKit.FONT_BOLD, 14, Color(1.0, 0.88, 0.62, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	for row in range(4):
		var kind := FIGHTER_KINDS[row]
		var row_screen: Vector2 = to_screen.call(Vector2(-330.0, row_world_y[row]))
		_add_label(overlay, FIGHTER_LABELS[kind], Vector2(38.0, row_screen.y - 8.0), Vector2(290.0, 26.0), UiKit.FONT_BOLD, 16, Color(1.0, 0.94, 0.8, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
		for column in range(4):
			var view: Node2D = UNIT_VIEW_SCRIPT.new()
			battle_scene.actors.add_child(view)
			view.call("setup", GameData.balance, _unit_dictionary(kind, FACINGS[column]))
			view.position = Vector2(column_world_x[column], row_world_y[row])
	await _frames(3)
	await _save("warriors_lineup.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()


func _show_units(positions: Dictionary, state: String = "idle") -> Dictionary:
	var views: Dictionary = {}
	for kind in FIGHTER_KINDS:
		var view: Node2D = UNIT_VIEW_SCRIPT.new()
		battle_scene.actors.add_child(view)
		view.position = IsoMath.flat_to_world(positions[kind], battle_scene.battle.grid_size, battle_scene.battle.tile_size)
		var facing := Vector2(1.0, 0.0) if kind != "lev" else Vector2(0.0, 1.0)
		var unit := _unit_dictionary(kind, facing, state)
		view.call("setup", GameData.balance, unit)
		views[kind] = view
	return views


func _capture_abilities() -> void:
	battle_scene = await _clean_arena(31)
	# Двухрядная сцена: сверху Кирилл и Егор, снизу Лев и Артём.
	battle_scene.camera.zoom = Vector2.ONE * 1.10
	battle_scene.camera.position = Vector2(0.0, 55.0)
	battle_scene.camera.clamp_to_bounds()
	var overlay := CanvasLayer.new()
	overlay.layer = 30
	battle_scene.add_child(overlay)
	_add_label(overlay, "СПОСОБНОСТИ · ТРИ АКТИВНЫЕ И ОБЫЧНЫЙ КИРИЛЛ", Vector2(40.0, 18.0), Vector2(1200.0, 40.0), UiKit.FONT_TITLE, 30, Color(1.0, 0.9, 0.68, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(overlay, "Кирилл — обычный атакующий · Дальний залп · Разгон бочки · Удар о землю (Пивоварня 2)", Vector2(42.0, 62.0), Vector2(1200.0, 26.0), UiKit.FONT_BODY, 16, Color(0.85, 0.86, 0.78, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	var positions := {
		"kirill": Vector2(30.75, 35.75), "egor": Vector2(35.75, 30.75),
		"lev": Vector2(37.0, 42.0), "artem": Vector2(42.0, 37.0),
	}
	var views := _show_units(positions)
	var units: Dictionary = {
		"kirill": _unit_dictionary("kirill", Vector2(1, 0)),
		"egor": _unit_dictionary("egor", Vector2(1, 0)).merged({"long_shots_left": 3}, true),
		"lev": _unit_dictionary("lev", Vector2(1, 0)).merged({"boost_ready": true}, true),
		"artem": _unit_dictionary("artem", Vector2(1, 0)),
	}
	var abilities := {"egor": "cork_volley", "lev": "barrel_boost", "artem": "ground_slam"}
	for kind in FIGHTER_KINDS:
		var view: Node2D = views[kind]
		if not abilities.has(kind):
			# Кирилл больше не способник: показываем его как обычного атакующего.
			view.call("sync_visual", units[kind], false, 0.0)
			continue
		view.call("play_ability")
		view.call("sync_visual", units[kind], false, 0.30)
		battle_scene.effects.call("spawn_ability_burst", abilities[kind], positions[kind], kind)
		if kind == "artem":
			battle_scene.effects.call("spawn_ground_slam", positions[kind], 1.8, "artem")
	battle_scene.effects.call("_process", 0.20)
	await _frames(2)
	var zoom := float(battle_scene.camera.zoom.x)
	var cam_pos: Vector2 = battle_scene.camera.position
	var viewport_size := get_viewport().get_visible_rect().size
	for kind in FIGHTER_KINDS:
		var world: Vector2 = views[kind].position
		var screen: Vector2 = viewport_size * 0.5 + (world - cam_pos) * zoom
		_add_label(overlay, ABILITY_LABELS[kind], screen + Vector2(-165.0, -112.0), Vector2(330.0, 26.0), UiKit.FONT_BOLD, 17, Color(1.0, 0.95, 0.82, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	await _frames(2)
	await _save("warriors_abilities.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()


func _capture_attacks() -> void:
	battle_scene = await _clean_arena(37)
	battle_scene.camera.zoom = Vector2.ONE * 1.10
	battle_scene.camera.position = Vector2(0.0, 70.0)
	battle_scene.camera.clamp_to_bounds()
	var overlay := CanvasLayer.new()
	overlay.layer = 30
	battle_scene.add_child(overlay)
	_add_label(overlay, "АТАКИ · У КАЖДОГО ВОИНА СВОЙ СЛЕД УДАРА", Vector2(40.0, 18.0), Vector2(1200.0, 40.0), UiKit.FONT_TITLE, 30, Color(1.0, 0.9, 0.68, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(overlay, "Щит-таран · пробка · молот · молот-кружка Артёма", Vector2(42.0, 62.0), Vector2(1200.0, 26.0), UiKit.FONT_BODY, 16, Color(0.85, 0.86, 0.78, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	var positions := {
		"kirill": Vector2(30.75, 35.75), "egor": Vector2(35.75, 30.75),
		"lev": Vector2(37.0, 42.0), "artem": Vector2(42.0, 37.0),
	}
	# Цель правее и чуть ближе к камере: направление +X/−Y во flat-координатах.
	var target_offset := Vector2(2.34375, -1.09375)
	var views := _show_units(positions, "attacking")
	var unit_views: Dictionary = {}
	for kind in FIGHTER_KINDS:
		var view: Node2D = views[kind]
		view.call("sync_visual", _unit_dictionary(kind, Vector2(1, 0), "attacking"), false, 0.14)
		view.call("sync_visual", _unit_dictionary(kind, Vector2(1, 0), "attacking"), false, 0.14)
		unit_views[kind] = view
	# Стадии подобраны так, чтобы в кадре были и полёт, и попадание, и след замаха.
	var advances := {"kirill": 0.20, "egor": 0.08, "lev": 0.06, "artem": 0.06}
	for kind in FIGHTER_KINDS:
		var from_flat: Vector2 = positions[kind]
		var to_flat: Vector2 = from_flat + target_offset
		battle_scene.effects.call("spawn_unit_attack", kind, from_flat, to_flat, false, false)
		battle_scene.effects.call("_process", float(advances[kind]))
	await _frames(2)
	var zoom := float(battle_scene.camera.zoom.x)
	var cam_pos: Vector2 = battle_scene.camera.position
	var viewport_size := get_viewport().get_visible_rect().size
	for kind in FIGHTER_KINDS:
		var world: Vector2 = unit_views[kind].position
		var screen: Vector2 = viewport_size * 0.5 + (world - cam_pos) * zoom
		_add_label(overlay, ATTACK_LABELS[kind], screen + Vector2(-165.0, -112.0), Vector2(330.0, 26.0), UiKit.FONT_BOLD, 17, Color(1.0, 0.95, 0.82, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	await _frames(2)
	await _save("warriors_attacks.png")
	battle_scene.queue_free()
	battle_scene = null
	await _frames(2)
	BattleService.clear()


func _add_label(parent: Node, text_value: String, position_value: Vector2, size_value: Vector2, font: Font, font_size: int, color: Color, alignment: int) -> Label:
	var label := UiKit.label(text_value, font, font_size, color)
	label.position = position_value
	label.size = size_value
	label.horizontal_alignment = alignment
	label.add_theme_color_override("font_outline_color", Color(0.025, 0.04, 0.03, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	parent.add_child(label)
	return label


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
