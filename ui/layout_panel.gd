extends Control
## Панель Layout Manager в духе бокового меню планировщика базы:
## стопка крупных зелёных кнопок, отдельные «Сохранить» и «Отмена», а внизу —
## палитра снятых построек. Вся логика остаётся в LayoutManager и main.gd;
## панель только показывает состояние и отправляет действия.

signal action_requested(action: StringName, payload: Variant)

const BUTTON_HEIGHT := 36.0
const GREEN_BG := Color(0.22, 0.47, 0.12, 0.99)
const GREEN_BORDER := Color(0.56, 0.8, 0.3, 0.95)
const GREEN_TEXT := Color(0.96, 1.0, 0.88, 1.0)
const RED_BG := Color(0.58, 0.12, 0.1, 0.99)
const RED_BORDER := Color(0.94, 0.4, 0.33, 0.95)
const SAVE_BG := Color(0.34, 0.62, 0.12, 1.0)

var side_panel: PanelContainer
var palette_panel: PanelContainer
var _status_label: Label
var _palette_title: Label
var _palette_grid: GridContainer
var _buttons: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_side_panel()
	_build_palette()


func _build_side_panel() -> void:
	side_panel = PanelContainer.new()
	side_panel.name = "LayoutSidePanel"
	side_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.apply_panel(
		side_panel, Color(0.13, 0.16, 0.11, 0.985), Color(0.52, 0.72, 0.28, 0.75),
		15, 2, 14.0, 12.0, 10
	)
	add_child(side_panel)
	UiKit.set_rect(side_panel, -338.0, 18.0, -18.0, 530.0, 1.0, 0.0, 1.0, 0.0)
	var column := UiKit.vbox(5)
	side_panel.add_child(column)
	var title := UiKit.label("LAYOUT MANAGER", UiKit.spaced_font(UiKit.FONT_BOLD, 1), 20, Color(0.91, 0.97, 0.72, 1.0))
	title.name = "LayoutTitle"
	column.add_child(title)
	var subtitle := UiKit.label("Планировка базы · без затрат ресурсов", UiKit.FONT_MEDIUM, 12, UiKit.MUTED_LIGHT)
	column.add_child(subtitle)
	_status_label = UiKit.label("", UiKit.FONT_BODY, 12, Color(0.86, 0.9, 0.8, 1.0))
	_status_label.name = "LayoutStatus"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0.0, 38.0)
	column.add_child(_status_label)
	_add_button(column, &"layout_erase", "LayoutEraseButton", "Стереть: выкл")
	_add_button(column, &"layout_remove_all", "LayoutRemoveAllButton", "Убрать всё")
	_add_button(column, &"layout_move_all", "LayoutMoveAllButton", "Переместить всё")
	_add_button(column, &"layout_walls", "LayoutWallsButton", "Скрыть стены")
	_add_button(column, &"layout_scout", "LayoutScoutButton", "Разведка: выкл")
	_add_button(column, &"layout_photo", "LayoutPhotoButton", "Фоторежим")
	var divider := ColorRect.new()
	divider.color = Color(1.0, 1.0, 1.0, 0.12)
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(divider)
	var save_button := _add_button(column, &"layout_save", "LayoutSaveButton", "Сохранить")
	_style_green(save_button, true)
	var cancel_button := _add_button(column, &"layout_cancel", "LayoutCancelButton", "Отмена")
	UiKit.style_button(
		cancel_button, RED_BG, RED_BORDER, Color(1.0, 0.96, 0.93, 1.0),
		9, 12.0, 6.0, UiKit.FONT_BOLD, 14
	)


func _build_palette() -> void:
	palette_panel = PanelContainer.new()
	palette_panel.name = "LayoutPalette"
	palette_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.apply_panel(
		palette_panel, Color(0.05, 0.075, 0.055, 0.975), Color(0.54, 0.78, 0.3, 0.65),
		14, 1, 12.0, 8.0, 7
	)
	add_child(palette_panel)
	UiKit.set_rect(palette_panel, -390.0, -190.0, 390.0, -18.0, 0.5, 1.0, 0.5, 1.0)
	var column := UiKit.vbox(5)
	palette_panel.add_child(column)
	_palette_title = UiKit.label("", UiKit.FONT_BOLD, 13, UiKit.GOLD_BRIGHT)
	column.add_child(_palette_title)
	_palette_grid = GridContainer.new()
	_palette_grid.columns = 4
	_palette_grid.add_theme_constant_override("h_separation", 6)
	_palette_grid.add_theme_constant_override("v_separation", 4)
	_palette_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_palette_grid)
	palette_panel.visible = false
	visible = false


func _add_button(
	parent: VBoxContainer, action: StringName, node_name: String, text_value: String
) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, BUTTON_HEIGHT)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(_on_side_button_pressed.bind(action))
	parent.add_child(button)
	_style_green(button, false)
	_buttons[action] = button
	return button


func _on_side_button_pressed(action: StringName) -> void:
	action_requested.emit(action, null)


func _on_palette_button_pressed(key: String) -> void:
	action_requested.emit(&"layout_pick", key)


func _style_green(button: Button, bright: bool) -> void:
	UiKit.style_button(
		button,
		SAVE_BG if bright else GREEN_BG,
		GREEN_BORDER,
		GREEN_TEXT, 9, 12.0, 6.0, UiKit.FONT_BOLD, 14
	)


func refresh(info: Dictionary) -> void:
	visible = bool(info.get("active", false))
	side_panel.visible = visible
	if not visible:
		palette_panel.visible = false
		return
	var placed := int(info.get("placed", 0))
	var inventory_total := int(info.get("inventory_count", 0))
	var erase := bool(info.get("erase", false))
	var scout := bool(info.get("scout", false))
	var walls := bool(info.get("walls_visible", true))
	var pickup := int(info.get("pickup_id", -1))
	var place_key := str(info.get("place_key", ""))
	var move_all_active := bool(info.get("move_all_active", false))
	var move_all_anchor := int(info.get("move_all_anchor_id", -1))
	_set_button_text(&"layout_erase", "Стереть: %s" % ("вкл" if erase else "выкл"))
	_set_button_text(&"layout_walls", "Скрыть стены" if walls else "Показать стены")
	_set_button_text(&"layout_scout", "Разведка: %s" % ("вкл" if scout else "выкл"))
	_set_button_text(&"layout_move_all", "Переместить всё")
	(_buttons[&"layout_remove_all"] as Button).disabled = placed <= 0 or scout
	(_buttons[&"layout_move_all"] as Button).disabled = placed <= 0 or scout
	(_buttons[&"layout_erase"] as Button).disabled = scout
	(_buttons[&"layout_erase"] as Button).modulate = Color(1.0, 0.82, 0.48, 1.0) if erase else Color.WHITE
	(_buttons[&"layout_scout"] as Button).modulate = Color(0.68, 0.9, 1.0, 1.0) if scout else Color.WHITE
	(_buttons[&"layout_walls"] as Button).modulate = Color(1.0, 0.82, 0.48, 1.0) if not walls else Color.WHITE
	var status := "Кликните постройку, чтобы перенести её. «Стереть» снимает постройку в палитру."
	if scout:
		status = "Разведка: видны только стены и защита. Выключите разведку, чтобы редактировать."
	elif move_all_active:
		status = (
			"Переместить всё: кликните по опорной постройке."
			if move_all_anchor == -1
			else "Теперь кликните новое место для опорной постройки — вся база сдвинется целиком."
		)
	elif erase:
		status = "Стирание включено: кликните постройку или стену, чтобы снять её в палитру."
	elif pickup != -1:
		status = "Перенос постройки: кликните новое место. ПКМ / Esc — вернуть на прежнее."
	elif place_key != "":
		status = "Размещение из палитры: кликните клетку. ПКМ / Esc — снять выбор."
	elif inventory_total > 0:
		status = "В палитре %d построек. Выберите нужную внизу, затем кликните клетку на карте." % inventory_total
	elif not walls:
		status = "Стены скрыты для обзора; их всё ещё можно ставить и переносить."
	_status_label.text = status
	_refresh_palette(info.get("inventory", []) as Array, place_key, scout, inventory_total)


func _set_button_text(action: StringName, text_value: String) -> void:
	var button: Button = _buttons.get(action)
	if button != null:
		button.text = text_value


func _refresh_palette(groups: Array, place_key: String, scout: bool, inventory_total: int) -> void:
	for child in _palette_grid.get_children():
		# Кнопку могли нажать именно сейчас: её signal ещё выполняется, поэтому
		# сначала убираем узел из сетки, а освобождаем отложенно.
		_palette_grid.remove_child(child)
		child.queue_free()
	palette_panel.visible = inventory_total > 0 and not scout
	if not palette_panel.visible:
		return
	var columns := clampi(groups.size(), 1, 4)
	_palette_grid.columns = columns
	var rows := ceili(float(groups.size()) / float(columns))
	var palette_height := clampf(50.0 + 32.0 * float(rows), 88.0, 172.0)
	UiKit.set_rect(palette_panel, -390.0, -palette_height, 390.0, -18.0, 0.5, 1.0, 0.5, 1.0)
	_palette_title.text = "Палитра: %d — выберите постройку, затем клетку на карте" % inventory_total
	for raw_group in groups:
		var group: Dictionary = raw_group as Dictionary
		var key := str(group.get("key", ""))
		var button := Button.new()
		button.name = "LayoutPalette_%s" % str(group.get("kind", "item"))
		button.text = "%s  ×%d" % [str(group.get("label", key)), int(group.get("count", 0))]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(170.0, 28.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = "Поставить снятую постройку с прежним уровнем и накоплениями"
		var selected := key == place_key
		UiKit.style_button(
			button,
			Color(0.42, 0.31, 0.12, 0.99) if selected else Color(0.25, 0.4, 0.16, 0.96),
			Color(1.0, 0.88, 0.55, 0.95) if selected else Color(0.5, 0.69, 0.3, 0.65),
			Color(1.0, 0.95, 0.78, 1.0), 8, 8.0, 4.0, UiKit.FONT_MEDIUM, 12
		)
		button.pressed.connect(_on_palette_button_pressed.bind(key))
		_palette_grid.add_child(button)
