extends Node2D
## Разметка боя этапа 3: клетка высадки (зелёная/красная) и пунктир пути
## выбранных воинов к текущей цели. Рисуется в мировых координатах.

const VALID_FILL := Color(0.45, 0.9, 0.45, 0.28)
const VALID_LINE := Color(0.72, 1.0, 0.66, 0.95)
const INVALID_FILL := Color(0.95, 0.4, 0.32, 0.25)
const INVALID_LINE := Color(1.0, 0.62, 0.54, 0.92)
const PATH_COLOR := Color(1.0, 0.86, 0.45, 0.7)

var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO

var _deploy_cell := GridMath.INVALID_CELL
var _deploy_valid := false
var _deploy_active := false
var _paths: Array = []     ## Array of PackedVector2Array
var _range_active := false
var _range_center := Vector2.ZERO
var _range_radius := 0.0


func configure(grid: Vector2i, tile: Vector2i) -> void:
	grid_size = grid
	tile_size = tile


func set_deploy(cell: Vector2i, valid: bool) -> void:
	if _deploy_active and _deploy_cell == cell and _deploy_valid == valid:
		return
	_deploy_active = true
	_deploy_cell = cell
	_deploy_valid = valid
	queue_redraw()


func clear_deploy() -> void:
	if not _deploy_active:
		return
	_deploy_active = false
	queue_redraw()


func set_paths(paths: Array) -> void:
	_paths = paths
	queue_redraw()


func clear_paths() -> void:
	if _paths.is_empty():
		return
	_paths.clear()
	queue_redraw()


func set_defense_range(center_flat: Vector2, radius_cells: float) -> void:
	## Радиус выбранного защитного сооружения в плоских клеточных координатах.
	if _range_active and _range_center == center_flat and is_equal_approx(_range_radius, radius_cells):
		return
	_range_active = true
	_range_center = center_flat
	_range_radius = radius_cells
	queue_redraw()


func clear_defense_range() -> void:
	if not _range_active:
		return
	_range_active = false
	queue_redraw()


func _draw() -> void:
	if _range_active and _range_radius > 0.0 and grid_size != Vector2i.ZERO:
		var circle := PackedVector2Array()
		var segments := 96
		for index in range(segments):
			var angle := TAU * float(index) / float(segments)
			var flat_point := _range_center + Vector2(cos(angle), sin(angle)) * _range_radius
			circle.append(IsoMath.flat_to_world(flat_point, grid_size, tile_size))
		circle.append(circle[0])
		draw_polyline(circle, Color(1.0, 0.86, 0.45, 0.72), 2.4, true)
	for path_points in _paths:
		var points: PackedVector2Array = path_points
		if points.size() < 2:
			continue
		for index in range(points.size() - 1):
			if index % 2 == 0:
				draw_line(points[index], points[index + 1], PATH_COLOR, 3.0, true)
		# Кружок у цели.
		draw_arc(points[points.size() - 1], 6.0, 0.0, TAU, 14, PATH_COLOR, 2.0, true)
	if _deploy_active and _deploy_cell != GridMath.INVALID_CELL:
		var corners := _cell_corners(_deploy_cell)
		var closed := PackedVector2Array(corners)
		closed.append(corners[0])
		draw_colored_polygon(corners, VALID_FILL if _deploy_valid else INVALID_FILL)
		draw_polyline(closed, VALID_LINE if _deploy_valid else INVALID_LINE, 2.4, true)


func _cell_corners(cell: Vector2i) -> PackedVector2Array:
	var center := IsoMath.cell_to_world(cell, grid_size, tile_size)
	var half := Vector2(tile_size) * 0.5
	return PackedVector2Array([
		center + Vector2(0.0, -half.y), center + Vector2(half.x, 0.0),
		center + Vector2(0.0, half.y), center + Vector2(-half.x, 0.0),
	])
