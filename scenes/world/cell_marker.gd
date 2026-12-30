extends Node2D
## Подсветка клетки под курсором, выбранной клетки и призрак размещения.

const TAG_FONT: Font = preload("res://assets/fonts/AlegreyaSans-Bold.ttf")
const TAG_FONT_SIZE := 24

var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var hover_cell := GridMath.INVALID_CELL
var selected_cell := GridMath.INVALID_CELL
var _tag_box := StyleBoxFlat.new()
var ghost_active := false
var ghost_origin := GridMath.INVALID_CELL
var ghost_size := Vector2i.ZERO
var ghost_valid := false


func _ready() -> void:
	_tag_box.bg_color = Color(0.055, 0.078, 0.063, 0.95)
	_tag_box.border_color = Color(0.96, 0.83, 0.55, 0.92)
	_tag_box.set_border_width_all(1)
	_tag_box.set_corner_radius_all(8)
	_tag_box.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	_tag_box.shadow_size = 5
	_tag_box.shadow_offset = Vector2(0.0, 2.0)


func configure(grid: Vector2i, tile: Vector2i) -> void:
	grid_size = grid
	tile_size = tile
	if hover_cell.x >= grid_size.x or hover_cell.y >= grid_size.y:
		hover_cell = GridMath.INVALID_CELL
	if selected_cell.x >= grid_size.x or selected_cell.y >= grid_size.y:
		selected_cell = GridMath.INVALID_CELL
	queue_redraw()


func set_hover(cell: Vector2i) -> void:
	if hover_cell == cell:
		return
	hover_cell = cell
	queue_redraw()


func set_selected(cell: Vector2i) -> void:
	if selected_cell == cell:
		return
	selected_cell = cell
	queue_redraw()


func set_ghost(origin: Vector2i, size: Vector2i, valid: bool) -> void:
	if ghost_active and ghost_origin == origin and ghost_size == size and ghost_valid == valid:
		return
	ghost_active = true
	ghost_origin = origin
	ghost_size = size
	ghost_valid = valid
	queue_redraw()


func clear_ghost() -> void:
	if not ghost_active:
		return
	ghost_active = false
	queue_redraw()


func _draw() -> void:
	if grid_size == Vector2i.ZERO:
		return
	if hover_cell != GridMath.INVALID_CELL and hover_cell != selected_cell:
		var hover_points := _cell_polygon(hover_cell, 1.6)
		draw_colored_polygon(hover_points, Color(1.0, 0.96, 0.84, 0.2))
		draw_polyline(_closed(hover_points), Color(0.04, 0.06, 0.045, 0.55), 4.6, true)
		draw_polyline(_closed(hover_points), Color(1.0, 0.96, 0.84, 0.94), 2.4, true)
	if selected_cell != GridMath.INVALID_CELL:
		var selected_points := _cell_polygon(selected_cell, 1.8)
		draw_colored_polygon(selected_points, Color(1.0, 0.83, 0.41, 0.34))
		# Тёмная подложка + золотой контур, чтобы выделение читалось на песке.
		draw_polyline(_closed(selected_points), Color(0.07, 0.05, 0.025, 0.78), 7.2, true)
		draw_polyline(_closed(selected_points), Color(1.0, 0.85, 0.49, 1.0), 3.6, true)
		# Внутренний светлый ромбик.
		var inner := _cell_polygon(selected_cell, 8.0)
		draw_polyline(_closed(inner), Color(1.0, 0.92, 0.7, 0.6), 1.4, true)
		_draw_tag(selected_cell)
	if ghost_active and grid_size != Vector2i.ZERO and ghost_size != Vector2i.ZERO:
		_draw_ghost()


func _cell_polygon(cell: Vector2i, inset: float) -> PackedVector2Array:
	var center := IsoMath.cell_to_world(cell, grid_size, tile_size)
	var half := Vector2(tile_size) * 0.5
	return PackedVector2Array([
		center + Vector2(0.0, -half.y + inset),
		center + Vector2(half.x - inset, 0.0),
		center + Vector2(0.0, half.y - inset),
		center + Vector2(-half.x + inset, 0.0),
	])


func _ghost_polygon() -> PackedVector2Array:
	var half := Vector2(tile_size) * 0.5
	var last := ghost_origin + ghost_size - Vector2i.ONE
	var top_center := IsoMath.cell_to_world(ghost_origin, grid_size, tile_size)
	var right_center := IsoMath.cell_to_world(Vector2i(last.x, ghost_origin.y), grid_size, tile_size)
	var bottom_center := IsoMath.cell_to_world(last, grid_size, tile_size)
	var left_center := IsoMath.cell_to_world(Vector2i(ghost_origin.x, last.y), grid_size, tile_size)
	return PackedVector2Array([
		top_center + Vector2(0.0, -half.y), right_center + Vector2(half.x, 0.0),
		bottom_center + Vector2(0.0, half.y), left_center + Vector2(-half.x, 0.0),
	])


func _draw_ghost() -> void:
	var points := _ghost_polygon()
	var fill_color := Color(0.48, 0.9, 0.5, 0.22) if ghost_valid else Color(1.0, 0.38, 0.32, 0.24)
	var line_color := Color(0.67, 0.96, 0.62, 1.0) if ghost_valid else Color(1.0, 0.48, 0.4, 1.0)
	draw_colored_polygon(points, fill_color)
	for dy in range(ghost_size.y):
		for dx in range(ghost_size.x):
			var cell := ghost_origin + Vector2i(dx, dy)
			var middle := IsoMath.cell_to_world(cell, grid_size, tile_size)
			var half := Vector2(tile_size) * 0.5
			var diamond := PackedVector2Array([
				middle + Vector2(0.0, -half.y), middle + Vector2(half.x, 0.0),
				middle + Vector2(0.0, half.y), middle + Vector2(-half.x, 0.0),
			])
			draw_polyline(_closed(diamond), Color(line_color.r, line_color.g, line_color.b, 0.34), 1.0, true)
	draw_polyline(_closed(points), Color(0.04, 0.06, 0.045, 0.62), 6.4, true)
	draw_polyline(_closed(points), line_color, 3.2, true)
	var center_point := (points[0] + points[2]) * 0.5
	draw_circle(center_point, 3.4, Color(0.04, 0.06, 0.045, 0.6))
	draw_circle(center_point, 2.3, line_color)


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array(points)
	result.append(points[0])
	return result


func _draw_tag(cell: Vector2i) -> void:
	var center := IsoMath.cell_to_world(cell, grid_size, tile_size)
	var text := "%d : %d" % [cell.x, cell.y]
	var text_size := TAG_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT_SIZE)
	var padding := Vector2(13.0, 6.0)
	var box_size := Vector2(text_size.x + padding.x * 2.0, text_size.y + padding.y * 2.0)
	var top := center.y - tile_size.y * 0.5
	var rect := Rect2(center.x - box_size.x * 0.5, top - box_size.y - 14.0, box_size.x, box_size.y)
	draw_style_box(_tag_box, rect)
	var ascent := TAG_FONT.get_ascent(TAG_FONT_SIZE)
	var descent := TAG_FONT.get_descent(TAG_FONT_SIZE)
	var baseline := Vector2(rect.position.x + padding.x, rect.position.y + (rect.size.y + ascent - descent) * 0.5)
	draw_string(TAG_FONT, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_FONT_SIZE, Color(1.0, 0.93, 0.78, 1.0))
