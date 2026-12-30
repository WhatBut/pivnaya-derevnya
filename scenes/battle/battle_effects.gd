extends Node2D
## Визуальные эффекты боя. На симуляцию не влияют: урон, цели и события
## считает BattleState, а сцена только показывает их.
##
## У каждой атаки свой почерк: щит-таран Кирилла, пробка Егора, молот Льва,
## молот-кружка Артёма, пивной шар пушки и струя крана. У каждой способности —
## отдельная вспышка: золотой купол «Крышки-щита», синий хоровод пробок
## «Залпа», оранжевый разгон бочки, сине-золотая руна «Удара о землю»,
## пенный вихрь «Пенного залпа» и янтарный манометр «Полного напора».

const BALL_DARK := Color(0.32, 0.18, 0.07, 0.95)
const BALL := Color(0.86, 0.58, 0.22, 1.0)
const BALL_LIGHT := Color(1.0, 0.86, 0.56, 0.95)
const FOAM := Color(0.99, 0.96, 0.87, 0.95)
const STREAM_DARK := Color(0.42, 0.27, 0.12, 0.55)
const STREAM := Color(0.93, 0.72, 0.34, 0.9)
const RING := Color(1.0, 0.86, 0.52, 0.85)
const RING_FILL := Color(0.95, 0.72, 0.32, 0.14)
const CORK := Color(0.82, 0.67, 0.45, 1.0)
const CORK_DARK := Color(0.48, 0.34, 0.20, 1.0)
const GOLD := Color(0.98, 0.82, 0.46, 1.0)
const WOOD := Color(0.55, 0.37, 0.21, 1.0)
const WOOD_DARK := Color(0.30, 0.20, 0.12, 1.0)
const STEEL := Color(0.82, 0.87, 0.90, 1.0)
const FROST := Color(0.58, 0.83, 1.0, 1.0)
const AMBER := Color(1.0, 0.66, 0.27, 1.0)

var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var cannon_shots_spawned := 0
var sprays_spawned := 0
var splashes_spawned := 0
var slams_spawned := 0
var melee_hits_spawned := 0
var unit_attacks_spawned := 0
var attack_kinds_spawned: Dictionary = {}
var ability_bursts_spawned := 0
var ability_kinds_spawned: Dictionary = {}

var _shots: Array[Dictionary] = []
var _sprays: Array[Dictionary] = []
var _splashes: Array[Dictionary] = []
var _slams: Array[Dictionary] = []
var _strikes: Array[Dictionary] = []
var _projectiles: Array[Dictionary] = []
var _ability_bursts: Array[Dictionary] = []


func configure(grid: Vector2i, tile: Vector2i) -> void:
	grid_size = grid
	tile_size = tile


func has_active_effects() -> bool:
	return not (
		_shots.is_empty() and _sprays.is_empty() and _splashes.is_empty() and _slams.is_empty()
		and _strikes.is_empty() and _projectiles.is_empty() and _ability_bursts.is_empty()
	)


func reset_counters() -> void:
	## Для тестов и документационных сценариев: обнуляет только счётчики.
	cannon_shots_spawned = 0
	sprays_spawned = 0
	splashes_spawned = 0
	slams_spawned = 0
	melee_hits_spawned = 0
	unit_attacks_spawned = 0
	attack_kinds_spawned.clear()
	ability_bursts_spawned = 0
	ability_kinds_spawned.clear()


func spawn_cannon_shot(from_flat: Vector2, to_flat: Vector2, splash_radius: float, salvo: bool = false) -> void:
	cannon_shots_spawned += 1
	var from_world: Vector2 = _flat_to_world(from_flat) + Vector2(10.0, -54.0)
	var to_world: Vector2 = _flat_to_world(to_flat) + Vector2(0.0, -15.0)
	var duration := clampf(from_world.distance_to(to_world) / 720.0, 0.10, 0.24)
	_shots.append({
		"from": from_world, "to": to_world, "to_flat": to_flat, "t": 0.0,
		"duration": duration, "splash": splash_radius, "salvo": salvo,
	})
	queue_redraw()


func spawn_spray(from_flat: Vector2, to_flat: Vector2, boosted: bool = false) -> void:
	sprays_spawned += 1
	var from_world: Vector2 = _flat_to_world(from_flat) + Vector2(22.0, -62.0)
	var to_world: Vector2 = _flat_to_world(to_flat) + Vector2(0.0, -14.0)
	_sprays.append({
		"from": from_world, "to": to_world, "t": 0.0, "duration": 0.11,
		"phase": float(sprays_spawned) * 1.37, "boosted": boosted,
	})
	queue_redraw()


func spawn_melee_hit(flat_point: Vector2) -> void:
	## Короткая вспышка пены в точке удара (совместимый старый вызов).
	melee_hits_spawned += 1
	_splashes.append({"flat": flat_point, "t": 0.0, "duration": 0.24, "radius": 0.4, "salvo": false, "fx": "melee"})
	queue_redraw()


func spawn_ground_slam(center_flat: Vector2, radius_cells: float, kind: String) -> void:
	## Удар по области: «Удар о землю» Артёма (kind="artem") или «Разгон бочки» (kind="lev").
	slams_spawned += 1
	_slams.append({
		"center": center_flat, "radius": radius_cells, "kind": kind, "t": 0.0, "duration": 0.55,
	})
	queue_redraw()


func spawn_unit_attack(kind: String, from_flat: Vector2, to_flat: Vector2, boosted: bool = false, against_wall: bool = false) -> void:
	## Атака воина. Егор стреляет пробкой, остальные бьют вблизи; у каждого
	## вида своя форма следа и своя вспышка в точке попадания.
	unit_attacks_spawned += 1
	attack_kinds_spawned[kind] = int(attack_kinds_spawned.get(kind, 0)) + 1
	var from_world: Vector2 = _flat_to_world(from_flat) + Vector2(10.0, -42.0)
	var to_world: Vector2 = _flat_to_world(to_flat) + Vector2(0.0, -26.0)
	if kind == "egor":
		var duration := clampf(from_world.distance_to(to_world) / 760.0, 0.08, 0.20)
		_projectiles.append({
			"fx": "cork", "from": from_world, "to": to_world, "to_flat": to_flat,
			"t": 0.0, "duration": duration, "boosted": boosted,
		})
	else:
		var attack_duration := {"kirill": 0.28, "lev": 0.34, "artem": 0.42}.get(kind, 0.30) as float
		if boosted:
			attack_duration += 0.12
		_strikes.append({
			"fx": kind, "from": from_world, "to": to_world, "to_flat": to_flat,
			"t": 0.0, "duration": attack_duration, "boosted": boosted, "wall": against_wall,
		})
	queue_redraw()


func spawn_ability_burst(ability: String, center_flat: Vector2, kind: String = "") -> void:
	## Вспышка способности у её носителя. Для "ground_slam" дополнительно
	## приходит событие удара по области — здесь только руна под ногами.
	ability_bursts_spawned += 1
	ability_kinds_spawned[ability] = int(ability_kinds_spawned.get(ability, 0)) + 1
	var durations := {
		"lid_shield": 0.78, "cork_volley": 0.78, "barrel_boost": 0.68,
		"ground_slam": 0.70, "foam_salvo": 1.05, "full_pressure": 0.95,
	}
	_ability_bursts.append({
		"ability": ability, "kind": kind, "center": center_flat, "t": 0.0,
		"duration": float(durations.get(ability, 0.65)),
	})
	queue_redraw()


func _process(delta: float) -> void:
	if not has_active_effects():
		return
	for index in range(_shots.size() - 1, -1, -1):
		_shots[index]["t"] = float(_shots[index]["t"]) + delta
		if float(_shots[index]["t"]) >= float(_shots[index]["duration"]):
			var shot: Dictionary = _shots[index]
			_shots.remove_at(index)
			_splashes.append({
				"flat": shot["to_flat"], "t": 0.0, "duration": 0.40,
				"radius": float(shot["splash"]), "salvo": bool(shot.get("salvo", false)), "fx": "cannon",
			})
			splashes_spawned += 1
	for index in range(_projectiles.size() - 1, -1, -1):
		_projectiles[index]["t"] = float(_projectiles[index]["t"]) + delta
		if float(_projectiles[index]["t"]) >= float(_projectiles[index]["duration"]):
			var projectile: Dictionary = _projectiles[index]
			_projectiles.remove_at(index)
			_splashes.append({
				"flat": projectile["to_flat"], "t": 0.0, "duration": 0.28,
				"radius": 0.30, "salvo": false, "fx": "cork",
				"boosted": bool(projectile.get("boosted", false)),
			})
			splashes_spawned += 1
	for index in range(_strikes.size() - 1, -1, -1):
		_strikes[index]["t"] = float(_strikes[index]["t"]) + delta
		if float(_strikes[index]["t"]) >= float(_strikes[index]["duration"]):
			var strike: Dictionary = _strikes[index]
			_strikes.remove_at(index)
			var fx := str(strike.get("fx", "kirill"))
			_splashes.append({
				"flat": strike["to_flat"], "t": 0.0, "duration": 0.34,
				"radius": {"kirill": 0.40, "lev": 0.50, "artem": 0.62}.get(fx, 0.4),
				"salvo": false, "fx": fx, "boosted": bool(strike.get("boosted", false)),
			})
			splashes_spawned += 1
	for index in range(_sprays.size() - 1, -1, -1):
		_sprays[index]["t"] = float(_sprays[index]["t"]) + delta
		if float(_sprays[index]["t"]) >= float(_sprays[index]["duration"]):
			_sprays.remove_at(index)
	for index in range(_splashes.size() - 1, -1, -1):
		_splashes[index]["t"] = float(_splashes[index]["t"]) + delta
		if float(_splashes[index]["t"]) >= float(_splashes[index]["duration"]):
			_splashes.remove_at(index)
	for index in range(_slams.size() - 1, -1, -1):
		_slams[index]["t"] = float(_slams[index]["t"]) + delta
		if float(_slams[index]["t"]) >= float(_slams[index]["duration"]):
			_slams.remove_at(index)
	for index in range(_ability_bursts.size() - 1, -1, -1):
		_ability_bursts[index]["t"] = float(_ability_bursts[index]["t"]) + delta
		if float(_ability_bursts[index]["t"]) >= float(_ability_bursts[index]["duration"]):
			_ability_bursts.remove_at(index)
	queue_redraw()


func _flat_to_world(flat_point: Vector2) -> Vector2:
	return IsoMath.flat_to_world(flat_point, grid_size, tile_size)


func _progress(entry: Dictionary) -> float:
	return clampf(float(entry["t"]) / maxf(float(entry["duration"]), 0.001), 0.0, 1.0)


func _flat_ring(center_flat: Vector2, radius: float, segments: int = 30) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		ring.append(_flat_to_world(center_flat + Vector2(cos(angle), sin(angle)) * radius))
	return ring


func _stroke_ring(center_flat: Vector2, radius: float, color: Color, width: float, segments: int = 30) -> void:
	var ring := _flat_ring(center_flat, radius, segments)
	if ring.size() >= 2:
		var closed := PackedVector2Array(ring)
		closed.append(ring[0])
		draw_polyline(closed, color, width, true)


func _fill_ring(center_flat: Vector2, radius: float, color: Color, segments: int = 30) -> void:
	var ring := _flat_ring(center_flat, radius, segments)
	if ring.size() >= 3:
		draw_colored_polygon(ring, color)


func _draw() -> void:
	for burst in _ability_bursts:
		_draw_ability_burst(burst)
	for slam in _slams:
		_draw_slam(slam)
	for splash in _splashes:
		_draw_splash(splash)
	for strike in _strikes:
		_draw_strike(strike)
	for spray in _sprays:
		_draw_spray(spray)
	for projectile in _projectiles:
		_draw_projectile(projectile)
	for shot in _shots:
		_draw_shot(shot)


func _draw_shot(shot: Dictionary) -> void:
	var duration := maxf(float(shot["duration"]), 0.001)
	var progress := clampf(float(shot["t"]) / duration, 0.0, 1.0)
	var from_world: Vector2 = shot["from"]
	var to_world: Vector2 = shot["to"]
	for index in range(1, 4):
		var back := clampf(progress - 0.055 * float(index), 0.0, 1.0)
		var point := _shot_point(from_world, to_world, back)
		draw_circle(point, 7.5 - 1.5 * float(index), Color(0.86, 0.6, 0.28, 0.34 - 0.08 * float(index)))
		draw_circle(point + Vector2(-1.0, -1.5), 2.0 - 0.4 * float(index), Color(0.99, 0.95, 0.85, 0.35))
	var center := _shot_point(from_world, to_world, progress)
	var salvo := bool(shot.get("salvo", false))
	var body_radius := 10.5 if salvo else 8.4
	draw_circle(center + Vector2(0.0, 2.0), body_radius + 0.6, BALL_DARK)
	draw_circle(center, body_radius, BALL)
	draw_circle(center + Vector2(-2.6, -2.8), 3.0, BALL_LIGHT)
	draw_arc(center + Vector2(1.5, -5.4), 4.2, PI, TAU, 10, FOAM, 2.0, true)
	draw_circle(center + Vector2(5.2, -4.4), 1.4, FOAM)
	if salvo:
		for index in range(6):
			var angle := float(index) * TAU / 6.0 + 0.6
			var bubble := center + Vector2(cos(angle), sin(angle) * 0.75) * body_radius * 1.35
			draw_circle(bubble, 2.4, Color(FOAM.r, FOAM.g, FOAM.b, 0.75))
		draw_arc(center, body_radius + 4.0, 0.0, TAU, 20, Color(0.7, 0.9, 1.0, 0.75), 2.0, true)


func _shot_point(from_world: Vector2, to_world: Vector2, progress: float) -> Vector2:
	var point := from_world.lerp(to_world, progress)
	point.y -= sin(progress * PI) * 24.0
	return point


func _draw_projectile(projectile: Dictionary) -> void:
	## Пробка Егора: короткая капсула с закрученным светлым следом.
	var progress := _progress(projectile)
	var from_world: Vector2 = projectile["from"]
	var to_world: Vector2 = projectile["to"]
	var center := _shot_point(from_world, to_world, progress)
	var next := _shot_point(from_world, to_world, minf(1.0, progress + 0.02))
	var direction := (next - center)
	if direction.length_squared() < 0.0001:
		direction = Vector2(1.0, 0.0)
	direction = direction.normalized()
	var perpendicular := Vector2(-direction.y, direction.x)
	draw_colored_polygon(
		_ellipse_points(Vector2(center.x, center.y + 46.0 + 10.0 * progress), 7.0, 2.8, 16),
		Color(0.03, 0.03, 0.025, 0.22)
	)
	for index in range(4):
		var back := clampf(progress - 0.035 * float(index + 1), 0.0, 1.0)
		var trail := _shot_point(from_world, to_world, back)
		var wobble := perpendicular * (sin((progress - back) * 38.0 + float(index)) * 3.0)
		draw_circle(trail + wobble, 3.6 - 0.6 * float(index), Color(1.0, 0.92, 0.68, 0.42 - 0.08 * float(index)))
		draw_circle(trail + wobble, 1.3, Color(0.55, 0.8, 1.0, 0.45))
	# Тело пробки — вдоль касательной к дуге.
	draw_line(center - direction * 8.0, center + direction * 8.0, CORK_DARK, 8.0, true)
	draw_line(center - direction * 7.0, center + direction * 7.0, CORK, 5.6, true)
	draw_circle(center + direction * 7.5, 4.2, Color(0.93, 0.82, 0.63, 1.0))
	draw_circle(center + direction * 8.3 + Vector2(-1.0, -1.4), 1.5, Color(1.0, 0.96, 0.82, 0.95))
	draw_circle(center - direction * 8.0, 3.0, Color(0.58, 0.83, 1.0, 0.85))
	if bool(projectile.get("boosted", false)):
		draw_arc(center, 14.0, 0.0, TAU, 18, Color(0.55, 0.82, 1.0, 0.65), 1.8, true)


func _draw_spray(spray: Dictionary) -> void:
	var duration := maxf(float(spray["duration"]), 0.001)
	var progress := clampf(float(spray["t"]) / duration, 0.0, 1.0)
	var fade := 1.0 - progress * 0.55
	var from_world: Vector2 = spray["from"]
	var to_world: Vector2 = spray["to"]
	var phase := float(spray["phase"])
	var boosted := bool(spray.get("boosted", false))
	var points := PackedVector2Array()
	var direction := to_world - from_world
	var length := maxf(direction.length(), 0.01)
	var perpendicular := Vector2(-direction.y, direction.x) / length
	for index in range(9):
		var fraction := float(index) / 8.0
		var wobble := sin(fraction * PI * 1.6 + phase) * (4.6 if boosted else 3.2) * (1.0 - fraction * 0.4)
		var point := from_world.lerp(to_world, fraction) + perpendicular * wobble
		point.y -= sin(fraction * PI) * 5.0
		points.append(point)
	if points.size() >= 2:
		draw_polyline(points, STREAM_DARK, 11.0 if boosted else 6.0, true)
		draw_polyline(points, Color(STREAM.r, STREAM.g, STREAM.b, STREAM.a * fade), 7.0 if boosted else 3.2, true)
		if boosted:
			draw_polyline(points, Color(FOAM.r, FOAM.g, FOAM.b, 0.7 * fade), 2.4, true)
	for index in range(8 if boosted else 3):
		var angle := phase + float(index) * 2.1 + progress * 5.0
		var drop_center := to_world + Vector2(cos(angle), sin(angle) * 0.55) * (5.0 + 5.0 * progress)
		draw_circle(drop_center, (3.0 if boosted else 2.3) - 0.4 * float(index % 3), Color(FOAM.r, FOAM.g, FOAM.b, 0.85 * fade))
	draw_circle(to_world + Vector2(0.0, 1.0), 4.8 if boosted else 4.2, Color(0.99, 0.95, 0.84, 0.8 * fade))
	draw_circle(to_world, 2.7 if boosted else 2.4, Color(STREAM.r, STREAM.g, STREAM.b, 0.95 * fade))


func _draw_splash(splash: Dictionary) -> void:
	var progress := _progress(splash)
	var fade := 1.0 - progress
	var flat_center: Vector2 = splash["flat"]
	var radius := float(splash["radius"]) * (0.35 + 0.8 * progress)
	var fx := str(splash.get("fx", "cannon"))
	if fx == "cork":
		_draw_cork_hit(flat_center, radius, progress, fade)
		return
	if fx == "kirill":
		_draw_weapon_hit(flat_center, radius, progress, fade, "kirill", bool(splash.get("boosted", false)))
		return
	if fx == "lev":
		_draw_weapon_hit(flat_center, radius, progress, fade, "lev", bool(splash.get("boosted", false)))
		return
	if fx == "artem":
		_draw_weapon_hit(flat_center, radius, progress, fade, "artem", bool(splash.get("boosted", false)))
		return
	if fx == "melee":
		for index in range(4):
			var angle := TAU * float(index) / 4.0 + 0.5 + progress
			var point := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * 0.6)
			point.y -= 6.0 + 14.0 * progress
			draw_circle(point, 2.3 * fade + 0.4, Color(FOAM.r, FOAM.g, FOAM.b, 0.75 * fade))
		return
	# Пивной шар пушки (в том числе пенный залп): кольцо взрыва на земле.
	var salvo := bool(splash.get("salvo", false))
	if salvo:
		_fill_ring(flat_center, radius * 1.22, Color(0.72, 0.90, 1.0, 0.10 * fade * 2.0))
		_stroke_ring(flat_center, radius * 1.22, Color(0.72, 0.9, 1.0, 0.7 * fade), 2.0)
	_fill_ring(flat_center, radius, Color(RING_FILL.r, RING_FILL.g, RING_FILL.b, RING_FILL.a * fade * 2.0))
	_stroke_ring(flat_center, radius, Color(RING.r, RING.g, RING.b, RING.a * fade), 2.8)
	for index in range(8):
		var angle := TAU * float(index) / 8.0 + 0.35
		var direction_flat := Vector2(cos(angle), sin(angle))
		var start_world := _flat_to_world(flat_center + direction_flat * radius * 0.45)
		var end_world := _flat_to_world(flat_center + direction_flat * radius * (0.95 + 0.35 * progress))
		start_world.y -= 4.0 + 10.0 * sin(progress * PI)
		end_world.y -= 6.0 + 20.0 * progress
		draw_line(start_world, end_world, Color(FOAM.r, FOAM.g, FOAM.b, 0.8 * fade), 2.2, true)
		draw_circle(end_world, 2.6 * (0.6 + 0.4 * fade), Color(FOAM.r, FOAM.g, FOAM.b, 0.85 * fade))
	if salvo:
		_stroke_ring(flat_center, radius * 0.62, Color(FOAM.r, FOAM.g, FOAM.b, 0.55 * fade), 2.0, 24)
		for index in range(7):
			var angle := TAU * float(index) / 7.0 + 0.4
			var bubble := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * 0.75)
			bubble.y -= 12.0 + 12.0 * progress
			draw_circle(bubble, 3.2, Color(FOAM.r, FOAM.g, FOAM.b, 0.7 * fade))
	for index in range(5):
		var angle := TAU * float(index) / 5.0 + 0.9
		var bubble := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * 0.25)
		bubble.y -= 8.0 + 16.0 * progress
		draw_circle(bubble, 2.4 + 1.2 * progress, Color(BALL_LIGHT.r, BALL_LIGHT.g, BALL_LIGHT.b, 0.75 * fade))


func _draw_cork_hit(flat_center: Vector2, radius: float, progress: float, fade: float) -> void:
	_stroke_ring(flat_center, radius * 1.35, Color(0.62, 0.86, 1.0, 0.75 * fade), 2.2, 22)
	_fill_ring(flat_center, radius * 0.9, Color(0.62, 0.86, 1.0, 0.10 * fade * 2.0))
	for index in range(7):
		var angle := TAU * float(index) / 7.0 + 0.3
		var start_world := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * 0.30)
		var end_world := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * (0.9 + 0.55 * progress))
		end_world.y -= 10.0 + 26.0 * progress
		draw_line(start_world, end_world, Color(CORK.r, CORK.g, CORK.b, 0.85 * fade), 3.0, true)
		draw_circle(end_world, 2.4 * fade + 0.8, Color(CORK.r, CORK.g, CORK.b, 0.9 * fade))
	for index in range(5):
		var angle := TAU * float(index) / 5.0 + 0.7
		var foam := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * 0.6)
		foam.y -= 6.0 + 14.0 * progress
		draw_circle(foam, 3.4 * (0.5 + 0.5 * fade), Color(FOAM.r, FOAM.g, FOAM.b, 0.8 * fade))


func _draw_weapon_hit(flat_center: Vector2, radius: float, progress: float, fade: float, fx: String, boosted: bool) -> void:
	## Вспышки ближних атак: у каждого оружия свой цвет, кольцо и обломки.
	var primary := GOLD
	var secondary := STEEL
	var debris := WOOD
	if fx == "lev":
		primary = AMBER
		secondary = Color(1.0, 0.86, 0.55, 1.0)
		debris = WOOD_DARK
	elif fx == "artem":
		primary = Color(0.66, 0.86, 1.0, 1.0)
		secondary = GOLD
		debris = STEEL
	if boosted:
		radius *= 1.35
	_stroke_ring(flat_center, radius * 1.30, Color(primary.r, primary.g, primary.b, 0.80 * fade), 3.0, 26)
	_stroke_ring(flat_center, radius * 0.90, Color(secondary.r, secondary.g, secondary.b, 0.55 * fade), 2.0, 22)
	_fill_ring(flat_center, radius * 0.85, Color(primary.r, primary.g, primary.b, 0.12 * fade * 2.0))
	# Звезда удара в центре.
	var center := _flat_to_world(flat_center)
	center.y -= 16.0
	var flash := 6.0 + 28.0 * progress
	for index in range(8 if fx == "artem" else 6):
		var angle := TAU * float(index) / float(8 if fx == "artem" else 6) + 0.35
		var from_point := center + Vector2(cos(angle), sin(angle) * 0.62) * flash * 0.35
		var to_point := center + Vector2(cos(angle), sin(angle) * 0.62) * flash
		draw_line(from_point, to_point, Color(primary.r, primary.g, primary.b, 0.8 * fade), 2.2, true)
		draw_circle(to_point, 2.3 * fade + 0.5, Color(1.0, 0.94, 0.75, 0.9 * fade))
	if fx == "kirill":
		# Щит-таран: дуга крышки и золотые заклёпки.
		draw_arc(center + Vector2(0.0, 4.0), flash * 0.95, -1.25, 0.7, 14, Color(GOLD.r, GOLD.g, GOLD.b, 0.8 * fade), 3.4, true)
		draw_arc(center + Vector2(0.0, 4.0), flash * 0.62, -1.1, 0.55, 10, Color(1.0, 0.96, 0.82, 0.6 * fade), 2.0, true)
		for index in range(5):
			var angle := TAU * float(index) / 5.0 + 0.3
			var chip := center + Vector2(cos(angle), sin(angle) * 0.65) * flash * 1.15
			draw_circle(chip, 2.5, Color(0.48, 0.31, 0.18, 0.85 * fade))
	elif fx == "lev":
		for index in range(8):
			var angle := TAU * float(index) / 8.0 + 0.2
			var chip := center + Vector2(cos(angle), sin(angle) * 0.7) * flash * (1.0 + 0.06 * float(index % 2))
			chip.y -= 6.0 + 8.0 * progress
			draw_line(chip, chip + Vector2(cos(angle) * 8.0, -8.0 - 5.0 * (index % 2)), Color(debris.r, debris.g, debris.b, 0.85 * fade), 3.0, true)
		for index in range(4):
			var angle := TAU * float(index) / 4.0 + 0.8
			var puff := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * 0.7)
			puff.y -= 4.0 + 16.0 * progress
			draw_circle(puff, 5.0 * (0.5 + 0.5 * fade), Color(0.83, 0.74, 0.58, 0.35 * fade))
	else:
		# Артём: широкая сине-золотая волна и искры.
		_stroke_ring(flat_center, radius * 1.65, Color(FROST.r, FROST.g, FROST.b, 0.58 * fade), 2.4, 28)
		for index in range(6):
			var angle := TAU * float(index) / 6.0 + 0.55
			var spark := _flat_to_world(flat_center + Vector2(cos(angle), sin(angle)) * radius * 0.95)
			spark.y -= 6.0 + 20.0 * progress
			draw_circle(spark, 3.0 * fade + 0.7, Color(GOLD.r, GOLD.g, GOLD.b, 0.9 * fade))


func _draw_slam(slam: Dictionary) -> void:
	var progress := _progress(slam)
	var fade := 1.0 - progress
	var center_flat: Vector2 = slam["center"]
	var radius := float(slam["radius"]) * (0.3 + 0.78 * progress)
	var kind := str(slam.get("kind", "artem"))
	var ring_color := Color(0.52, 0.78, 0.98, 0.9) if kind == "artem" else Color(1.0, 0.78, 0.4, 0.9)
	var fill_color := Color(0.6, 0.84, 1.0, 0.14) if kind == "artem" else Color(1.0, 0.72, 0.32, 0.16)
	var foam_color := Color(0.98, 0.97, 0.92, 0.9) if kind == "artem" else Color(1.0, 0.9, 0.62, 0.9)
	_fill_ring(center_flat, radius, Color(fill_color.r, fill_color.g, fill_color.b, fill_color.a * fade * 2.0))
	_stroke_ring(center_flat, radius, Color(ring_color.r, ring_color.g, ring_color.b, ring_color.a * fade), 3.4)
	var inner_radius := float(slam["radius"]) * (0.22 + 0.55 * progress)
	_stroke_ring(center_flat, inner_radius, Color(foam_color.r, foam_color.g, foam_color.b, 0.6 * fade), 2.0, 26)
	for index in range(12):
		var angle := TAU * float(index) / 12.0 + 0.25
		var start_flat := center_flat + Vector2(cos(angle), sin(angle)) * radius * 0.35
		var end_flat := center_flat + Vector2(cos(angle), sin(angle)) * radius * (0.8 + 0.25 * progress)
		var start_world := _flat_to_world(start_flat)
		var end_world := _flat_to_world(end_flat)
		start_world.y -= 4.0 + 10.0 * progress
		end_world.y -= 12.0 + 26.0 * progress
		draw_line(start_world, end_world, Color(foam_color.r, foam_color.g, foam_color.b, 0.8 * fade), 2.4, true)
		draw_circle(end_world, 3.0 * (0.5 + 0.5 * fade), Color(foam_color.r, foam_color.g, foam_color.b, 0.85 * fade))
	var center_world := _flat_to_world(center_flat)
	center_world.y -= 10.0 + 10.0 * progress
	if kind == "artem":
		for index in range(5):
			var angle := progress * 3.0 + TAU * float(index) / 5.0
			var star := center_world + Vector2(cos(angle) * 18.0, sin(angle) * 6.0 - 24.0 - 10.0 * progress)
			draw_circle(star, 3.0 * fade + 0.6, Color(0.96, 0.94, 0.78, 0.95 * fade))
			draw_line(star + Vector2(-4.5, 0.0), star + Vector2(4.5, 0.0), Color(1.0, 0.96, 0.78, 0.9 * fade), 1.6, true)
		draw_arc(center_world, 22.0 + 18.0 * progress, 0.0, TAU, 26, Color(0.86, 0.95, 1.0, 0.55 * fade), 2.2, true)
	else:
		for index in range(8):
			var angle := TAU * float(index) / 8.0 + 0.7
			var hop := center_world + Vector2(cos(angle) * 30.0 * (0.5 + progress), sin(angle) * 12.0 - 8.0 - 30.0 * progress)
			draw_circle(hop, 4.0 * (0.5 + 0.5 * fade), Color(0.99, 0.90, 0.66, 0.85 * fade))
		draw_arc(center_world, 26.0 + 24.0 * progress, PI, TAU, 18, Color(1.0, 0.85, 0.55, 0.6 * fade), 3.0, true)


func _draw_strike(strike: Dictionary) -> void:
	## След замаха от воина к цели. Пробка летит отдельно, здесь — ближние:
	## золотая дуга щита, оранжевая дуга молота, сине-золотая — Артёма.
	var progress := _progress(strike)
	var fx := str(strike.get("fx", "kirill"))
	var from_world: Vector2 = strike["from"]
	var to_world: Vector2 = strike["to"]
	var control := from_world.lerp(to_world, 0.5) + Vector2(0.0, -46.0 - (18.0 if fx == "artem" else 0.0))
	var color := GOLD
	var glow := Color(1.0, 0.96, 0.78, 1.0)
	if fx == "lev":
		color = AMBER
		glow = Color(1.0, 0.9, 0.62, 1.0)
	elif fx == "artem":
		color = FROST
		glow = GOLD
	control.y -= 30.0 * progress
	var start_t := clampf(progress - 0.35, 0.0, 1.0)
	var points := PackedVector2Array()
	var steps := 14
	for index in range(steps + 1):
		var t := lerpf(start_t, progress, float(index) / float(steps))
		var point := from_world.lerp(to_world, t).lerp(control, sin(t * PI))
		points.append(point)
	if points.size() >= 2:
		draw_polyline(points, Color(0.08, 0.06, 0.04, 0.35), 9.0 if fx == "artem" else 6.5, true)
		draw_polyline(points, Color(color.r, color.g, color.b, 0.82), 5.0 if fx == "artem" else 3.6, true)
		draw_polyline(points, Color(glow.r, glow.g, glow.b, 0.8), 1.8, true)
	var head: Vector2 = points[points.size() - 1]
	if fx == "kirill":
		draw_arc(head, 18.0 + 6.0 * progress, -1.3, 0.8, 12, Color(GOLD.r, GOLD.g, GOLD.b, 0.85), 3.2, true)
		draw_circle(head, 4.0, Color(1.0, 0.95, 0.78, 0.85))
	elif fx == "lev":
		draw_arc(head, 20.0 + 8.0 * progress, 1.4, 4.2, 14, Color(1.0, 0.8, 0.44, 0.85), 3.8, true)
		draw_circle(head, 4.5, Color(1.0, 0.92, 0.7, 0.85))
	else:
		draw_circle(head, 6.0, Color(0.86, 0.95, 1.0, 0.9))
		draw_arc(head, 22.0 + 10.0 * progress, 0.0, TAU, 18, Color(0.74, 0.9, 1.0, 0.7), 2.4, true)
		draw_arc(head, 15.0 + 6.0 * progress, 0.0, TAU, 14, Color(GOLD.r, GOLD.g, GOLD.b, 0.7), 2.0, true)
	if bool(strike.get("boosted", false)):
		draw_arc(head, 26.0, 0.0, TAU, 20, Color(1.0, 0.7, 0.32, 0.7), 2.8, true)


func _draw_ability_burst(burst: Dictionary) -> void:
	var ability := str(burst.get("ability", ""))
	var progress := _progress(burst)
	var fade := clampf(1.0 - progress, 0.0, 1.0)
	var center_flat: Vector2 = burst["center"]
	var ground := _flat_to_world(center_flat)
	var center := ground + Vector2(0.0, -34.0)
	match ability:
		"lid_shield":
			_draw_shield_bubble(center, progress, fade)
		"cork_volley":
			_draw_cork_volley(center, center_flat, progress, fade)
		"barrel_boost":
			_draw_barrel_boost(center, ground, center_flat, progress, fade)
		"ground_slam":
			_draw_slam_rune(center_flat, ground, progress, fade)
		"foam_salvo":
			_draw_foam_salvo(center, ground, center_flat, progress, fade)
		"full_pressure":
			_draw_full_pressure(center, ground, progress, fade)
		_:
			draw_arc(center, 18.0 + 28.0 * progress, 0.0, TAU, 24, Color(GOLD.r, GOLD.g, GOLD.b, 0.7 * fade), 2.4, true)


func _draw_shield_bubble(center: Vector2, progress: float, fade: float) -> void:
	## «Крышка-щит»: золотой купол, обод из заклёпок и волна от центра.
	var radius := 22.0 + 34.0 * progress
	draw_circle(center, radius, Color(1.0, 0.86, 0.48, 0.10 * (0.5 + fade)))
	draw_circle(center + Vector2(-radius * 0.28, -radius * 0.30), radius * 0.48, Color(1.0, 0.95, 0.8, 0.10 * fade))
	draw_arc(center, radius, 0.0, TAU, 34, Color(GOLD.r, GOLD.g, GOLD.b, 0.82 * fade), 3.0, true)
	draw_arc(center, radius * 0.82, -0.9, 1.6, 18, Color(1.0, 0.97, 0.86, 0.65 * fade), 2.0, true)
	draw_arc(center + Vector2(0.0, radius * 0.30), radius * 0.70, 0.15, PI - 0.15, 18, Color(0.54, 0.36, 0.18, 0.5 * fade), 3.8, true)
	for index in range(8):
		var angle := TAU * float(index) / 8.0 + progress * 0.9
		var rivet := center + Vector2(cos(angle), sin(angle) * 0.88) * radius * 0.90
		draw_circle(rivet, 3.4, Color(1.0, 0.9, 0.6, 0.9 * fade))
		draw_circle(rivet + Vector2(-0.8, -0.8), 1.2, Color(1.0, 1.0, 0.92, 0.9 * fade))
	for index in range(4):
		var angle := -PI * 0.5 + (index - 1.5) * 0.42
		var ray_start := center + Vector2(cos(angle), sin(angle)) * radius * 0.55
		var ray_end := center + Vector2(cos(angle), sin(angle)) * radius * (1.10 + 0.25 * progress)
		draw_line(ray_start, ray_end, Color(1.0, 0.94, 0.72, 0.5 * fade), 2.0, true)


func _draw_cork_volley(center: Vector2, center_flat: Vector2, progress: float, fade: float) -> void:
	## «Залп пробок»: синее кольцо и хоровод пробок, вылетающих по спирали.
	_stroke_ring(center_flat, 26.0 * (0.4 + 0.8 * progress), Color(0.62, 0.86, 1.0, 0.7 * fade), 2.4, 26)
	_fill_ring(center_flat, 24.0 * (0.4 + 0.8 * progress), Color(0.62, 0.86, 1.0, 0.08 * fade * 2.0))
	draw_arc(center, 24.0 + 26.0 * progress, 0.0, TAU, 30, Color(0.78, 0.92, 1.0, 0.78 * fade), 2.2, true)
	for index in range(10):
		var angle := TAU * float(index) / 10.0 + progress * TAU * 0.85
		var radius := 12.0 + 42.0 * progress + float(index % 2) * 5.0
		var cork := center + Vector2(cos(angle), sin(angle) * 0.82) * radius
		var tangent := Vector2(-sin(angle), cos(angle) * 0.82).normalized()
		cork.y -= 14.0 * (1.0 - progress)
		draw_line(cork - tangent * 7.0, cork + tangent * 7.0, CORK_DARK, 7.0, true)
		draw_line(cork - tangent * 6.0, cork + tangent * 6.0, CORK, 4.6, true)
		draw_circle(cork + tangent * 6.5, 3.4, Color(0.93, 0.82, 0.63, 0.95 * fade + 0.05))
		draw_circle(cork - tangent * 6.5, 2.4, Color(0.62, 0.86, 1.0, 0.85 * fade))
		if index % 3 == 0:
			draw_line(cork, cork + tangent * 14.0, Color(0.62, 0.86, 1.0, 0.55 * fade), 1.8, true)
	draw_circle(center, 7.0 + 10.0 * progress, Color(1.0, 0.95, 0.78, 0.28 * fade))
	draw_arc(center, 16.0 + 20.0 * progress, 0.0, TAU, 24, Color(GOLD.r, GOLD.g, GOLD.b, 0.55 * fade), 1.8, true)


func _draw_barrel_boost(center: Vector2, ground: Vector2, center_flat: Vector2, progress: float, fade: float) -> void:
	## «Разгон бочки»: янтарное кольцо, бочонок-силуэт и пена.
	_stroke_ring(center_flat, (0.5 + 0.7 * progress) * 0.95, Color(AMBER.r, AMBER.g, AMBER.b, 0.85 * fade), 3.0, 26)
	_fill_ring(center_flat, (0.5 + 0.7 * progress) * 0.95, Color(1.0, 0.68, 0.28, 0.10 * fade * 2.0))
	draw_arc(ground + Vector2(0.0, -10.0), 26.0 + 24.0 * progress, 0.0, TAU, 26, Color(1.0, 0.85, 0.55, 0.55 * fade), 2.4, true)
	# Бочонок, вылетающий вперёд-вверх из-за спины.
	var keg_center := center + Vector2(0.0, -12.0 - 18.0 * progress)
	var keg_w := 22.0
	var keg_h := 30.0
	draw_rect(Rect2(keg_center.x - keg_w * 0.5, keg_center.y - keg_h * 0.5, keg_w, keg_h), Color(WOOD.r, WOOD.g, WOOD.b, 0.85 * (0.35 + fade * 0.65)), true)
	draw_arc(keg_center + Vector2(0.0, -keg_h * 0.5), keg_w * 0.5, PI, TAU, 12, Color(WOOD_DARK.r, WOOD_DARK.g, WOOD_DARK.b, 0.8 * fade), 3.0, true)
	for band_y in [-0.25, 0.25]:
		var y: float = keg_center.y + float(band_y) * keg_h
		draw_line(Vector2(keg_center.x - keg_w * 0.55, y), Vector2(keg_center.x + keg_w * 0.55, y), Color(0.85, 0.7, 0.42, 0.9 * fade), 2.4, true)
	draw_circle(keg_center + Vector2(0.0, -keg_h * 0.5 - 4.0), 5.5 + 2.0 * (1.0 - progress), Color(FOAM.r, FOAM.g, FOAM.b, 0.85 * fade))
	for index in range(7):
		var angle := TAU * float(index) / 7.0 + 0.4
		var bubble := center + Vector2(cos(angle) * (16.0 + 24.0 * progress), sin(angle) * 10.0 - 8.0 - 26.0 * progress)
		draw_circle(bubble, 3.2 * fade + 0.5, Color(1.0, 0.92, 0.72, 0.85 * fade))
	for index in range(4):
		var angle := -PI * 0.5 + (index - 1.5) * 0.33
		var start := center + Vector2(cos(angle), sin(angle) * 0.5) * 16.0
		var end := center + Vector2(cos(angle), sin(angle) * 0.5) * (40.0 + 16.0 * progress)
		draw_line(start, end, Color(1.0, 0.78, 0.38, 0.55 * fade), 2.2, true)
		draw_circle(end, 2.8 * fade + 0.5, Color(1.0, 0.9, 0.62, 0.85 * fade))


func _draw_slam_rune(center_flat: Vector2, ground: Vector2, progress: float, fade: float) -> void:
	## «Удар о землю»: сине-золотая руна под ногами героя.
	var radius := 28.0 + 18.0 * progress
	_fill_ring(center_flat, radius * 0.95, Color(0.58, 0.83, 1.0, 0.08 * fade * 2.0))
	_stroke_ring(center_flat, radius, Color(0.66, 0.87, 1.0, 0.80 * fade), 2.8, 32)
	_stroke_ring(center_flat, radius * 0.70, Color(GOLD.r, GOLD.g, GOLD.b, 0.65 * fade), 2.0, 28)
	for index in range(8):
		var angle := TAU * float(index) / 8.0 + progress * 1.2
		var inner := _flat_to_world(center_flat + Vector2(cos(angle), sin(angle)) * radius * 0.34)
		var outer := _flat_to_world(center_flat + Vector2(cos(angle), sin(angle)) * radius * 0.96)
		draw_line(inner, outer, Color(0.72, 0.9, 1.0, 0.55 * fade), 2.0, true)
		draw_circle(outer, 2.8 * fade + 0.5, Color(GOLD.r, GOLD.g, GOLD.b, 0.9 * fade))
	for index in range(6):
		var angle := TAU * float(index) / 6.0 + 0.3
		var point := ground + Vector2(cos(angle) * (26.0 + 14.0 * progress), sin(angle) * 11.0 - 18.0 - 24.0 * progress)
		draw_circle(point, 3.3 * fade + 0.5, Color(0.86, 0.95, 1.0, 0.8 * fade))


func _draw_foam_salvo(center: Vector2, ground: Vector2, center_flat: Vector2, progress: float, fade: float) -> void:
	## «Пенный залп»: вихрь пены вокруг пушки и пузыри, предвещающие залп.
	_stroke_ring(center_flat, 28.0 + 22.0 * progress, Color(FOAM.r, FOAM.g, FOAM.b, 0.72 * fade), 2.6, 28)
	for arm in range(4):
		var base_angle := progress * 3.2 + float(arm) * PI * 0.5
		var points := PackedVector2Array()
		for index in range(7):
			var t := float(index) / 6.0
			var angle := base_angle + t * 1.7
			var radius := 12.0 + t * 26.0 + 8.0 * progress
			points.append(center + Vector2(cos(angle) * radius, sin(angle) * radius * 0.58 - 14.0 * t))
		draw_polyline(points, Color(FOAM.r, FOAM.g, FOAM.b, 0.55 * fade), 6.0 - 2.5 * progress, true)
		draw_polyline(points, Color(0.78, 0.92, 1.0, 0.55 * fade), 1.6, true)
	for index in range(12):
		var angle := TAU * float(index) / 12.0 + progress * 2.4
		var radius := 14.0 + 28.0 * progress + float(index % 3) * 4.0
		var bubble := center + Vector2(cos(angle) * radius, sin(angle) * radius * 0.55 - 8.0 - 20.0 * progress)
		draw_circle(bubble, 3.0 + float(index % 2) * 1.2, Color(FOAM.r, FOAM.g, FOAM.b, 0.82 * fade))
		draw_circle(bubble + Vector2(-1.0, -1.0), 1.2, Color(1.0, 1.0, 0.96, 0.85 * fade))
	draw_circle(center + Vector2(0.0, -8.0), 20.0 + 12.0 * progress, Color(0.78, 0.92, 1.0, 0.18 * fade))
	draw_arc(ground, 30.0 + 24.0 * progress, 0.0, TAU, 28, Color(0.62, 0.86, 1.0, 0.55 * fade), 2.0, true)


func _draw_full_pressure(center: Vector2, ground: Vector2, progress: float, fade: float) -> void:
	## «Полный напор»: янтарный манометр и струи пара, бьющие вверх.
	draw_arc(ground + Vector2(0.0, -6.0), 27.0 + 20.0 * progress, 0.0, TAU, 26, Color(1.0, 0.72, 0.32, 0.62 * fade), 2.6, true)
	var gauge := center + Vector2(0.0, -22.0)
	draw_circle(gauge, 22.0, Color(0.10, 0.08, 0.06, 0.35 * fade))
	draw_arc(gauge, 22.0, 0.0, TAU, 28, Color(GOLD.r, GOLD.g, GOLD.b, 0.85 * fade), 3.2, true)
	draw_arc(gauge, 15.0, PI, TAU, 18, Color(1.0, 0.72, 0.32, 0.85 * fade), 4.0, true)
	var needle_angle := lerpf(PI * 0.9, -PI * 0.25, clampf(progress * 1.25, 0.0, 1.0))
	draw_line(gauge, gauge + Vector2(cos(needle_angle), sin(needle_angle)) * 16.0, Color(0.12, 0.09, 0.07, 0.9 * fade), 2.6, true)
	draw_circle(gauge, 3.4, Color(GOLD.r, GOLD.g, GOLD.b, 0.9 * fade))
	for index in range(6):
		var angle := -PI * 0.5 + (float(index) - 2.5) * 0.36
		var start := gauge + Vector2(cos(angle), sin(angle) * 0.6) * 30.0
		var end := gauge + Vector2(cos(angle) * (56.0 + 12.0 * progress), sin(angle) * 40.0 - 16.0 * progress)
		draw_line(start, end, Color(1.0, 0.86, 0.58, 0.42 * fade), 2.0, true)
		draw_circle(end, 2.6 * fade + 0.6, Color(1.0, 0.94, 0.82, 0.8 * fade))
	for index in range(7):
		var side := -1.0 if index % 2 == 0 else 1.0
		var start := center + Vector2(side * (24.0 + 5.0 * (index % 3)), 6.0 - 6.0 * progress)
		var end := start + Vector2(side * (12.0 + 8.0 * progress), -22.0 - 16.0 * progress)
		draw_line(start, end, Color(0.86, 0.95, 1.0, 0.5 * fade), 3.0, true)
		draw_circle(end, 4.2 * fade + 0.8, Color(FOAM.r, FOAM.g, FOAM.b, 0.55 * fade))


func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int = 20) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(segments):
		var angle := TAU * float(index) / float(segments)
		points.append(center + Vector2(cos(angle) * rx, sin(angle) * ry))
	return points
