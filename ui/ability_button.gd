extends Button
## Кнопка способности с кругом перезарядки (отдельный дочерний Control,
## поэтому круг гарантированно рисуется поверх кнопки и не перехватывает мышь).

const OVERLAY_SCRIPT: Script = preload("res://ui/ability_cooldown_overlay.gd")

var cooldown_left := 0.0
var cooldown_total := 0.0
var ability_ready := true
var armed := false
var _overlay: Control = null


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ensure_overlay()
	_push_overlay()


func _ensure_overlay() -> void:
	if _overlay != null:
		return
	_overlay = OVERLAY_SCRIPT.new()
	_overlay.name = "CooldownOverlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_cooldown_info(left_seconds: float, total_seconds: float, is_ready: bool, is_armed: bool) -> void:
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
	_push_overlay()


func _push_overlay() -> void:
	_ensure_overlay()
	if _overlay != null and _overlay.has_method("set_cooldown"):
		_overlay.call("set_cooldown", cooldown_left, cooldown_total, ability_ready, armed)
