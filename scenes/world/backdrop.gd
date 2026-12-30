extends Node2D
## Подложка под картой: тень «настольной» доски, силуэты внешней полосы
## и центральной зоны. Заливки совпадают по тону с тайлами и прячут
## волосяные швы между ромбами при любом масштабе камеры.

var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO

var _map_outline := PackedVector2Array()
var _zone_outline := PackedVector2Array()


func configure(grid: Vector2i, tile: Vector2i, village: Vector2i) -> void:
	grid_size = grid
	tile_size = tile
	village_size = village
	_map_outline = _map_polygon()
	_zone_outline = _zone_polygon()
	queue_redraw()


func _map_polygon() -> PackedVector2Array:
	var bounds := IsoMath.grid_world_bounds(grid_size, tile_size)
	var half := bounds.size * 0.5
	var center := bounds.get_center()
	# Ровно силуэт внешнего ромба карты (без припуска).
	return PackedVector2Array([
		center + Vector2(0.0, -half.y),
		center + Vector2(half.x, 0.0),
		center + Vector2(0.0, half.y),
		center + Vector2(-half.x, 0.0),
	])


func _zone_polygon() -> PackedVector2Array:
	var origin := GridMath.building_origin(grid_size, village_size)
	var half := Vector2(tile_size) * 0.5
	var last := origin + village_size - Vector2i.ONE
	var top_center := IsoMath.cell_to_world(origin, grid_size, tile_size)
	var right_center := IsoMath.cell_to_world(Vector2i(last.x, origin.y), grid_size, tile_size)
	var bottom_center := IsoMath.cell_to_world(last, grid_size, tile_size)
	var left_center := IsoMath.cell_to_world(Vector2i(origin.x, last.y), grid_size, tile_size)
	return PackedVector2Array([
		top_center + Vector2(0.0, -half.y),
		right_center + Vector2(half.x, 0.0),
		bottom_center + Vector2(0.0, half.y),
		left_center + Vector2(-half.x, 0.0),
	])


func _draw() -> void:
	if grid_size == Vector2i.ZERO:
		return
	# Мягкая тень под доской.
	var shadow_polygon := PackedVector2Array()
	for point in _map_outline:
		shadow_polygon.append(point + Vector2(0.0, 18.0))
	draw_colored_polygon(shadow_polygon, Color(0.0, 0.0, 0.0, 0.32))
	# Подложка совпадает со средними тонами 3D-тайлов: она прячет швы между
	# ромбами при дробном масштабе. Средние цвета сняты с terrain_atlas.png.
	draw_colored_polygon(_map_outline, Color(0.466, 0.490, 0.302, 1.0))
	draw_colored_polygon(_zone_outline, Color(0.698, 0.608, 0.478, 1.0))
	# Тёплый кант «настольной» карты и тонкая бронзовая рамка зоны застройки.
	draw_polyline(_closed(_map_outline), Color(0.17, 0.13, 0.085, 0.82), 6.0, true)
	draw_polyline(_closed(_map_outline), Color(0.78, 0.63, 0.40, 0.62), 2.0, true)
	draw_polyline(_closed(_zone_outline), Color(0.19, 0.14, 0.085, 0.58), 4.0, true)
	draw_polyline(_closed(_zone_outline), Color(0.92, 0.80, 0.56, 0.78), 1.8, true)


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array(points)
	result.append(points[0])
	return result
