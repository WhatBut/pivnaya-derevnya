extends PanelContainer
## Правая карточка выбранной постройки: характеристики, улучшение,
## перемещение и сбор излишка, накопившегося в буфере скважины при полном складе.

signal action_requested(action: StringName)

const WIDTH := 340.0
const RIGHT_MARGIN := 24.0
const TOP := 152.0

var building_id := -1
var _state: VillageState = null
var _header_font: FontVariation
var _title: Label
var _level_label: Label
var _stats_label: Label
var _stored_label: Label
var _upgrade_button: Button
var _upgrade_hint: Label
var _move_button: Button
var _collect_button: Button
var _last_height := -1.0
var _built := false
var _fit_pending := false


func _ready() -> void:
	if _built:
		return
	_built = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_header_font = UiKit.spaced_font(UiKit.FONT_BOLD, 1)
	custom_minimum_size = Vector2(WIDTH, 0.0)
	UiKit.apply_panel(
		self, Color(0.035, 0.055, 0.043, 0.982), Color(0.906, 0.745, 0.427, 0.34),
		16, 1, 18.0, 14.0, 14
	)
	var column := UiKit.vbox(7)
	add_child(column)

	var top_row := UiKit.hbox(6)
	column.add_child(top_row)
	var overline := UiKit.label("ПОСТРОЙКА", _header_font, 11, UiKit.MUTED)
	overline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(overline)
	var close_button := Button.new()
	close_button.text = "×"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(28.0, 24.0)
	UiKit.style_button(
		close_button, Color(1.0, 1.0, 1.0, 0.04), Color(1.0, 1.0, 1.0, 0.09),
		UiKit.MUTED_LIGHT, 7, 5.0, 0.0, UiKit.FONT_TITLE_BOLD, 20
	)
	close_button.pressed.connect(func() -> void: action_requested.emit(&"deselect"))
	top_row.add_child(close_button)

	_title = UiKit.label("", UiKit.FONT_TITLE, 29, UiKit.GOLD_BRIGHT)
	_title.name = "Title"
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	column.add_child(_title)

	var badge_row := UiKit.hbox(8)
	column.add_child(badge_row)
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.apply_panel(badge, Color(0.24, 0.19, 0.1, 0.72), Color(0.906, 0.745, 0.427, 0.38), 8, 1, 9.0, 3.0)
	_level_label = UiKit.label("УРОВЕНЬ 1", _header_font, 11, UiKit.GOLD_BRIGHT)
	_level_label.name = "Level"
	badge.add_child(_level_label)
	badge_row.add_child(badge)
	badge_row.add_child(UiKit.gap(0.0, 0.0))

	var divider := ColorRect.new()
	divider.color = Color(0.95, 0.87, 0.7, 0.14)
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(divider)

	_stats_label = UiKit.label("", UiKit.FONT_BODY, 15, UiKit.MUTED_LIGHT)
	_stats_label.name = "Stats"
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stats_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_stats_label.add_theme_constant_override("line_spacing", 3)
	column.add_child(_stats_label)

	_stored_label = UiKit.label("", UiKit.FONT_MEDIUM, 16, UiKit.GOLD_BRIGHT)
	_stored_label.name = "Stored"
	column.add_child(_stored_label)

	_upgrade_button = Button.new()
	_upgrade_button.name = "UpgradeButton"
	_upgrade_button.focus_mode = Control.FOCUS_NONE
	_upgrade_button.pressed.connect(func() -> void: action_requested.emit(&"upgrade"))
	column.add_child(_upgrade_button)
	_upgrade_hint = UiKit.label("", UiKit.FONT_BODY, 14, UiKit.MUTED_LIGHT)
	_upgrade_hint.name = "UpgradeHint"
	_upgrade_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upgrade_hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	column.add_child(_upgrade_hint)

	var secondary := UiKit.hbox(8)
	column.add_child(secondary)
	_move_button = Button.new()
	_move_button.name = "MoveButton"
	_move_button.text = "Переместить"
	_move_button.focus_mode = Control.FOCUS_NONE
	_move_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_move_button.pressed.connect(func() -> void: action_requested.emit(&"move"))
	UiKit.style_button(
		_move_button, Color(1.0, 1.0, 1.0, 0.055), Color(1.0, 1.0, 1.0, 0.13),
		UiKit.CREAM, 9, 12.0, 7.0, UiKit.FONT_MEDIUM, 15
	)
	secondary.add_child(_move_button)
	_collect_button = Button.new()
	_collect_button.name = "CollectButton"
	_collect_button.focus_mode = Control.FOCUS_NONE
	_collect_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_collect_button.pressed.connect(func() -> void: action_requested.emit(&"collect"))
	secondary.add_child(_collect_button)
	# Панель скрыта до первого выбора, но сразу стоит на своём месте справа:
	# при показе не будет кадра с панелью в левом верхнем углу.
	_last_height = 360.0
	UiKit.set_rect(self, -RIGHT_MARGIN - WIDTH, TOP, -RIGHT_MARGIN, TOP + _last_height, 1.0, 0.0, 1.0, 0.0)
	visible = false


func show_building(state: VillageState, id: int) -> void:
	_state = state
	building_id = id
	visible = true
	refresh()


func refresh() -> void:
	if not _built or _state == null:
		return
	var building := _state.building_by_id(building_id)
	if building.is_empty():
		visible = false
		return
	var balance := _state.balance
	var kind := str(building["kind"])
	var level := int(building["level"])
	var max_level := BuildingRules.max_level(balance, kind)
	var entry := BuildingRules.level_entry(balance, kind, level)
	_title.text = BuildingRules.display_name(balance, kind, level)
	_level_label.text = "УРОВЕНЬ %d из %d" % [level, max_level]
	_stats_label.text = BuildingTexts.describe_level(balance, kind, level)
	_stored_label.visible = BuildingRules.is_well(kind)
	if BuildingRules.is_well(kind):
		var capacity := BuildingRules.well_capacity(balance, kind, level)
		var stored := int(floor(float(building.get("stored", 0.0))))
		_stored_label.text = "Буфер скважины: %s / %s" % [VillageState.format_int(stored), VillageState.format_int(capacity)]

	var upgrade_check := _state.check_upgrade(building_id)
	if level >= max_level:
		_upgrade_button.text = "Максимальный уровень"
		_upgrade_button.disabled = true
		_upgrade_hint.text = "Выше этого уровня постройка не улучшается."
		_upgrade_hint.add_theme_color_override("font_color", UiKit.MUTED)
		_style_disabled_button(_upgrade_button)
	elif bool(upgrade_check.get("ok", false)):
		var next_level := int(upgrade_check["next_level"])
		_upgrade_button.text = "Улучшить до ур. %d" % next_level
		_upgrade_button.disabled = false
		_upgrade_hint.text = "Цена: %s" % UiKit.cost_string(_state, upgrade_check["cost"] as Dictionary)
		_upgrade_hint.add_theme_color_override("font_color", UiKit.GOLD_BRIGHT)
		UiKit.style_button(
			_upgrade_button, Color(0.43, 0.305, 0.13, 0.98), Color(0.973, 0.867, 0.639, 0.82),
			Color(1.0, 0.94, 0.8, 1.0), 10, 14.0, 9.0, UiKit.FONT_BOLD, 16
		)
	else:
		var reason := str(upgrade_check.get("reason", ""))
		_upgrade_button.text = "Улучшить до ур. %d" % (level + 1) if level < max_level else "Максимальный уровень"
		_upgrade_button.disabled = true
		_upgrade_hint.text = str(upgrade_check.get("message", ""))
		# Полная цена всегда перед глазами: иначе строка «Не хватает: …»
		# читается как цена улучшения, хотя это только недостающая часть.
		var next_cost := BuildingRules.upgrade_cost(balance, kind, level)
		if not next_cost.is_empty():
			_upgrade_hint.text = "Цена: %s\n%s" % [
				UiKit.cost_string(_state, next_cost), _upgrade_hint.text,
			]
		_upgrade_hint.add_theme_color_override(
			"font_color", UiKit.ERROR if reason == "resources" else UiKit.MUTED
		)
		_style_disabled_button(_upgrade_button)

	_collect_button.visible = BuildingRules.is_well(kind)
	if BuildingRules.is_well(kind):
		var collect_check := _state.check_collect(building_id)
		if bool(collect_check.get("ok", false)):
			_collect_button.text = "Собрать %s" % VillageState.format_int(int(collect_check["amount"]))
			_collect_button.disabled = false
			UiKit.style_button(
				_collect_button, Color(0.11, 0.25, 0.34, 0.95), Color(0.37, 0.65, 0.86, 0.7),
				Color(0.8, 0.92, 1.0, 1.0), 9, 12.0, 7.0, UiKit.FONT_BOLD, 15
			)
		else:
			var collect_reason := str(collect_check.get("reason", ""))
			_collect_button.disabled = true
			_collect_button.text = "Собрать · нет места" if collect_reason == "storage_full" else "Собрать 0"
			_style_disabled_button(_collect_button)
	_schedule_fit()


func _style_disabled_button(button: Button) -> void:
	UiKit.style_button(
		button, Color(0.13, 0.14, 0.12, 0.72), Color(1.0, 1.0, 1.0, 0.09),
		UiKit.MUTED, 9, 12.0, 8.0, UiKit.FONT_BOLD, 15
	)


func _schedule_fit() -> void:
	if _fit_pending:
		return
	_fit_pending = true
	_fit_after_layout.call_deferred()


func _fit_after_layout() -> void:
	# Ждём раскладку текущего кадра: у Label с переносом строк минимальная
	# высота зависит от уже назначенной ширины панели.
	await get_tree().process_frame
	_fit_pending = false
	if not is_inside_tree() or not visible:
		return
	_fit()


func _fit() -> void:
	var height := maxf(get_combined_minimum_size().y, 150.0)
	if is_equal_approx(height, _last_height):
		return
	_last_height = height
	UiKit.set_rect(self, -RIGHT_MARGIN - WIDTH, TOP, -RIGHT_MARGIN, TOP + height, 1.0, 0.0, 1.0, 0.0)
