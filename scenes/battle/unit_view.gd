extends Node2D
## Вид бойца на 3D-спрайтах. Модели Кирилла, Егора, Льва и Артёма собраны в
## Blender по тому же четырёхэтапному пайплайну, что и постройки, и
## отрендерены в четырёх диагональных направлениях. Для каждого направления
## есть пять лент анимации: покой, ходьба, атака, способность и гибель.
## Симуляция и движение остаются в BattleState; вид только выбирает кадр,
## рисует тень, выделение, ауры эффектов, полосу здоровья и проигрывает смерть.

signal attack_sound(kind: String)

const UNIT_SPRITES = preload("res://scenes/battle/unit_sprites.gd")
const CAST_DURATION := 0.55
const DEATH_DURATION := 0.62
const IDLE_FRAME_SECONDS := 0.30
const FALLBACK_COLORS := {
	"kirill": Color(0.72, 0.70, 0.66, 1.0),
	"egor": Color(0.25, 0.5, 0.77, 1.0),
	"lev": Color(0.3, 0.45, 0.26, 1.0),
	"artem": Color(0.85, 0.68, 0.38, 1.0),
}

var balance: Dictionary = {}
var unit_id := -1
var kind := ""
var hp := 0
var max_hp := 1
var unit_state := "idle"
var selected := false
var hovered := false
var shield_active := false
var long_shots_active := false
var boost_ready := false
var slow_active := false
var stunned := false

var _facing := Vector2(1.0, 0.0)
var _flip := false
var _back_view := false
var _dir_index := 0
var _animate_time := 0.0
var _walk_phase := 0.0
var _windup_ticks := 0
var _attack_sound_timer := 0.0
var _attack_anim_time := 0.0
var _was_attacking := false
var _cast_time := 0.0
var _dying := false
var _death_time := 0.0
var _sprite_state := "idle"
var _sprite_frame := 0


func setup(balance_data: Dictionary, unit: Dictionary) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	balance = balance_data
	unit_id = int(unit["id"])
	kind = str(unit["kind"])
	hp = int(unit["hp"])
	max_hp = int(unit["max_hp"])
	unit_state = str(unit["state"])
	_facing = unit["facing"]
	_attack_anim_time = 0.0
	_was_attacking = false
	_cast_time = 0.0
	_dying = false
	_death_time = 0.0
	sync_visual(unit, false, 0.0)


func sync_visual(unit: Dictionary, is_selected: bool, delta: float) -> void:
	hp = int(unit["hp"])
	max_hp = int(unit["max_hp"])
	unit_state = str(unit["state"])
	_facing = unit["facing"]
	selected = is_selected
	shield_active = int(unit.get("shield_ticks", 0)) > 0
	long_shots_active = int(unit.get("long_shots_left", 0)) > 0
	boost_ready = bool(unit.get("boost_ready", false))
	slow_active = int(unit.get("slow_ticks", 0)) > 0
	stunned = int(unit.get("stun_ticks", 0)) > 0
	var screen_dir := Vector2(_facing.x - _facing.y, _facing.x + _facing.y)
	# Флаги сохранены для тестов, перекрытия и старой логики выбора силуэта;
	# сам спрайт теперь выбирается по одному из четырёх отрендеренных видов.
	_flip = screen_dir.x < -0.05
	_back_view = screen_dir.y < -0.05
	_dir_index = UNIT_SPRITES.direction_for_facing(_facing)
	_windup_ticks = int(unit.get("windup_ticks", 0))
	_animate_time += delta
	if unit_state == "moving":
		_walk_phase += delta * (18.0 if boost_ready else 11.0)
	elif unit_state == "attacking":
		_walk_phase += delta * 7.0
	var attacking := unit_state == "attacking"
	if attacking:
		if not _was_attacking:
			_attack_sound_timer = _attack_interval_seconds()
			_attack_anim_time = 0.0
		else:
			_attack_anim_time += delta
		_attack_sound_timer -= delta
		if _attack_sound_timer <= 0.0:
			_attack_sound_timer += _attack_interval_seconds()
			attack_sound.emit(kind)
	else:
		_attack_anim_time = 0.0
	_was_attacking = attacking
	if _cast_time > 0.0:
		_cast_time = maxf(0.0, _cast_time - delta)
	_refresh_animation()
	queue_redraw()


func set_hovered(value: bool) -> void:
	hovered = value


func play_ability() -> void:
	## Анимация применения способности: отдельная лента кадров «способность».
	_cast_time = CAST_DURATION
	_refresh_animation()
	queue_redraw()


func play_death() -> void:
	## Гибель: кадры падения из 3D-ленты, затем вид растворяется и удаляется.
	if _dying:
		return
	_dying = true
	_death_time = 0.0
	selected = false
	hovered = false
	set_process(true)
	_refresh_animation()
	queue_redraw()


func _process(delta: float) -> void:
	if not _dying:
		return
	_death_time += delta
	var progress := clampf(_death_time / DEATH_DURATION, 0.0, 1.0)
	modulate = Color(1.0, 0.93, 0.84, 1.0 - progress)
	_refresh_animation()
	queue_redraw()
	if progress >= 1.0:
		queue_free()


func _attack_interval_seconds() -> float:
	var fighters: Dictionary = balance.get("fighters", {}) as Dictionary
	var fighter: Dictionary = fighters.get(kind, {}) as Dictionary
	var tick_seconds := float((balance.get("time", {}) as Dictionary).get("tick_seconds", 0.05))
	return maxf(0.3, float(fighter.get("attack_interval_ticks", 20)) * tick_seconds)


func _attack_frame_seconds() -> float:
	var interval := _attack_interval_seconds()
	return clampf(interval / 6.0, 0.07, 0.14)


func _refresh_animation() -> void:
	## Выбирает ленту и номер кадра для текущего состояния. Гибель важнее
	## способности, способность — атаки: способность можно применить и в бою.
	if _dying:
		_sprite_state = "death"
		var progress := clampf(_death_time / DEATH_DURATION, 0.0, 1.0)
		_sprite_frame = clampi(roundi(progress * 5.0), 0, 5)
		return
	if _cast_time > 0.0:
		_sprite_state = "ability"
		var progress := clampf(1.0 - _cast_time / CAST_DURATION, 0.0, 1.0)
		_sprite_frame = clampi(int(progress * float(UNIT_SPRITES.frame_count("ability"))), 0, UNIT_SPRITES.frame_count("ability") - 1)
		return
	if unit_state == "attacking":
		_sprite_state = "attack"
		var attack_count := UNIT_SPRITES.frame_count("attack")
		_sprite_frame = int(_attack_anim_time / _attack_frame_seconds()) % attack_count
		return
	if unit_state == "moving":
		_sprite_state = "walk"
		var walk_count := UNIT_SPRITES.frame_count("walk")
		_sprite_frame = int(_walk_phase * 0.60) % walk_count
		return
	_sprite_state = "idle"
	_sprite_frame = int(_animate_time / IDLE_FRAME_SECONDS) % UNIT_SPRITES.frame_count("idle")


func add_offset() -> Vector2:
	## Небольшое смещение поверх отрендеренной анимации: шаг, выпад и подъём.
	## Нужно для «живости» на поле и сохранено для тестов анимации.
	if stunned:
		return Vector2.ZERO
	if unit_state == "moving":
		return Vector2(sin(_walk_phase * 0.25) * 0.8, -absf(sin(_walk_phase * 0.25)) * 1.6)
	if unit_state == "attacking":
		var screen_dir := Vector2(_facing.x - _facing.y, _facing.x + _facing.y).normalized()
		var lunge := 0.5 + 0.5 * sin(_walk_phase * 0.5 - 0.6)
		return screen_dir * (0.5 + 1.4 * lunge) + Vector2(0.0, -0.5 * lunge)
	if _cast_time > 0.0:
		var cast_progress := 1.0 - _cast_time / CAST_DURATION
		return Vector2(0.0, -sin(cast_progress * PI) * 2.0)
	return Vector2(0.0, sin(_animate_time * 1.7) * 0.4)


func get_sprite_state() -> String:
	return _sprite_state


func get_sprite_frame() -> int:
	return _sprite_frame


func get_direction_index() -> int:
	return _dir_index


func get_sprite_texture() -> Texture2D:
	return UNIT_SPRITES.texture(kind, _dir_index, _sprite_state)


func _draw() -> void:
	if _dying:
		_draw_death()
		return
	for layer in range(4):
		var spread := float(layer) * 2.4
		draw_colored_polygon(
			_ellipse_points(
				Vector2(1.2 + spread * 0.45, 1.2 + spread * 0.16),
				15.5 + spread * 1.5, 6.2 + spread * 0.55, 22
			),
			Color(0.02, 0.03, 0.021, 0.135 - float(layer) * 0.027)
		)
	if hovered and not selected:
		var hover_ring := _ellipse_points(Vector2.ZERO, 20.0, 9.0, 26)
		draw_polyline(_closed(hover_ring), Color(1.0, 0.96, 0.86, 0.5), 1.4, true)
	if selected:
		var ring := _ellipse_points(Vector2(0.0, 1.0), 21.0, 9.6, 26)
		draw_polyline(_closed(ring), Color(0.05, 0.045, 0.03, 0.75), 5.0, true)
		draw_polyline(_closed(ring), Color(1.0, 0.86, 0.45, 1.0), 2.6, true)
	var offset := add_offset()
	draw_set_transform(offset, 0.0, Vector2.ONE)
	_draw_sprite_frame(_sprite_state, _sprite_frame)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_effect_auras()
	_draw_cast_effects()
	_draw_hp_bar()


func _draw_sprite_frame(state: String, frame: int) -> void:
	var texture: Texture2D = UNIT_SPRITES.texture(kind, _dir_index, state)
	if texture == null:
		_draw_fallback()
		return
	var frame_size := UNIT_SPRITES.frame_size_px()
	var anchor := UNIT_SPRITES.anchor_px()
	var scale := UNIT_SPRITES.display_scale()
	var count := UNIT_SPRITES.frame_count(state)
	var source := Rect2(frame_size.x * float(clampi(frame, 0, count - 1)), 0.0, frame_size.x, frame_size.y)
	var destination := Rect2(-anchor * scale, frame_size * scale)
	draw_texture_rect_region(texture, destination, source, Color.WHITE)


func _draw_fallback() -> void:
	## Страховка, если спрайт-лист не загрузился: маленькая цветная фигурка,
	## чтобы бой не остался без визуальной обратной связи.
	var color: Color = FALLBACK_COLORS.get(kind, Color(0.7, 0.7, 0.7, 1.0))
	var height := 80.0 if kind == "artem" else 58.0
	var width := 20.0 if kind in ["artem", "lev"] else 17.0
	draw_circle(Vector2(0.0, -height * 0.78), width * 0.42, color.lightened(0.25))
	draw_rect(Rect2(-width * 0.5, -height * 0.68, width, height * 0.45), color, true)
	draw_rect(Rect2(-width * 0.45, -height * 0.24, width * 0.35, height * 0.25), color.darkened(0.25), true)
	draw_rect(Rect2(width * 0.08, -height * 0.24, width * 0.35, height * 0.25), color.darkened(0.18), true)


func _draw_hp_bar() -> void:
	if hp >= max_hp and not selected and not hovered:
		return
	var width := 32.0
	var height := 5.0
	var bar_y := -88.0 if kind == "artem" else (-78.0 if kind == "lev" else (-76.0 if kind == "egor" else -73.0))
	var rect := Rect2(-width * 0.5, bar_y, width, height)
	var ratio := clampf(float(hp) / float(maxi(max_hp, 1)), 0.0, 1.0)
	draw_rect(rect.grow(1.5), Color(0.03, 0.035, 0.03, 0.82), true)
	draw_rect(rect, Color(0.17, 0.13, 0.1, 0.95), true)
	var color := Color(0.52, 0.82, 0.45, 1.0)
	if ratio <= 0.34:
		color = Color(0.9, 0.36, 0.28, 1.0)
	elif ratio <= 0.67:
		color = Color(0.94, 0.72, 0.35, 1.0)
	draw_rect(Rect2(rect.position, Vector2(width * ratio, height)), color, true)
	draw_rect(rect, Color(0.04, 0.04, 0.035, 0.75), false, 1.0)


func _draw_death() -> void:
	## Гибель: кадры падения из ленты + пыль. Общая прозрачность меняется в _process.
	var progress := clampf(_death_time / DEATH_DURATION, 0.0, 1.0)
	draw_colored_polygon(
		_ellipse_points(Vector2(0.0, 2.0), 17.0 + 6.0 * progress, 6.8),
		Color(0.02, 0.03, 0.021, 0.34 * (1.0 - progress * 0.6))
	)
	draw_set_transform(Vector2(0.0, 0.0), 0.0, Vector2.ONE)
	_draw_sprite_frame("death", _sprite_frame)
	for index in range(5):
		var spread := -13.0 + float(index) * 6.5
		var lift := progress * (7.0 + float(index % 2) * 4.0)
		var dust := Vector2(spread, 1.0 - lift)
		draw_circle(dust, 2.6 + 1.6 * (1.0 - progress), Color(0.82, 0.74, 0.6, 0.22 * (1.0 - progress)))


func _draw_cast_effects() -> void:
	## Кольцо и искры способности — в экранных осях поверх спрайта.
	if _cast_time <= 0.0:
		return
	var progress := 1.0 - _cast_time / CAST_DURATION
	var fade := clampf(1.0 - progress, 0.0, 1.0)
	var center := Vector2(0.0, -34.0 if kind != "artem" else -50.0)
	var radius := 18.0 + 27.0 * progress
	draw_arc(center, radius, 0.0, TAU, 32, Color(1.0, 0.86, 0.5, 0.6 * fade), 2.4, true)
	draw_arc(center, radius * 0.68, 0.0, TAU, 26, Color(0.82, 0.94, 1.0, 0.34 * fade), 1.5, true)
	for index in range(6):
		var angle := TAU * float(index) / 6.0 + progress * 2.0
		var point := center + Vector2(cos(angle) * radius, sin(angle) * radius * 0.5)
		draw_circle(point, 2.8 * fade + 0.4, Color(1.0, 0.93, 0.68, 0.9 * fade))
		draw_line(point, point + Vector2(cos(angle), sin(angle) * 0.5) * 5.0, Color(1.0, 0.9, 0.6, 0.5 * fade), 1.4, true)


func _draw_effect_auras() -> void:
	## Визуальные подсказки активных эффектов способностей.
	if shield_active:
		var bubble_center := Vector2(0.0, -31.0)
		var pulse := 0.5 + 0.5 * sin(_animate_time * 6.0)
		draw_circle(bubble_center, 31.0, Color(1.0, 0.86, 0.48, 0.10))
		draw_arc(bubble_center, 31.0, 0.0, TAU, 34, Color(1.0, 0.88, 0.55, 0.55 + 0.2 * pulse), 2.2, true)
		for index in range(4):
			var angle := TAU * float(index) / 4.0 + _animate_time * 0.6
			draw_circle(bubble_center + Vector2(cos(angle), sin(angle) * 0.85) * 28.0, 2.4, Color(1.0, 0.93, 0.72, 0.75))
	if long_shots_active:
		var volley_pulse := 0.5 + 0.5 * sin(_animate_time * 16.0)
		draw_polyline(_closed(_ellipse_points(Vector2(0.0, 1.0), 22.0, 9.5, 26)), Color(0.55, 0.82, 1.0, 0.45 + 0.3 * volley_pulse), 2.0, true)
		for index in range(3):
			var angle := _animate_time * 5.0 + TAU * float(index) / 3.0
			var spark := Vector2(cos(angle) * 20.0, -30.0 + sin(angle) * 8.0)
			draw_circle(spark, 2.2, Color(0.98, 0.88, 0.6, 0.85))
	if boost_ready:
		var boost_pulse := 0.5 + 0.5 * sin(_animate_time * 8.0)
		draw_polyline(_closed(_ellipse_points(Vector2(0.0, 1.0), 24.0, 10.5, 26)), Color(1.0, 0.66, 0.28, 0.45 + 0.35 * boost_pulse), 2.4, true)
		draw_circle(Vector2(-17.0, -28.0), 3.0 + boost_pulse, Color(1.0, 0.82, 0.45, 0.8))
		draw_circle(Vector2(17.0, -34.0), 2.0 + 0.8 * boost_pulse, Color(1.0, 0.9, 0.62, 0.7))
		# Полосы позади Льва подчёркивают разгон во время движения.
		var screen_direction := Vector2(_facing.x - _facing.y, _facing.x + _facing.y)
		if screen_direction.length_squared() > 0.0001:
			screen_direction = screen_direction.normalized()
			for index in range(3):
				var side := Vector2(-screen_direction.y, screen_direction.x) * (float(index) - 1.0) * 8.0
				var tail := Vector2(0.0, -32.0) + side - screen_direction * (19.0 + 5.0 * boost_pulse)
				draw_line(
					tail, tail - screen_direction * (13.0 + float(index) * 3.0),
					Color(1.0, 0.72, 0.34, 0.28 + 0.3 * boost_pulse), 2.0, true
				)
	if slow_active:
		for index in range(4):
			var angle := TAU * float(index) / 4.0 + 0.5 + _animate_time * 0.8
			var bubble := Vector2(cos(angle) * 17.0, -2.0 + sin(angle) * 5.0 - absf(sin(_animate_time * 3.0 + float(index))) * 3.0)
			draw_arc(bubble, 2.7, 0.0, TAU, 12, Color(0.62, 0.86, 1.0, 0.85), 1.3, true)
			draw_circle(bubble + Vector2(-0.9, -0.9), 0.9, Color(0.9, 0.97, 1.0, 0.85))
	if stunned:
		for index in range(3):
			var angle := _animate_time * 3.4 + TAU * float(index) / 3.0
			var star := Vector2(cos(angle) * 10.0, (-76.0 if kind == "artem" else -57.0) + sin(angle) * 3.0)
			draw_circle(star, 2.6, Color(1.0, 0.9, 0.42, 0.95))
			draw_line(star + Vector2(-3.4, 0.0), star + Vector2(3.4, 0.0), Color(1.0, 0.95, 0.65, 0.9), 1.2, true)


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int = 20) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points


func _closed(points: PackedVector2Array) -> PackedVector2Array:
	if points.is_empty():
		return points
	var result := PackedVector2Array(points)
	result.append(points[0])
	return result
