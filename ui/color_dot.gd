extends Control
## Маленькая цветная точка/ромбик для цен и подписей ресурсов.

var _color := Color.WHITE
var _diamond := false
var _radius := 4.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(_radius * 2.0, _radius * 2.0)


func configure(color: Color, radius: float = 4.0, diamond: bool = false) -> void:
	_color = color
	_radius = radius
	_diamond = diamond
	custom_minimum_size = Vector2(radius * 2.0, radius * 2.0)
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	if _diamond:
		var points := PackedVector2Array([
			center + Vector2(0.0, -_radius),
			center + Vector2(_radius, 0.0),
			center + Vector2(0.0, _radius),
			center + Vector2(-_radius, 0.0),
		])
		draw_colored_polygon(points, _color)
	else:
		draw_circle(center, _radius, _color)
