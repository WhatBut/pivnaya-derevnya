extends Control
## Ряд звёзд матча (0–3). Звёзды рисуются векторно, поэтому не зависят от
## наличия символа ★ в шрифте. Используется в верхней панели и итогах.

const FILLED := Color(0.98, 0.79, 0.32, 1.0)
const FILLED_EDGE := Color(0.66, 0.45, 0.15, 0.9)
const EMPTY_FILL := Color(1.0, 1.0, 1.0, 0.045)
const EMPTY_EDGE := Color(0.86, 0.76, 0.54, 0.5)

var stars := 0
var max_stars := 3
var star_radius := 9.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_min_size()


func set_stars(value: int, maximum: int = -1) -> void:
	var new_max := maximum if maximum > 0 else max_stars
	var new_value := clampi(value, 0, new_max)
	if new_value == stars and new_max == max_stars:
		return
	stars = new_value
	max_stars = new_max
	_update_min_size()
	queue_redraw()


func set_radius(value: float) -> void:
	var new_radius := maxf(4.0, value)
	if is_equal_approx(new_radius, star_radius):
		return
	star_radius = new_radius
	_update_min_size()
	queue_redraw()


func _update_min_size() -> void:
	var gap := star_radius * 0.45
	var width := float(max_stars) * star_radius * 2.0 + float(max_stars - 1) * gap
	custom_minimum_size = Vector2(width, star_radius * 2.0 + 2.0)


func _star_points(center: Vector2, radius: float, inner_ratio: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(10):
		var angle := -PI * 0.5 + float(index) * PI / 5.0
		var point_radius := radius if index % 2 == 0 else radius * inner_ratio
		points.append(center + Vector2(cos(angle), sin(angle)) * point_radius)
	return points


func _draw() -> void:
	if max_stars <= 0:
		return
	var gap := star_radius * 0.45
	var width := float(max_stars) * star_radius * 2.0 + float(max_stars - 1) * gap
	var left := (size.x - width) * 0.5 + star_radius
	var center_y := size.y * 0.5
	for star_index in range(max_stars):
		var center := Vector2(left + float(star_index) * (star_radius * 2.0 + gap), center_y)
		var points := _star_points(center, star_radius, 0.45)
		var filled := star_index < stars
		var fill_color := FILLED if filled else EMPTY_FILL
		# Звезда звездообразна относительно центра — заполняем треугольниками
		# от центра к каждой паре соседних вершин (надёжнее, чем вогнутый полигон).
		for point_index in range(points.size()):
			var first: Vector2 = points[point_index]
			var second: Vector2 = points[(point_index + 1) % points.size()]
			draw_colored_polygon(PackedVector2Array([center, first, second]), fill_color)
		var outline := PackedVector2Array(points)
		outline.append(points[0])
		draw_polyline(outline, FILLED_EDGE if filled else EMPTY_EDGE, maxf(1.0, star_radius * 0.13), true)
