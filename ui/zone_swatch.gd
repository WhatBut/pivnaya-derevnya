extends Control
## Маленький ромбик-образец цвета для легенды карты.

var _fill := Color.WHITE
var _border := Color.WHITE


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(22.0, 22.0)


func configure(fill: Color, border: Color) -> void:
	_fill = fill
	_border = border
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var points := PackedVector2Array([
		center + Vector2(0.0, -7.5),
		center + Vector2(11.0, 0.0),
		center + Vector2(0.0, 7.5),
		center + Vector2(-11.0, 0.0),
	])
	var closed := PackedVector2Array(points)
	closed.append(points[0])
	draw_colored_polygon(points, _fill)
	draw_polyline(closed, _border, 1.4, true)
	var inner := PackedVector2Array([
		center + Vector2(0.0, -4.0),
		center + Vector2(5.8, 0.0),
		center + Vector2(0.0, 4.0),
		center + Vector2(-5.8, 0.0),
	])
	draw_colored_polygon(inner, Color(1.0, 1.0, 1.0, 0.12))
