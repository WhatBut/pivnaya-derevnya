class_name UiKit
extends RefCounted
## Общие шрифты, цвета и небольшие фабрики элементов интерфейса.

const FONT_TITLE: Font = preload("res://assets/fonts/CormorantGaramond-SemiBold.ttf")
const FONT_TITLE_BOLD: Font = preload("res://assets/fonts/CormorantGaramond-Bold.ttf")
const FONT_BODY: Font = preload("res://assets/fonts/AlegreyaSans-Regular.ttf")
const FONT_MEDIUM: Font = preload("res://assets/fonts/AlegreyaSans-Medium.ttf")
const FONT_BOLD: Font = preload("res://assets/fonts/AlegreyaSans-Bold.ttf")

const GOLD := Color(0.906, 0.745, 0.427, 1.0)
const GOLD_BRIGHT := Color(0.973, 0.867, 0.639, 1.0)
const CREAM := Color(0.953, 0.910, 0.824, 1.0)
const MUTED := Color(0.722, 0.682, 0.6, 1.0)
const MUTED_LIGHT := Color(0.831, 0.788, 0.694, 1.0)
const PANEL := Color(0.047, 0.073, 0.059, 0.94)
const PANEL_SOLID := Color(0.055, 0.084, 0.067, 0.985)
const TERRACOTTA := Color(0.776, 0.42, 0.286, 1.0)
const ERROR := Color(0.94, 0.52, 0.43, 1.0)
const SUCCESS := Color(0.72, 0.87, 0.56, 1.0)
const INFO := Color(0.76, 0.85, 0.9, 1.0)

const RESOURCE_GENITIVE := {
	"melnik": "Мельника",
	"badlight": "Бадлайта",
}


static func label(text_value: String, font: Font, font_size: int, color: Color) -> Label:
	var new_label := Label.new()
	new_label.text = text_value
	new_label.add_theme_font_override("font", font)
	new_label.add_theme_font_size_override("font_size", font_size)
	new_label.add_theme_color_override("font_color", color)
	new_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	new_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return new_label


static func spaced_font(base: Font = FONT_BOLD, spacing: int = 1) -> FontVariation:
	var varied := FontVariation.new()
	varied.base_font = base
	varied.spacing_glyph = spacing
	return varied


static func hbox(separation: int = 8) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


static func vbox(separation: int = 8) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	return box


static func gap(width: float, height: float = 0.0) -> Control:
	var gap_control := Control.new()
	gap_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap_control.custom_minimum_size = Vector2(width, height)
	return gap_control


static func make_box(
	bg: Color,
	border: Color,
	radius: int = 12,
	border_width: int = 1,
	pad_x: float = 14.0,
	pad_y: float = 10.0,
	shadow_size: int = 0
) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	box.anti_aliasing = true
	if shadow_size > 0:
		box.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
		box.shadow_size = shadow_size
		box.shadow_offset = Vector2(0.0, 4.0)
	return box


static func apply_panel(
	panel: PanelContainer,
	bg: Color,
	border: Color,
	radius: int = 12,
	border_width: int = 1,
	pad_x: float = 14.0,
	pad_y: float = 10.0,
	shadow_size: int = 0
) -> void:
	panel.add_theme_stylebox_override("panel", make_box(bg, border, radius, border_width, pad_x, pad_y, shadow_size))


static func set_rect(
	control: Control,
	left: float,
	top: float,
	right: float,
	bottom: float,
	anchor_left: float = 0.0,
	anchor_top: float = 0.0,
	anchor_right: float = 0.0,
	anchor_bottom: float = 0.0
) -> void:
	control.anchor_left = anchor_left
	control.anchor_top = anchor_top
	control.anchor_right = anchor_right
	control.anchor_bottom = anchor_bottom
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom


static func style_button(
	button: Button,
	bg: Color,
	border: Color,
	text_color: Color,
	radius: int = 10,
	pad_x: float = 16.0,
	pad_y: float = 8.0,
	font: Font = FONT_BOLD,
	font_size: int = 15
) -> void:
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color.lightened(0.12))
	button.add_theme_color_override("font_pressed_color", text_color.darkened(0.08))
	button.add_theme_color_override("font_disabled_color", Color(text_color.r, text_color.g, text_color.b, 0.42))
	button.add_theme_color_override("font_focus_color", text_color)
	button.add_theme_stylebox_override("normal", make_box(bg, border, radius, 1, pad_x, pad_y))
	button.add_theme_stylebox_override("hover", make_box(bg.lightened(0.09), border.lightened(0.18), radius, 1, pad_x, pad_y))
	button.add_theme_stylebox_override("pressed", make_box(bg.darkened(0.06), border, radius, 1, pad_x, pad_y))
	button.add_theme_stylebox_override(
		"disabled",
		make_box(
			Color(bg.r, bg.g, bg.b, bg.a * 0.45),
			Color(border.r, border.g, border.b, border.a * 0.35),
			radius, 1, pad_x, pad_y
		)
	)
	var focus_box := StyleBoxFlat.new()
	focus_box.bg_color = Color(1.0, 1.0, 1.0, 0.02)
	focus_box.border_color = Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.75)
	focus_box.set_border_width_all(2)
	focus_box.set_corner_radius_all(radius)
	button.add_theme_stylebox_override("focus", focus_box)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func cost_string(state: VillageState, cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource_id in VillageState.RESOURCE_IDS:
		var amount := int(cost.get(resource_id, 0))
		if amount > 0:
			parts.append("%s %s" % [VillageState.format_int(amount), str(RESOURCE_GENITIVE.get(resource_id, resource_id))])
	return " · ".join(parts) if not parts.is_empty() else "бесплатно"


static func format_int(value: int) -> String:
	return VillageState.format_int(value)
