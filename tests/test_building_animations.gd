extends "res://tests/test_case.gd"
## Анимации зданий: каталог кадров, постоянные анимации в BuildingView,
## поворот пушки к цели по 16 направлениям, выстрел, работа крана и алтаря.

const BUILDING_VIEW_SCRIPT: Script = preload("res://scenes/world/building_view.gd")
const BUILDING_ANIMATIONS: Script = preload("res://scenes/world/building_animations.gd")
const BUILDING_SPRITES = preload("res://scenes/buildings/building_sprites.gd")

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _view(kind: String, level: int = 1, origin_cell: Vector2i = Vector2i(18, 18)) -> Node2D:
	var view: Node2D = BUILDING_VIEW_SCRIPT.new()
	_root().add_child(view)
	view.call("setup", data, {"id": 1, "kind": kind, "level": level, "origin": origin_cell}, Vector2i(40, 40), Vector2i(64, 32))
	return view


func test_building_animation_manifest_has_all_assets_and_sheets():
	BUILDING_ANIMATIONS.clear_cache()
	var manifest: Dictionary = BUILDING_ANIMATIONS.manifest()
	var assets: Dictionary = manifest.get("assets", {}) as Dictionary
	check_eq(assets.size(), 19, "анимации есть у всех 19 моделей зданий")
	var expected_sheets := 0
	for asset_key in assets.keys():
		var spec: Dictionary = assets[asset_key] as Dictionary
		var states: Dictionary = spec.get("states", {}) as Dictionary
		check_true(states.has("idle"), "%s: есть постоянная анимация idle" % asset_key)
		if str(spec.get("animator", "")) == "cannon":
			check_true(states.has("fire"), "%s: у пушки есть анимация выстрела fire" % asset_key)
		if str(spec.get("animator", "")) in ["crane", "altar"]:
			check_true(states.has("work"), "%s: есть рабочая анимация work" % asset_key)
		for state_name in states.keys():
			var state: Dictionary = states[state_name] as Dictionary
			var frames := int(state.get("frames", 0))
			var yaws := int(state.get("yaws", 0))
			check_true(frames >= 2, "%s/%s: несколько кадров" % [asset_key, state_name])
			check_eq(yaws, 16 if str(spec.get("animator", "")) == "cannon" else 1, "%s/%s: направлений поворота" % [asset_key, state_name])
			var texture: Texture2D = load(str(state.get("sheet", ""))) as Texture2D
			check_true(texture != null, "%s/%s: лист загружается" % [asset_key, state_name])
			if texture != null:
				check_vec(texture.get_size(), Vector2(512.0 * frames, 512.0 * yaws), 0.01, "%s/%s: сетка кадров × направлений" % [asset_key, state_name])
			check_true(float(state.get("fps", 0.0)) > 0.0, "%s/%s: частота кадров задана" % [asset_key, state_name])
			expected_sheets += 1
	check_eq(expected_sheets, 24, "24 листа: 19 покоев, 2 выстрела и 3 рабочих состояния")
	check_vec(BUILDING_ANIMATIONS.frame_size_px(), Vector2(512.0, 512.0), 0.001, "кадр анимации 512 × 512")
	check_vec(BUILDING_ANIMATIONS.anchor_px(), Vector2(256.0, 342.0), 0.001, "якорь анимации как у зданий")
	check_true(is_equal_approx(BUILDING_ANIMATIONS.display_scale(), 0.5), "масштаб анимации 0,5")


func test_every_building_view_gets_its_animation_overlay():
	BUILDING_ANIMATIONS.clear_cache()
	var assets: Dictionary = BUILDING_ANIMATIONS.manifest().get("assets", {}) as Dictionary
	for asset_key in assets.keys():
		var spec: Dictionary = assets[asset_key] as Dictionary
		var kind := str(spec.get("kind", ""))
		var level := int(spec.get("level", 1))
		var view := _view(kind, level)
		check_eq(str(view.call("get_anim_asset_key")), asset_key, "%s: выбран нужный лист по виду и уровню" % asset_key)
		check_true(bool(view.call("has_animation")), "%s: анимация подключена" % asset_key)
		var overlay := view.get_node_or_null("BuildingAnimation") as Sprite2D
		check_true(overlay != null, "%s: создан узел BuildingAnimation" % asset_key)
		if overlay != null:
			check_true(overlay.texture != null and overlay.texture.resource_path.ends_with("%s_idle.png" % asset_key), "%s: стартовая лента idle" % asset_key)
			check_eq(int(overlay.hframes), BUILDING_ANIMATIONS.frame_count(asset_key, "idle"), "%s: число кадров в hframes" % asset_key)
			check_eq(int(overlay.vframes), BUILDING_ANIMATIONS.yaw_count(asset_key, "idle"), "%s: число направлений в vframes" % asset_key)
			check_eq(int(overlay.texture_filter), CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "%s: фильтрация с мипмапами" % asset_key)
		# Статичный спрайт остаётся в сцене (совместимость с проверками), но скрыт.
		if kind == "brewery":
			var brewery_sprite := view.get_node_or_null("Brewery/Sprite2D") as Sprite2D
			check_true(brewery_sprite != null and not brewery_sprite.visible, "%s: статичный спрайт Пивоварни скрыт под анимацией" % asset_key)
		else:
			var static_sprite := view.get_node_or_null("BuildingSprite") as Sprite2D
			check_true(static_sprite != null and not static_sprite.visible, "%s: статичный BuildingSprite скрыт под анимацией" % asset_key)
		check_true(not bool(view.get("_animated")), "%s: векторный fallback не включён" % asset_key)
		view.free()


func test_cannon_turns_to_target_and_fires():
	var view := _view("cannon", 1, Vector2i(18, 18))
	var footprint := BuildingRules.footprint(data, "cannon")
	var center := Vector2(18.0, 18.0) + Vector2(footprint.x - 1, footprint.y - 1) * 0.5
	var cases := [
		[Vector2(3, 0), 0, "вправо-вниз"],
		[Vector2(0, 3), 12, "влево-вниз"],
		[Vector2(-3, 0), 8, "влево-вверх"],
		[Vector2(0, -3), 4, "вправо-вверх"],
	]
	for item in cases:
		view.call("set_aim_target", center + (item[0] as Vector2))
		view.call("_process", 1.0)
		check_true(bool(view.call("get_anim_is_aiming")), "пушка держит цель %s" % str(item[2]))
		check_eq(int(view.call("get_anim_yaw_index")), int(item[1]), "башня повёрнута к цели %s" % str(item[2]))
	view.call("clear_aim_target")
	var yaw_before := int(view.call("get_anim_yaw_index"))
	view.call("_process", 3.0)
	check_true(int(view.call("get_anim_yaw_index")) != yaw_before, "без цели башня снова медленно осматривается")
	# Выстрел: отдельная лента fire и возврат к покою.
	view.call("set_aim_target", center + Vector2(3, 0))
	view.call("_process", 1.0)
	view.call("play_fire")
	check_eq(str(view.call("get_anim_state")), "fire", "выстрел включает ленту fire")
	var fire_texture: Texture2D = view.call("get_animation_texture")
	check_true(fire_texture != null and fire_texture.resource_path.ends_with("cannon_lvl1_fire.png"), "загружена лента выстрела пушки")
	var overlay := view.get_node_or_null("BuildingAnimation") as Sprite2D
	if overlay != null:
		check_eq(int(overlay.hframes), 6, "в выстреле шесть кадров")
		check_eq(int(overlay.vframes), 16, "выстрел хранит 16 направлений")
	view.call("_process", 0.20)
	check_eq(str(view.call("get_anim_state")), "fire", "выстрел ещё проигрывается")
	check_true(int(view.call("get_anim_frame")) > 0, "кадр выстрела продвинулся")
	view.call("_process", 0.30)
	check_eq(str(view.call("get_anim_state")), "idle", "после выстрела башня возвращается к покою")
	# Рабочего состояния у пушки нет: play_work не должен его включать.
	view.call("play_work", 1.0)
	check_eq(str(view.call("get_anim_state")), "idle", "у пушки нет рабочего состояния work")
	view.free()


func test_crane_and_altar_work_state_and_loops():
	for item in [["crane", "crane_lvl1"], ["altar", "altar_lvl1"]]:
		var view := _view(str(item[0]), 1)
		var asset_key := str(item[1])
		check_eq(str(view.call("get_anim_state")), "idle", "%s: старт в покое" % asset_key)
		view.call("_process", 0.30)
		view.call("play_work", 0.50)
		check_eq(str(view.call("get_anim_state")), "work", "%s: способность/работа включает work" % asset_key)
		var work_texture: Texture2D = view.call("get_animation_texture")
		check_true(work_texture != null and work_texture.resource_path.ends_with("%s_work.png" % asset_key), "%s: загружена рабочая лента" % asset_key)
		view.call("_process", 0.10)
		check_eq(str(view.call("get_anim_state")), "work", "%s: рабочая лента ещё идёт" % asset_key)
		view.call("_process", 0.55)
		check_eq(str(view.call("get_anim_state")), "idle", "%s: после работы возврат в покой" % asset_key)
		view.call("_process", 0.25)
		check_true(int(view.call("get_anim_frame")) >= 0, "%s: кадр покоя обновляется" % asset_key)
		view.free()
	# У пивоварни рабочего состояния нет: play_work игнорируется.
	var brewery := _view("brewery", 1)
	brewery.call("play_work", 1.0)
	check_eq(str(brewery.call("get_anim_state")), "idle", "у пивоварни нет отдельного work")
	brewery.free()


func test_building_idle_animation_frames_advance():
	var view := _view("bar", 1)
	view.call("_process", 0.05)
	var first_frame := int(view.call("get_anim_frame"))
	view.call("_process", 0.35)
	check_true(int(view.call("get_anim_frame")) != first_frame, "постоянная анимация бара меняет кадр")
	check_eq(str(view.call("get_anim_state")), "idle", "бар остаётся в постоянной анимации")
	view.free()
