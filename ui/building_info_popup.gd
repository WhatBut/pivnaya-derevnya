extends PanelContainer
## Всплывающее описание постройки, открывается кнопкой «i» на карточке каталога.

signal close_requested

var _header_font: FontVariation
var _title: Label
var _role: Label
var _stats: Label
var _cost_label: Label
var _preview: TextureRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_header_font = UiKit.spaced_font(UiKit.FONT_BOLD, 1)
	UiKit.apply_panel(
		self, Color(0.035, 0.055, 0.043, 0.988), Color(0.906, 0.745, 0.427, 0.42),
		16, 1, 16.0, 10.0, 14
	)
	var column := UiKit.vbox(6)
	add_child(column)
	var header := UiKit.hbox(8)
	column.add_child(header)
	var overline := UiKit.label("ОПИСАНИЕ ПОСТРОЙКИ", _header_font, 11, UiKit.GOLD)
	overline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(overline)
	var close_button := Button.new()
	close_button.text = "×"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(24.0, 22.0)
	UiKit.style_button(
		close_button, Color(1.0, 1.0, 1.0, 0.045), Color(1.0, 1.0, 1.0, 0.1),
		UiKit.MUTED_LIGHT, 6, 4.0, 0.0, UiKit.FONT_TITLE_BOLD, 18
	)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close_button)

	var body := UiKit.hbox(14)
	column.add_child(body)
	var preview_frame := PanelContainer.new()
	preview_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame.custom_minimum_size = Vector2(104.0, 92.0)
	preview_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	UiKit.apply_panel(preview_frame, Color(0.82, 0.745, 0.59, 0.98), Color(1.0, 1.0, 1.0, 0.22), 10, 1, 4.0, 4.0)
	body.add_child(preview_frame)
	_preview = TextureRect.new()
	_preview.name = "Preview"
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_frame.add_child(_preview)

	var info := UiKit.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(info)
	_title = UiKit.label("", UiKit.FONT_TITLE, 27, UiKit.GOLD_BRIGHT)
	_title.name = "Title"
	info.add_child(_title)
	_role = UiKit.label("", UiKit.FONT_MEDIUM, 15, UiKit.CREAM)
	_role.name = "Role"
	info.add_child(_role)
	_stats = UiKit.label("", UiKit.FONT_BODY, 14, UiKit.MUTED_LIGHT)
	_stats.name = "Stats"
	_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_stats.add_theme_constant_override("line_spacing", 2)
	info.add_child(_stats)
	_cost_label = UiKit.label("", UiKit.FONT_MEDIUM, 14, UiKit.GOLD_BRIGHT)
	_cost_label.name = "Cost"
	_cost_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cost_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	info.add_child(_cost_label)
	visible = false


func show_for(state: VillageState, kind: String) -> void:
	var balance := state.balance
	_title.text = BuildingRules.display_name(balance, kind, 1)
	_role.text = BuildingTexts.role(kind)
	_stats.text = BuildingTexts.describe_level(balance, kind, 1)
	var footprint_size := BuildingRules.footprint(balance, kind)
	var brewery_level := state.brewery_level()
	var limit := BuildingRules.limit_at_brewery(balance, kind, brewery_level)
	var required := BuildingRules.required_brewery_level(balance, kind, 1)
	var max_level := BuildingRules.max_level_at_brewery(balance, kind, brewery_level)
	var cost := BuildingRules.build_cost(balance, kind)
	var parts: Array[String] = []
	parts.append("Цена: %s" % UiKit.cost_string(state, cost))
	parts.append("Размер: %d × %d" % [footprint_size.x, footprint_size.y])
	if required > brewery_level:
		parts.append("Откроется на Пивоварне %d" % required)
	else:
		parts.append("Лимит: %d, построено %d" % [limit, state.count_buildings(kind)])
		parts.append("Доступные уровни: до %d" % max_level)
	_cost_label.text = "  ·  ".join(parts)
	var preview_path := "res://assets/previews/%s.png" % kind
	_preview.texture = load(preview_path) as Texture2D if ResourceLoader.exists(preview_path) else null
	visible = true
