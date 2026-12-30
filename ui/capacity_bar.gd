extends Control
## Тонкая полоска заполненности хранилища в чипе ресурса.

var _ratio := 0.0
var _color := Color.WHITE
var _background := StyleBoxFlat.new()
var _fill := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, 4.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_background.bg_color = Color(1.0, 1.0, 1.0, 0.11)
	_background.set_corner_radius_all(2)
	_fill.set_corner_radius_all(2)


func configure(fill_color: Color) -> void:
	_color = fill_color
	_fill.bg_color = fill_color
	queue_redraw()


func set_ratio(value: float) -> void:
	var clamped := clampf(value, 0.0, 1.0)
	if is_equal_approx(clamped, _ratio):
		return
	_ratio = clamped
	queue_redraw()


func _draw() -> void:
	draw_style_box(_background, Rect2(Vector2.ZERO, size))
	var width := size.x * _ratio
	if width > 0.0:
		draw_style_box(_fill, Rect2(0.0, 0.0, maxf(width, minf(size.y, size.x)), size.y))
