extends Node2D
## Графика построек: 3D-спрайты из Blender с общей ортокамерой 2:1, светом
## сверху-слева и якорем в центре основания. У каждого вида есть визуальные
## ступени (например, синие баннеры Пивоварни 2-го уровня и три ступени
## хранилищ). Ниже оставлена процедурная векторная отрисовка как резервная:
## она включается, только если для вида или уровня нет текстуры в каталоге.
## (0, 0) — нижняя точка основания (передний угол следа на земле).

const OUTLINE := Color(0.085, 0.065, 0.045, 0.62)
const LABEL_TARGET_SCREEN_PX := 13.5
const BREWERY_SCENE: PackedScene = preload("res://scenes/buildings/brewery.tscn")
const BUILDING_SPRITES = preload("res://scenes/buildings/building_sprites.gd")
const BUILDING_ANIMATIONS = preload("res://scenes/world/building_animations.gd")
const BREWERY_ART_TOP_PX_DEFAULT := 18.0
## Направления соединений стен в клеточной сетке: +x (вправо-вниз),
## -x (влево-вверх), +y (влево-вниз), -y (вправо-вверх на экране).
const WALL_DIRECTIONS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const WALL_ARM_BITS := [1, 2, 4, 8]
const WALL_ARM_SPECS := {
	"WallArmXPos": {"bit": 1, "part": "xp"},
	"WallArmXNeg": {"bit": 2, "part": "xn"},
	"WallArmYPos": {"bit": 4, "part": "yp"},
	"WallArmYNeg": {"bit": 8, "part": "yn"},
}

const STONE_TOP := Color(0.93, 0.86, 0.72, 1.0)
const STONE_LIGHT := Color(0.84, 0.74, 0.6, 1.0)
const STONE_MID := Color(0.67, 0.57, 0.445, 1.0)
const STONE_DARK := Color(0.48, 0.4, 0.3, 1.0)
const OCHRE_TOP := Color(0.94, 0.82, 0.64, 1.0)
const OCHRE_LEFT := Color(0.85, 0.68, 0.48, 1.0)
const OCHRE_RIGHT := Color(0.66, 0.51, 0.35, 1.0)
const TERRACOTTA := Color(0.77, 0.41, 0.27, 1.0)
const TERRACOTTA_LIGHT := Color(0.9, 0.54, 0.35, 1.0)
const TERRACOTTA_DARK := Color(0.52, 0.255, 0.155, 1.0)
const WOOD_TOP := Color(0.66, 0.46, 0.27, 1.0)
const WOOD_LIGHT := Color(0.56, 0.38, 0.22, 1.0)
const WOOD_DARK := Color(0.3, 0.195, 0.11, 1.0)
const COPPER_LIGHT := Color(0.93, 0.68, 0.4, 1.0)
const COPPER := Color(0.76, 0.46, 0.24, 1.0)
const COPPER_DARK := Color(0.42, 0.24, 0.12, 1.0)
const GOLD := Color(0.93, 0.75, 0.42, 1.0)
const GOLD_DARK := Color(0.56, 0.4, 0.17, 1.0)
const MARBLE_TOP := Color(0.965, 0.94, 0.875, 1.0)
const MARBLE_LEFT := Color(0.88, 0.855, 0.79, 1.0)
const MARBLE_RIGHT := Color(0.68, 0.665, 0.61, 1.0)
const ARMOR_LIGHT := Color(0.94, 0.78, 0.48, 1.0)
const ARMOR := Color(0.79, 0.6, 0.29, 1.0)
const ARMOR_DARK := Color(0.46, 0.33, 0.17, 1.0)
const FOAM := Color(0.98, 0.95, 0.86, 1.0)
const BLUE := Color(0.25, 0.5, 0.77, 1.0)
const BLUE_LIGHT := Color(0.47, 0.7, 0.9, 1.0)
const BLUE_DARK := Color(0.14, 0.3, 0.5, 1.0)
const DARK_OPENING := Color(0.16, 0.105, 0.065, 0.88)

var balance: Dictionary = {}
var building_id := -1
var kind := ""
var level := 1
var origin := Vector2i.ZERO
var footprint := Vector2i.ONE
var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var hovered := false
var selected := false
var show_label := true
var labels_suppressed := false
var draw_shadow := true
var hp_value := 0
var hp_max := 0
var slot_number := 0
var slot_active := false
static var _soft_shadow_texture: Texture2D = null

var _width := 0.0
var _height := 0.0
var _a := 0.0
var _b := 0.0
var _c := Vector2.ZERO
var _tag_style := StyleBoxFlat.new()
var _label_font_size := 22
var _last_art_top_y := NAN
var _anim_time := 0.0
var _animated := false
var _brewery_visual: Node2D = null
var _brewery_art_top_y := -226.0
var _building_sprite: Sprite2D = null
var _building_art_top_y := 0.0
var _has_sprite_texture := false
var _wall_mask := 0
var _wall_arms: Dictionary = {}
var _wall_straight_sprite: Sprite2D = null
var _wall_post_visible := true
var _wall_raster_ratio := 2.0
var _animation_sprite: Sprite2D = null
var _anim_asset_key := ""
var _anim_state := "idle"
var _anim_state_time := 0.0
var _anim_elapsed := 0.0
var _anim_frame := 0
var _anim_yaw_index := 0
var _anim_yaw_angle := 0.0
var _anim_aim_valid := false
var _anim_aim_angle := 0.0
var _anim_work_left := 0.0
var _anim_fire_left := 0.0


func setup(balance_data: Dictionary, building: Dictionary, grid: Vector2i, tile: Vector2i) -> void:
	balance = balance_data
	building_id = int(building["id"])
	kind = str(building["kind"])
	level = int(building["level"])
	origin = building["origin"]
	footprint = BuildingRules.footprint(balance, kind)
	grid_size = grid
	tile_size = tile
	_width = float(footprint.x + footprint.y) * float(tile_size.x) * 0.5
	_height = float(footprint.x + footprint.y) * float(tile_size.y) * 0.5
	_a = _width * 0.5
	_b = _height * 0.5
	_c = Vector2(0.0, -_b)
	_tag_style.bg_color = Color(0.04, 0.062, 0.05, 0.94)
	_tag_style.set_corner_radius_all(9)
	_tag_style.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	_tag_style.shadow_size = 4
	_tag_style.shadow_offset = Vector2(0.0, 2.0)
	var bottom_cell := origin + footprint - Vector2i.ONE
	position = IsoMath.cell_to_world(bottom_cell, grid_size, tile_size) + Vector2(0.0, float(tile_size.y) * 0.5)
	_setup_sprite_visual()
	_animated = (kind == "brewery" or kind == "melnik_well" or kind == "badlight_well") and not _has_sprite_texture
	queue_redraw()


func _setup_sprite_visual() -> void:
	## Текстура выбирается по виду и уровню из sprites_manifest.json. Для
	## Пивоварни сохраняется отдельная сцена Brewery (её требует пайплайн и
	## проверки), остальные виды получают один дочерний Sprite2D. В обоих
	## случаях якорь текстуры (128, 171) ставится в центр основания вида:
	## BuildingView по-прежнему находится в нижней точке следа для Y-сортировки.
	_has_sprite_texture = false
	var texture: Texture2D = BUILDING_SPRITES.texture(kind, level)
	if kind == "brewery":
		_discard_building_sprite()
		if texture == null:
			_discard_brewery_visual()
			_discard_animation_sprite()
			_brewery_art_top_y = -226.0
			_last_art_top_y = NAN
			return
		if _brewery_visual == null:
			_brewery_visual = BREWERY_SCENE.instantiate()
			_brewery_visual.name = "Brewery"
			add_child(_brewery_visual)
		_brewery_visual.position = _c
		_brewery_visual.y_sort_enabled = true
		var brewery_sprite := _brewery_visual.get_node_or_null("Sprite2D") as Sprite2D
		if brewery_sprite == null:
			push_error("Brewery: в сцене нет Sprite2D")
			_discard_brewery_visual()
			_discard_animation_sprite()
			_last_art_top_y = NAN
			return
		brewery_sprite.texture = texture
		var brewery_ratio := texture.get_size().x / maxf(1.0, BUILDING_SPRITES.DESIGN_SIZE.x)
		brewery_sprite.scale = Vector2.ONE / brewery_ratio
		brewery_sprite.offset = Vector2(0.0, BUILDING_SPRITES.DESIGN_OFFSET_Y * brewery_ratio)
		brewery_sprite.centered = true
		brewery_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_brewery_art_top_y = _compute_sprite_art_top(brewery_sprite, _c.y)
		_last_art_top_y = _brewery_art_top_y
		_has_sprite_texture = true
		_setup_animation_overlay()
		return
	_discard_brewery_visual()
	if texture == null:
		_discard_building_sprite()
		_discard_animation_sprite()
		_building_art_top_y = 0.0
		_last_art_top_y = NAN
		return
	if _building_sprite == null:
		_building_sprite = Sprite2D.new()
		_building_sprite.name = "BuildingSprite"
		_building_sprite.centered = true
		_building_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(_building_sprite)
	_building_sprite.texture = texture
	_building_sprite.position = _c
	var raster_ratio := texture.get_size().x / maxf(1.0, BUILDING_SPRITES.DESIGN_SIZE.x)
	_building_sprite.scale = Vector2.ONE / raster_ratio
	_building_sprite.offset = Vector2(0.0, BUILDING_SPRITES.DESIGN_OFFSET_Y * raster_ratio)
	_building_art_top_y = _compute_sprite_art_top(_building_sprite, 0.0)
	_last_art_top_y = _building_art_top_y
	_has_sprite_texture = true
	_setup_animation_overlay()
	if kind == "wall":
		_setup_wall_arms(raster_ratio)
	else:
		_hide_wall_arms()


func _setup_wall_arms(raster_ratio: float) -> void:
	## Соединительные секции стен — отдельные Sprite2D поверх общего якоря.
	## Бит маски включает секцию к соседу. Все четыре направления — отдельные
	## рендеры (xp, xn, yp, yn), поэтому освещение секций одинаковое и стыки не
	## выглядят «шахматкой».
	if _building_sprite == null:
		return
	_wall_raster_ratio = raster_ratio
	for arm_name in WALL_ARM_SPECS.keys():
		var spec: Dictionary = WALL_ARM_SPECS[arm_name]
		var arm: Sprite2D = _wall_arms.get(arm_name)
		if arm == null or not is_instance_valid(arm):
			arm = Sprite2D.new()
			arm.name = arm_name
			arm.centered = true
			arm.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			add_child(arm)
			_wall_arms[arm_name] = arm
		var arm_texture: Texture2D = _wall_arm_texture(str(spec["part"]))
		arm.texture = arm_texture
		arm.position = _c
		arm.scale = Vector2.ONE / raster_ratio
		arm.offset = Vector2(0.0, BUILDING_SPRITES.DESIGN_OFFSET_Y * raster_ratio)
		arm.flip_h = false
		arm.flip_v = false
		# Секции должны рисоваться под центральной тумбой.
		if arm.get_parent() == self and _building_sprite.get_parent() == self:
			move_child(arm, _building_sprite.get_index())
	# Цельная плита прямого пролёта: одна текстура на всю клетку, без
	# центрального шва между двумя полусекциями.
	if _wall_straight_sprite == null or not is_instance_valid(_wall_straight_sprite):
		_wall_straight_sprite = Sprite2D.new()
		_wall_straight_sprite.name = "WallStraight"
		_wall_straight_sprite.centered = true
		_wall_straight_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(_wall_straight_sprite)
	_wall_straight_sprite.position = _c
	_wall_straight_sprite.scale = Vector2.ONE / raster_ratio
	_wall_straight_sprite.offset = Vector2(0.0, BUILDING_SPRITES.DESIGN_OFFSET_Y * raster_ratio)
	_apply_wall_visual_state()


func _wall_arm_texture(part: String) -> Texture2D:
	var wall_level := 1 if level < 2 else 2
	var path := "res://assets/buildings/wall_arm_%s_lvl%d.png" % [part, wall_level]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _wall_straight_texture(axis: String) -> Texture2D:
	var wall_level := 1 if level < 2 else 2
	var path := "res://assets/buildings/wall_straight_%s_lvl%d.png" % [axis, wall_level]
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _apply_wall_visual_state() -> void:
	## Прямой пролёт (маска 3 или 12) — одна цельная плита на всю клетку.
	## Узел (угол, Т, крест, конец) — низкие секции к соседям и одна тумба,
	## если она не уступает соседнему узлу (решение принимает слой построек).
	if kind != "wall" or _building_sprite == null:
		return
	var straight_x := _wall_mask == 3
	var straight_y := _wall_mask == 12
	var straight := straight_x or straight_y
	if _wall_straight_sprite != null:
		var straight_texture: Texture2D = null
		if straight_x:
			straight_texture = _wall_straight_texture("x")
		elif straight_y:
			straight_texture = _wall_straight_texture("y")
		_wall_straight_sprite.texture = straight_texture
		_wall_straight_sprite.visible = straight and straight_texture != null
	_building_sprite.visible = (not straight) and _wall_post_visible
	for arm_name in _wall_arms.keys():
		var arm: Sprite2D = _wall_arms[arm_name]
		if is_instance_valid(arm):
			arm.visible = (not straight) and arm.texture != null and (_wall_mask & int((WALL_ARM_SPECS[arm_name] as Dictionary)["bit"])) != 0


func _hide_wall_arms() -> void:
	for arm in _wall_arms.values():
		if is_instance_valid(arm):
			arm.visible = false
	if _wall_straight_sprite != null and is_instance_valid(_wall_straight_sprite):
		_wall_straight_sprite.visible = false


func set_wall_mask(mask: int, show_post: bool = true) -> void:
	## Вызывается слоем построек после расчёта соседей. Для не-стен ничего не делает.
	## `show_post` — показывать ли тумбу в этом узле; слой скрывает её у узла,
	## рядом с которым есть более приоритетный узел, чтобы две тумбы не стояли
	## вплотную. У прямого пролёта тумба скрывается всегда.
	if kind != "wall":
		return
	_wall_mask = mask
	_wall_post_visible = show_post
	_apply_wall_visual_state()


func get_wall_mask() -> int:
	return _wall_mask


func get_wall_post_visible() -> bool:
	return _wall_post_visible and (_wall_mask != 3 and _wall_mask != 12)


func _compute_sprite_art_top(sprite: Sprite2D, parent_offset_y: float) -> float:
	var texture_size := Vector2.ZERO
	if sprite.texture != null:
		texture_size = sprite.texture.get_size()
	# Sprite2D масштабирован (512 -> 256 логических px), поэтому верхний край
	# считается в мировых пикселях: (offset - половина текстуры) * scale.
	var top_left_y := parent_offset_y + sprite.position.y + (sprite.offset.y - texture_size.y * 0.5) * sprite.scale.y
	return top_left_y + BUILDING_SPRITES.world_art_top_px(kind, level)


func _discard_brewery_visual() -> void:
	if _brewery_visual != null and is_instance_valid(_brewery_visual):
		if _brewery_visual.get_parent() == self:
			remove_child(_brewery_visual)
		_brewery_visual.queue_free()
	_brewery_visual = null


func _discard_building_sprite() -> void:
	if _building_sprite != null and is_instance_valid(_building_sprite):
		if _building_sprite.get_parent() == self:
			remove_child(_building_sprite)
		_building_sprite.queue_free()
	_building_sprite = null


func _setup_animation_overlay() -> void:
	## Постоянная анимация здания. Статичный спрайт остаётся в сцене (его
	## проверяют тесты и он нужен как запасной вариант), но на время анимации
	## скрывается; кадры рисует дочерний Sprite2D "BuildingAnimation".
	var sprite_key := BUILDING_SPRITES.resolve_key(kind, level)
	if kind == "wall" or not BUILDING_ANIMATIONS.has_asset(sprite_key):
		_discard_animation_sprite()
		_set_static_visual_visible(true)
		return
	if _animation_sprite == null or not is_instance_valid(_animation_sprite):
		_animation_sprite = Sprite2D.new()
		_animation_sprite.name = "BuildingAnimation"
		_animation_sprite.centered = true
		_animation_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		add_child(_animation_sprite)
	_anim_asset_key = sprite_key
	_anim_state = "idle"
	_anim_state_time = 0.0
	_anim_elapsed = 0.0
	_anim_frame = 0
	_anim_yaw_index = 0
	_anim_yaw_angle = 0.0
	_anim_aim_valid = false
	_anim_aim_angle = 0.0
	_anim_work_left = 0.0
	_anim_fire_left = 0.0
	var raster_ratio := BUILDING_ANIMATIONS.frame_size_px().x / maxf(1.0, BUILDING_SPRITES.DESIGN_SIZE.x)
	_animation_sprite.position = _c
	_animation_sprite.scale = Vector2.ONE / raster_ratio
	_animation_sprite.offset = Vector2(0.0, BUILDING_SPRITES.DESIGN_OFFSET_Y * raster_ratio)
	_set_static_visual_visible(false)
	_apply_animation_frame()


func _discard_animation_sprite() -> void:
	if _animation_sprite != null and is_instance_valid(_animation_sprite):
		if _animation_sprite.get_parent() == self:
			remove_child(_animation_sprite)
		_animation_sprite.queue_free()
	_animation_sprite = null
	_anim_asset_key = ""
	_anim_aim_valid = false
	_anim_work_left = 0.0
	_anim_fire_left = 0.0


func _static_visual_node() -> Sprite2D:
	if kind == "brewery" and _brewery_visual != null and is_instance_valid(_brewery_visual):
		return _brewery_visual.get_node_or_null("Sprite2D") as Sprite2D
	return _building_sprite


func _set_static_visual_visible(value: bool) -> void:
	var base := _static_visual_node()
	if base != null:
		base.visible = value


func _apply_animation_frame() -> void:
	if _animation_sprite == null or not is_instance_valid(_animation_sprite) or _anim_asset_key.is_empty():
		return
	var state_name := _anim_state
	if not BUILDING_ANIMATIONS.has_state(_anim_asset_key, state_name):
		state_name = "idle"
	var state_spec: Dictionary = BUILDING_ANIMATIONS.state(_anim_asset_key, state_name)
	if state_spec.is_empty():
		return
	var texture: Texture2D = BUILDING_ANIMATIONS.texture(_anim_asset_key, state_name)
	if texture != null:
		_animation_sprite.texture = texture
	else:
		_discard_animation_sprite()
		_set_static_visual_visible(true)
		return
	var frame_count := maxi(1, int(state_spec.get("frames", 1)))
	var yaw_count := maxi(1, int(state_spec.get("yaws", 1)))
	_animation_sprite.hframes = frame_count
	_animation_sprite.vframes = yaw_count
	_animation_sprite.frame = (
		clampi(_anim_yaw_index, 0, yaw_count - 1) * frame_count
		+ clampi(_anim_frame, 0, frame_count - 1)
	)


func _switch_anim_state(state_name: String) -> void:
	_anim_state = state_name
	_anim_state_time = 0.0
	_anim_frame = 0


func _advance_sprite_animation(delta: float) -> void:
	if _animation_sprite == null or not is_instance_valid(_animation_sprite) or _anim_asset_key.is_empty():
		return
	_anim_elapsed += delta
	_anim_state_time += delta
	if _anim_state == "fire":
		_anim_fire_left -= delta
		if _anim_fire_left <= 0.0:
			_switch_anim_state("idle")
	elif _anim_state == "work":
		_anim_work_left -= delta
		if _anim_work_left <= 0.0:
			_switch_anim_state("idle")
	if not BUILDING_ANIMATIONS.has_state(_anim_asset_key, _anim_state):
		_switch_anim_state("idle")
	var state_spec: Dictionary = BUILDING_ANIMATIONS.state(_anim_asset_key, _anim_state)
	if state_spec.is_empty():
		return
	var frame_count := maxi(1, int(state_spec.get("frames", 1)))
	var frame_rate := maxf(0.1, float(state_spec.get("fps", 8.0)))
	var clock := _anim_elapsed if _anim_state == "idle" else _anim_state_time
	_anim_frame = int(clock * frame_rate) % frame_count
	var yaw_count := maxi(1, int(state_spec.get("yaws", 1)))
	if yaw_count > 1:
		if _anim_aim_valid:
			var difference := wrapf(_anim_aim_angle - _anim_yaw_angle, -PI, PI)
			var max_step := 4.6 * delta
			_anim_yaw_angle = wrapf(_anim_yaw_angle + clampf(difference, -max_step, max_step), -PI, PI)
		else:
			# В деревне башня медленно обшаривает сектор, оставаясь живой.
			_anim_yaw_angle = wrapf(_anim_yaw_angle + 0.52 * delta, -PI, PI)
		_anim_yaw_index = posmod(roundi(_anim_yaw_angle / TAU * float(yaw_count)), yaw_count)
	else:
		_anim_yaw_index = 0
	_apply_animation_frame()


func play_work(duration: float = 0.75) -> void:
	## Ускоренная рабочая анимация (кран качает/льёт, алтарь пробуждается).
	if _animation_sprite == null or _anim_asset_key.is_empty():
		return
	if not BUILDING_ANIMATIONS.has_state(_anim_asset_key, "work"):
		return
	if _anim_state != "work":
		_switch_anim_state("work")
	_anim_work_left = maxf(_anim_work_left, duration)
	_anim_fire_left = 0.0
	_apply_animation_frame()


func play_fire() -> void:
	## Выстрел пушки: откат ствола, вспышка и пар из жерла на выбранном yaw.
	if _animation_sprite == null or _anim_asset_key.is_empty():
		return
	var state_spec: Dictionary = BUILDING_ANIMATIONS.state(_anim_asset_key, "fire")
	if state_spec.is_empty():
		return
	_switch_anim_state("fire")
	_anim_fire_left = float(int(state_spec.get("frames", 1))) / maxf(0.1, float(state_spec.get("fps", 14.0)))
	_anim_work_left = 0.0
	_apply_animation_frame()


func set_aim_target(target_flat: Vector2) -> void:
	## Цель в плоских координатах боя. Пушка плавно доворачивает башню к ней.
	if _animation_sprite == null or _anim_asset_key.is_empty():
		return
	if BUILDING_ANIMATIONS.yaw_count(_anim_asset_key, "idle") <= 1:
		return
	var center := Vector2(origin) + Vector2(footprint - Vector2i.ONE) * 0.5
	var direction := target_flat - center
	if direction.length_squared() < 0.0001:
		return
	_anim_aim_angle = atan2(-direction.y, direction.x)
	_anim_aim_valid = true


func clear_aim_target() -> void:
	_anim_aim_valid = false


func has_animation() -> bool:
	return _animation_sprite != null and _animation_sprite.texture != null


func get_anim_asset_key() -> String:
	return _anim_asset_key


func get_anim_state() -> String:
	return _anim_state


func get_anim_frame() -> int:
	return _anim_frame


func get_anim_yaw_index() -> int:
	return _anim_yaw_index


func get_anim_yaw_angle() -> float:
	return _anim_yaw_angle


func get_anim_is_aiming() -> bool:
	return _anim_aim_valid


func get_animation_texture() -> Texture2D:
	return _animation_sprite.texture if _animation_sprite != null else null


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _animated:
		_anim_time += delta
		queue_redraw()
	if _animation_sprite != null and is_instance_valid(_animation_sprite):
		_advance_sprite_animation(delta)


func is_occluding_body(body_pos: Vector2) -> bool:
	## true, если боец в этой точке мира стоит за постройкой: основание
	## постройки ближе к камере, а сам боец попадает в её силуэт. Сцена боя
	## использует это для полупрозрачного силуэта скрытых бойцов.
	if not visible or is_nan(_last_art_top_y):
		return false
	var base_y := position.y
	if base_y <= body_pos.y + 0.5:
		return false
	var top_y := base_y + _last_art_top_y
	if body_pos.y < top_y + 2.0 or body_pos.y > base_y + 2.0:
		return false
	var height_ratio := clampf((body_pos.y - top_y) / maxf(base_y - top_y, 1.0), 0.0, 1.0)
	# Объём постройки уже наверху и шире у основания — как шатёр/купол.
	var half_width := _a * (0.38 + 0.54 * height_ratio)
	return absf(body_pos.x - position.x) <= half_width


func set_hovered(value: bool) -> void:
	if hovered == value:
		return
	hovered = value
	queue_redraw()


func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	queue_redraw()


func set_hp_values(value: int, maximum: int) -> void:
	## Полоска здоровья для боя. maximum <= 0 — полоска не показывается.
	if hp_value == value and hp_max == maximum:
		return
	hp_value = value
	hp_max = maximum
	queue_redraw()


func set_defense_slot(number: int, active: bool) -> void:
	## Номер слота защиты (1–5) для горячих клавиш; рисуется даже без подписи.
	if slot_number == number and slot_active == active:
		return
	slot_number = number
	slot_active = active
	queue_redraw()


func set_view_zoom(zoom_value: float) -> void:
	## Подпись остаётся примерно одного размера на экране при любом масштабе:
	## в мировых координатах она обратно пропорциональна зуму камеры.
	var new_size := maxi(7, roundi(LABEL_TARGET_SCREEN_PX / maxf(zoom_value, 0.01)))
	if new_size == _label_font_size:
		return
	_label_font_size = new_size
	queue_redraw()


func set_show_label(value: bool) -> void:
	if show_label == value:
		return
	show_label = value
	queue_redraw()


func set_labels_suppressed(value: bool) -> void:
	## В бою подписи не нужны совсем (даже у наведённой/выбранной постройки):
	## там важнее кольцо цели, полоска здоровья и сама фигурка.
	if labels_suppressed == value:
		return
	labels_suppressed = value
	queue_redraw()


func get_label_rect_world() -> Rect2:
	## Прямоугольник подписи в мировых координатах (для проверки пересечений).
	if is_nan(_last_art_top_y):
		return Rect2()
	var rect: Rect2 = _label_metrics(_last_art_top_y)["rect"]
	return Rect2(position + rect.position, rect.size)


func get_art_bounds_world() -> Rect2:
	## Приближённая рамка рисунка постройки без подписи — для избегания наложений.
	if is_nan(_last_art_top_y):
		return Rect2()
	return Rect2(position + Vector2(-_a - 2.0, _last_art_top_y - 2.0), Vector2(_width + 4.0, -_last_art_top_y + 2.0))


func _draw() -> void:
	if balance.is_empty():
		return
	_draw_ground_feedback()
	var top_y := 0.0
	if kind == "brewery" and _brewery_visual != null:
		top_y = _brewery_art_top_y
	elif _building_sprite != null:
		top_y = _building_art_top_y
	else:
		match kind:
			"brewery":
				top_y = _draw_brewery()
			"melnik_well", "badlight_well":
				top_y = _draw_well()
			"melnik_storage", "badlight_storage":
				top_y = _draw_storage()
			"bar":
				top_y = _draw_bar()
			"wall":
				top_y = _draw_wall()
			"cannon":
				top_y = _draw_cannon()
			"crane":
				top_y = _draw_crane()
			"altar":
				top_y = _draw_altar()
	_last_art_top_y = top_y
	if not labels_suppressed:
		if kind == "wall":
			if hovered or selected:
				_draw_name_tag(top_y)
		elif show_label or hovered or selected:
			_draw_name_tag(top_y)
	_draw_hp_bar(top_y)
	_draw_slot_badge(top_y)


func _draw_hp_bar(top_y: float) -> void:
	if hp_max <= 0:
		return
	# Полоска видна, когда постройка повреждена или под курсором/выбрана.
	if hp_value >= hp_max and not hovered and not selected:
		return
	var ratio := clampf(float(hp_value) / float(hp_max), 0.0, 1.0)
	var width := clampf(_width * 0.56, 40.0, 120.0)
	var height := 7.0
	var center := Vector2(0.0, top_y - 14.0)
	var rect := Rect2(center - Vector2(width * 0.5, height * 0.5), Vector2(width, height))
	draw_rect(rect.grow(2.0), Color(0.03, 0.035, 0.03, 0.82), true)
	draw_rect(rect, Color(0.16, 0.13, 0.11, 0.95), true)
	var fill_color := Color(0.52, 0.82, 0.45, 1.0)
	if ratio <= 0.34:
		fill_color = Color(0.9, 0.36, 0.28, 1.0)
	elif ratio <= 0.67:
		fill_color = Color(0.94, 0.72, 0.35, 1.0)
	draw_rect(Rect2(rect.position, Vector2(width * ratio, height)), fill_color, true)
	draw_rect(rect, Color(0.04, 0.04, 0.035, 0.8), false, 1.0)


func _draw_slot_badge(top_y: float) -> void:
	if slot_number <= 0:
		return
	var font := UiKit.FONT_BOLD
	var font_size := maxi(8, _label_font_size)
	var badge_radius := maxf(6.5, float(font_size) * 0.82)
	var bar_width := clampf(_width * 0.56, 40.0, 120.0)
	var center := Vector2(bar_width * 0.5 + badge_radius + 7.0, top_y - 14.0)
	draw_circle(center, badge_radius + 2.0, Color(0.03, 0.04, 0.032, 0.86))
	draw_circle(center, badge_radius, Color(0.07, 0.1, 0.08, 0.98))
	var ring := Color(1.0, 0.85, 0.45, 0.95) if slot_active else Color(0.66, 0.63, 0.55, 0.8)
	draw_arc(center, badge_radius, 0.0, TAU, 28, ring, maxf(1.6, float(font_size) * 0.13), true)
	var text_value := str(slot_number)
	var text_size := font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent := font.get_ascent(font_size)
	var descent := font.get_descent(font_size)
	draw_string(
		font,
		Vector2(center.x - text_size.x * 0.5, center.y + (ascent - descent) * 0.5),
		text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		Color(1.0, 0.9, 0.62, 1.0) if slot_active else Color(0.82, 0.8, 0.74, 0.95)
	)


# ----------------------------------------------------------------------------
# Земля, тень, рамка выделения
# ----------------------------------------------------------------------------

func _draw_ground_feedback() -> void:
	if draw_shadow:
		# Вместо жёстких ромбов — два мягких радиальных пятна: контактная тень
		# под основанием и вытянутая тень от объёма вниз-вправо (свет сверху-слева).
		var art_height := maxf(_height * 0.8, -_last_art_top_y if not is_nan(_last_art_top_y) else _height * 0.8)
		_draw_soft_shadow(
			_c + Vector2(2.5, 2.0), _width * 1.10, _height * 1.18,
			Color(0.02, 0.032, 0.026, 0.58)
		)
		var dx := clampf(art_height * 0.24, _height * 0.12, _a * 0.7)
		var dy := clampf(art_height * 0.12, _height * 0.08, _b * 0.7)
		_draw_soft_shadow(
			_c + Vector2(dx * 0.62, dy * 0.55), _width + dx * 1.5, _height * 0.95 + dy * 1.9,
			Color(0.028, 0.043, 0.031, 0.30)
		)
	if hovered or selected:
		var ring_points := _diamond(_c, maxf(_a - 1.5, 8.0), maxf(_b - 1.0, 4.0))
		var closed := _closed(ring_points)
		draw_colored_polygon(ring_points, Color(1.0, 0.84, 0.42, 0.2) if selected else Color(1.0, 0.96, 0.85, 0.12))
		draw_polyline(closed, Color(0.055, 0.045, 0.03, 0.62), 6.4 if selected else 4.4, true)
		draw_polyline(closed, Color(1.0, 0.86, 0.5, 1.0) if selected else Color(1.0, 0.96, 0.86, 0.92), 3.3 if selected else 2.2, true)


static func _get_soft_shadow_texture() -> Texture2D:
	if _soft_shadow_texture != null:
		return _soft_shadow_texture
	var width := 128
	var height := 64
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	for py in range(height):
		var ny := ((float(py) + 0.5) / float(height)) * 2.0 - 1.0
		for px in range(width):
			var nx := ((float(px) + 0.5) / float(width)) * 2.0 - 1.0
			var distance := sqrt(nx * nx + ny * ny)
			var strength := clampf(1.0 - distance, 0.0, 1.0)
			# Гладкое затухание к краю: в центре альфа 1, на границе 0.
			var alpha := strength * strength * (3.0 - 2.0 * strength)
			image.set_pixel(px, py, Color(1.0, 1.0, 1.0, alpha))
	_soft_shadow_texture = ImageTexture.create_from_image(image)
	return _soft_shadow_texture


func _draw_soft_shadow(center: Vector2, width: float, height: float, color: Color) -> void:
	draw_texture_rect(_get_soft_shadow_texture(), Rect2(center.x - width * 0.5, center.y - height * 0.5, width, height), false, color)


# ----------------------------------------------------------------------------
# Базовые примитивы изометрии
# ----------------------------------------------------------------------------

func _fill(points: PackedVector2Array, color: Color, outline: Color = OUTLINE, outline_width: float = 1.1) -> void:
	draw_colored_polygon(points, color)
	if outline.a > 0.0:
		draw_polyline(_closed(points), outline, outline_width, true)


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array(points)
	result.append(points[0])
	return result


func _diamond(center: Vector2, a: float, b: float) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0.0, -b), center + Vector2(a, 0.0),
		center + Vector2(0.0, b), center + Vector2(-a, 0.0),
	])


func _ellipse(center: Vector2, rx: float, ry: float, steps: int = 28) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(steps):
		var angle := TAU * float(index) / float(steps)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


func _draw_box(center: Vector2, a: float, b: float, height: float, top_color: Color, left_color: Color, right_color: Color, outline: Color = OUTLINE, outline_width: float = 1.2) -> void:
	var left_bottom := center + Vector2(-a, 0.0)
	var front_bottom := center + Vector2(0.0, b)
	var right_bottom := center + Vector2(a, 0.0)
	var left_top := left_bottom + Vector2(0.0, -height)
	var front_top := front_bottom + Vector2(0.0, -height)
	var right_top := right_bottom + Vector2(0.0, -height)
	var back_top := center + Vector2(0.0, -b - height)
	_fill(PackedVector2Array([left_bottom, front_bottom, front_top, left_top]), left_color, outline, outline_width)
	_fill(PackedVector2Array([front_bottom, right_bottom, right_top, front_top]), right_color, outline, outline_width)
	_fill(PackedVector2Array([back_top, right_top, front_top, left_top]), top_color, outline, outline_width)


func _draw_drum(center_ground: Vector2, rx: float, height: float, side_color: Color, top_color: Color, outline: Color = OUTLINE, outline_width: float = 1.1) -> void:
	var ry := rx * 0.5
	var top_center := center_ground + Vector2(0.0, -height)
	var points := PackedVector2Array()
	var steps := 20
	for index in range(steps + 1):
		var theta := PI - PI * float(index) / float(steps)
		points.append(top_center + Vector2(rx * cos(theta), ry * sin(theta)))
	points.append(center_ground + Vector2(rx, 0.0))
	for index in range(1, steps + 1):
		var theta := PI * float(index) / float(steps)
		points.append(center_ground + Vector2(rx * cos(theta), ry * sin(theta)))
	_fill(points, side_color, outline, outline_width)
	_fill(_ellipse(top_center, rx, ry, 28), top_color, outline, outline_width)


func _draw_drum_band(center_ground: Vector2, rx: float, height: float, lift: float, color: Color, width: float = 1.6) -> void:
	var ry := rx * 0.5
	var pts := PackedVector2Array()
	for index in range(17):
		var theta := PI * float(index) / 16.0
		pts.append(center_ground + Vector2(rx * cos(theta), -height + lift + ry * sin(theta)))
	draw_polyline(pts, color, width, true)


func _draw_hip_roof(center: Vector2, a: float, b: float, height: float, light_color: Color, dark_color: Color, outline: Color = OUTLINE, courses: int = 3) -> Vector2:
	var apex := center + Vector2(0.0, -height)
	var left := center + Vector2(-a, 0.0)
	var right := center + Vector2(a, 0.0)
	var front := center + Vector2(0.0, b)
	_fill(PackedVector2Array([left, front, apex]), light_color, outline, 1.3)
	_fill(PackedVector2Array([front, right, apex]), dark_color, outline, 1.3)
	for index in range(1, courses + 1):
		var t := float(index) / float(courses + 1)
		draw_line(apex.lerp(left, t), apex.lerp(front, t), Color(0.24, 0.1, 0.055, 0.22), 1.0, true)
		draw_line(apex.lerp(front, t), apex.lerp(right, t), Color(0.2, 0.08, 0.04, 0.26), 1.0, true)
	return apex


func _draw_arch(base_center: Vector2, width: float, height: float, color: Color, outline: Color = Color(0, 0, 0, 0)) -> void:
	var radius := width * 0.5
	var straight := maxf(height - radius, 0.0)
	var points := PackedVector2Array()
	points.append(base_center + Vector2(-radius, 0.0))
	points.append(base_center + Vector2(-radius, -straight))
	var steps := 10
	for index in range(1, steps):
		var angle := PI - PI * float(index) / float(steps)
		points.append(base_center + Vector2(cos(angle) * radius, -straight - sin(angle) * radius))
	points.append(base_center + Vector2(radius, -straight))
	points.append(base_center + Vector2(radius, 0.0))
	draw_colored_polygon(points, color)
	if outline.a > 0.0:
		draw_polyline(_closed(points), outline, 1.0, true)


func _draw_face_arch(base_center: Vector2, slope_sign: float, slope: float, width: float, height: float, color: Color, outline: Color = Color(0, 0, 0, 0)) -> void:
	## Арка, лежащая в плоскости изометрической стены: низ и верх идут вдоль
	## наклонной линии фасада. slope_sign = -1 для правого фасада, +1 для левого.
	var radius := width * 0.5
	var straight := maxf(height - radius, 0.0)
	var points := PackedVector2Array()
	points.append(_face_point(base_center, -radius, 0.0, slope_sign, slope))
	points.append(_face_point(base_center, -radius, straight, slope_sign, slope))
	for index in range(1, 10):
		var angle := PI - PI * float(index) / 10.0
		points.append(_face_point(base_center, cos(angle) * radius, straight + sin(angle) * radius, slope_sign, slope))
	points.append(_face_point(base_center, radius, straight, slope_sign, slope))
	points.append(_face_point(base_center, radius, 0.0, slope_sign, slope))
	draw_colored_polygon(points, color)
	if outline.a > 0.0:
		draw_polyline(_closed(points), outline, 1.1, true)


func _face_point(base_center: Vector2, u: float, v: float, slope_sign: float, slope: float) -> Vector2:
	return base_center + Vector2(u, slope_sign * u * slope - v)


func _draw_face_window(base_center: Vector2, slope_sign: float, slope: float, width: float, height: float, glass_color: Color, frame_color: Color = Color(0.975, 0.91, 0.78, 0.96)) -> void:
	## Окно с каменной обвязкой, тёплым стеклом и переплётом; всё в плоскости стены.
	_draw_face_arch(base_center, slope_sign, slope, width + 7.0, height + 6.0, frame_color, Color(0.29, 0.21, 0.13, 0.38))
	_draw_face_arch(base_center + Vector2(0.0, -1.6), slope_sign, slope, width, height, glass_color, Color(0.2, 0.13, 0.07, 0.42))
	# Вертикальный и горизонтальный переплёты.
	draw_line(
		_face_point(base_center, 0.0, 2.0, slope_sign, slope),
		_face_point(base_center, 0.0, height * 0.62, slope_sign, slope),
		Color(0.25, 0.16, 0.085, 0.42), 1.2, true
	)
	draw_line(
		_face_point(base_center, -width * 0.35, height * 0.58, slope_sign, slope),
		_face_point(base_center, width * 0.35, height * 0.58, slope_sign, slope),
		Color(0.25, 0.16, 0.085, 0.38), 1.1, true
	)


func _draw_tapered(start: Vector2, end: Vector2, radius_start: float, radius_end: float, color: Color, outline: Color = OUTLINE, outline_width: float = 1.3) -> void:
	var direction := (end - start).normalized()
	var normal := Vector2(-direction.y, direction.x)
	var points := PackedVector2Array([
		start + normal * radius_start, end + normal * radius_end,
		end - normal * radius_end, start - normal * radius_start,
	])
	_fill(points, color, outline, outline_width)


func _draw_barrel(center_ground: Vector2, rx: float, height: float) -> void:
	_draw_drum(center_ground, rx, height, WOOD_LIGHT.darkened(0.12), WOOD_TOP, OUTLINE, 1.0)
	_draw_drum_band(center_ground, rx, height, height * 0.27, Color(0.16, 0.11, 0.075, 0.8), 1.7)
	_draw_drum_band(center_ground, rx, height, height * 0.7, Color(0.16, 0.11, 0.075, 0.8), 1.7)
	# Светлое пятно на боку бочки.
	draw_line(center_ground + Vector2(-rx * 0.45, -height * 0.86), center_ground + Vector2(-rx * 0.58, -height * 0.35), Color(1.0, 0.8, 0.55, 0.18), 2.0, true)


func _draw_pennant(pole_top: Vector2, direction: float, color: Color) -> void:
	var wave := sin(_anim_time * 3.2 + direction * 0.9) * 2.3
	var points := PackedVector2Array([
		pole_top, pole_top + Vector2(11.0 * direction, 1.2 + wave * 0.3),
		pole_top + Vector2(24.0 * direction, 3.0 + wave),
		pole_top + Vector2(17.0 * direction, 8.0 + wave * 0.4),
		pole_top + Vector2(24.0 * direction, 13.0 - wave * 0.5),
		pole_top + Vector2(0.0, 13.0),
	])
	_fill(points, color, BLUE_DARK, 0.9)
	draw_line(pole_top + Vector2(2.0 * direction, 11.0), pole_top + Vector2(19.0 * direction, 9.0), Color(0.76, 0.88, 0.98, 0.5), 1.1, true)


# ----------------------------------------------------------------------------
# Пивоварня: собор с куполом, чанами; на ур. 2 — башня и синие флаги
# ----------------------------------------------------------------------------

func _draw_brewery() -> float:
	var c := _c
	var wall_h := 64.0
	var front_x := 112.0
	var front_b := 56.0
	var slope := front_b / front_x
	var highest := 0.0
	_draw_box(c, front_x, front_b, wall_h, STONE_TOP, STONE_LIGHT, STONE_MID, OUTLINE, 1.4)
	# Линия цоколя по нижнему краю обоих фасадов.
	draw_polyline(
		PackedVector2Array([c + Vector2(-front_x, -7.0), c + Vector2(0.0, front_b - 7.0), c + Vector2(front_x, -7.0)]),
		Color(0.37, 0.275, 0.18, 0.28), 1.6, true
	)
	# Золотистый карниз по переднему краю кровли.
	var cornice_y := c.y - wall_h
	draw_polyline(
		PackedVector2Array([
			Vector2(-front_x, cornice_y), Vector2(0.0, cornice_y + front_b), Vector2(front_x, cornice_y),
		]),
		Color(0.99, 0.88, 0.63, 0.7), 2.3, true
	)
	# Два высоких арочных окна на каждом видимом фасаде. Арки, переплёты и
	# каменная обвязка лежат в плоскости стены (наклонены вдоль фасада).
	for t_value in [0.24, 0.76]:
		var t := float(t_value)
		var base_right := Vector2(front_x * t, c.y + front_b * (1.0 - t)) + Vector2(0.0, -11.0)
		_draw_face_window(base_right, -1.0, slope, 24.0, 32.0, Color(0.94, 0.67, 0.31, 0.86))
		var base_left := Vector2(-front_x * t, c.y + front_b * (1.0 - t)) + Vector2(0.0, -11.0)
		_draw_face_window(base_left, 1.0, slope, 24.0, 32.0, Color(0.94, 0.67, 0.31, 0.82))

	highest = c.y - wall_h
	var roof_center := Vector2(0.0, c.y - wall_h)
	var roof_h := 27.0
	var roof_apex := _draw_hip_roof(roof_center, 118.0, 59.0, roof_h, TERRACOTTA_LIGHT, TERRACOTTA, OUTLINE, 3)
	highest = roof_apex.y
	if level >= 2:
		highest = minf(highest, _draw_brewery_tower())

	# Барабан купола.
	var drum_rx := 51.0
	var drum_h := 24.0
	var drum_ground := roof_apex + Vector2(0.0, 1.0)
	_draw_drum(drum_ground, drum_rx, drum_h, STONE_MID, STONE_TOP, OUTLINE, 1.2)
	# Тонкий золотой пояс барабана.
	_draw_drum_band(drum_ground, drum_rx, drum_h, drum_h * 0.28, Color(0.97, 0.84, 0.57, 0.55), 1.8)
	var dome_base := drum_ground + Vector2(0.0, -drum_h)
	var dome_h := 58.0
	var dome_top := _draw_dome(dome_base, drum_rx, dome_h)
	highest = minf(highest, dome_top)

	# Два медных чана у входа — в промежутках между окнами, не поверх них.
	_draw_copper_vat(Vector2(-57.0, -29.0), 10.5, 22.5)
	_draw_copper_vat(Vector2(57.0, -29.0), 10.5, 22.5)
	return highest - 16.0


func _draw_brewery_tower() -> float:
	var tower_base := Vector2(64.0, -82.0)
	var tower_a := 24.0
	var tower_b := 12.0
	var tower_h := 162.0
	_draw_box(tower_base, tower_a, tower_b, tower_h, STONE_TOP, STONE_LIGHT.lightened(0.03), STONE_MID.lightened(0.04), OUTLINE, 1.3)
	# Звонница: по одному высокому окну на каждом видимом фасаде.
	var right_face_base_y := tower_base.y + tower_b
	for t_value in [0.5]:
		var t := float(t_value)
		var base_right := Vector2(tower_base.x + tower_a * t, right_face_base_y - tower_b * t)
		_draw_face_window(base_right + Vector2(0.0, -tower_h + 82.0), -1.0, tower_b / tower_a, 10.0, 22.0, Color(0.94, 0.67, 0.31, 0.84))
		var base_left := Vector2(tower_base.x - tower_a * t, right_face_base_y - tower_b * t)
		_draw_face_window(base_left + Vector2(0.0, -tower_h + 82.0), 1.0, tower_b / tower_a, 10.0, 22.0, Color(0.94, 0.67, 0.31, 0.8))
	# Золотая полоска под крышей башни.
	var top_y := tower_base.y - tower_h
	draw_polyline(
		PackedVector2Array([
			tower_base + Vector2(-tower_a, -tower_h), tower_base + Vector2(0.0, tower_b - tower_h),
			tower_base + Vector2(tower_a, -tower_h),
		]),
		Color(0.98, 0.86, 0.62, 0.6), 1.9, true
	)
	var tower_roof_center := tower_base + Vector2(0.0, -tower_h)
	var roof_apex := _draw_hip_roof(tower_roof_center, 29.0, 14.5, 27.0, TERRACOTTA_LIGHT, TERRACOTTA, OUTLINE, 2)
	var highest := roof_apex.y
	# Два синих флага на шпилях по краям крыши.
	for side in [-1.0, 1.0]:
		var pole_bottom: Vector2 = Vector2(tower_base.x + side * 12.0, top_y - 6.0)
		var pole_top: Vector2 = pole_bottom + Vector2(0.0, -34.0)
		draw_line(pole_bottom, pole_top, Color(0.2, 0.14, 0.085, 0.95), 2.3, true)
		_draw_pennant(pole_top, side, BLUE)
		highest = minf(highest, pole_top.y - 1.0)
	return highest - 12.0


func _draw_dome(base_center: Vector2, rx: float, height: float) -> float:
	var ry := rx * 0.5
	# Верхняя полусфера и нижняя (передняя) половина — единый терракотовый объём
	# без грубого шва посередине.
	var steps := 28
	var points := PackedVector2Array()
	for index in range(steps + 1):
		var theta := PI - PI * float(index) / float(steps)
		points.append(base_center + Vector2(rx * cos(theta), -height * sin(theta)))
	points.append(base_center + Vector2(rx, 0.0))
	points.append(base_center + Vector2(-rx, 0.0))
	draw_colored_polygon(_ellipse(base_center, rx, ry), TERRACOTTA)
	draw_colored_polygon(points, TERRACOTTA)
	# Силуэт: верхняя дуга и нижняя передняя дуга основания, без хорды.
	var silhouette := PackedVector2Array()
	for index in range(steps + 1):
		var theta := PI - PI * float(index) / float(steps)
		silhouette.append(base_center + Vector2(rx * cos(theta), -height * sin(theta)))
	for index in range(1, steps + 1):
		var theta := PI * float(index) / float(steps)
		silhouette.append(base_center + Vector2(rx * cos(theta), ry * sin(theta)))
	draw_polyline(_closed(silhouette), OUTLINE, 1.4, true)
	var apex := base_center + Vector2(0.0, -height)
	# Рёбра купола от вершины к передней дуге основания.
	for u_value in [-0.62, -0.31, 0.0, 0.31, 0.62]:
		var u := float(u_value)
		var base_point := base_center + Vector2(rx * u, ry * sqrt(maxf(1.0 - u * u, 0.0)))
		draw_line(apex + Vector2(0.0, 3.0), base_point, Color(0.33, 0.15, 0.08, 0.24), 1.0, true)
	# Блик сверху-слева.
	_fill(_ellipse(base_center + Vector2(-rx * 0.3, -height * 0.58), rx * 0.38, height * 0.2), Color(1.0, 0.82, 0.62, 0.17), Color(0, 0, 0, 0))
	# Фонарь-башенка на вершине купола.
	var lantern_rx := 8.5
	var lantern_h := 16.0
	_draw_drum(apex + Vector2(0.0, 3.0), lantern_rx, lantern_h, STONE_LIGHT, STONE_TOP, OUTLINE, 1.0)
	var ball_center := apex + Vector2(0.0, -lantern_h - 5.0)
	draw_circle(ball_center, 6.0, GOLD_DARK)
	draw_circle(ball_center, 4.4, GOLD)
	draw_circle(ball_center + Vector2(-1.4, -1.4), 1.5, Color(1.0, 0.97, 0.78, 0.8))
	return ball_center.y - 8.0


func _draw_copper_vat(center_ground: Vector2, rx: float, height: float) -> void:
	_draw_drum(center_ground, rx, height, COPPER, COPPER_LIGHT, OUTLINE, 1.15)
	_draw_drum_band(center_ground, rx, height, height * 0.25, Color(0.3, 0.16, 0.07, 0.48), 1.6)
	_draw_drum_band(center_ground, rx, height, height * 0.72, Color(0.3, 0.16, 0.07, 0.48), 1.6)
	# Белая пивная пена на поверхности чана.
	var top_center := center_ground + Vector2(0.0, -height)
	_fill(_ellipse(top_center, rx * 0.72, rx * 0.34), Color(0.98, 0.94, 0.82, 0.92), Color(0, 0, 0, 0))
	draw_circle(top_center + Vector2(-rx * 0.25, -1.5), 2.6, FOAM)
	draw_circle(top_center + Vector2(rx * 0.12, -2.0), 2.0, FOAM)


# ----------------------------------------------------------------------------
# Скважины: итальянский фонтан с чашей цвета своего ресурса
# ----------------------------------------------------------------------------

func _draw_well() -> float:
	var c := _c
	var resource_id := BuildingRules.well_resource(balance, kind)
	var accent := Color(str(balance["resources"][resource_id]["color"]))
	var accent_light := accent.lightened(0.32)
	var accent_dark := accent.darkened(0.28)
	# Каменная чаша фонтана.
	_draw_drum(c, 55.0, 14.0, STONE_MID, STONE_LIGHT, OUTLINE, 1.25)
	var basin_top := c + Vector2(0.0, -14.0)
	_fill(_ellipse(basin_top, 44.0, 22.0), accent_dark, Color(0.08, 0.06, 0.04, 0.45), 1.0)
	_fill(_ellipse(basin_top + Vector2(0.0, -1.0), 39.0, 19.5), accent, Color(0, 0, 0, 0))
	_fill(_ellipse(basin_top + Vector2(-11.0, -5.5), 15.0, 4.6), Color(accent_light.r, accent_light.g, accent_light.b, 0.55), Color(0, 0, 0, 0))
	# Каменная колонна и верхняя чаша.
	_draw_drum(basin_top + Vector2(0.0, 2.0), 11.0, 40.0, STONE_MID, STONE_LIGHT, OUTLINE, 1.1)
	var bowl_base := basin_top + Vector2(0.0, -38.0)
	_draw_drum(bowl_base, 20.0, 7.0, STONE_LIGHT, STONE_TOP, OUTLINE, 1.1)
	var bowl_top := bowl_base + Vector2(0.0, -7.0)
	_fill(_ellipse(bowl_top, 14.0, 7.0), accent_dark, Color(0, 0, 0, 0))
	_fill(_ellipse(bowl_top + Vector2(0.0, -1.2), 12.0, 5.8), accent_light, Color(0, 0, 0, 0))
	# Золотое навершие.
	var finial_center := bowl_top + Vector2(0.0, -8.0)
	draw_circle(finial_center, 5.8, GOLD_DARK)
	draw_circle(finial_center, 4.2, GOLD)
	draw_circle(finial_center + Vector2(-1.3, -1.3), 1.4, Color(1.0, 0.97, 0.8, 0.85))
	# Пузырьки и блики на воде — лёгкая живая анимация фонтана.
	for bubble_index in range(4):
		var phase := _anim_time * 1.25 + float(bubble_index) * 1.57
		var bubble_center := basin_top + Vector2(cos(phase) * 27.0, sin(phase) * 7.0 - 3.0)
		draw_circle(bubble_center, 1.9 - float(bubble_index) * 0.22, Color(1.0, 1.0, 0.92, 0.62))
		draw_circle(bubble_center + Vector2(-0.6, -0.6), 0.7, Color(1.0, 1.0, 0.96, 0.72))
	var shimmer := 0.5 + 0.5 * sin(_anim_time * 1.9)
	draw_arc(basin_top + Vector2(-8.0, -4.0), 18.0, PI * 1.05 + shimmer * 0.2, PI * 1.65 + shimmer * 0.2, 10, Color(accent_light.r, accent_light.g, accent_light.b, 0.45), 1.5, true)
	return finial_center.y - 10.0


# ----------------------------------------------------------------------------
# Хранилища: каменный погреб с терракотовой крышей и бочками
# ----------------------------------------------------------------------------

func _draw_storage() -> float:
	var c := _c
	var resource_id := BuildingRules.storage_resource(balance, kind)
	var accent := Color(str(balance["resources"][resource_id]["color"]))
	var accent_dark := accent.darkened(0.25)
	var wall_h := 38.0
	_draw_box(c, 86.0, 43.0, wall_h, OCHRE_TOP, OCHRE_LEFT, OCHRE_RIGHT, OUTLINE, 1.25)
	# Тёплый блик на левом фасаде.
	draw_line(c + Vector2(-62.0, -32.0), c + Vector2(-10.0, -8.0), Color(1.0, 0.94, 0.78, 0.14), 2.0, true)
	# Арочная дверь на правом фасаде, наклонённая вдоль стены.
	var door_base := Vector2(86.0 * 0.5, c.y + 43.0 * 0.5)
	_draw_face_arch(door_base, -1.0, 43.0 / 86.0, 26.0, 25.0, Color(0.975, 0.895, 0.75, 0.94), Color(0.29, 0.21, 0.13, 0.4))
	_draw_face_arch(door_base + Vector2(0.0, -1.7), -1.0, 43.0 / 86.0, 19.0, 20.0, Color(0.39, 0.25, 0.135, 0.97), Color(0.21, 0.13, 0.07, 0.5))
	# Цветной пояс-кромка под крышей — различает хранилища Мельника и Бадлайта.
	var top_y := c.y - wall_h
	draw_polyline(
		PackedVector2Array([Vector2(-86.0, top_y), Vector2(0.0, top_y + 43.0), Vector2(86.0, top_y)]),
		Color(accent.r, accent.g, accent.b, 0.9), 2.8, true
	)
	# Крыша.
	var roof_center := Vector2(0.0, top_y)
	var apex := _draw_hip_roof(roof_center, 95.0, 47.5, 42.0, TERRACOTTA_LIGHT, TERRACOTTA, OUTLINE, 3)
	draw_circle(apex + Vector2(0.0, -3.0), 5.6, accent_dark)
	draw_circle(apex + Vector2(0.0, -3.0), 4.0, accent)
	# Бочки у входа.
	_draw_barrel(Vector2(-23.0, -18.0), 10.0, 24.0)
	_draw_barrel(Vector2(8.0, -8.0), 10.5, 25.0)
	return apex.y - 14.0


# ----------------------------------------------------------------------------
# Бар: таверна с аркадой и тёплым светом внутри
# ----------------------------------------------------------------------------

func _draw_bar() -> float:
	var c := _c
	var wall_h := 58.0
	_draw_box(c, 86.0, 43.0, wall_h, OCHRE_TOP, OCHRE_LEFT, OCHRE_RIGHT, OUTLINE, 1.3)
	# Три окна-арки на каждом видимом фасаде, лежащие в плоскости стены.
	for t_value in [0.22, 0.5, 0.78]:
		var t := float(t_value)
		var base_right := Vector2(86.0 * t, c.y + 43.0 * (1.0 - t))
		_draw_face_window(base_right + Vector2(0.0, -2.0), -1.0, 43.0 / 86.0, 16.0, 30.0, Color(0.96, 0.72, 0.37, 0.74), Color(0.29, 0.185, 0.095, 0.96))
		var base_left := Vector2(-86.0 * t, c.y + 43.0 * (1.0 - t))
		_draw_face_window(base_left + Vector2(0.0, -2.0), 1.0, 43.0 / 86.0, 16.0, 30.0, Color(0.96, 0.72, 0.37, 0.68), Color(0.29, 0.185, 0.095, 0.96))
	# Деревянный карниз под крышей.
	var top_y := c.y - wall_h
	draw_polyline(
		PackedVector2Array([Vector2(-87.0, top_y), Vector2(0.0, top_y + 43.0), Vector2(87.0, top_y)]),
		Color(0.3, 0.18, 0.09, 0.75), 3.0, true
	)
	# Небольшая вывеска на правом фасаде.
	var sign_center := Vector2(54.0, top_y + 13.0)
	var sign_points := PackedVector2Array([
		sign_center + Vector2(-8.0, 0.0), sign_center + Vector2(8.0, 4.0),
		sign_center + Vector2(8.0, -8.0), sign_center + Vector2(-8.0, -12.0),
	])
	_fill(sign_points, Color(0.27, 0.16, 0.08, 0.95), GOLD_DARK, 1.0)
	draw_circle(sign_center + Vector2(0.0, -4.0), 3.0, GOLD)
	var apex := _draw_hip_roof(Vector2(0.0, top_y), 95.0, 47.5, 41.0, TERRACOTTA_LIGHT, TERRACOTTA, OUTLINE, 3)
	# Флюгер-золотой шар.
	draw_line(apex + Vector2(0.0, 1.0), apex + Vector2(0.0, -10.0), GOLD_DARK, 1.8, true)
	draw_circle(apex + Vector2(0.0, -10.0), 3.6, GOLD)
	return apex.y - 17.0


# ----------------------------------------------------------------------------
# Стены: низкие блоки, соседние клетки сливаются в общую линию
# ----------------------------------------------------------------------------

func _draw_wall() -> float:
	var c := _c
	var height := 26.0 if level == 1 else 31.0
	var top_color: Color
	var left_color: Color
	var right_color: Color
	var inlay: Color
	if level == 1:
		top_color = Color(0.965, 0.83, 0.56, 1.0)
		left_color = Color(0.86, 0.67, 0.37, 1.0)
		right_color = Color(0.66, 0.47, 0.235, 1.0)
		inlay = Color(1.0, 0.93, 0.72, 0.5)
	else:
		top_color = Color(0.58, 0.76, 0.93, 1.0)
		left_color = Color(0.31, 0.55, 0.8, 1.0)
		right_color = Color(0.19, 0.37, 0.6, 1.0)
		inlay = Color(0.84, 0.92, 1.0, 0.55)
	# След стены — вся клетка, поэтому соседние блоки визуально соединяются.
	_draw_box(c, 32.0, 16.0, height, top_color, left_color, right_color, Color(0.1, 0.075, 0.045, 0.28), 1.0)
	# Светлая фаска на верхней грани.
	_fill(_diamond(c + Vector2(0.0, -height), 21.0, 10.5), inlay, Color(0, 0, 0, 0))
	# Горизонтальная линия кладки на передних гранях.
	var lower_left := c + Vector2(-32.0, -height * 0.45)
	var lower_front := c + Vector2(0.0, 16.0 - height * 0.45)
	var lower_right := c + Vector2(32.0, -height * 0.45)
	draw_polyline(PackedVector2Array([lower_left, lower_front, lower_right]), Color(0.2, 0.13, 0.07, 0.24), 1.1, true)
	return c.y - height - 8.0


# ----------------------------------------------------------------------------
# Пивная пушка: каменный подиум, лафет и бронзовый ствол
# ----------------------------------------------------------------------------

func _draw_cannon() -> float:
	var c := _c
	_draw_box(c, 46.0, 23.0, 16.0, STONE_TOP, STONE_LIGHT, STONE_MID, OUTLINE, 1.2)
	var top_surface := c + Vector2(0.0, -16.0)
	_fill(_ellipse(top_surface, 38.0, 19.0), Color(0.42, 0.3, 0.19, 0.95), OUTLINE, 1.1)
	_fill(_ellipse(top_surface + Vector2(0.0, -1.0), 33.0, 16.5), WOOD_LIGHT, OUTLINE, 1.0)
	var wheel_center := Vector2(-3.0, top_surface.y - 13.0)
	draw_circle(wheel_center, 15.8, Color(0.16, 0.105, 0.06, 0.98))
	draw_circle(wheel_center, 13.1, WOOD_LIGHT)
	draw_circle(wheel_center, 4.0, COPPER_DARK)
	for spoke_index in range(8):
		var angle := TAU * float(spoke_index) / 8.0
		draw_line(wheel_center + Vector2(cos(angle), sin(angle)) * 4.2, wheel_center + Vector2(cos(angle), sin(angle)) * 12.6, WOOD_TOP, 1.6, true)
	draw_arc(wheel_center, 12.9, 0.0, TAU, 28, GOLD_DARK, 1.4, true)
	# Лафет под стволом.
	var carriage_center := Vector2(6.0, top_surface.y - 22.0)
	_draw_box(carriage_center, 22.0, 11.0, 13.0, WOOD_TOP, WOOD_LIGHT, WOOD_DARK, OUTLINE, 1.0)
	# Ствол, поднятый вверх-вправо.
	var barrel_start := Vector2(2.0, top_surface.y - 27.0)
	var barrel_end := Vector2(60.0, top_surface.y - 62.0)
	_draw_tapered(barrel_start, barrel_end, 11.0, 7.2, COPPER, OUTLINE, 1.4)
	var direction := (barrel_end - barrel_start).normalized()
	var normal := Vector2(-direction.y, direction.x)
	draw_line(barrel_start + normal * 5.0, barrel_end + normal * 3.0, Color(1.0, 0.82, 0.56, 0.5), 2.1, true)
	draw_circle(barrel_end, 8.4, COPPER_DARK)
	draw_circle(barrel_end, 6.4, COPPER_LIGHT)
	draw_circle(barrel_end, 3.6, COPPER_DARK.darkened(0.25))
	# Золотая окантовка дула.
	draw_arc(barrel_end, 8.0, 0.0, TAU, 20, GOLD, 1.4, true)
	# Маленькое дульное кольцо посередине ствола.
	var ring_center := barrel_start.lerp(barrel_end, 0.55)
	draw_line(ring_center + normal * 9.0, ring_center - normal * 9.0, GOLD_DARK, 2.2, true)
	return barrel_end.y - 22.0


# ----------------------------------------------------------------------------
# Пивной кран: деревянный журавль с медной трубой и синим вентилем
# ----------------------------------------------------------------------------

func _draw_crane() -> float:
	var c := _c
	_draw_box(c, 46.0, 23.0, 14.0, STONE_TOP, STONE_LIGHT, STONE_MID, OUTLINE, 1.2)
	var base_y := c.y - 14.0
	# Опорная стойка из дерева.
	draw_line(Vector2(-22.0, base_y + 2.0), Vector2(-22.0, base_y - 96.0), WOOD_DARK, 9.0, true)
	draw_line(Vector2(-22.0, base_y + 2.0), Vector2(-22.0, base_y - 96.0), WOOD_LIGHT, 4.5, true)
	# Раскос и задняя опора.
	draw_line(Vector2(-22.0, base_y - 62.0), Vector2(14.0, base_y - 2.0), WOOD_DARK, 4.6, true)
	draw_line(Vector2(15.0, base_y - 2.0), Vector2(15.0, base_y - 44.0), WOOD_DARK, 4.6, true)
	draw_line(Vector2(15.0, base_y - 2.0), Vector2(15.0, base_y - 44.0), WOOD_LIGHT, 2.0, true)
	# Верхняя перекладина.
	var beam_y := base_y - 92.0
	draw_line(Vector2(-40.0, beam_y), Vector2(52.0, beam_y), WOOD_DARK, 7.5, true)
	draw_line(Vector2(-40.0, beam_y - 1.2), Vector2(52.0, beam_y - 1.2), WOOD_LIGHT, 3.2, true)
	# Маленькое медное ведёрко, подвешенное к перекладине.
	draw_line(Vector2(-13.0, beam_y + 3.0), Vector2(-13.0, beam_y + 18.0), COPPER_DARK, 1.6, true)
	_draw_drum(Vector2(-13.0, beam_y + 41.0), 10.5, 17.0, COPPER, COPPER_LIGHT, OUTLINE, 1.0)
	draw_arc(Vector2(-13.0, beam_y + 26.0), 10.6, PI, TAU, 12, GOLD, 1.4, true)
	# Медная труба-кран: вертикальная часть, отвод и носик.
	var pipe_path := PackedVector2Array([
		Vector2(31.0, beam_y - 4.0), Vector2(31.0, beam_y + 28.0),
		Vector2(31.0, beam_y + 36.0), Vector2(51.0, beam_y + 36.0),
	])
	draw_polyline(pipe_path, COPPER_DARK, 10.5, true)
	draw_polyline(pipe_path, COPPER, 6.2, true)
	draw_line(Vector2(29.0, beam_y + 2.0), Vector2(29.0, beam_y + 28.0), Color(1.0, 0.82, 0.58, 0.5), 1.5, true)
	# Синий вентиль на трубе.
	var valve_center := Vector2(31.0, beam_y + 10.0)
	draw_circle(valve_center, 11.5, BLUE_DARK)
	draw_circle(valve_center, 9.2, BLUE)
	draw_circle(valve_center, 3.2, BLUE_DARK)
	for spoke_index in range(4):
		var angle := TAU * float(spoke_index) / 4.0 + PI / 4.0
		draw_line(valve_center + Vector2(cos(angle), sin(angle)) * 3.0, valve_center + Vector2(cos(angle), sin(angle)) * 10.0, BLUE_LIGHT, 2.0, true)
	draw_arc(valve_center, 9.5, 0.0, TAU, 20, GOLD, 1.0, true)
	# Кран-носик и маленькая капля у конца трубы.
	draw_circle(Vector2(51.0, beam_y + 36.0), 6.0, COPPER_DARK)
	draw_circle(Vector2(51.0, beam_y + 36.0), 3.4, COPPER_LIGHT)
	_fill(_ellipse(Vector2(51.0, beam_y + 49.0), 2.7, 4.6), BLUE_LIGHT, Color(0, 0, 0, 0))
	return beam_y - 18.0


# ----------------------------------------------------------------------------
# Алтарь Артёма: мраморный постамент и статуя героя с молотом-кружкой
# ----------------------------------------------------------------------------

func _draw_altar() -> float:
	var c := _c
	var step_one := c
	_draw_box(step_one, 84.0, 42.0, 12.0, MARBLE_TOP, MARBLE_LEFT, MARBLE_RIGHT, OUTLINE, 1.2)
	var step_two := c + Vector2(0.0, -12.0)
	_draw_box(step_two, 63.0, 31.5, 12.0, MARBLE_TOP, MARBLE_LEFT, MARBLE_RIGHT, OUTLINE, 1.2)
	var pedestal := step_two + Vector2(0.0, -12.0)
	_draw_box(pedestal, 42.0, 21.0, 44.0, MARBLE_TOP, MARBLE_LEFT, MARBLE_RIGHT, OUTLINE, 1.25)
	var capital := pedestal + Vector2(0.0, -44.0)
	_draw_box(capital, 50.0, 25.0, 8.0, MARBLE_TOP, MARBLE_LEFT, MARBLE_RIGHT, OUTLINE, 1.2)
	# Золотые полоски на постаменте.
	for band_y in [pedestal.y - 34.0, pedestal.y - 15.0]:
		draw_polyline(
			PackedVector2Array([Vector2(-40.0, band_y), Vector2(0.0, band_y + 20.0), Vector2(40.0, band_y)]),
			Color(0.93, 0.77, 0.48, 0.7), 1.6, true
		)
	# Золотая табличка-ромб на передней грани.
	var plate_center := Vector2(0.0, pedestal.y + 4.0)
	_fill(_diamond(plate_center, 8.0, 11.0), Color(0.86, 0.69, 0.37, 0.9), GOLD_DARK, 1.0)
	draw_circle(plate_center + Vector2(0.0, -1.0), 2.2, GOLD_DARK)
	var statue_base_y := capital.y - 8.0
	var highest := _draw_artem_statue(Vector2(0.0, statue_base_y))
	return highest - 14.0


func _draw_artem_statue(base: Vector2) -> float:
	var x := base.x
	var y := base.y
	# Ноги в поножах.
	draw_line(Vector2(x - 5.5, y - 1.0), Vector2(x - 5.0, y - 19.0), ARMOR_DARK, 7.5, true)
	draw_line(Vector2(x + 5.5, y - 1.0), Vector2(x + 5.0, y - 19.0), ARMOR_DARK, 7.5, true)
	draw_line(Vector2(x - 5.5, y - 2.0), Vector2(x - 5.0, y - 18.0), ARMOR, 4.5, true)
	draw_line(Vector2(x + 5.5, y - 2.0), Vector2(x + 5.0, y - 18.0), ARMOR, 4.5, true)
	draw_circle(Vector2(x - 6.0, y - 1.0), 4.0, ARMOR_DARK)
	draw_circle(Vector2(x + 6.0, y - 1.0), 4.0, ARMOR_DARK)
	# Кираса.
	_fill(PackedVector2Array([
		Vector2(x - 10.5, y - 20.0), Vector2(x - 14.0, y - 44.0),
		Vector2(x, y - 48.0), Vector2(x + 14.0, y - 44.0),
		Vector2(x + 10.5, y - 20.0), Vector2(x, y - 16.0),
	]), ARMOR, OUTLINE, 1.1)
	_fill(PackedVector2Array([
		Vector2(x - 8.0, y - 24.0), Vector2(x - 10.5, y - 42.0),
		Vector2(x - 1.0, y - 45.0), Vector2(x - 1.0, y - 22.0),
	]), Color(1.0, 0.88, 0.6, 0.34), Color(0, 0, 0, 0))
	# Синяя лента через грудь.
	draw_line(Vector2(x - 9.0, y - 43.0), Vector2(x + 8.0, y - 21.0), BLUE, 3.6, true)
	draw_circle(Vector2(x + 2.0, y - 35.0), 3.2, GOLD)
	# Наплечники.
	draw_circle(Vector2(x - 13.5, y - 42.0), 6.5, ARMOR_DARK)
	draw_circle(Vector2(x - 13.5, y - 42.0), 5.2, ARMOR_LIGHT)
	draw_circle(Vector2(x + 13.5, y - 42.0), 6.5, ARMOR_DARK)
	draw_circle(Vector2(x + 13.5, y - 42.0), 5.2, ARMOR_LIGHT)
	# Левая рука — упёрлась в бок.
	draw_polyline(PackedVector2Array([
		Vector2(x - 15.0, y - 41.0), Vector2(x - 20.0, y - 31.0), Vector2(x - 11.5, y - 23.0),
	]), ARMOR_DARK, 6.0, true)
	draw_polyline(PackedVector2Array([
		Vector2(x - 15.0, y - 41.0), Vector2(x - 20.0, y - 31.0), Vector2(x - 11.5, y - 23.0),
	]), ARMOR, 3.4, true)
	# Правая рука поднята и держит молот.
	var shoulder := Vector2(x + 14.0, y - 41.0)
	var elbow := Vector2(x + 22.0, y - 47.0)
	var hand := Vector2(x + 26.0, y - 61.0)
	draw_polyline(PackedVector2Array([shoulder, elbow, hand]), ARMOR_DARK, 6.2, true)
	draw_polyline(PackedVector2Array([shoulder, elbow, hand]), ARMOR, 3.6, true)
	_draw_beer_hammer(hand)
	# Голова и шлем с синим плюмажем.
	draw_circle(Vector2(x + 1.0, y - 55.0), 7.6, Color(0.93, 0.82, 0.65, 1.0))
	draw_circle(Vector2(x + 1.0, y - 56.0), 8.1, Color(0, 0, 0, 0))
	_fill(PackedVector2Array([
		Vector2(x - 7.0, y - 57.0), Vector2(x - 5.0, y - 64.0),
		Vector2(x + 1.0, y - 67.0), Vector2(x + 8.0, y - 63.0),
		Vector2(x + 8.5, y - 57.0), Vector2(x + 1.0, y - 60.0),
	]), ARMOR_LIGHT, OUTLINE, 0.9)
	_fill(PackedVector2Array([
		Vector2(x - 1.0, y - 66.0), Vector2(x - 18.0, y - 69.0),
		Vector2(x - 12.0, y - 63.0), Vector2(x - 19.0, y - 58.0),
		Vector2(x - 4.0, y - 61.0),
	]), BLUE, BLUE_DARK, 0.8)
	draw_circle(Vector2(x + 3.4, y - 54.6), 1.1, Color(0.2, 0.13, 0.08, 0.85))
	draw_line(Vector2(x - 2.2, y - 51.0), Vector2(x + 3.0, y - 50.4), Color(0.33, 0.2, 0.12, 0.5), 1.0, true)
	var hammer_top := hand + Vector2(10.0, -29.0)
	return minf(y - 80.0, hammer_top.y - 22.0)


func _draw_beer_hammer(hand: Vector2) -> void:
	var shaft_end := hand + Vector2(10.0, -29.0)
	draw_line(hand, shaft_end, WOOD_DARK, 4.6, true)
	draw_line(hand, shaft_end, Color(0.72, 0.53, 0.32, 1.0), 2.2, true)
	var direction := (shaft_end - hand).normalized()
	var normal := Vector2(-direction.y, direction.x)
	var half_length := 12.5
	var half_thickness := 6.2
	var head_points := PackedVector2Array([
		shaft_end + normal * half_length + direction * half_thickness,
		shaft_end - normal * half_length + direction * half_thickness,
		shaft_end - normal * half_length - direction * half_thickness,
		shaft_end + normal * half_length - direction * half_thickness,
	])
	_fill(head_points, ARMOR_LIGHT, GOLD_DARK, 1.1)
	# Ручка-дужка пивной кружки на торце молота.
	draw_arc(shaft_end - normal * (half_length + 2.0) + direction * 0.5, 5.2, -PI * 0.5, PI * 0.5, 12, GOLD_DARK, 2.4, true)
	# Пена на верхней кромке молота-кружки.
	for foam_index in range(4):
		var offset := -half_length + 3.0 + float(foam_index) * 6.2
		draw_circle(shaft_end + normal * offset - direction * (half_thickness + 0.5), 4.0, FOAM)
	draw_line(shaft_end - normal * 5.0 - direction * 1.0, shaft_end - normal * 5.0 + direction * 3.0, Color(0.72, 0.51, 0.24, 0.7), 1.7, true)


# ----------------------------------------------------------------------------
# Подпись постройки с кружком уровня
# ----------------------------------------------------------------------------

func _label_metrics(top_y: float) -> Dictionary:
	var text_value := BuildingRules.display_name(balance, kind, level)
	if kind == "brewery":
		text_value = "Пивоварня"
	var font := UiKit.FONT_BOLD
	var font_size := _label_font_size
	var label_scale := float(font_size) / 21.0
	var text_size := font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad_left := 11.0 * label_scale
	var gap := 7.0 * label_scale
	var pad_right := 6.0 * label_scale
	var badge_radius := 11.0 * label_scale
	var badge_diameter := badge_radius * 2.0
	var box_height := maxf(text_size.y, badge_diameter) + 8.0 * label_scale
	var box_width := pad_left + text_size.x + gap + badge_diameter + pad_right
	var rect := Rect2(-box_width * 0.5, top_y - box_height - 12.0 * label_scale, box_width, box_height)
	return {
		"text": text_value, "font": font, "font_size": font_size, "label_scale": label_scale,
		"rect": rect, "pad_left": pad_left, "pad_right": pad_right, "text_size": text_size,
		"badge_radius": badge_radius, "box_width": box_width, "box_height": box_height,
	}


func _draw_name_tag(top_y: float) -> void:
	var metrics := _label_metrics(top_y)
	var text_value := str(metrics["text"])
	var font: Font = metrics["font"]
	var font_size := int(metrics["font_size"])
	var label_scale := float(metrics["label_scale"])
	var rect: Rect2 = metrics["rect"]
	var pad_left := float(metrics["pad_left"])
	var pad_right := float(metrics["pad_right"])
	var badge_radius := float(metrics["badge_radius"])
	var box_width := float(metrics["box_width"])
	var box_height := float(metrics["box_height"])
	_tag_style.set_corner_radius_all(maxi(4, roundi(9.0 * label_scale)))
	if selected:
		_tag_style.border_color = Color(1.0, 0.87, 0.52, 0.95)
		_tag_style.set_border_width_all(2)
	elif hovered:
		_tag_style.border_color = Color(0.98, 0.92, 0.8, 0.62)
		_tag_style.set_border_width_all(1)
	else:
		_tag_style.border_color = Color(1.0, 1.0, 1.0, 0.14)
		_tag_style.set_border_width_all(1)
	draw_style_box(_tag_style, rect)
	var ascent := font.get_ascent(font_size)
	var descent := font.get_descent(font_size)
	var baseline := Vector2(rect.position.x + pad_left, rect.position.y + (box_height + ascent - descent) * 0.5)
	draw_string(font, baseline, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiKit.CREAM if not selected else Color(1.0, 0.95, 0.82, 1.0))
	var badge_center := Vector2(rect.position.x + box_width - pad_right - badge_radius, rect.position.y + box_height * 0.5)
	draw_circle(badge_center, badge_radius + 1.0 * label_scale, GOLD_DARK)
	draw_circle(badge_center, badge_radius, GOLD)
	var level_text := str(level)
	var level_font_size := maxi(8, roundi(14.0 * label_scale))
	var level_size := font.get_string_size(level_text, HORIZONTAL_ALIGNMENT_LEFT, -1, level_font_size)
	var level_ascent := font.get_ascent(level_font_size)
	var level_descent := font.get_descent(level_font_size)
	draw_string(
		font,
		Vector2(badge_center.x - level_size.x * 0.5, badge_center.y + (level_ascent - level_descent) * 0.5),
		level_text, HORIZONTAL_ALIGNMENT_LEFT, -1, level_font_size, Color(0.16, 0.11, 0.055, 1.0)
	)
