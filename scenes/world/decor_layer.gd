extends Node2D
## 3D-декорации деревни: мощёная площадь с розой-звездой и четырьмя авеню,
## каменные кашпо с цветами на углах площади, кипарисы и оливковые рощи по
## внешней полосе. Площадь и авеню — один спрайт 30 × 30 клеток, который
## всегда остаётся в центре карты, даже когда поле выросло до 70 × 70.
## Кипарисы и оливы — отдельные спрайты с общим якорем (128, 171), поэтому
## они стоят на клетках без ручной подгонки. Слой рисуется над дорожками и
## землёй, но под постройками и бойцами, не участвует в логике и не ловит клики.

const ANCHOR_PX := Vector2(128.0, 171.0)
const SPRITE_SIZE := Vector2(256.0, 256.0)
## Центральная площадь с авеню — квадрат 30 × 30 клеток. Он не растягивается
## вместе с зоной строительства: зона теперь 60 × 60, а площадь прежняя.
const PLAZA_CELLS := 30.0
## Экранная высота эталонного спрайта в текстуре 256 × 256 (вариант 2):
## от якоря основания до верхушки. От неё масштабируются все деревья, чтобы
## сохранить игровые высоты 86–111 px у кипарисов и 76–96 px у олив.
const CYPRESS_REFERENCE_HEIGHT_PX := 123.0
const OLIVE_REFERENCE_HEIGHT_PX := 111.0

## Два слоя мощения: круг площади можно скрыть, авеню остаются всегда.
## Текстуры 3840 x 1920 (2x к мировому размеру 1920 x 960) — при приближении
## камеры до 2,2x они не растягиваются в мыло.
const GROUND_TEXTURE: Texture2D = preload("res://assets/decor/plaza_avenues.png")
const CIRCLE_TEXTURE: Texture2D = preload("res://assets/decor/plaza_circle.png")
const CYPRESS_TEXTURES: Array[Texture2D] = [
	preload("res://assets/decor/cypress_1.png"),
	preload("res://assets/decor/cypress_2.png"),
	preload("res://assets/decor/cypress_3.png"),
]
const OLIVE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/decor/olive_1.png"),
	preload("res://assets/decor/olive_2.png"),
	preload("res://assets/decor/olive_3.png"),
]
const PLANTER_TEXTURES: Array[Texture2D] = [
	preload("res://assets/decor/planter_1.png"),
	preload("res://assets/decor/planter_2.png"),
]

var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO
var plaza_radius := 7.6
var circle_enabled := true
var tree_count := 0
var olive_count := 0
var avenue_slabs := 0
var pot_count := 0

var _origin := Vector2i.ZERO
var _center_flat := Vector2.ZERO
var _trees: Array[Dictionary] = []
var _pots: Array[Dictionary] = []
var _blocked_cells: Array[Vector2i] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func configure(grid: Vector2i, tile: Vector2i, village: Vector2i, show_circle: bool = true) -> void:
	grid_size = grid
	tile_size = tile
	village_size = village
	circle_enabled = show_circle
	_origin = GridMath.building_origin(grid, village)
	_center_flat = Vector2(
		float(_origin.x) + float(village.x) * 0.5 - 0.5,
		float(_origin.y) + float(village.y) * 0.5 - 0.5
	)
	_build_trees()
	_build_pots()
	avenue_slabs = _count_avenue_slabs()
	queue_redraw()


func set_circle_enabled(enabled: bool) -> void:
	## Включает/выключает только круглую площадь; авеню и декор не трогаются.
	if circle_enabled == enabled:
		return
	circle_enabled = enabled
	queue_redraw()


func _build_trees() -> void:
	_trees.clear()
	olive_count = 0
	var gx := grid_size.x
	var gy := grid_size.y
	# Кипарисы: углы и середина каждой стороны внешней полосы. Внешняя полоса
	# теперь шире (60 × 60 зона внутри 70 × 70 поля), поэтому деревья стоят
	# именно в ней, а не на месте будущих построек.
	var cypress_cells: Array[Vector2i] = [
		Vector2i(2, 2), Vector2i(gx - 3, 2), Vector2i(2, gy - 3), Vector2i(gx - 3, gy - 3),
		Vector2i(2, 15), Vector2i(2, 34), Vector2i(2, 53),
		Vector2i(gx - 3, 15), Vector2i(gx - 3, 34), Vector2i(gx - 3, 53),
		Vector2i(15, 2), Vector2i(34, 2), Vector2i(53, 2),
		Vector2i(15, gy - 3), Vector2i(34, gy - 3), Vector2i(53, gy - 3),
	]
	var cypress_index := 0
	for cell in cypress_cells:
		if not GridMath.in_bounds(cell, grid_size):
			continue
		_trees.append({
			"kind": "cypress",
			"flat": Vector2(cell),
			"height": 86.0 + float((cypress_index * 17 + 5) % 26),
			"variant": cypress_index % CYPRESS_TEXTURES.size(),
		})
		cypress_index += 1
	tree_count = cypress_index

	# Оливковые рощи: две колонки у западного и восточного краёв внешней
	# полосы. Они повторяют характер оливковых полей с карты 70 × 70.
	var olive_cols: Array[int] = [1, 3, gx - 4, gx - 2]
	var olive_rows: Array[int] = [10, 16, 22, 28, 41, 47, 53, 59]
	var olive_index := 0
	for col in olive_cols:
		for row in olive_rows:
			var cell := Vector2i(col, row)
			if not GridMath.in_bounds(cell, grid_size):
				continue
			if GridMath.zone_of(cell, grid_size, village_size) != GridMath.Zone.OUTER:
				continue
			_trees.append({
				"kind": "olive",
				"flat": Vector2(cell),
				"height": 76.0 + float((olive_index * 13 + 7) % 21),
				"variant": olive_index % OLIVE_TEXTURES.size(),
			})
			olive_index += 1
	olive_count = olive_index
	# Рисуем сзади наперёд: у изометрии большая сумма x + y ниже на экране.
	_trees.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var flat_a: Vector2 = a["flat"]
		var flat_b: Vector2 = b["flat"]
		return flat_a.x + flat_a.y < flat_b.x + flat_b.y
	)


func _build_pots() -> void:
	_pots.clear()
	_blocked_cells.clear()
	var index := 0
	for offset in [Vector2(-8.9, -8.9), Vector2(8.9, -8.9), Vector2(-8.9, 8.9), Vector2(8.9, 8.9)]:
		var flat: Vector2 = _center_flat + (offset as Vector2)
		_pots.append({"flat": flat, "variant": index % PLANTER_TEXTURES.size()})
		_blocked_cells.append(Vector2i(roundi(flat.x), roundi(flat.y)))
		index += 1
	pot_count = index


func get_blocked_cells() -> Array[Vector2i]:
	## Клетки, занятые декором внутри зоны строительства. Дорожки обходят их
	## стороной, чтобы не прорастать сквозь кашпо. Деревья стоят во внешней
	## полосе и маршрутам внутри зоны не мешают.
	return _blocked_cells.duplicate()


func _count_avenue_slabs() -> int:
	## Повторяет раскладку плит из blender/build_map_3d_assets.py: четыре
	## направления, два ряда плит, шаг 0,93 м и плита длиной 0,835 м. Авеню
	## доходят до границы площади 30 × 30 клеток, а не до края поля.
	var slab_count := 0
	var start := 7.96
	var step := 0.93
	var slab_length := 0.835
	var far := PLAZA_CELLS * 0.5
	for _direction in range(4):
		var position := 0.0
		while start + position < far - 0.05:
			if min(slab_length, far - (start + position)) < 0.25:
				break
			slab_count += 2
			position += step
	return slab_count


func _world(flat: Vector2) -> Vector2:
	return IsoMath.flat_to_world(flat, grid_size, tile_size)


func _draw() -> void:
	if grid_size == Vector2i.ZERO:
		return
	_draw_ground_overlay()
	_draw_trees()
	_draw_pots()


func _draw_ground_overlay() -> void:
	## Квадрат площади и авеню 30 × 30 клеток всегда стоит по центру карты.
	## В мировых пикселях он занимает 30 * 64 = 1920 по ширине и 30 * 32 = 960
	## по высоте; при поле 70 × 70 вокруг остаётся место для новых улиц.
	var center_world := _world(_center_flat)
	var overlay_size := Vector2(PLAZA_CELLS * float(tile_size.x), PLAZA_CELLS * float(tile_size.y))
	var rect := Rect2(center_world - overlay_size * 0.5, overlay_size)
	draw_texture_rect(GROUND_TEXTURE, rect, false)
	if circle_enabled:
		draw_texture_rect(CIRCLE_TEXTURE, rect, false)


func _flat_shadow(center: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for index in range(24):
		var angle := TAU * float(index) / 24.0
		result.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return result


func _draw_trees() -> void:
	for tree in _trees:
		var base := _world(tree["flat"] as Vector2)
		var desired_height := float(tree["height"])
		var is_olive := str(tree["kind"]) == "olive"
		if is_olive:
			var olive_texture: Texture2D = OLIVE_TEXTURES[int(tree["variant"]) % OLIVE_TEXTURES.size()]
			var olive_scale := desired_height / OLIVE_REFERENCE_HEIGHT_PX
			# У оливы тень шире и мягче, чем у узкого кипариса.
			draw_colored_polygon(
				_flat_shadow(base + Vector2(5.0, 2.0), desired_height * 0.34, desired_height * 0.115),
				Color(0.025, 0.035, 0.022, 0.26)
			)
			draw_texture_rect(
				olive_texture,
				Rect2(base - ANCHOR_PX * olive_scale, SPRITE_SIZE * olive_scale),
				false
			)
			continue
		var texture: Texture2D = CYPRESS_TEXTURES[int(tree["variant"]) % CYPRESS_TEXTURES.size()]
		var scale_factor := desired_height / CYPRESS_REFERENCE_HEIGHT_PX
		# Мягкая тень на земле, смещённая вниз-вправо (свет сверху-слева).
		draw_colored_polygon(
			_flat_shadow(base + Vector2(4.0, 1.5), desired_height * 0.23, desired_height * 0.085),
			Color(0.025, 0.035, 0.022, 0.30)
		)
		draw_texture_rect(
			texture,
			Rect2(base - ANCHOR_PX * scale_factor, SPRITE_SIZE * scale_factor),
			false
		)


func _draw_pots() -> void:
	for pot in _pots:
		var base := _world(pot["flat"] as Vector2)
		var texture: Texture2D = PLANTER_TEXTURES[int(pot["variant"]) % PLANTER_TEXTURES.size()]
		draw_colored_polygon(
			_flat_shadow(base + Vector2(4.0, 1.5), 23.0, 8.0),
			Color(0.025, 0.035, 0.022, 0.32)
		)
		draw_texture_rect(texture, Rect2(base - ANCHOR_PX, SPRITE_SIZE), false)
