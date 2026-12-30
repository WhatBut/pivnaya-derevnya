extends PanelContainer
## Компактная карточка постройки: миниатюра её реального вида, название,
## цена, счётчик лимита и отдельная кнопка «i» с описанием.

signal chosen(kind: String)
signal info_requested(kind: String)

const DOT_SCRIPT: Script = preload("res://ui/color_dot.gd")
const PREVIEW_DIR := "res://assets/previews/"

var kind := ""
var _title: Label
var _status_label: Label
var _price_groups: Dictionary = {}
var _info_button: Button
var _normal_style: StyleBoxFlat
var _hover_style: StyleBoxFlat
var _selected_style: StyleBoxFlat
var _hovered := false
var _selected := false
var _available := true


func setup(kind_value: String, balance: Dictionary) -> void:
	kind = kind_value
	name = "Card_%s" % kind
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_minimum_size = Vector2(196.0, 112.0)
	size_flags_horizontal = Control.SIZE_FILL
	size_flags_vertical = Control.SIZE_FILL
	_normal_style = UiKit.make_box(Color(0.075, 0.108, 0.087, 0.96), Color(1, 1, 1, 0.09), 12, 1, 10.0, 8.0)
	_hover_style = UiKit.make_box(Color(0.11, 0.15, 0.12, 0.99), Color(0.906, 0.745, 0.427, 0.55), 12, 1, 10.0, 8.0)
	_selected_style = UiKit.make_box(Color(0.185, 0.15, 0.088, 0.99), Color(0.973, 0.867, 0.639, 0.95), 12, 2, 10.0, 8.0)
	add_theme_stylebox_override("panel", _normal_style)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	gui_input.connect(_on_gui_input)

	var column := UiKit.vbox(4)
	add_child(column)
	var top := UiKit.hbox(8)
	column.add_child(top)

	# Миниатюра — настоящая отрисовка BuildingView, сохранённая в assets/previews.
	var preview_frame := PanelContainer.new()
	preview_frame.name = "PreviewFrame"
	preview_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame.custom_minimum_size = Vector2(60.0, 52.0)
	preview_frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	UiKit.apply_panel(preview_frame, Color(0.82, 0.745, 0.59, 0.98), Color(1.0, 1.0, 1.0, 0.22), 8, 1, 3.0, 3.0)
	top.add_child(preview_frame)
	var preview_texture := TextureRect.new()
	preview_texture.name = "Preview"
	preview_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var preview_path := PREVIEW_DIR + kind + ".png"
	if ResourceLoader.exists(preview_path):
		preview_texture.texture = load(preview_path) as Texture2D
	preview_frame.add_child(preview_texture)

	var right := UiKit.vbox(2)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
	_title = UiKit.label("", UiKit.FONT_TITLE, 20, UiKit.CREAM)
	_title.name = "Title"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	right.add_child(_title)

	var price_row := UiKit.hbox(8)
	price_row.name = "Price"
	price_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_child(price_row)
	for resource_id in ["melnik", "badlight"]:
		var group := UiKit.hbox(4)
		group.name = "Price_%s" % resource_id
		var bullet = DOT_SCRIPT.new()
		bullet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bullet.configure(Color(str(balance["resources"][resource_id]["color"])), 4.2)
		group.add_child(bullet)
		var amount_label := UiKit.label("", UiKit.FONT_BOLD, 15, UiKit.GOLD_BRIGHT)
		group.add_child(amount_label)
		var name_label := UiKit.label(str(UiKit.RESOURCE_GENITIVE.get(resource_id, resource_id)), UiKit.FONT_BODY, 12, UiKit.MUTED_LIGHT)
		group.add_child(name_label)
		price_row.add_child(group)
		_price_groups[resource_id] = {"group": group, "amount": amount_label, "name": name_label}

	var bottom := UiKit.hbox(6)
	column.add_child(bottom)
	_status_label = UiKit.label("", UiKit.FONT_BODY, 12, UiKit.MUTED)
	_status_label.name = "Status"
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bottom.add_child(_status_label)
	_info_button = Button.new()
	_info_button.name = "InfoButton"
	_info_button.text = "i"
	_info_button.tooltip_text = "Описание постройки"
	_info_button.focus_mode = Control.FOCUS_NONE
	_info_button.custom_minimum_size = Vector2(22.0, 22.0)
	_info_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiKit.style_button(
		_info_button, Color(1.0, 1.0, 1.0, 0.07), Color(1.0, 1.0, 1.0, 0.18),
		UiKit.GOLD_BRIGHT, 11, 0.0, 0.0, UiKit.FONT_TITLE_BOLD, 18
	)
	_info_button.pressed.connect(_on_info_pressed)
	bottom.add_child(_info_button)


func refresh(state: VillageState) -> void:
	if kind == "":
		return
	var balance := state.balance
	var brewery_level := state.brewery_level()
	var limit := BuildingRules.limit_at_brewery(balance, kind, brewery_level)
	var allowed_level := BuildingRules.max_level_at_brewery(balance, kind, brewery_level)
	var required := BuildingRules.required_brewery_level(balance, kind, 1)
	_available = limit > 0 and allowed_level >= 1 and (required == 0 or brewery_level >= required)
	var built := state.count_buildings(kind)
	var cost := BuildingRules.build_cost(balance, kind)
	var affordable := state.can_afford(cost)

	_title.text = BuildingRules.display_name(balance, kind, 1)
	_title.add_theme_color_override("font_color", UiKit.CREAM if _available else UiKit.MUTED)
	for resource_id in _price_groups.keys():
		var group_data: Dictionary = _price_groups[resource_id]
		var amount := int(cost.get(resource_id, 0))
		var group: Control = group_data["group"]
		group.visible = amount > 0
		if amount > 0:
			var amount_label: Label = group_data["amount"]
			amount_label.text = VillageState.format_int(amount)
			amount_label.add_theme_color_override(
				"font_color",
				UiKit.GOLD_BRIGHT if affordable else Color(0.94, 0.56, 0.47, 1.0)
			)
	if not _available:
		_status_label.text = ("Откроется на Пивоварне %d" % required) if required > 0 else "Пока недоступно"
		_status_label.add_theme_color_override("font_color", UiKit.MUTED)
	elif built >= limit:
		_status_label.text = "Лимит исчерпан · %d / %d" % [built, limit]
		_status_label.add_theme_color_override("font_color", Color(0.86, 0.62, 0.5, 1.0))
	elif not affordable:
		_status_label.text = "%d / %d · не хватает ресурсов" % [built, limit]
		_status_label.add_theme_color_override("font_color", Color(0.86, 0.64, 0.54, 1.0))
	else:
		_status_label.text = "Построено %d / %d" % [built, limit]
		_status_label.add_theme_color_override("font_color", UiKit.MUTED)
	modulate = Color(1.0, 1.0, 1.0, 1.0) if _available else Color(1.0, 1.0, 1.0, 0.72)
	_update_style()


func set_selected(value: bool) -> void:
	if _selected == value:
		return
	_selected = value
	_update_style()


func _update_style() -> void:
	if _selected:
		add_theme_stylebox_override("panel", _selected_style)
	elif _hovered:
		add_theme_stylebox_override("panel", _hover_style)
	else:
		add_theme_stylebox_override("panel", _normal_style)


func _on_mouse_entered() -> void:
	_hovered = true
	_update_style()


func _on_mouse_exited() -> void:
	_hovered = false
	_update_style()


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			accept_event()
			chosen.emit(kind)


func _on_info_pressed() -> void:
	info_requested.emit(kind)
