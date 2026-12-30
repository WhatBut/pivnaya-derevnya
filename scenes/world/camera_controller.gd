extends Camera2D
## Камера с фиксированным изометрическим углом обзора.
## WASD / стрелки — движение, перетаскивание мышью — сдвиг карты,
## колесо — масштаб к точке под курсором. ЛКМ без движения — клик по клетке.
## В деревне Q/E или СКМ-перетаскивание водят камеру по кругу вокруг центра
## карты (полный оборот 360°), сохраняя изометрический ракурс и масштаб.

signal camera_clicked(screen_position: Vector2)
signal camera_secondary_clicked(screen_position: Vector2)

@export_group("Движение")
@export var move_speed_screen_px: float = 640.0

@export_group("Масштаб")
@export var zoom_step: float = 1.12
## Поле 70 × 70 целиком помещается в окно 1280 × 720 при таком масштабе.
@export var min_zoom: float = 0.27
@export var max_zoom: float = 2.2
@export var initial_zoom: float = 0.62

@export_group("Мышь")
@export var drag_threshold_px: float = 6.0
## В бою ЛКМ занята рамкой выделения и приказами, поэтому камера её не трогает.
## ПКМ/СКМ по-прежнему сдвигают карту, колесо — масштаб.
@export var left_drag_pans: bool = true

@export_group("Круговой обзор")
## Включается в деревне; в бою СКМ остаётся обычным сдвигом карты.
@export var orbit_enabled: bool = false
@export var orbit_speed_deg: float = 70.0
## Горизонтальное движение СКМ в пикселях → угол поворота вокруг центра.
@export var orbit_drag_degrees_per_pixel: float = 0.32
## Радиус орбиты по умолчанию, если камера стоит точно в центре карты.
@export var orbit_default_radius: float = 520.0

@export_group("Границы")
## Не позволять отдалению выйти за прямоугольник фонового кадра.
@export var keep_view_inside_bounds: bool = false

const CAMERA_ACTIONS := {
	"camera_left": [KEY_A, KEY_LEFT],
	"camera_right": [KEY_D, KEY_RIGHT],
	"camera_up": [KEY_W, KEY_UP],
	"camera_down": [KEY_S, KEY_DOWN],
}
const ORBIT_ACTIONS := {
	"camera_orbit_left": [KEY_Q],
	"camera_orbit_right": [KEY_E],
}

var map_bounds := Rect2(-1280.0, -640.0, 2560.0, 1280.0)

var _drag_button: MouseButton = MOUSE_BUTTON_NONE
var _press_position := Vector2.ZERO
var _drag_moved := false
var _configured := false


func _ready() -> void:
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	zoom = Vector2.ONE * initial_zoom
	position = Vector2.ZERO
	_ensure_input_actions()
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	make_current()


func _ensure_input_actions() -> void:
	## Действия камеры регистрируются в InputMap: физические клавиши WASD
	## работают при любой раскладке, стрелки — как альтернатива.
	for action in CAMERA_ACTIONS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in CAMERA_ACTIONS[action]:
			var already_mapped := false
			for existing in InputMap.action_get_events(action):
				if existing is InputEventKey and (existing as InputEventKey).physical_keycode == keycode:
					already_mapped = true
					break
			if not already_mapped:
				var key_event := InputEventKey.new()
				key_event.physical_keycode = keycode
				InputMap.action_add_event(action, key_event)
	for action in ORBIT_ACTIONS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in ORBIT_ACTIONS[action]:
			var already_mapped := false
			for existing in InputMap.action_get_events(action):
				if existing is InputEventKey and (existing as InputEventKey).physical_keycode == keycode:
					already_mapped = true
					break
			if not already_mapped:
				var key_event := InputEventKey.new()
				key_event.physical_keycode = keycode
				InputMap.action_add_event(action, key_event)


func configure(bounds: Rect2) -> void:
	map_bounds = bounds
	position = map_bounds.get_center()
	_configured = true
	clamp_to_bounds()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _drag_button != MOUSE_BUTTON_NONE:
		# Окно потеряло фокус посреди перетаскивания — сбрасываем захват.
		_drag_button = MOUSE_BUTTON_NONE
		_drag_moved = false
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _process(delta: float) -> void:
	if not _configured:
		return
	var direction := _keyboard_direction()
	if direction != Vector2.ZERO:
		# Скорость задана в экранных пикселях в секунду и не зависит от масштаба.
		pan_by_screen_delta(-direction.normalized() * move_speed_screen_px * delta)
	if orbit_enabled:
		var orbit_direction := 0.0
		if Input.is_action_pressed("camera_orbit_right"):
			orbit_direction += 1.0
		if Input.is_action_pressed("camera_orbit_left"):
			orbit_direction -= 1.0
		if absf(orbit_direction) > 0.001:
			orbit_by(deg_to_rad(orbit_direction * orbit_speed_deg * delta))


func _keyboard_direction() -> Vector2:
	var direction := Vector2.ZERO
	if Input.is_action_pressed("camera_left"):
		direction.x -= 1.0
	if Input.is_action_pressed("camera_right"):
		direction.x += 1.0
	if Input.is_action_pressed("camera_up"):
		direction.y -= 1.0
	if Input.is_action_pressed("camera_down"):
		direction.y += 1.0
	return direction


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _handle_mouse_button(mouse_button: InputEventMouseButton) -> void:
	if mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
		if mouse_button.pressed:
			zoom_at(mouse_button.position, zoom_step)
			get_viewport().set_input_as_handled()
		return
	if mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if mouse_button.pressed:
			zoom_at(mouse_button.position, 1.0 / zoom_step)
			get_viewport().set_input_as_handled()
		return
	if mouse_button.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		return
	if mouse_button.button_index == MOUSE_BUTTON_LEFT and not left_drag_pans:
		return
	if mouse_button.pressed:
		if _drag_button == MOUSE_BUTTON_NONE:
			_drag_button = mouse_button.button_index
			_press_position = mouse_button.position
			_drag_moved = false
		get_viewport().set_input_as_handled()
	elif mouse_button.button_index == _drag_button:
		_end_drag(mouse_button.position)
		get_viewport().set_input_as_handled()


func _handle_mouse_motion(motion: InputEventMouseMotion) -> void:
	if _drag_button == MOUSE_BUTTON_NONE:
		return
	if _drag_button == MOUSE_BUTTON_LEFT and not _drag_moved:
		if motion.position.distance_to(_press_position) < drag_threshold_px:
			return
		_drag_moved = true
		Input.set_default_cursor_shape(Input.CURSOR_DRAG)
	elif _drag_button != MOUSE_BUTTON_LEFT and not _drag_moved:
		_drag_moved = true
		Input.set_default_cursor_shape(Input.CURSOR_DRAG)
	var orbiting := orbit_enabled and _drag_button == MOUSE_BUTTON_MIDDLE
	if orbiting:
		if absf(motion.relative.x) > 0.01:
			orbit_by(deg_to_rad(motion.relative.x * orbit_drag_degrees_per_pixel))
	else:
		# Тянем саму карту: она сдвигается за указателем.
		pan_by_screen_delta(motion.relative)
	get_viewport().set_input_as_handled()


func _end_drag(release_position: Vector2) -> void:
	var released_button := _drag_button
	var was_dragged := _drag_moved
	_drag_button = MOUSE_BUTTON_NONE
	_drag_moved = false
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if released_button == MOUSE_BUTTON_LEFT and not was_dragged:
		camera_clicked.emit(release_position)
	elif released_button == MOUSE_BUTTON_RIGHT and not was_dragged:
		camera_secondary_clicked.emit(release_position)


func pan_by_screen_delta(delta_px: Vector2) -> void:
	## Сдвигает камеру так, словно карту потянули за курсор на delta_px.
	if zoom.x <= 0.0:
		return
	position -= delta_px / zoom.x
	clamp_to_bounds()


func zoom_at(screen_pos: Vector2, factor: float) -> void:
	## Меняет масштаб, оставляя точку мира под курсором на месте.
	var world_before := screen_to_world(screen_pos)
	var target_zoom := clampf(zoom.x * factor, effective_min_zoom(), max_zoom)
	if is_equal_approx(target_zoom, zoom.x):
		return
	zoom = Vector2(target_zoom, target_zoom)
	position += world_before - screen_to_world(screen_pos)
	clamp_to_bounds()


func effective_min_zoom() -> float:
	## При большом окне или необычном соотношении сторон не даём кадру
	## фона закончиться раньше, чем он заполнит весь вьюпорт.
	if not keep_view_inside_bounds or map_bounds.size.x <= 0.0 or map_bounds.size.y <= 0.0:
		return min_zoom
	var view := get_viewport_rect().size
	return maxf(min_zoom, maxf(view.x / map_bounds.size.x, view.y / map_bounds.size.y))


func _orbit_max_radius() -> float:
	if not _configured:
		return 0.0
	var half_view := get_viewport_rect().size / (2.0 * maxf(zoom.x, 0.0001))
	var half_map := map_bounds.size * 0.5
	var allowed := Vector2(
		maxf(0.0, half_map.x - half_view.x),
		maxf(0.0, half_map.y - half_view.y)
	)
	return minf(allowed.x, allowed.y)


func orbit_radius() -> float:
	return (position - map_bounds.get_center()).length()


func orbit_angle_degrees() -> float:
	return rad_to_deg((position - map_bounds.get_center()).angle())


func orbit_by(angle_delta: float, radius: float = -1.0) -> Vector2:
	## Сдвигает камеру по окружности вокруг центра карты. Радиус сохраняется,
	## а если камера стоит точно в центре — берётся orbit_default_radius.
	## Это движение камеры, а не поворот спрайтов: изометрия и здания
	## остаются вертикальными и читаемыми.
	if not _configured:
		return position
	var center := map_bounds.get_center()
	var offset := position - center
	var current_radius := offset.length()
	var target_radius := radius
	if target_radius < 0.0:
		target_radius = current_radius if current_radius > 1.0 else orbit_default_radius
	target_radius = minf(target_radius, _orbit_max_radius())
	if target_radius <= 0.01:
		position = center
		clamp_to_bounds()
		return position
	var base_angle := offset.angle() if current_radius > 1.0 else 0.0
	var target_angle := base_angle + angle_delta
	position = center + Vector2(cos(target_angle), sin(target_angle)) * target_radius
	clamp_to_bounds()
	return position


func clamp_to_bounds() -> void:
	if not _configured:
		return
	var half_view := get_viewport_rect().size / (2.0 * zoom.x)
	var center := map_bounds.get_center()
	var half_map := map_bounds.size * 0.5
	var allowed := Vector2(
		maxf(0.0, half_map.x - half_view.x),
		maxf(0.0, half_map.y - half_view.y)
	)
	position.x = clampf(position.x, center.x - allowed.x, center.x + allowed.x)
	position.y = clampf(position.y, center.y - allowed.y, center.y + allowed.y)


func screen_to_world(screen_pos: Vector2) -> Vector2:
	return position + (screen_pos - get_viewport_rect().size * 0.5) / zoom.x


func world_to_screen(world_pos: Vector2) -> Vector2:
	return (world_pos - position) * zoom.x + get_viewport_rect().size * 0.5


func _on_viewport_size_changed() -> void:
	enforce_zoom_limits.call_deferred()


func enforce_zoom_limits() -> void:
	## После изменения окна или границ фон не должен оказаться меньше кадра:
	## при необходимости приближаем камеру до эффективного минимума.
	if not _configured:
		return
	var lower := effective_min_zoom()
	if zoom.x < lower:
		zoom = Vector2(lower, lower)
	clamp_to_bounds()
