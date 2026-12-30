class_name IsoMath
extends RefCounted
## Чистая изометрия 2:1: только перевод «клетка <-> мировые пиксели».
## Никаких узлов, отрисовки и состояния. Координата (0, 0) мира — центр карты.
## Ось X клетки идёт вправо-вниз, ось Y — влево-вниз (как в TileMapLayer).


static func cell_to_world(cell: Vector2i, grid_size: Vector2i, tile_size: Vector2i) -> Vector2:
	var half := Vector2(tile_size) * 0.5
	var center_sum := float(grid_size.x + grid_size.y - 2) * 0.5
	return Vector2(
		float(cell.x - cell.y) * half.x,
		(float(cell.x) + float(cell.y) - center_sum) * half.y
	)


static func world_to_cell(world_pos: Vector2, grid_size: Vector2i, tile_size: Vector2i) -> Vector2i:
	var half := Vector2(tile_size) * 0.5
	var center_sum := float(grid_size.x + grid_size.y - 2) * 0.5
	# Центры клеток лежат в узлах решётки: x - y = diff, x + y = total.
	var diff := world_pos.x / half.x
	var total := world_pos.y / half.y + center_sum
	return Vector2i(roundi((total + diff) * 0.5), roundi((total - diff) * 0.5))


static func flat_to_world(flat_pos: Vector2, grid_size: Vector2i, tile_size: Vector2i) -> Vector2:
	## Дробная клеточная координата (центры клеток — целые числа) в мировые пиксели.
	var half := Vector2(tile_size) * 0.5
	var center_sum := float(grid_size.x + grid_size.y - 2) * 0.5
	return Vector2(
		(flat_pos.x - flat_pos.y) * half.x,
		(flat_pos.x + flat_pos.y - center_sum) * half.y
	)


static func grid_world_bounds(grid_size: Vector2i, tile_size: Vector2i) -> Rect2:
	var half := Vector2(tile_size) * 0.5
	var top_left := cell_to_world(Vector2i(0, grid_size.y - 1), grid_size, tile_size)
	var top := cell_to_world(Vector2i.ZERO, grid_size, tile_size)
	var right := cell_to_world(Vector2i(grid_size.x - 1, 0), grid_size, tile_size)
	var bottom := cell_to_world(grid_size - Vector2i.ONE, grid_size, tile_size)
	var min_x := top_left.x - half.x
	var max_x := right.x + half.x
	var min_y := top.y - half.y
	var max_y := bottom.y + half.y
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


static func cell_diamond(cell: Vector2i, grid_size: Vector2i, tile_size: Vector2i) -> PackedVector2Array:
	var center := cell_to_world(cell, grid_size, tile_size)
	var half := Vector2(tile_size) * 0.5
	return PackedVector2Array([
		center + Vector2(0.0, -half.y),
		center + Vector2(half.x, 0.0),
		center + Vector2(0.0, half.y),
		center + Vector2(-half.x, 0.0),
	])
