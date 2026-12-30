extends Control
## Круг перезарядки поверх кнопки способности: заполненная дуга/сектор
## показывает остаток, число в центре — секунды. Готовность — зелёная точка.

var cooldown_left := 0.0
var cooldown_total := 0.0
var ability_ready := true
var armed := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_cooldown(left_seconds: float, total_seconds: float, is_ready: bool, is_armed: bool) -> void:
	if (
		is_equal_approx(cooldown_left, left_seconds)
		and is_equal_approx(cooldown_total, total_seconds)
		and ability_ready == is_ready and armed == is_armed
	):
		return
	cooldown_left = maxf(0.0, left_seconds)
	cooldown_total = maxf(0.0, total_seconds)
	ability_ready = is_ready
	armed = is_armed
	queue_redraw()


func _draw() -> void:
	if cooldown_total <= 0.001:
		return
	var radius := minf(10.5, maxf(6.0, size.y * 0.30))
	var center := Vector2(size.x - radius - 10.0, size.y * 0.5)
	draw_circle(center, radius + 1.8, Color(0.02, 0.03, 0.025, 0.92))
	draw_circle(center, radius, Color(0.085, 0.115, 0.092, 0.98))
	if cooldown_left > 0.001:
		var fraction := clampf(cooldown_left / cooldown_total, 0.0, 1.0)
		var points := PackedVector2Array()
		points.append(center)
		var segments := 24
		for index in range(segments + 1):
			var angle := -PI * 0.5 + TAU * fraction * float(index) / float(segments)
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, Color(0.0, 0.0, 0.0, 0.34))
		draw_arc(
			center, radius, -PI * 0.5, -PI * 0.5 + TAU * fraction, 24,
			Color(0.97, 0.87, 0.64, 0.95), 2.0, true
		)
		_draw_centered(str(int(ceil(cooldown_left))), center, Color(1.0, 0.91, 0.72, 1.0), 11)
	else:
		draw_arc(center, radius, 0.0, TAU, 24, Color(0.72, 0.87, 0.56, 0.95), 2.0, true)
		draw_circle(center, 2.3, Color(0.72, 0.87, 0.56, 0.95))
	if armed:
		draw_arc(center, radius + 3.0, 0.0, TAU, 26, Color(1.0, 0.86, 0.45, 0.95), 1.6, true)


func _draw_centered(text_value: String, center: Vector2, color: Color, font_size: int) -> void:
	var font := UiKit.FONT_BOLD
	var text_size := font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent := font.get_ascent(font_size)
	var descent := font.get_descent(font_size)
	draw_string(
		font,
		Vector2(center.x - text_size.x * 0.5, center.y + (ascent - descent) * 0.5),
		text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color
	)
