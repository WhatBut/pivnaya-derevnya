extends Control
## Маленький оригинальный значок ресурса: золотая монета Мельника
## или синий кристалл Бадлайта. Рисуется кодом, без внешних ассетов.

var _color := Color.WHITE
var _gem := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(22.0, 22.0)


func configure(color: Color, gem: bool = false) -> void:
	_color = color
	_gem = gem
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 1.0
	if _gem:
		_draw_gem(center, radius)
	else:
		_draw_coin(center, radius)


func _draw_coin(center: Vector2, radius: float) -> void:
	draw_circle(center + Vector2(0.0, 1.5), radius, Color(0.0, 0.0, 0.0, 0.38))
	draw_circle(center, radius, _color.darkened(0.34))
	draw_circle(center, radius - 1.7, _color)
	draw_arc(center, radius - 3.7, 0.0, TAU, 28, _color.lightened(0.34), 1.3, true)
	draw_circle(center + Vector2(-radius * 0.28, -radius * 0.3), radius * 0.22, Color(1.0, 1.0, 1.0, 0.38))


func _draw_gem(center: Vector2, radius: float) -> void:
	var points := PackedVector2Array([
		center + Vector2(0.0, -radius - 0.5),
		center + Vector2(radius * 0.86, 0.0),
		center + Vector2(0.0, radius + 0.5),
		center + Vector2(-radius * 0.86, 0.0),
	])
	draw_colored_polygon(_offset(points, Vector2(0.0, 1.5)), Color(0.0, 0.0, 0.0, 0.38))
	draw_colored_polygon(points, _color.darkened(0.32))
	var inner := PackedVector2Array([
		center + Vector2(0.0, -radius + 2.2),
		center + Vector2(radius * 0.86 - 3.0, 0.0),
		center + Vector2(0.0, radius - 2.2),
		center + Vector2(-radius * 0.86 + 3.0, 0.0),
	])
	draw_colored_polygon(inner, _color)
	var top_facet := PackedVector2Array([
		inner[0],
		center + Vector2(radius * 0.86 - 3.0, 0.0),
		center,
		center + Vector2(-radius * 0.86 + 3.0, 0.0),
	])
	draw_colored_polygon(top_facet, _color.lightened(0.28))
	draw_circle(center + Vector2(-2.6, -3.2), 1.25, Color(1.0, 1.0, 1.0, 0.68))


func _offset(points: PackedVector2Array, delta: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(point + delta)
	return result
