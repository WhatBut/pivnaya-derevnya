extends CanvasLayer
## Компактный HUD деревни этапа 2 (редизайн по замечаниям):
## — никакой широкой верхней полосы: только две небольшие плашки ресурсов;
## — профиль игрока в левом верхнем углу, в нём вся дополнительная информация;
## — компактный каталог с миниатюрами, отдельной кнопкой «i» и окном описания;
## — компактная карточка клетки внизу слева и небольшая панель действий.

signal action_requested(action: StringName, payload: Variant)

const COIN_SCRIPT: Script = preload("res://ui/resource_coin.gd")
const CAPACITY_BAR_SCRIPT: Script = preload("res://ui/capacity_bar.gd")
const BUILD_CATALOGUE_SCRIPT: Script = preload("res://ui/build_catalogue.gd")
const INSPECTOR_SCRIPT: Script = preload("res://ui/building_inspector.gd")
const INFO_POPUP_SCRIPT: Script = preload("res://ui/building_info_popup.gd")
const ARMY_PANEL_SCRIPT: Script = preload("res://ui/army_panel.gd")
const REFERENCE_VILLAGE_SCRIPT: Script = preload("res://bot/reference_village.gd")
const LAYOUT_PANEL_SCRIPT: Script = preload("res://ui/layout_panel.gd")

const BOTTOM_MARGIN := 14.0
const ACTION_HEIGHT := 50.0
const CATALOGUE_HEIGHT := 176.0
const CATALOGUE_WIDTH := 1080.0
const CATALOGUE_BOTTOM_OFFSET := BOTTOM_MARGIN + ACTION_HEIGHT + 8.0
const MATCH_DIFFICULTY_LABELS := {"easy": "Лёгкий", "medium": "Средний", "hard": "Сложный"}

var coord_label: Label
var zone_label: Label
var selected_label: Label
var zoom_label: Label
var catalogue: PanelContainer
var inspector: PanelContainer
var info_popup: PanelContainer
var profile_button: Button
var profile_panel: PanelContainer
var army_panel: PanelContainer

var _root: Control
var _spaced_header: FontVariation
var _ui_panels: Array[PanelContainer] = []
var _profile_ui_panels: Array[Control] = []
var _hover_cell := GridMath.INVALID_CELL
var _hover_zone := ""
var _selected_cell := GridMath.INVALID_CELL
var _selected_zone := ""
var _selected_building_text := ""

var _resource_value_labels: Dictionary = {}
var _resource_cap_labels: Dictionary = {}
var _resource_bars: Dictionary = {}
var _profile_amount_labels: Dictionary = {}
var _profile_stats_values: Label
var _build_button: Button
var _army_button: Button
var _battle_button: Button
var _match_button: Button
var _match_setup_backdrop: ColorRect
var _match_setup_panel: PanelContainer
var _match_setup_difficulty_buttons: Dictionary = {}
var _match_setup_opponent_buttons: Dictionary = {}
var _match_setup_note: Label
var _match_setup_start_button: Button
var _match_difficulty := "medium"
var _match_opponent := "medium"
var _network_button: Button
var _network_backdrop: ColorRect
var _network_panel: PanelContainer
var _network_host_button: Button
var _network_join_button: Button
var _network_ip_edit: LineEdit
var _network_port_edit: LineEdit
var _network_status_label: Label
var _network_addresses_label: Label
var _network_start_button: Button
var _network_leave_button: Button
var _network_close_button: Button
var _network_controls_active := false
var _network_state_cache: Dictionary = {}
var _network_button_active := false
var _plaza_circle_button: Button
var _plaza_circle_enabled := true
var _layout_button: Button
var layout_panel: Control
var _layout_photo_exit_button: Button
var _layout_active := false
var _layout_photo_mode := false
## Кнопки вне PanelContainer'ов, которые тоже перехватывают мышь над картой.
var _extra_ui_controls: Array[Control] = []
var _hints_primary: Label
var _hints_mode := "normal"
var _info_panel: PanelContainer
var _hints_panel: PanelContainer
var _action_bar: PanelContainer
var _resources_row: HBoxContainer
var _message_panel: PanelContainer
var _message_label: Label
var _message_serial := 0
var _catalogue_open := false
var _profile_open := false
var _inspector_elapsed := 0.0
var _cached_resources: Dictionary = {}
var _cached_stats_text := ""
var _cached_profile_button_text := ""


func _ready() -> void:
	layer = 10
	_spaced_header = UiKit.spaced_font(UiKit.FONT_BOLD, 1)
	_build_ui()
	_build_layout_controls()


# ----------------------------------------------------------------------------
# Сборка интерфейса
# ----------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "HudRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_profile()
	_build_resource_pills()
	_build_plaza_toggle()
	_build_info_card()
	_build_hints()
	_build_action_bar()
	_build_catalogue()
	_build_inspector()
	_build_info_popup()
	_build_army_panel()
	_build_message()
	_build_match_setup()
	_build_network_panel()
	set_hints_mode("normal")


func _register_panel(panel: PanelContainer) -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui_panels.append(panel)


func _build_profile() -> void:
	profile_button = Button.new()
	profile_button.name = "ProfileButton"
	profile_button.text = "Пивовар  ·  ур. 1"
	profile_button.focus_mode = Control.FOCUS_NONE
	profile_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# Небольшой аватар из оригинальной иконки проекта (уменьшаем до 34 px).
	var avatar_source := load("res://assets/branding/icon.svg") as Texture2D
	if avatar_source != null:
		var avatar_image := avatar_source.get_image()
		avatar_image.resize(34, 34, Image.INTERPOLATE_LANCZOS)
		profile_button.icon = ImageTexture.create_from_image(avatar_image)
	profile_button.expand_icon = false
	_style_profile_button(false)
	_root.add_child(profile_button)
	UiKit.set_rect(profile_button, 18.0, 14.0, 18.0 + 206.0, 14.0 + 46.0)
	profile_button.pressed.connect(_toggle_profile)
	_profile_ui_panels.append(profile_button)

	profile_panel = PanelContainer.new()
	profile_panel.name = "ProfilePanel"
	profile_panel.visible = false
	UiKit.apply_panel(
		profile_panel, Color(0.035, 0.055, 0.043, 0.985), Color(0.906, 0.745, 0.427, 0.38),
		16, 1, 16.0, 11.0, 14
	)
	_root.add_child(profile_panel)
	UiKit.set_rect(profile_panel, 18.0, 66.0, 18.0 + 402.0, 66.0 + 404.0)
	_register_panel(profile_panel)
	_ui_panels.erase(profile_panel)
	_profile_ui_panels.append(profile_panel)

	var column := UiKit.vbox(4)
	profile_panel.add_child(column)
	var header := UiKit.hbox(6)
	column.add_child(header)
	var overline := UiKit.label("ПРОФИЛЬ ИГРОКА", _spaced_header, 11, UiKit.GOLD)
	overline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(overline)
	var close_button := Button.new()
	close_button.name = "CloseProfile"
	close_button.text = "×"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(24.0, 22.0)
	UiKit.style_button(
		close_button, Color(1.0, 1.0, 1.0, 0.045), Color(1.0, 1.0, 1.0, 0.1),
		UiKit.MUTED_LIGHT, 6, 4.0, 0.0, UiKit.FONT_TITLE_BOLD, 18
	)
	close_button.pressed.connect(_close_profile)
	header.add_child(close_button)

	column.add_child(UiKit.label("Пивовар", UiKit.FONT_TITLE, 29, UiKit.GOLD_BRIGHT))
	column.add_child(UiKit.label("Хозяин Пивной деревни", UiKit.FONT_BODY, 13, UiKit.MUTED))
	column.add_child(_divider())

	var stats_row := UiKit.hbox(8)
	column.add_child(stats_row)
	var stats_names := UiKit.label("Пивоварня\nПостроек\nСтены", UiKit.FONT_BODY, 14, UiKit.MUTED_LIGHT)
	stats_names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_names.add_theme_constant_override("line_spacing", 3)
	stats_row.add_child(stats_names)
	_profile_stats_values = UiKit.label("ур. 1\n1\n0 / 30", UiKit.FONT_MEDIUM, 14, UiKit.CREAM)
	_profile_stats_values.name = "ProfileStatsValues"
	_profile_stats_values.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_profile_stats_values.add_theme_constant_override("line_spacing", 3)
	stats_row.add_child(_profile_stats_values)

	var resources_cfg: Dictionary = GameData.balance.get("resources", {}) as Dictionary
	for resource_id in ["melnik", "badlight"]:
		var cfg: Dictionary = resources_cfg.get(resource_id, {}) as Dictionary
		var row := UiKit.hbox(6)
		column.add_child(row)
		var name_label := UiKit.label(str(cfg.get("label", resource_id)), UiKit.FONT_BODY, 14, UiKit.MUTED_LIGHT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var amount_label := UiKit.label("", UiKit.FONT_MEDIUM, 14, UiKit.CREAM)
		row.add_child(amount_label)
		_profile_amount_labels[resource_id] = amount_label
		var cap_label := UiKit.label("/ 0", UiKit.FONT_BODY, 13, UiKit.MUTED)
		row.add_child(cap_label)
		_resource_cap_labels[resource_id] = cap_label
		var bar = CAPACITY_BAR_SCRIPT.new()
		bar.configure(Color(str(cfg.get("color", "#ffffff"))))
		column.add_child(bar)
		_resource_bars[resource_id] = bar

	column.add_child(_divider())
	var zoom_row := UiKit.hbox(6)
	column.add_child(zoom_row)
	var zoom_caption := UiKit.label("Масштаб", UiKit.FONT_BODY, 14, UiKit.MUTED_LIGHT)
	zoom_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_row.add_child(zoom_caption)
	zoom_label = UiKit.label("0,62×", UiKit.FONT_TITLE, 24, UiKit.GOLD_BRIGHT)
	zoom_row.add_child(zoom_label)

	column.add_child(UiKit.label("КАРТА И УПРАВЛЕНИЕ", _spaced_header, 11, UiKit.GOLD))
	var help_label := UiKit.label(
		"Поле 70 × 70. Центральная зона 60 × 60 — строительство. Высадка — в любую свободную клетку не ближе 4 клеток к зданиям и стенам.\n" +
		"WASD / стрелки — камера · колесо — масштаб\n" +
		"Q / E или СКМ-перетаскивание — круговой обзор вокруг центра деревни\n" +
		"Перетаскивание мышью — сдвиг карты\n" +
		"ЛКМ — выбрать / поставить · ПКМ или Esc — отмена\n" +
		"Скважины добывают сами · клик — забрать излишек\n" +
		"P — временно добавить 500 Мельника и 500 Бадлайта",
		UiKit.FONT_BODY, 13, UiKit.MUTED_LIGHT
	)
	help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	help_label.add_theme_constant_override("line_spacing", 1)
	column.add_child(help_label)


func _divider() -> ColorRect:
	var divider := ColorRect.new()
	divider.color = Color(0.95, 0.87, 0.7, 0.14)
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider


func _style_profile_button(active: bool) -> void:
	UiKit.style_button(
		profile_button, Color(0.04, 0.062, 0.05, 0.94),
		Color(0.906, 0.745, 0.427, 0.62 if active else 0.34),
		UiKit.CREAM, 23, 13.0, 5.0, UiKit.FONT_MEDIUM, 16
	)
	profile_button.add_theme_color_override("icon_normal_color", Color.WHITE)


func _toggle_profile() -> void:
	if _profile_open:
		_close_profile()
		return
	_close_info_popup()
	_close_army_panel()
	_set_profile_open(true)


func _set_profile_open(open: bool) -> void:
	_profile_open = open
	profile_panel.visible = open
	_style_profile_button(open)


func _close_profile() -> void:
	if _profile_open:
		_set_profile_open(false)


func _build_resource_pills() -> void:
	_resources_row = UiKit.hbox(8)
	_resources_row.alignment = BoxContainer.ALIGNMENT_END
	_root.add_child(_resources_row)
	UiKit.set_rect(_resources_row, -400.0, 15.0, -18.0, 55.0, 1.0, 0.0, 1.0, 0.0)
	var resources_cfg: Dictionary = GameData.balance.get("resources", {}) as Dictionary
	for resource_id in ["melnik", "badlight"]:
		var cfg: Dictionary = resources_cfg.get(resource_id, {}) as Dictionary
		var chip := PanelContainer.new()
		chip.name = "Pill_%s" % resource_id
		UiKit.apply_panel(
			chip, Color(0.04, 0.062, 0.05, 0.93), Color(0.906, 0.745, 0.427, 0.24),
			20, 1, 12.0, 4.0, 6
		)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_register_panel(chip)
		_resources_row.add_child(chip)
		var row := UiKit.hbox(7)
		chip.add_child(row)
		var coin = COIN_SCRIPT.new()
		coin.custom_minimum_size = Vector2(22.0, 22.0)
		coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		coin.configure(Color(str(cfg.get("color", "#ffffff"))), resource_id == "badlight")
		row.add_child(coin)
		var name_label := UiKit.label(str(cfg.get("label", resource_id)), UiKit.FONT_MEDIUM, 15, UiKit.CREAM)
		row.add_child(name_label)
		var value_label := UiKit.label("0", UiKit.FONT_BOLD, 16, UiKit.GOLD_BRIGHT)
		row.add_child(value_label)
		_resource_value_labels[resource_id] = value_label


func _build_info_card() -> void:
	_info_panel = PanelContainer.new()
	_info_panel.name = "CellInfo"
	UiKit.apply_panel(_info_panel, Color(0.047, 0.071, 0.057, 0.94), Color(0.906, 0.745, 0.427, 0.22), 12, 1, 13.0, 5.0, 7)
	_root.add_child(_info_panel)
	UiKit.set_rect(_info_panel, 18.0, -BOTTOM_MARGIN - 62.0, 18.0 + 336.0, -BOTTOM_MARGIN, 0.0, 1.0, 0.0, 1.0)
	_register_panel(_info_panel)
	var column := UiKit.vbox(-2)
	_info_panel.add_child(column)
	var value_row := UiKit.hbox(8)
	column.add_child(value_row)
	coord_label = UiKit.label("—", UiKit.FONT_TITLE, 24, UiKit.GOLD_BRIGHT)
	coord_label.name = "CoordValue"
	coord_label.custom_minimum_size = Vector2(72.0, 0.0)
	value_row.add_child(coord_label)
	zone_label = UiKit.label("наведите курсор на карту", UiKit.FONT_MEDIUM, 13, UiKit.MUTED_LIGHT)
	zone_label.name = "ZoneValue"
	zone_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_row.add_child(zone_label)
	selected_label = UiKit.label("Выбрано: —", UiKit.FONT_BODY, 13, UiKit.MUTED)
	selected_label.name = "SelectedValue"
	column.add_child(selected_label)


func _build_hints() -> void:
	_hints_panel = PanelContainer.new()
	_hints_panel.name = "ModeHint"
	_hints_panel.visible = false
	UiKit.apply_panel(_hints_panel, Color(0.04, 0.062, 0.05, 0.95), Color(0.906, 0.745, 0.427, 0.34), 13, 1, 14.0, 5.0, 6)
	_root.add_child(_hints_panel)
	UiKit.set_rect(_hints_panel, -190.0, -CATALOGUE_BOTTOM_OFFSET - 36.0, 190.0, -CATALOGUE_BOTTOM_OFFSET, 0.5, 1.0, 0.5, 1.0)
	_register_panel(_hints_panel)
	_hints_primary = UiKit.label("", UiKit.FONT_MEDIUM, 13, UiKit.CREAM)
	_hints_primary.name = "HintsPrimary"
	_hints_primary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hints_panel.add_child(_hints_primary)


func _update_hints_visibility() -> void:
	_hints_panel.visible = _hints_mode != "normal" and not _catalogue_open


func _build_action_bar() -> void:
	_action_bar = PanelContainer.new()
	_action_bar.name = "ActionBar"
	UiKit.apply_panel(_action_bar, Color(0.04, 0.062, 0.05, 0.96), Color(0.906, 0.745, 0.427, 0.26), 14, 1, 7.0, 6.0, 8)
	_root.add_child(_action_bar)
	# Пять кнопок в одном ряду: «Строить», «Армия», «В бой» (тренировка), «Матч», «Сеть».
	UiKit.set_rect(_action_bar, -260.0, -BOTTOM_MARGIN - ACTION_HEIGHT, 260.0, -BOTTOM_MARGIN, 0.5, 1.0, 0.5, 1.0)
	_register_panel(_action_bar)
	var row := UiKit.hbox(4)
	_action_bar.add_child(row)

	_build_button = Button.new()
	_build_button.name = "BuildButton"
	_build_button.text = "Строить"
	_build_button.focus_mode = Control.FOCUS_NONE
	_build_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_button.custom_minimum_size = Vector2(104.0, 38.0)
	_build_button.pressed.connect(_on_build_button_pressed)
	row.add_child(_build_button)
	_style_build_button(false)

	_army_button = Button.new()
	_army_button.name = "ArmyButton"
	_army_button.text = "Армия"
	_army_button.focus_mode = Control.FOCUS_NONE
	_army_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_army_button.custom_minimum_size = Vector2(96.0, 38.0)
	_army_button.tooltip_text = "Найм воинов и состав армии."
	_army_button.pressed.connect(_on_army_button_pressed)
	_style_army_button(false)
	row.add_child(_army_button)

	_battle_button = Button.new()
	_battle_button.name = "BattleButton"
	_battle_button.text = "В бой"
	_battle_button.focus_mode = Control.FOCUS_NONE
	_battle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_button.custom_minimum_size = Vector2(96.0, 38.0)
	_battle_button.tooltip_text = "Тренировочный бой с высадкой воинов."
	_battle_button.pressed.connect(_on_battle_button_pressed)
	_style_battle_button()
	row.add_child(_battle_button)

	_match_button = Button.new()
	_match_button.name = "MatchButton"
	_match_button.text = "Матч"
	_match_button.focus_mode = Control.FOCUS_NONE
	_match_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_button.custom_minimum_size = Vector2(96.0, 38.0)
	_match_button.tooltip_text = "Матч из двух раундов: подготовка, бой 180 секунд, звёзды и награды."
	_match_button.pressed.connect(_on_match_button_pressed)
	_style_match_button()
	row.add_child(_match_button)

	_network_button = Button.new()
	_network_button.name = "NetworkButton"
	_network_button.text = "Сеть"
	_network_button.focus_mode = Control.FOCUS_NONE
	_network_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_network_button.custom_minimum_size = Vector2(96.0, 38.0)
	_network_button.tooltip_text = "Матч по локальной сети: создать игру или подключиться по IP."
	_network_button.pressed.connect(_on_network_button_pressed)
	_style_network_button(false)
	row.add_child(_network_button)


func _build_plaza_toggle() -> void:
	## Небольшая кнопка под плашками ресурсов: включает и выключает круглую
	## площадь в центре деревни. Авеню, дорожки и декор остаются на месте.
	_plaza_circle_button = Button.new()
	_plaza_circle_button.name = "PlazaCircleButton"
	_plaza_circle_button.focus_mode = Control.FOCUS_NONE
	_plaza_circle_button.tooltip_text = "Показать или скрыть круглую площадь в центре деревни."
	_root.add_child(_plaza_circle_button)
	UiKit.set_rect(_plaza_circle_button, -226.0, 64.0, -18.0, 100.0, 1.0, 0.0, 1.0, 0.0)
	_plaza_circle_button.pressed.connect(_on_plaza_circle_pressed)
	_extra_ui_controls.append(_plaza_circle_button)
	set_plaza_circle_enabled(GameData.plaza_circle_enabled)


func set_plaza_circle_enabled(enabled: bool) -> void:
	_plaza_circle_enabled = enabled
	if _plaza_circle_button == null:
		return
	_plaza_circle_button.text = "Круг площади: вкл" if enabled else "Круг площади: выкл"
	UiKit.style_button(
		_plaza_circle_button,
		Color(0.04, 0.062, 0.05, 0.94) if enabled else Color(0.07, 0.07, 0.065, 0.9),
		Color(0.906, 0.745, 0.427, 0.55 if enabled else 0.25),
		UiKit.CREAM if enabled else Color(0.72, 0.68, 0.6, 0.9),
		12, 12.0, 4.0, UiKit.FONT_MEDIUM, 14
	)


func _on_plaza_circle_pressed() -> void:
	_close_profile()
	_close_info_popup()
	action_requested.emit(&"toggle_plaza_circle", null)


func _build_layout_controls() -> void:
	## Маленькая отдельная кнопка Layout под переключателем площади. Сама
	## панель живёт в отдельном control-скрипте и перехватывает мышь через
	## _extra_ui_controls, поэтому клики по ней не проваливаются в карту.
	_layout_button = Button.new()
	_layout_button.name = "LayoutButton"
	_layout_button.text = "Layout"
	_layout_button.focus_mode = Control.FOCUS_NONE
	_layout_button.tooltip_text = "Открыть Layout Manager — планировку базы без затрат ресурсов."
	_root.add_child(_layout_button)
	UiKit.set_rect(_layout_button, -124.0, 106.0, -18.0, 140.0, 1.0, 0.0, 1.0, 0.0)
	UiKit.style_button(
		_layout_button, Color(0.09, 0.17, 0.095, 0.97), Color(0.55, 0.78, 0.3, 0.8),
		Color(0.9, 0.98, 0.82, 1.0), 11, 10.0, 4.0, UiKit.FONT_BOLD, 14
	)
	_layout_button.pressed.connect(_on_layout_button_pressed)
	_extra_ui_controls.append(_layout_button)

	layout_panel = LAYOUT_PANEL_SCRIPT.new()
	layout_panel.name = "LayoutPanel"
	_root.add_child(layout_panel)
	layout_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout_panel.action_requested.connect(_on_layout_panel_action)
	_extra_ui_controls.append(layout_panel.side_panel)
	_extra_ui_controls.append(layout_panel.palette_panel)

	_layout_photo_exit_button = Button.new()
	_layout_photo_exit_button.name = "LayoutPhotoExitButton"
	_layout_photo_exit_button.text = "Выйти из фоторежима (Esc)"
	_layout_photo_exit_button.focus_mode = Control.FOCUS_NONE
	_layout_photo_exit_button.visible = false
	_layout_photo_exit_button.tooltip_text = "Вернуть интерфейс Layout Manager."
	add_child(_layout_photo_exit_button)
	UiKit.set_rect(_layout_photo_exit_button, 18.0, 14.0, 272.0, 50.0, 0.0, 0.0, 0.0, 0.0)
	UiKit.style_button(
		_layout_photo_exit_button, Color(0.09, 0.17, 0.095, 0.97), Color(0.55, 0.78, 0.3, 0.8),
		Color(0.9, 0.98, 0.82, 1.0), 11, 12.0, 5.0, UiKit.FONT_BOLD, 14
	)
	_layout_photo_exit_button.pressed.connect(_on_layout_photo_exit_pressed)
	_extra_ui_controls.append(_layout_photo_exit_button)


func _on_layout_button_pressed() -> void:
	if _layout_active:
		return
	_close_profile()
	_close_info_popup()
	_close_army_panel()
	action_requested.emit(&"toggle_layout", null)


func _on_layout_panel_action(action: StringName, payload: Variant) -> void:
	action_requested.emit(action, payload)


func _on_layout_photo_exit_pressed() -> void:
	action_requested.emit(&"layout_photo_exit", null)


func set_layout_mode(active: bool, info: Dictionary = {}) -> void:
	_layout_active = active
	if active:
		_close_profile()
		_close_info_popup()
		_close_army_panel()
		if catalogue.visible:
			set_catalogue_open(false)
	if not active:
		_layout_photo_mode = false
		_root.visible = true
		_layout_photo_exit_button.visible = false
	profile_button.visible = not active
	_resources_row.visible = not active
	_action_bar.visible = not active
	_plaza_circle_button.visible = not active
	_info_panel.visible = not active and not catalogue.visible
	_hints_panel.visible = false if active else _hints_mode != "normal" and not _catalogue_open
	_layout_button.visible = not active
	layout_panel.call("refresh", info)
	if not active:
		_layout_photo_exit_button.visible = false
		_root.visible = true


func refresh_layout(info: Dictionary) -> void:
	if layout_panel != null:
		layout_panel.call("refresh", info)


func set_layout_photo_mode(enabled: bool) -> void:
	_layout_photo_mode = enabled
	_root.visible = not enabled
	_layout_photo_exit_button.visible = enabled and _layout_active


func _on_build_button_pressed() -> void:
	_close_profile()
	_close_info_popup()
	_close_army_panel()
	action_requested.emit(&"toggle_build", null)


func _on_army_button_pressed() -> void:
	_close_profile()
	_close_info_popup()
	action_requested.emit(&"toggle_army", null)


func _on_battle_button_pressed() -> void:
	_close_profile()
	_close_info_popup()
	action_requested.emit(&"start_battle", null)


func _on_match_button_pressed() -> void:
	_close_profile()
	_close_info_popup()
	_close_army_panel()
	_open_match_setup()


func _style_army_button(active: bool) -> void:
	if active:
		UiKit.style_button(
			_army_button, Color(0.5, 0.355, 0.155, 0.99), Color(1.0, 0.9, 0.68, 0.95),
			Color(1.0, 0.95, 0.82, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 16
		)
	else:
		UiKit.style_button(
			_army_button, Color(0.085, 0.12, 0.095, 0.97), Color(0.906, 0.745, 0.427, 0.4),
			UiKit.CREAM, 10, 14.0, 6.0, UiKit.FONT_MEDIUM, 16
		)


func _style_battle_button() -> void:
	UiKit.style_button(
		_battle_button, Color(0.28, 0.17, 0.1, 0.98), Color(0.906, 0.745, 0.427, 0.62),
		UiKit.GOLD_BRIGHT, 10, 14.0, 6.0, UiKit.FONT_BOLD, 16
	)


func _style_match_button() -> void:
	UiKit.style_button(
		_match_button, Color(0.1, 0.24, 0.18, 0.98), Color(0.54, 0.82, 0.62, 0.65),
		Color(0.92, 1.0, 0.9, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 16
	)


func _style_network_button(active: bool) -> void:
	if active:
		UiKit.style_button(
			_network_button, Color(0.23, 0.31, 0.42, 0.99), Color(0.62, 0.8, 1.0, 0.95),
			Color(0.94, 0.98, 1.0, 1.0), 10, 10.0, 6.0, UiKit.FONT_BOLD, 15
		)
	else:
		UiKit.style_button(
			_network_button, Color(0.09, 0.15, 0.2, 0.98), Color(0.48, 0.68, 0.9, 0.55),
			Color(0.9, 0.96, 1.0, 1.0), 10, 10.0, 6.0, UiKit.FONT_BOLD, 15
		)


func _style_build_button(active: bool) -> void:
	if active:
		UiKit.style_button(
			_build_button, Color(0.5, 0.355, 0.155, 0.99), Color(1.0, 0.9, 0.68, 0.95),
			Color(1.0, 0.95, 0.82, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 16
		)
	else:
		UiKit.style_button(
			_build_button, Color(0.39, 0.28, 0.12, 0.98), Color(0.94, 0.82, 0.58, 0.76),
			Color(1.0, 0.94, 0.8, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 16
		)


func _style_locked_button(button: Button) -> void:
	UiKit.style_button(
		button, Color(1.0, 1.0, 1.0, 0.045), Color(1.0, 1.0, 1.0, 0.085),
		UiKit.MUTED_LIGHT, 10, 12.0, 6.0, UiKit.FONT_MEDIUM, 15
	)
	button.add_theme_color_override("font_disabled_color", Color(0.62, 0.59, 0.52, 0.9))


func _build_catalogue() -> void:
	catalogue = BUILD_CATALOGUE_SCRIPT.new()
	catalogue.name = "BuildCatalogue"
	catalogue.visible = false
	_root.add_child(catalogue)
	UiKit.set_rect(
		catalogue, -CATALOGUE_WIDTH * 0.5, -CATALOGUE_BOTTOM_OFFSET - CATALOGUE_HEIGHT,
		CATALOGUE_WIDTH * 0.5, -CATALOGUE_BOTTOM_OFFSET, 0.5, 1.0, 0.5, 1.0
	)
	_ui_panels.append(catalogue)
	catalogue.chosen.connect(_on_catalogue_chosen)
	catalogue.info_requested.connect(_on_catalogue_info_requested)
	catalogue.cancel_requested.connect(func() -> void: action_requested.emit(&"cancel_mode", null))
	catalogue.tab_selected.connect(func(tab_id: String) -> void: action_requested.emit(&"catalogue_tab", tab_id))


func _on_catalogue_chosen(kind: String) -> void:
	_close_info_popup()
	action_requested.emit(&"choose_build", kind)


func _on_catalogue_info_requested(kind: String) -> void:
	if info_popup.visible and info_popup.get_meta("kind", "") == kind:
		_close_info_popup()
		return
	info_popup.call("show_for", VillageService.state, kind)
	info_popup.set_meta("kind", kind)


func _build_inspector() -> void:
	inspector = INSPECTOR_SCRIPT.new()
	inspector.name = "BuildingInspector"
	_root.add_child(inspector)
	_ui_panels.append(inspector)
	inspector.action_requested.connect(func(action: StringName) -> void: action_requested.emit(action, null))


func _build_info_popup() -> void:
	info_popup = INFO_POPUP_SCRIPT.new()
	info_popup.name = "BuildingInfo"
	_root.add_child(info_popup)
	UiKit.set_rect(
		info_popup, -320.0, -CATALOGUE_BOTTOM_OFFSET - CATALOGUE_HEIGHT - 8.0 - 212.0,
		320.0, -CATALOGUE_BOTTOM_OFFSET - CATALOGUE_HEIGHT - 8.0, 0.5, 1.0, 0.5, 1.0
	)
	_ui_panels.append(info_popup)
	info_popup.close_requested.connect(_close_info_popup)


func _build_army_panel() -> void:
	army_panel = ARMY_PANEL_SCRIPT.new()
	army_panel.name = "ArmyPanel"
	army_panel.visible = false
	_root.add_child(army_panel)
	UiKit.set_rect(army_panel, -430.0, -114.0, 430.0, 114.0, 0.5, 0.5, 0.5, 0.5)
	_register_panel(army_panel)
	army_panel.connect("train_requested", func(kind: String) -> void: action_requested.emit(&"train_unit", kind))
	army_panel.connect("close_requested", _close_army_panel)


func toggle_army_panel(state: VillageState) -> void:
	if army_panel.visible:
		_close_army_panel()
		return
	_close_profile()
	_close_info_popup()
	army_panel.call("show_for", state)
	_style_army_button(true)


func _close_army_panel() -> void:
	if army_panel != null and army_panel.visible:
		army_panel.visible = false
		_style_army_button(false)


func _close_info_popup() -> void:
	if info_popup != null:
		info_popup.visible = false


func _build_message() -> void:
	_message_panel = PanelContainer.new()
	_message_panel.name = "MessageToast"
	_message_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message_panel.visible = false
	_root.add_child(_message_panel)
	UiKit.set_rect(_message_panel, -260.0, 72.0, 260.0, 112.0, 0.5, 0.0, 0.5, 0.0)
	_message_label = UiKit.label("", UiKit.FONT_MEDIUM, 15, UiKit.GOLD_BRIGHT)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.clip_text = true
	_message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message_panel.add_child(_message_label)


func _build_match_setup() -> void:
	## Модальное окно перед матчем: выбор чужой эталонной деревни и сложности
	## бота. Полноэкранный затемнитель перехватывает мышь, поэтому карта под
	## ним не реагирует.
	_match_setup_backdrop = ColorRect.new()
	_match_setup_backdrop.name = "MatchSetupBackdrop"
	_match_setup_backdrop.color = Color(0.015, 0.025, 0.02, 0.62)
	_match_setup_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_match_setup_backdrop.visible = false
	_root.add_child(_match_setup_backdrop)
	_match_setup_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_match_setup_panel = PanelContainer.new()
	_match_setup_panel.name = "MatchSetupPanel"
	UiKit.apply_panel(
		_match_setup_panel, Color(0.035, 0.055, 0.043, 0.995), Color(0.906, 0.745, 0.427, 0.58),
		16, 1, 20.0, 14.0, 16
	)
	_match_setup_backdrop.add_child(_match_setup_panel)
	UiKit.set_rect(_match_setup_panel, -360.0, -160.0, 360.0, 160.0, 0.5, 0.5, 0.5, 0.5)
	var column := UiKit.vbox(8)
	_match_setup_panel.add_child(column)
	var overline := UiKit.label("МАТЧ С БОТОМ", _spaced_header, 11, UiKit.GOLD)
	overline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(overline)
	var title := UiKit.label("Соперник и сложность", UiKit.FONT_TITLE, 30, UiKit.CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var delays: Dictionary = (GameData.balance.get("bots", {}) as Dictionary).get(
		"reaction_delay_seconds", {}
	) as Dictionary
	var delay_parts: Array[String] = []
	for key in ["easy", "medium", "hard"]:
		delay_parts.append("%s — %s с" % [
			str(MATCH_DIFFICULTY_LABELS.get(key, key)),
			("%.1f" % float(delays.get(key, 0.0))).replace(".", ","),
		])
	var description := UiKit.label(
		"Вы атакуете чужую деревню, а во втором раунде защищаете собственную. Бот управляет стороной соперника: в первом раунде защищается, во втором атакует. Сложность меняет скорость его реакции.\nЗадержка: %s." % " · ".join(delay_parts),
		UiKit.FONT_MEDIUM, 14, UiKit.MUTED_LIGHT
	)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(description)
	var opponent_caption := UiKit.label("ДЕРЕВНЯ-СОПЕРНИК", _spaced_header, 11, UiKit.GOLD)
	opponent_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(opponent_caption)
	var opponent_row := UiKit.hbox(8)
	column.add_child(opponent_row)
	for preset_id in REFERENCE_VILLAGE_SCRIPT.preset_ids():
		var button := Button.new()
		button.name = "MatchOpponent_%s" % preset_id
		button.text = str(REFERENCE_VILLAGE_SCRIPT.preset_label(preset_id))
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.pressed.connect(_on_match_opponent_pressed.bind(preset_id))
		opponent_row.add_child(button)
		_match_setup_opponent_buttons[preset_id] = button
	var difficulty_caption := UiKit.label("СЛОЖНОСТЬ БОТА", _spaced_header, 11, UiKit.GOLD)
	difficulty_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(difficulty_caption)
	var difficulty_row := UiKit.hbox(8)
	column.add_child(difficulty_row)
	for key in ["easy", "medium", "hard"]:
		var button := Button.new()
		button.name = "MatchDifficulty_%s" % key
		button.text = str(MATCH_DIFFICULTY_LABELS.get(key, key))
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.pressed.connect(_on_match_difficulty_pressed.bind(key))
		difficulty_row.add_child(button)
		_match_setup_difficulty_buttons[key] = button
	_match_setup_note = UiKit.label("", UiKit.FONT_BODY, 13, UiKit.GOLD_BRIGHT)
	_match_setup_note.name = "MatchSetupNote"
	_match_setup_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_setup_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_match_setup_note)
	var button_row := UiKit.hbox(8)
	column.add_child(button_row)
	_match_setup_start_button = Button.new()
	_match_setup_start_button.name = "MatchSetupStartButton"
	_match_setup_start_button.text = "Начать матч"
	_match_setup_start_button.focus_mode = Control.FOCUS_NONE
	_match_setup_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_setup_start_button.custom_minimum_size = Vector2(0.0, 42.0)
	UiKit.style_button(
		_match_setup_start_button, Color(0.42, 0.3, 0.13, 0.98), Color(0.95, 0.82, 0.58, 0.8),
		Color(1.0, 0.94, 0.8, 1.0), 10, 16.0, 6.0, UiKit.FONT_BOLD, 16
	)
	_match_setup_start_button.pressed.connect(_on_match_setup_start_pressed)
	button_row.add_child(_match_setup_start_button)
	var cancel_button := Button.new()
	cancel_button.name = "MatchSetupCancelButton"
	cancel_button.text = "Отмена"
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.custom_minimum_size = Vector2(0.0, 42.0)
	UiKit.style_button(
		cancel_button, Color(0.085, 0.12, 0.095, 0.98), Color(0.906, 0.745, 0.427, 0.45),
		UiKit.CREAM, 10, 16.0, 6.0, UiKit.FONT_BOLD, 16
	)
	cancel_button.pressed.connect(_close_match_setup)
	button_row.add_child(cancel_button)
	_refresh_match_setup_ui()


func _open_match_setup() -> void:
	_close_profile()
	_close_info_popup()
	_close_army_panel()
	_close_network_panel()
	_match_setup_backdrop.visible = true
	_refresh_match_setup_ui()


func _close_match_setup() -> void:
	if _match_setup_backdrop != null:
		_match_setup_backdrop.visible = false


func _on_match_difficulty_pressed(difficulty: String) -> void:
	if not MATCH_DIFFICULTY_LABELS.has(difficulty):
		return
	_match_difficulty = difficulty
	_refresh_match_setup_ui()


func _on_match_opponent_pressed(preset_id: String) -> void:
	if not REFERENCE_VILLAGE_SCRIPT.is_preset(preset_id):
		return
	_match_opponent = preset_id
	_refresh_match_setup_ui()


func _on_match_setup_start_pressed() -> void:
	var difficulty := _match_difficulty
	var opponent_preset := _match_opponent
	_close_match_setup()
	action_requested.emit(
		&"start_match", {"difficulty": difficulty, "opponent": opponent_preset}
	)


func _refresh_match_setup_ui() -> void:
	_style_choice_row(_match_setup_opponent_buttons, _match_opponent)
	_style_choice_row(_match_setup_difficulty_buttons, _match_difficulty)
	if _match_setup_note == null:
		return
	var delays: Dictionary = (GameData.balance.get("bots", {}) as Dictionary).get(
		"reaction_delay_seconds", {}
	) as Dictionary
	var opponent_label := str(REFERENCE_VILLAGE_SCRIPT.preset_label(_match_opponent))
	var opponent_summary := str(
		REFERENCE_VILLAGE_SCRIPT.preset_summary(GameData.balance, _match_opponent)
	)
	_match_setup_note.text = "%s: %s.\nБот: %s, задержка реакции %s с." % [
		opponent_label, opponent_summary,
		str(MATCH_DIFFICULTY_LABELS.get(_match_difficulty, _match_difficulty)),
		("%.1f" % float(delays.get(_match_difficulty, 0.0))).replace(".", ","),
	]


func _style_choice_row(buttons: Dictionary, selected_key: String) -> void:
	for key in buttons.keys():
		var button: Button = buttons[key]
		if str(key) == selected_key:
			UiKit.style_button(
				button, Color(0.5, 0.355, 0.155, 0.99), Color(1.0, 0.9, 0.68, 0.95),
				Color(1.0, 0.95, 0.82, 1.0), 10, 10.0, 6.0, UiKit.FONT_BOLD, 15
			)
		else:
			UiKit.style_button(
				button, Color(0.09, 0.13, 0.1, 0.98), Color(0.906, 0.745, 0.427, 0.36),
				UiKit.CREAM, 10, 10.0, 6.0, UiKit.FONT_MEDIUM, 15
			)


# ----------------------------------------------------------------------------
# Этап 9: окно сетевой игры по локальной сети
# ----------------------------------------------------------------------------

func _build_network_panel() -> void:
	_network_backdrop = ColorRect.new()
	_network_backdrop.name = "NetworkBackdrop"
	_network_backdrop.color = Color(0.015, 0.025, 0.02, 0.68)
	_network_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_network_backdrop.visible = false
	_root.add_child(_network_backdrop)
	_network_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_network_panel = PanelContainer.new()
	_network_panel.name = "NetworkPanel"
	UiKit.apply_panel(
		_network_panel, Color(0.03, 0.052, 0.043, 0.998), Color(0.52, 0.71, 0.9, 0.62),
		16, 1, 22.0, 15.0, 16
	)
	_network_backdrop.add_child(_network_panel)
	UiKit.set_rect(_network_panel, -350.0, -220.0, 350.0, 220.0, 0.5, 0.5, 0.5, 0.5)
	var column := UiKit.vbox(8)
	_network_panel.add_child(column)
	var overline := UiKit.label("СЕТЕВАЯ ИГРА · LAN", _spaced_header, 11, Color(0.58, 0.78, 0.98, 0.95))
	overline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(overline)
	var title := UiKit.label("Игра по локальной сети", UiKit.FONT_TITLE, 29, UiKit.CREAM)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var description := UiKit.label(
		"Хозяин создаёт игру и ждёт гостя. Гость вводит IP хозяина и подключается. Каждый играет своей деревней; бот в сетевом матче не участвует. Для двух компьютеров нужна одна локальная сеть или VPN.",
		UiKit.FONT_MEDIUM, 13, UiKit.MUTED_LIGHT
	)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(description)

	_network_host_button = Button.new()
	_network_host_button.name = "NetworkHostButton"
	_network_host_button.text = "Создать игру (хозяин)"
	_network_host_button.focus_mode = Control.FOCUS_NONE
	_network_host_button.custom_minimum_size = Vector2(0.0, 40.0)
	UiKit.style_button(
		_network_host_button, Color(0.1, 0.24, 0.18, 0.98), Color(0.54, 0.82, 0.62, 0.65),
		Color(0.92, 1.0, 0.9, 1.0), 10, 16.0, 6.0, UiKit.FONT_BOLD, 16
	)
	_network_host_button.pressed.connect(_on_network_host_pressed)
	column.add_child(_network_host_button)

	var ip_row := UiKit.hbox(6)
	column.add_child(ip_row)
	var ip_caption := UiKit.label("IP хоста", UiKit.FONT_MEDIUM, 13, UiKit.MUTED_LIGHT)
	ip_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ip_row.add_child(ip_caption)
	_network_ip_edit = LineEdit.new()
	_network_ip_edit.name = "NetworkIpEdit"
	_network_ip_edit.text = "127.0.0.1"
	_network_ip_edit.placeholder_text = "192.168.1.10"
	_network_ip_edit.max_length = 64
	_network_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_network_ip_edit.custom_minimum_size = Vector2(0.0, 36.0)
	_style_line_edit(_network_ip_edit)
	ip_row.add_child(_network_ip_edit)
	var port_caption := UiKit.label("Порт", UiKit.FONT_MEDIUM, 13, UiKit.MUTED_LIGHT)
	port_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ip_row.add_child(port_caption)
	_network_port_edit = LineEdit.new()
	_network_port_edit.name = "NetworkPortEdit"
	_network_port_edit.text = str(LanProtocol.DEFAULT_PORT)
	_network_port_edit.max_length = 5
	_network_port_edit.custom_minimum_size = Vector2(82.0, 36.0)
	_network_port_edit.size_flags_horizontal = Control.SIZE_SHRINK_END
	_style_line_edit(_network_port_edit)
	ip_row.add_child(_network_port_edit)

	_network_join_button = Button.new()
	_network_join_button.name = "NetworkJoinButton"
	_network_join_button.text = "Подключиться к хосту"
	_network_join_button.focus_mode = Control.FOCUS_NONE
	_network_join_button.custom_minimum_size = Vector2(0.0, 40.0)
	UiKit.style_button(
		_network_join_button, Color(0.11, 0.18, 0.27, 0.98), Color(0.5, 0.7, 0.92, 0.7),
		Color(0.92, 0.97, 1.0, 1.0), 10, 16.0, 6.0, UiKit.FONT_BOLD, 16
	)
	_network_join_button.pressed.connect(_on_network_join_pressed)
	column.add_child(_network_join_button)
	_network_ip_edit.text_submitted.connect(func(_text: String) -> void: _on_network_join_pressed())
	_network_port_edit.text_submitted.connect(func(_text: String) -> void: _on_network_join_pressed())

	_network_status_label = UiKit.label("", UiKit.FONT_MEDIUM, 14, UiKit.GOLD_BRIGHT)
	_network_status_label.name = "NetworkStatus"
	_network_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_network_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_network_status_label.custom_minimum_size = Vector2(0.0, 40.0)
	column.add_child(_network_status_label)
	_network_addresses_label = UiKit.label("", UiKit.FONT_BODY, 12, UiKit.MUTED_LIGHT)
	_network_addresses_label.name = "NetworkAddresses"
	_network_addresses_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_network_addresses_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_network_addresses_label.custom_minimum_size = Vector2(0.0, 30.0)
	column.add_child(_network_addresses_label)

	var button_row := UiKit.hbox(8)
	column.add_child(button_row)
	_network_start_button = Button.new()
	_network_start_button.name = "NetworkStartButton"
	_network_start_button.text = "Начать матч"
	_network_start_button.focus_mode = Control.FOCUS_NONE
	_network_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_network_start_button.custom_minimum_size = Vector2(0.0, 40.0)
	_network_start_button.visible = false
	UiKit.style_button(
		_network_start_button, Color(0.42, 0.3, 0.13, 0.98), Color(0.95, 0.82, 0.58, 0.8),
		Color(1.0, 0.94, 0.8, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 16
	)
	_network_start_button.pressed.connect(_on_network_start_pressed)
	button_row.add_child(_network_start_button)
	_network_leave_button = Button.new()
	_network_leave_button.name = "NetworkLeaveButton"
	_network_leave_button.text = "Отключиться"
	_network_leave_button.focus_mode = Control.FOCUS_NONE
	_network_leave_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_network_leave_button.custom_minimum_size = Vector2(0.0, 40.0)
	_network_leave_button.visible = false
	UiKit.style_button(
		_network_leave_button, Color(0.16, 0.1, 0.085, 0.98), Color(0.86, 0.55, 0.42, 0.6),
		Color(1.0, 0.9, 0.82, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 15
	)
	_network_leave_button.pressed.connect(_on_network_leave_pressed)
	button_row.add_child(_network_leave_button)
	_network_close_button = Button.new()
	_network_close_button.name = "NetworkCloseButton"
	_network_close_button.text = "Закрыть"
	_network_close_button.focus_mode = Control.FOCUS_NONE
	_network_close_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_network_close_button.custom_minimum_size = Vector2(0.0, 40.0)
	UiKit.style_button(
		_network_close_button, Color(0.085, 0.12, 0.095, 0.98), Color(0.906, 0.745, 0.427, 0.4),
		UiKit.CREAM, 10, 14.0, 6.0, UiKit.FONT_BOLD, 15
	)
	_network_close_button.pressed.connect(_close_network_panel)
	button_row.add_child(_network_close_button)
	update_network_state({})


func _style_line_edit(edit: LineEdit) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.055, 0.08, 0.066, 0.99)
	normal.border_color = Color(0.58, 0.74, 0.9, 0.42)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	normal.content_margin_left = 9.0
	normal.content_margin_right = 9.0
	normal.content_margin_top = 5.0
	normal.content_margin_bottom = 5.0
	var focus := normal.duplicate() as StyleBoxFlat
	focus.border_color = Color(0.72, 0.86, 1.0, 0.9)
	focus.set_border_width_all(2)
	var readonly := normal.duplicate() as StyleBoxFlat
	readonly.bg_color = Color(0.045, 0.06, 0.052, 0.85)
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_stylebox_override("read_only", readonly)
	edit.add_theme_color_override("font_color", UiKit.CREAM)
	edit.add_theme_color_override("font_placeholder_color", Color(0.78, 0.82, 0.76, 0.45))
	edit.add_theme_color_override("caret_color", UiKit.GOLD_BRIGHT)
	edit.add_theme_font_override("font", UiKit.FONT_BODY)
	edit.add_theme_font_size_override("font_size", 15)


func _on_network_button_pressed() -> void:
	_close_profile()
	_close_info_popup()
	_close_army_panel()
	_close_match_setup()
	_network_backdrop.visible = true
	update_network_state(_network_state_cache)


func _close_network_panel() -> void:
	if _network_backdrop != null:
		_network_backdrop.visible = false
	if _network_ip_edit != null:
		_network_ip_edit.release_focus()
	if _network_port_edit != null:
		_network_port_edit.release_focus()


func _read_network_port() -> int:
	var text := _network_port_edit.text.strip_edges()
	if not text.is_valid_int():
		return -1
	var port := int(text)
	if port < 1024 or port > 65535:
		return -1
	return port


func _on_network_host_pressed() -> void:
	var port := _read_network_port()
	if port < 0:
		show_message("Порт должен быть числом от 1024 до 65535", "error", 2.8)
		return
	action_requested.emit(&"network_host", port)


func _on_network_join_pressed() -> void:
	var port := _read_network_port()
	if port < 0:
		show_message("Порт должен быть числом от 1024 до 65535", "error", 2.8)
		return
	var address := _network_ip_edit.text.strip_edges()
	if address == "":
		show_message("Укажите IP-адрес хозяина", "error", 2.5)
		return
	action_requested.emit(&"network_join", {"ip": address, "port": port})


func _on_network_start_pressed() -> void:
	action_requested.emit(&"network_start", null)


func _on_network_leave_pressed() -> void:
	action_requested.emit(&"network_leave", null)


func update_network_state(view: Dictionary) -> void:
	## Вызывается главной сценой (опрос NetService). view может быть пустым при
	## первом построении панели. Обновляет подписи и доступность кнопок.
	if view != null:
		_network_state_cache = view
	if _network_host_button == null:
		return
	var role := str(_network_state_cache.get("role", ""))
	var in_session := bool(_network_state_cache.get("in_session", false))
	var port := int(_network_state_cache.get("port", LanProtocol.DEFAULT_PORT))
	var addresses := str(_network_state_cache.get("addresses", ""))
	var remote_ip := str(_network_state_cache.get("remote_ip", ""))
	var error_text := str(_network_state_cache.get("error", ""))
	var notice_text := str(_network_state_cache.get("notice", ""))
	var guest_connected := bool(_network_state_cache.get("guest_connected", false))
	var village_received := bool(_network_state_cache.get("guest_village_received", false))
	var pending_start := bool(_network_state_cache.get("pending_start", false))
	_network_host_button.disabled = in_session
	_network_join_button.disabled = in_session
	_network_ip_edit.editable = not in_session
	_network_port_edit.editable = not in_session
	_network_start_button.visible = role == "host" and in_session
	_network_start_button.disabled = not (village_received and not pending_start)
	_network_start_button.text = "Подготовка матча…" if pending_start else "Начать матч"
	_network_leave_button.visible = in_session
	_network_button.text = "Сеть ●" if in_session else "Сеть"
	if in_session != _network_button_active:
		_network_button_active = in_session
		_style_network_button(in_session)
	var status := ""
	var is_error := false
	if error_text != "":
		status = "Ошибка: " + error_text
		is_error = true
	elif role == "host":
		if pending_start:
			status = "Готовим матч: запрашиваем свежую деревню гостя…"
		elif village_received:
			status = "Гость подключён. Можно начинать: каждый играет своей деревней."
		elif guest_connected:
			status = "Гость подключился, ждём данные его деревни…"
		else:
			status = "Вы хозяин. Ожидание гостя на порту %d." % port
	elif role == "client":
		if str(_network_state_cache.get("state", "")) == "connecting":
			status = "Подключение к %s:%d…" % [remote_ip, port]
		else:
			status = "Вы подключены к %s:%d. Ждём, пока хозяин начнёт матч." % [remote_ip, port]
	else:
		status = "Хозяин создаёт игру, гость вводит IP хозяина и подключается."
		if notice_text != "":
			status += "\n" + notice_text
	_network_status_label.text = status
	_network_status_label.add_theme_color_override(
		"font_color", Color(1.0, 0.68, 0.58, 1.0) if is_error else UiKit.GOLD_BRIGHT
	)
	if role == "host":
		_network_addresses_label.text = "Ваши локальные адреса: %s. Порт %d (UDP). Друг вводит этот адрес и порт; разрешите порт в брандмауэре." % [addresses, port]
	elif role == "client":
		_network_addresses_label.text = "Хозяин: %s:%d (UDP). Если подключение не идёт, проверьте одну ли сеть и брандмауэр." % [remote_ip, port]
	else:
		_network_addresses_label.text = "Порт по умолчанию 24567 (UDP). Для игры на одном компьютере можно подключиться к 127.0.0.1, но запустите второй экземпляр с другим файлом сохранения."


# ----------------------------------------------------------------------------
# Обновление данных из главной сцены
# ----------------------------------------------------------------------------

func update_live(state: VillageState, delta: float = 0.0) -> void:
	for resource_id in VillageState.RESOURCE_IDS:
		var amount := int(state.resources.get(resource_id, 0))
		var capacity := state.capacity_for(resource_id)
		if int(_cached_resources.get(resource_id + "_amount", -1)) != amount:
			_cached_resources[resource_id + "_amount"] = amount
			(_resource_value_labels[resource_id] as Label).text = VillageState.format_int(amount)
			(_profile_amount_labels[resource_id] as Label).text = VillageState.format_int(amount)
		if int(_cached_resources.get(resource_id + "_capacity", -1)) != capacity:
			_cached_resources[resource_id + "_capacity"] = capacity
			(_resource_cap_labels[resource_id] as Label).text = "/ " + VillageState.format_int(capacity)
		var ratio := float(amount) / float(maxi(capacity, 1))
		(_resource_bars[resource_id] as Control).call("set_ratio", ratio)
	var level := state.brewery_level()
	var wall_limit := BuildingRules.limit_at_brewery(state.balance, "wall", level)
	var stats_text := "ур. %d\n%d\n%d / %d" % [level, state.buildings.size(), state.count_buildings("wall"), wall_limit]
	if stats_text != _cached_stats_text:
		_cached_stats_text = stats_text
		_profile_stats_values.text = stats_text
	var button_text := "Пивовар  ·  ур. %d" % level
	if button_text != _cached_profile_button_text:
		_cached_profile_button_text = button_text
		profile_button.text = button_text
	if inspector.visible:
		_inspector_elapsed += delta
		if _inspector_elapsed >= 0.12:
			_inspector_elapsed = 0.0
			inspector.call("refresh")


func refresh_after_change(state: VillageState) -> void:
	update_live(state, 0.0)
	if catalogue.visible:
		catalogue.call("refresh", state)
	if inspector.visible:
		_inspector_elapsed = 0.0
		inspector.call("refresh")
	if army_panel.visible:
		army_panel.call("refresh", state)


func set_hover(cell: Vector2i, zone_text: String = "") -> void:
	if cell == _hover_cell and zone_text == _hover_zone:
		return
	_hover_cell = cell
	_hover_zone = zone_text
	if cell == GridMath.INVALID_CELL:
		coord_label.text = "—"
		zone_label.text = zone_text if zone_text != "" else "наведите курсор на карту"
	else:
		coord_label.text = "%d : %d" % [cell.x, cell.y]
		zone_label.text = zone_text


func set_selected(cell: Vector2i, zone_text: String = "") -> void:
	_selected_cell = cell
	_selected_zone = zone_text
	_selected_building_text = ""
	_refresh_selected_label()


func set_selected_building(text_value: String) -> void:
	_selected_cell = GridMath.INVALID_CELL
	_selected_zone = ""
	_selected_building_text = text_value
	_refresh_selected_label()


func _refresh_selected_label() -> void:
	if _selected_building_text != "":
		selected_label.text = "Выбрано: %s" % _selected_building_text
		selected_label.add_theme_color_override("font_color", UiKit.GOLD_BRIGHT)
	elif _selected_cell != GridMath.INVALID_CELL:
		selected_label.text = "Выбрано: %d : %d  ·  %s" % [_selected_cell.x, _selected_cell.y, _selected_zone]
		selected_label.add_theme_color_override("font_color", UiKit.GOLD_BRIGHT)
	else:
		selected_label.text = "Выбрано: —"
		selected_label.add_theme_color_override("font_color", UiKit.MUTED)


func set_zoom(value: float) -> void:
	var text := "%.2f" % value
	if text.contains("."):
		text = text.rstrip("0").rstrip(".")
	var formatted := text.replace(".", ",") + "×"
	if zoom_label.text != formatted:
		zoom_label.text = formatted


func set_hints_mode(mode: String) -> void:
	_hints_mode = mode
	match mode:
		"build":
			_hints_primary.text = "ЛКМ — поставить · ПКМ / Esc — отмена"
		"move":
			_hints_primary.text = "ЛКМ — перенести · ПКМ / Esc — отмена"
		_:
			_hints_primary.text = "ЛКМ — выбрать · ПКМ — отмена"
	_update_hints_visibility()


func set_catalogue_open(open: bool) -> void:
	_catalogue_open = open
	catalogue.visible = open
	_info_panel.visible = not open
	_style_build_button(open)
	if open:
		_close_profile()
		_close_info_popup()
		_close_army_panel()
	else:
		_close_info_popup()
	_update_hints_visibility()


func open_catalogue(state: VillageState, kind: String = "") -> void:
	catalogue.call("open_for", state, kind)
	set_catalogue_open(true)


func select_catalogue_kind(kind: String) -> void:
	catalogue.call("set_selected_kind", kind)


func show_inspector(state: VillageState, building_id: int) -> void:
	_close_profile()
	_close_info_popup()
	_close_army_panel()
	inspector.call("show_building", state, building_id)
	_inspector_elapsed = 0.0


func hide_inspector() -> void:
	inspector.visible = false


func dismiss_overlay() -> bool:
	## Закрывает верхний информационный слой (описание или профиль). true — что-то закрыли.
	if _network_backdrop != null and _network_backdrop.visible:
		_close_network_panel()
		return true
	if _match_setup_backdrop != null and _match_setup_backdrop.visible:
		_close_match_setup()
		return true
	if info_popup != null and info_popup.visible:
		_close_info_popup()
		return true
	if army_panel != null and army_panel.visible:
		_close_army_panel()
		return true
	if _profile_open:
		_close_profile()
		return true
	return false


func show_message(text_value: String, tone: String = "info", hold_seconds: float = 2.8) -> void:
	_message_serial += 1
	var serial := _message_serial
	var border := Color(0.906, 0.745, 0.427, 0.5)
	var text_color := UiKit.GOLD_BRIGHT
	match tone:
		"error":
			border = Color(0.94, 0.52, 0.43, 0.75)
			text_color = Color(1.0, 0.78, 0.7, 1.0)
		"success":
			border = Color(0.72, 0.87, 0.56, 0.62)
			text_color = Color(0.88, 0.95, 0.8, 1.0)
		"neutral":
			border = Color(1.0, 1.0, 1.0, 0.16)
			text_color = UiKit.CREAM
	UiKit.apply_panel(_message_panel, Color(0.035, 0.055, 0.043, 0.975), border, 12, 1, 16.0, 6.0, 8)
	_message_label.text = text_value
	_message_label.add_theme_color_override("font_color", text_color)
	_message_panel.visible = true
	get_tree().create_timer(hold_seconds).timeout.connect(_hide_message.bind(serial))


func _hide_message(serial: int) -> void:
	if serial == _message_serial:
		_message_panel.visible = false


func is_pointer_over_ui(screen_pos: Vector2) -> bool:
	if _root != null and not _root.visible:
		# Фоторежим: из интерфейса остаётся только отдельная кнопка выхода,
		# которая живёт прямо на CanvasLayer, а не внутри скрытого HudRoot.
		return (
			_layout_photo_exit_button != null
			and _layout_photo_exit_button.is_visible_in_tree()
			and _layout_photo_exit_button.get_global_rect().has_point(screen_pos)
		)
	if _network_backdrop != null and _network_backdrop.visible:
		return true
	if _match_setup_backdrop != null and _match_setup_backdrop.visible:
		return true
	for panel in _ui_panels:
		if not is_instance_valid(panel):
			continue
		if _profile_ui_panels.has(panel) and not _profile_open:
			continue
		if panel.is_visible_in_tree() and panel.get_global_rect().has_point(screen_pos):
			return true
	for control in _profile_ui_panels:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(screen_pos):
			return true
	for control in _extra_ui_controls:
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(screen_pos):
			return true
	return false
