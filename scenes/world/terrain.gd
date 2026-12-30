extends TileMapLayer
## Изометрическая карта 40 x 40 на TileMapLayer.
## Рисование — изометрия 2:1; выбор клетки — через чистую математику IsoMath.

const ATLAS_PATH := "res://assets/tiles/terrain_atlas.png"
const ATLAS_COLUMNS := 4
## Регион исходного атласа высокого разрешения (2048 x 512). TileSet.tile_size
## остаётся 64 x 32 из JSON: Godot рисует регион в размере клетки, но берёт
## текстуру 512 x 256, поэтому при приближении тайлы не мылятся.
const ATLAS_REGION_SIZE := Vector2i(512, 256)
const ROW_VILLAGE := 0
const ROW_OUTER := 1
const MAP_SEED := 20261228

var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO
var cells_painted := 0


func build(grid: Vector2i, tile: Vector2i, village: Vector2i) -> void:
	grid_size = grid
	tile_size = tile
	village_size = village
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var atlas_texture := load(ATLAS_PATH) as Texture2D
	if atlas_texture == null:
		push_error("Не найден атлас карты: %s" % ATLAS_PATH)
		return
	tile_set = _create_tile_set(atlas_texture)
	# Совмещаем локальную сетку TileMapLayer с мировыми координатами IsoMath:
	# центр карты (0, 0) мира — середина поля.
	position = IsoMath.cell_to_world(Vector2i.ZERO, grid_size, tile_size) - map_to_local(Vector2i.ZERO)
	_paint_cells()


func _create_tile_set(atlas_texture: Texture2D) -> TileSet:
	var new_tile_set := TileSet.new()
	new_tile_set.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	new_tile_set.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	new_tile_set.tile_size = tile_size
	var source := TileSetAtlasSource.new()
	source.texture = atlas_texture
	source.texture_region_size = ATLAS_REGION_SIZE
	for row in range(2):
		for column in range(ATLAS_COLUMNS):
			source.create_tile(Vector2i(column, row))
	new_tile_set.add_source(source, 0)
	return new_tile_set


func _paint_cells() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = MAP_SEED
	cells_painted = 0
	for y in range(grid_size.y):
		for x in range(grid_size.x):
			var cell := Vector2i(x, y)
			var is_village := GridMath.zone_of(cell, grid_size, village_size) == GridMath.Zone.VILLAGE
			# Шахматное чередование двух базовых оттенков + редкие вариации.
			var variant := (x + y) & 1
			var roll := rng.randi_range(0, 99)
			if is_village:
				if roll < 10:
					variant = 2
				elif roll < 14:
					variant = 3
			else:
				if roll < 14:
					variant = 2
				elif roll < 18:
					variant = 3
			var row := ROW_VILLAGE if is_village else ROW_OUTER
			set_cell(cell, 0, Vector2i(variant, row))
			cells_painted += 1


func cell_at_world(world_pos: Vector2) -> Vector2i:
	## Клетка под точкой мира или GridMath.INVALID_CELL вне поля 40 x 40.
	if grid_size == Vector2i.ZERO:
		return GridMath.INVALID_CELL
	var cell := IsoMath.world_to_cell(world_pos, grid_size, tile_size)
	if not GridMath.in_bounds(cell, grid_size):
		return GridMath.INVALID_CELL
	return cell
