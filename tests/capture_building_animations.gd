extends Node
## Документационные кадры анимаций зданий (1280 × 720):
##   buildings_animations_village.png — пивоварня, бар, склад и кран в работе;
##   buildings_animations_defense.png — пушка целится и стреляет, алтарь
##   пробуждается, скважина и синий склад живут своей жизнью.
## Использует настоящую боевую сцену как чистую площадь и временный файл.
## Запуск: godot --path . res://tests/capture_building_animations.tscn

const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")
const BUILDING_VIEW_SCRIPT: Script = preload("res://scenes/world/building_view.gd")
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")
const SAVE_PATH := "res://tests/.tmp/capture_building_animations.json"
const SHOT_DIR := "res://docs/screenshots/"

var scene: Node = null
var _id := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	VillageService.state = REFERENCE_SCRIPT.build(GameData.balance)
	await _capture_set(
		"buildings_animations_village.png",
		"ДЕРЕВНЯ ОЖИВАЕТ · ПАР, ВЫВЕСКИ, ВЕНТИЛИ И ИСКРЫ",
		"Пивоварня, бар, склад и кран · постоянные 3D-анимации",
		[
			["brewery", 2, Vector2i(28, 33)],
			["bar", 2, Vector2i(34, 28)],
			["melnik_storage", 4, Vector2i(35, 40)],
			["crane", 2, Vector2i(41, 36)],
		],
		{"crane": "work"},
		Vector2(8.0, -12.0), 1.12,
	)
	await _capture_set(
		"buildings_animations_defense.png",
		"ЗАЩИТА И ДОБЫЧА · ПУШКА ЦЕЛИТСЯ И СТРЕЛЯЕТ",
		"Пушка, алтарь, скважина и синий склад · кадр боевого цикла",
		[
			["cannon", 2, Vector2i(29, 34)],
			["altar", 1, Vector2i(34, 29)],
			["badlight_well", 3, Vector2i(36, 41)],
			["badlight_storage", 4, Vector2i(41, 36)],
		],
		{"cannon": "fire", "altar": "work"},
		Vector2(8.0, -12.0), 1.12,
	)
	MatchService.clear()
	BattleService.clear()
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	print("CAPTURE: кадры анимаций зданий готовы")
	get_tree().quit(0)


func _new_clean_scene(seed_value: int) -> void:
	BattleService.start_training(GameData.balance, VillageService.state, seed_value)
	scene = BATTLE_SCENE.instantiate()
	add_child(scene)
	for index in range(4):
		await get_tree().process_frame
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
	for index in range(2):
		await get_tree().process_frame


func _building_view(kind: String, level: int, origin_cell: Vector2i) -> Node2D:
	_id += 1
	var view: Node2D = BUILDING_VIEW_SCRIPT.new()
	view.name = "Showcase_%s_%d" % [kind, _id]
	scene.actors.add_child(view)
	view.call("setup", GameData.balance, {
		"id": _id, "kind": kind, "level": level, "origin": origin_cell,
	}, scene.battle.grid_size, scene.battle.tile_size)
	view.call("set_labels_suppressed", true)
	view.call("set_show_label", false)
	view.set_process(false)
	return view


func _capture_set(file_name: String, title: String, subtitle: String, specs: Array, phases: Dictionary, camera_center: Vector2, zoom: float) -> void:
	await _new_clean_scene(int(100 + specs.size()))
	scene.camera.zoom = Vector2.ONE * zoom
	scene.camera.position = camera_center
	scene.camera.clamp_to_bounds()
	var overlay := CanvasLayer.new()
	overlay.layer = 30
	scene.add_child(overlay)
	var strip := ColorRect.new()
	strip.color = Color(0.035, 0.055, 0.043, 0.88)
	strip.size = Vector2(1280.0, 98.0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(strip)
	var gold_line := ColorRect.new()
	gold_line.color = Color(0.85, 0.69, 0.39, 0.75)
	gold_line.position = Vector2(0.0, 98.0)
	gold_line.size = Vector2(1280.0, 2.0)
	overlay.add_child(gold_line)
	_add_label(overlay, title, Vector2(40.0, 16.0), Vector2(1200.0, 40.0), UiKit.FONT_TITLE, 29, Color(1.0, 0.9, 0.68, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	_add_label(overlay, subtitle, Vector2(42.0, 60.0), Vector2(1200.0, 26.0), UiKit.FONT_BODY, 15, Color(0.85, 0.86, 0.78, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	var labels := []
	for spec in specs:
		var kind := str(spec[0])
		var level := int(spec[1])
		var view := _building_view(kind, level, spec[2])
		var phase := str(phases.get(kind, "idle"))
		if phase == "work":
			view.call("play_work", 1.2)
			view.call("_process", 0.22)
		elif phase == "fire":
			var center := Vector2(spec[2]) + Vector2(BuildingRules.footprint(GameData.balance, kind) - Vector2i.ONE) * 0.5
			view.call("set_aim_target", center + Vector2(0.6, -3.0))
			view.call("_process", 0.85)
			view.call("play_fire")
			view.call("_process", 0.12)
		else:
			view.call("_process", 0.42)
		var state := str(view.call("get_anim_state"))
		var yaw := int(view.call("get_anim_yaw_index"))
		print("CAPTURE_BUILDING %-22s level=%d state=%s yaw=%d asset=%s" % [kind, level, state, yaw, str(view.call("get_anim_asset_key"))])
		labels.append([kind, view])
	await _frames(2)
	var zoom_now := float(scene.camera.zoom.x)
	var cam_pos: Vector2 = scene.camera.position
	var viewport_size := get_viewport().get_visible_rect().size
	for item in labels:
		var kind := str(item[0])
		var view: Node2D = item[1]
		var world_point: Vector2 = view.position + Vector2(0.0, 16.0)
		var screen: Vector2 = viewport_size * 0.5 + (world_point - cam_pos) * zoom_now
		_add_label(overlay, str(SPEC_LABELS.get(kind, kind)), screen + Vector2(-175.0, 0.0), Vector2(350.0, 24.0), UiKit.FONT_BOLD, 15, Color(1.0, 0.96, 0.82, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	await _frames(3)
	await _save(file_name)
	scene.queue_free()
	scene = null
	await _frames(2)
	BattleService.clear()


const SPEC_LABELS := {
	"brewery": "Пивоварня · пар и качающаяся вывеска",
	"bar": "Бар · вывеска, дверь и дым трубы",
	"melnik_storage": "Склад · пульс медальона и искры",
	"crane": "Кран · вентиль, ведро и капли пива",
	"cannon": "Пушка · поворот башни и выстрел",
	"altar": "Алтарь · солнечная роза и искры",
	"badlight_well": "Скважина · пузыри, вода и кристалл",
	"badlight_storage": "Синий склад · мерцание и искры",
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
