extends Node2D
## Полупрозрачные силуэты бойцов, скрытых за впереди стоящей постройкой
## (требование 2.5D этапа 8). Сцена боя каждый кадр передаёт сюда список
## видимых, но перекрытых бойцов; слой рисуется над постройками и под
## эффектами и метками. На логику и выбор не влияет.

const BODY := Color(0.96, 0.98, 1.0, 0.30)
const BODY_LIGHT := Color(1.0, 0.99, 0.9, 0.44)
const BODY_DARK := Color(0.80, 0.88, 1.0, 0.20)
const EDGE := Color(1.0, 0.96, 0.82, 0.52)

var entries: Array[Dictionary] = []


func set_occluded(new_entries: Array) -> void:
	entries.clear()
	for entry in new_entries:
		entries.append(entry as Dictionary)
	queue_redraw()


func clear() -> void:
	if entries.is_empty():
		return
	entries.clear()
	queue_redraw()


func _draw() -> void:
	for entry in entries:
		_draw_silhouette(entry)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _ellipse(center: Vector2, rx: float, ry: float, steps: int = 20) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(steps):
		var angle := TAU * float(index) / float(steps)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


func _draw_silhouette(entry: Dictionary) -> void:
	var kind := str(entry.get("kind", "kirill"))
	var height := float(entry.get("height", 58.0))
	var width := float(entry.get("width", 15.0))
	var flip := bool(entry.get("flip", false))
	var pos: Vector2 = entry.get("pos", Vector2.ZERO)
	draw_set_transform(pos + Vector2(0.0, 1.0), 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
	# Мягкая тень и силуэт фигуры.
	draw_colored_polygon(_ellipse(Vector2(0.0, 0.0), width * 1.3, width * 0.5), Color(0.02, 0.03, 0.02, 0.16))
	draw_rect(Rect2(-width * 0.42, -height * 0.30, width * 0.36, height * 0.30), BODY_DARK, true)
	draw_rect(Rect2(width * 0.06, -height * 0.30, width * 0.36, height * 0.30), BODY_DARK, true)
	var torso := PackedVector2Array([
		Vector2(-width * 0.62, -height * 0.72), Vector2(width * 0.62, -height * 0.72),
		Vector2(width * 0.7, -height * 0.3), Vector2(0.0, -height * 0.22),
		Vector2(-width * 0.7, -height * 0.3),
	])
	draw_colored_polygon(torso, BODY)
	var closed := PackedVector2Array(torso)
	closed.append(torso[0])
	draw_polyline(closed, EDGE, 1.5, true)
	# Голова и головной убор.
	var head_center := Vector2(0.0, -height * 0.86)
	draw_circle(head_center, height * 0.105, BODY)
	draw_arc(head_center, height * 0.105, 0.0, TAU, 16, EDGE, 1.4, true)
	# Отличительные детали каждого бойца.
	match kind:
		"egor":
			draw_line(head_center + Vector2(-4.0, -5.0), head_center + Vector2(7.0, -11.0), BODY_LIGHT, 2.6, true)
			draw_line(head_center + Vector2(5.0, -9.0), head_center + Vector2(12.0, -18.0), EDGE, 2.0, true)
			draw_line(Vector2(5.0, -height * 0.5), Vector2(22.0, -height * 0.58), BODY_LIGHT, 2.8, true)
			draw_arc(Vector2(18.0, -height * 0.56), 7.0, -1.4, 1.4, 10, EDGE, 2.0, true)
			draw_line(Vector2(width * 0.5, -height * 0.5), Vector2(width * 0.95, -height * 0.82), BODY_DARK, 4.0, true)
		"lev":
			draw_colored_polygon(_ellipse(Vector2(width * 0.72, -height * 0.44), width * 0.55, height * 0.2), BODY_DARK)
			draw_arc(Vector2(width * 0.72, -height * 0.44), width * 0.55, 0.0, TAU, 18, EDGE, 1.6, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-width * 0.4, -height * 0.86), Vector2(width * 0.4, -height * 0.86),
				Vector2(width * 0.3, -height * 0.62), Vector2(0.0, -height * 0.52),
				Vector2(-width * 0.3, -height * 0.62),
			]), BODY_LIGHT)
			draw_line(Vector2(width * 0.65, -height * 0.52), Vector2(width * 1.15, -height * 0.16), EDGE, 3.2, true)
			draw_rect(Rect2(width * 0.9, -height * 0.26, width * 0.55, height * 0.2), BODY_LIGHT, true)
		"artem":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-width * 0.7, -height * 0.72), Vector2(width * 0.7, -height * 0.72),
				Vector2(width * 1.1, -height * 0.25), Vector2(0.0, -height * 0.14),
				Vector2(-width * 1.1, -height * 0.25),
			]), BODY_DARK)
			draw_line(Vector2(width * 0.7, -height * 0.66), Vector2(width * 1.25, -height * 1.02), BODY_LIGHT, 2.8, true)
			draw_rect(Rect2(width * 1.05, -height * 1.2, width * 0.62, height * 0.18), BODY_LIGHT, true)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-width * 0.1, -height * 0.98), Vector2(-width * 0.9, -height * 1.08),
				Vector2(-width * 0.5, -height * 0.96), Vector2(-width * 0.85, -height * 0.86),
				Vector2(-width * 0.1, -height * 0.9),
			]), BODY_LIGHT)
		_:
			draw_circle(Vector2(-width * 0.5, -height * 0.48), height * 0.26, BODY_LIGHT)
			draw_arc(Vector2(-width * 0.5, -height * 0.48), height * 0.26, 0.0, TAU, 20, EDGE, 1.6, true)
			draw_arc(Vector2(-width * 0.5, -height * 0.48), height * 0.16, 0.0, TAU, 16, EDGE, 1.2, true)
			draw_arc(head_center, height * 0.125, PI, TAU, 14, BODY_LIGHT, 2.6, true)
