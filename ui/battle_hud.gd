extends CanvasLayer
## Боевой HUD этапов 3–5: бейдж тренировки, кнопка возврата, панель резерва,
## кнопки способностей с кругом перезарядки, сводка и панель защиты
## (вкл/выкл, три режима прицеливания, способность), рамка выделения,
## сообщения и итоговый оверлей.

signal deploy_type_selected(kind: String)
signal exit_requested
signal defense_toggle_requested(defense_id: int)
signal defense_mode_selected(defense_id: int, mode: String)
signal defense_close_requested
signal defense_ability_requested(defense_id: int)
signal attack_ability_requested(kind: String)

const ABILITY_BUTTON_SCRIPT: Script = preload("res://ui/ability_button.gd")

const BOTTOM_MARGIN := 14.0
const PANEL_WIDTH := 850.0
const PANEL_HEIGHT := 164.0
const DEFENSE_SUMMARY_WIDTH := 846.0
const DEFENSE_SUMMARY_HEIGHT := 30.0
const DEFENSE_PANEL_WIDTH := 356.0
const DEFENSE_PANEL_HEIGHT := 380.0
const DEFENSE_MODE_LABELS := {"manual": "Ручной", "nearest": "Ближайший", "until_end": "До конца"}
const DEFENSE_MODE_HINTS := {
	"manual": "Кликните по воину на карте: сооружение бьёт его, пока он в радиусе. Без приказа — ближайший.",
	"nearest": "Всегда бьёт ближайшего воина в радиусе и переключается на более близкого.",
	"until_end": "Держит одну цель, пока она не погибнет или не выйдет из радиуса.",
}
const ATTACK_HINT_TRAINING := "ЛКМ по зелёной клетке — высадка (не ближе 4 клеток к зданиям и стенам) · ЛКМ по воину — выбор · рамка — группа · Ctrl+A — все · клик по зданию — атака · клик по пустой клетке — идти и остановиться · кнопки способностей и Q срабатывают сразу · 1–5 — вкл/выкл защиту · клик по защите — панель · Пробел — способность выбранной защиты · ПКМ / Esc — снять выбор"
const ATTACK_HINT_MATCH := "МАТЧ: вы атакуете · ЛКМ по зелёной клетке — высадка (не ближе 4 клеток к зданиям и стенам) · ЛКМ по воину — выбор · рамка — группа · Ctrl+A — все · клик по зданию — атака · клик по пустой клетке — идти и остановиться · кнопки способностей и Q срабатывают сразу · ПКМ / Esc — снять выбор"

var _root: Control
var _header_font: FontVariation
var _deploy_buttons: Dictionary = {}
var _deploy_kind := ""
var _selection_label: Label
var _selection_box: Panel
var _message_panel: PanelContainer
var _message_label: Label
var _message_serial := 0
var _result_overlay: Control
var _result_title: Label
var _result_text: Label
var _result_button: Button
var _panels: Array[Control] = []
var _defense_summary_panel: PanelContainer
var _defense_summary_label: Label
var _defense_panel: PanelContainer
var _defense_overline: Label
var _defense_title: Label
var _defense_status: Label
var _defense_target: Label
var _defense_hint: Label
var _defense_toggle: Button
var _defense_mode_buttons: Dictionary = {}
var _defense_id := -1
var _defense_mode := "nearest"
var _defense_active := false
var _defense_mode_style := ""
var _defense_toggle_style_active := false
var _defense_toggle_style_ready := false
var _defense_ability_button: Button
var _defense_ability_note: Label
var _attack_ability_buttons: Dictionary = {}
var _attack_ability_styles: Dictionary = {}
var _hero_deploy_button: Button
var _hero_ability_button: Button
var _hero_ability_styles: Dictionary = {}
var _hero_available := false
var _badge_panel: PanelContainer
var _exit_button: Button
var _bottom_panel: PanelContainer
var _hint_label: Label
var _match_mode := false
var _match_role := ""


func _ready() -> void:
	layer = 10
	_header_font = UiKit.spaced_font(UiKit.FONT_BOLD, 1)
	_root = Control.new()
	_root.name = "BattleHudRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_selection_box()
	_build_badge()
	_build_defense_summary()
	_build_exit_button()
	_build_bottom_panel()
	_build_defense_panel()
	_build_message()
	_build_result_overlay()


func _register_panel(panel: Control) -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panels.append(panel)


func _build_selection_box() -> void:
	_selection_box = Panel.new()
	_selection_box.name = "SelectionBox"
	_selection_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selection_box.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.92, 0.68, 0.12)
	style.border_color = Color(1.0, 0.9, 0.62, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	_selection_box.add_theme_stylebox_override("panel", style)
	_root.add_child(_selection_box)


func _build_badge() -> void:
	var panel := PanelContainer.new()
	panel.name = "BattleBadge"
	UiKit.apply_panel(panel, Color(0.035, 0.055, 0.043, 0.96), Color(0.906, 0.745, 0.427, 0.4), 14, 1, 16.0, 9.0, 10)
	_root.add_child(panel)
	UiKit.set_rect(panel, 18.0, 14.0, 18.0 + 314.0, 14.0 + 78.0)
	_register_panel(panel)
	_badge_panel = panel
	var column := UiKit.vbox(1)
	panel.add_child(column)
	column.add_child(UiKit.label("ТРЕНИРОВОЧНЫЙ БОЙ", _header_font, 11, UiKit.GOLD))
	column.add_child(UiKit.label("Штурм деревни", UiKit.FONT_TITLE, 25, UiKit.CREAM))
	column.add_child(UiKit.label("Атака и защита — защитники уже на посту", UiKit.FONT_BODY, 13, UiKit.MUTED_LIGHT))


func _build_defense_summary() -> void:
	_defense_summary_panel = PanelContainer.new()
	_defense_summary_panel.name = "DefenseSummaryPanel"
	_defense_summary_panel.visible = false
	UiKit.apply_panel(
		_defense_summary_panel, Color(0.035, 0.055, 0.043, 0.94), Color(0.906, 0.745, 0.427, 0.24),
		11, 1, 12.0, 4.0, 0
	)
	_root.add_child(_defense_summary_panel)
	UiKit.set_rect(_defense_summary_panel, 18.0, 100.0, 18.0 + DEFENSE_SUMMARY_WIDTH, 100.0 + DEFENSE_SUMMARY_HEIGHT)
	_register_panel(_defense_summary_panel)
	_defense_summary_label = UiKit.label("", UiKit.FONT_MEDIUM, 11, UiKit.MUTED_LIGHT)
	_defense_summary_label.name = "DefenseSummaryLabel"
	_defense_summary_label.clip_text = true
	_defense_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_defense_summary_panel.add_child(_defense_summary_label)


func _build_exit_button() -> void:
	var button := Button.new()
	button.name = "ExitBattleButton"
	button.text = "В деревню"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(126.0, 40.0)
	UiKit.style_button(
		button, Color(0.09, 0.125, 0.1, 0.97), Color(0.906, 0.745, 0.427, 0.5),
		UiKit.CREAM, 11, 14.0, 6.0, UiKit.FONT_BOLD, 15
	)
	button.pressed.connect(func() -> void: exit_requested.emit())
	_root.add_child(button)
	UiKit.set_rect(button, -146.0, 14.0, -18.0, 56.0, 1.0, 0.0, 1.0, 0.0)
	_exit_button = button


func _build_bottom_panel() -> void:
	var panel := PanelContainer.new()
	panel.name = "BattleArmyPanel"
	UiKit.apply_panel(panel, Color(0.035, 0.055, 0.043, 0.972), Color(0.906, 0.745, 0.427, 0.3), 15, 1, 16.0, 9.0, 10)
	_root.add_child(panel)
	UiKit.set_rect(
		panel, -PANEL_WIDTH * 0.5, -BOTTOM_MARGIN - PANEL_HEIGHT,
		PANEL_WIDTH * 0.5, -BOTTOM_MARGIN, 0.5, 1.0, 0.5, 1.0
	)
	_register_panel(panel)
	_bottom_panel = panel
	var column := UiKit.vbox(6)
	panel.add_child(column)

	var row := UiKit.hbox(8)
	column.add_child(row)
	var caption := UiKit.label("ВЫСАДКА", _header_font, 12, UiKit.GOLD)
	caption.custom_minimum_size = Vector2(76.0, 0.0)
	row.add_child(caption)
	var balance_data: Dictionary = GameData.balance
	for kind in BattleState.TRAINABLE_KINDS:
		var button := Button.new()
		button.name = "Deploy_%s" % kind
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(122.0, 38.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_deploy_pressed.bind(kind))
		row.add_child(button)
		_deploy_buttons[kind] = button
		button.tooltip_text = str(balance_data["fighters"][kind].get("role", ""))
	# Артём — отдельная кнопка героя, чтобы не путать его с обычным резервом
	# и не менять три основные кнопки войны. Видна всегда: без Алтаря она
	# объясняет, почему герой не может участвовать.
	_hero_deploy_button = Button.new()
	_hero_deploy_button.name = "Deploy_artem"
	_hero_deploy_button.focus_mode = Control.FOCUS_NONE
	_hero_deploy_button.custom_minimum_size = Vector2(128.0, 38.0)
	_hero_deploy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_deploy_button.pressed.connect(_on_deploy_pressed.bind(BattleState.ATTACK_HERO_KIND))
	row.add_child(_hero_deploy_button)
	_hero_deploy_button.text = "Артём  ×0"
	_hero_deploy_button.disabled = true
	_hero_deploy_button.tooltip_text = "Нужен Алтарь Артёма в атакующей деревне"
	_selection_label = UiKit.label("Выбрано: 0", UiKit.FONT_MEDIUM, 14, UiKit.MUTED_LIGHT)
	_selection_label.name = "BattleSelectionLabel"
	_selection_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_selection_label.custom_minimum_size = Vector2(112.0, 0.0)
	row.add_child(_selection_label)

	# Ряд способностей воинов: кнопка сразу применяет способность подходящему
	# готовому воину (он не требует отдельного клика по бойцу).
	var ability_row := UiKit.hbox(8)
	column.add_child(ability_row)
	var ability_caption := UiKit.label("СПОСОБНОСТИ", _header_font, 12, UiKit.GOLD)
	ability_caption.custom_minimum_size = Vector2(112.0, 0.0)
	ability_row.add_child(ability_caption)
	for kind in BattleState.TRAINABLE_KINDS:
		var ability_button = ABILITY_BUTTON_SCRIPT.new()
		ability_button.name = "Ability_%s" % kind
		ability_button.focus_mode = Control.FOCUS_NONE
		ability_button.custom_minimum_size = Vector2(0.0, 34.0)
		ability_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ability_button.pressed.connect(_on_attack_ability_pressed.bind(kind))
		ability_row.add_child(ability_button)
		_attack_ability_buttons[kind] = ability_button
		var fighter_name := str(balance_data["fighters"][kind].get("label", kind))
		var ability_label := AbilityTexts.label(balance_data, kind)
		ability_button.visible = not ((balance_data["fighters"][kind] as Dictionary).get("ability", {}) as Dictionary).is_empty()
		ability_button.text = "%s: %s" % [fighter_name, ability_label]
		ability_button.tooltip_text = "%s — %s" % [fighter_name, AbilityTexts.fighter_hint(balance_data, kind)]
	# Способность героя атаки. Кнопка не входит в _attack_ability_buttons:
	# три обычные кнопки войны остаются без изменений.
	_hero_ability_button = ABILITY_BUTTON_SCRIPT.new()
	_hero_ability_button.name = "Ability_artem"
	_hero_ability_button.focus_mode = Control.FOCUS_NONE
	_hero_ability_button.custom_minimum_size = Vector2(190.0, 34.0)
	_hero_ability_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hero_ability_button.pressed.connect(_on_attack_ability_pressed.bind(BattleState.ATTACK_HERO_KIND))
	_hero_ability_button.visible = false
	ability_row.add_child(_hero_ability_button)
	var hero_name := str(balance_data["fighters"][BattleState.ATTACK_HERO_KIND].get("label", "Артём"))
	var hero_ability_label := AbilityTexts.label(balance_data, BattleState.ATTACK_HERO_KIND)
	_hero_ability_button.text = "%s: %s" % [hero_name, hero_ability_label]
	_hero_ability_button.tooltip_text = "%s — %s" % [hero_name, AbilityTexts.fighter_hint(balance_data, BattleState.ATTACK_HERO_KIND)]

	var hint := UiKit.label(ATTACK_HINT_TRAINING, UiKit.FONT_BODY, 13, UiKit.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	_hint_label = hint
	_refresh_button_styles()


func set_match_mode(enabled: bool, role: String = "") -> void:
	## В матче прячем тренировочный бейдж и кнопку выхода, а панель войск
	## показываем только атакующей стороне. Защитник работает через панель защиты.
	_match_mode = enabled
	_match_role = role if enabled else ""
	if _badge_panel != null:
		_badge_panel.visible = not enabled
	if _exit_button != null:
		_exit_button.visible = not enabled
	if _bottom_panel != null:
		_bottom_panel.visible = (not enabled) or role == "attacker"
	if _hint_label != null:
		_hint_label.text = ATTACK_HINT_MATCH if enabled and role == "attacker" else ATTACK_HINT_TRAINING


func _on_deploy_pressed(kind: String) -> void:
	deploy_type_selected.emit(kind)


func _on_attack_ability_pressed(kind: String) -> void:
	attack_ability_requested.emit(kind)


func _on_defense_ability_pressed() -> void:
	if _defense_id != -1:
		defense_ability_requested.emit(_defense_id)


func _build_defense_panel() -> void:
	_defense_panel = PanelContainer.new()
	_defense_panel.name = "DefensePanel"
	_defense_panel.visible = false
	UiKit.apply_panel(
		_defense_panel, Color(0.035, 0.055, 0.043, 0.986), Color(0.906, 0.745, 0.427, 0.42),
		15, 1, 15.0, 10.0, 12
	)
	_root.add_child(_defense_panel)
	UiKit.set_rect(
		_defense_panel, -18.0 - DEFENSE_PANEL_WIDTH, 68.0, -18.0, 68.0 + DEFENSE_PANEL_HEIGHT,
		1.0, 0.0, 1.0, 0.0
	)
	_register_panel(_defense_panel)
	var column := UiKit.vbox(4)
	_defense_panel.add_child(column)

	var header := UiKit.hbox(6)
	column.add_child(header)
	_defense_overline = UiKit.label("УПРАВЛЕНИЕ ЗАЩИТОЙ", _header_font, 11, UiKit.GOLD)
	_defense_overline.name = "DefenseOverline"
	_defense_overline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_defense_overline)
	var close_button := Button.new()
	close_button.name = "CloseDefense"
	close_button.text = "×"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(24.0, 22.0)
	UiKit.style_button(
		close_button, Color(1.0, 1.0, 1.0, 0.045), Color(1.0, 1.0, 1.0, 0.1),
		UiKit.MUTED_LIGHT, 6, 4.0, 0.0, UiKit.FONT_TITLE_BOLD, 18
	)
	close_button.pressed.connect(func() -> void: defense_close_requested.emit())
	header.add_child(close_button)

	_defense_title = UiKit.label("", UiKit.FONT_TITLE, 25, UiKit.CREAM)
	_defense_title.name = "DefenseTitle"
	column.add_child(_defense_title)
	_defense_status = UiKit.label("", UiKit.FONT_MEDIUM, 13, UiKit.MUTED)
	_defense_status.name = "DefenseStatus"
	_defense_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_defense_status)

	_defense_toggle = Button.new()
	_defense_toggle.name = "DefenseToggle"
	_defense_toggle.text = "Включить"
	_defense_toggle.focus_mode = Control.FOCUS_NONE
	_defense_toggle.custom_minimum_size = Vector2(0.0, 32.0)
	_defense_toggle.pressed.connect(_on_defense_toggle_pressed)
	column.add_child(_defense_toggle)

	column.add_child(UiKit.label("РЕЖИМ ПРИЦЕЛИВАНИЯ", _header_font, 11, UiKit.GOLD))
	var mode_row := UiKit.hbox(6)
	column.add_child(mode_row)
	for mode in ["manual", "nearest", "until_end"]:
		var button := Button.new()
		button.name = "DefenseMode_%s" % mode
		button.text = str(DEFENSE_MODE_LABELS.get(mode, mode))
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0.0, 30.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_defense_mode_pressed.bind(mode))
		mode_row.add_child(button)
		_defense_mode_buttons[mode] = button

	_defense_hint = UiKit.label("", UiKit.FONT_BODY, 12, UiKit.MUTED_LIGHT)
	_defense_hint.name = "DefenseModeHint"
	_defense_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_defense_hint.custom_minimum_size = Vector2(0.0, 32.0)
	column.add_child(_defense_hint)
	_defense_target = UiKit.label("", UiKit.FONT_MEDIUM, 13, UiKit.GOLD_BRIGHT)
	_defense_target.name = "DefenseTargetLabel"
	column.add_child(_defense_target)
	_defense_ability_button = ABILITY_BUTTON_SCRIPT.new()
	_defense_ability_button.name = "DefenseAbilityButton"
	_defense_ability_button.text = "Способность"
	_defense_ability_button.focus_mode = Control.FOCUS_NONE
	_defense_ability_button.custom_minimum_size = Vector2(0.0, 32.0)
	_defense_ability_button.pressed.connect(_on_defense_ability_pressed)
	UiKit.style_button(
		_defense_ability_button, Color(0.085, 0.12, 0.095, 0.97), Color(0.906, 0.745, 0.427, 0.42),
		UiKit.CREAM, 8, 10.0, 4.0, UiKit.FONT_BOLD, 13
	)
	column.add_child(_defense_ability_button)
	_defense_ability_note = UiKit.label("", UiKit.FONT_BODY, 11, UiKit.MUTED_LIGHT)
	_defense_ability_note.name = "DefenseAbilityNote"
	_defense_ability_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_defense_ability_note)
	var footer := UiKit.label(
		"Пробел — способность выбранной защиты. Клавиши 1–5 переключают защиты.",
		UiKit.FONT_BODY, 11, UiKit.MUTED
	)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(footer)


func _on_defense_toggle_pressed() -> void:
	if _defense_id != -1:
		defense_toggle_requested.emit(_defense_id)


func _on_defense_mode_pressed(mode: String) -> void:
	if _defense_id != -1:
		defense_mode_selected.emit(_defense_id, mode)


func _build_message() -> void:
	_message_panel = PanelContainer.new()
	_message_panel.name = "BattleMessage"
	_message_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message_panel.visible = false
	_root.add_child(_message_panel)
	# Ниже сводки защит (она занимает y 100–130) и левее панели защиты.
	UiKit.set_rect(_message_panel, -260.0, 140.0, 260.0, 180.0, 0.5, 0.0, 0.5, 0.0)
	_message_label = UiKit.label("", UiKit.FONT_MEDIUM, 15, UiKit.GOLD_BRIGHT)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.clip_text = true
	_message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message_panel.add_child(_message_label)


func _build_result_overlay() -> void:
	_result_overlay = ColorRect.new()
	_result_overlay.name = "BattleResult"
	_result_overlay.color = Color(0.02, 0.03, 0.025, 0.62)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	_root.add_child(_result_overlay)
	_result_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	UiKit.apply_panel(panel, Color(0.035, 0.055, 0.043, 0.99), Color(0.906, 0.745, 0.427, 0.5), 18, 1, 24.0, 18.0, 16)
	_result_overlay.add_child(panel)
	UiKit.set_rect(panel, -250.0, -116.0, 250.0, 116.0, 0.5, 0.5, 0.5, 0.5)
	var column := UiKit.vbox(8)
	panel.add_child(column)
	var overline := UiKit.label("ИТОГ ТРЕНИРОВОЧНОГО БОЯ", _header_font, 11, UiKit.GOLD)
	overline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(overline)
	_result_title = UiKit.label("Все постройки разрушены", UiKit.FONT_TITLE, 31, UiKit.GOLD_BRIGHT)
	_result_title.name = "BattleResultTitle"
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_title)
	_result_text = UiKit.label("", UiKit.FONT_BODY, 15, UiKit.MUTED_LIGHT)
	_result_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_text.name = "BattleResultText"
	column.add_child(_result_text)
	_result_button = Button.new()
	_result_button.name = "BattleResultExitButton"
	_result_button.text = "Вернуться в деревню"
	_result_button.focus_mode = Control.FOCUS_NONE
	_result_button.custom_minimum_size = Vector2(230.0, 42.0)
	_result_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UiKit.style_button(
		_result_button, Color(0.39, 0.28, 0.12, 0.98), Color(0.94, 0.82, 0.58, 0.76),
		Color(1.0, 0.94, 0.8, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 16
	)
	_result_button.pressed.connect(func() -> void: exit_requested.emit())
	column.add_child(_result_button)


# ----------------------------------------------------------------------------
# API сцены боя
# ----------------------------------------------------------------------------

func get_deploy_type() -> String:
	return _deploy_kind


func set_deploy_type(kind: String) -> void:
	_deploy_kind = kind
	_refresh_button_styles()


func set_defense_summary(text_value: String) -> void:
	if _defense_summary_panel == null:
		return
	_defense_summary_panel.visible = text_value != ""
	if _defense_summary_label.text != text_value:
		_defense_summary_label.text = text_value


func update_defense_panel(info: Dictionary) -> void:
	if info.is_empty():
		hide_defense_panel()
		return
	_defense_id = int(info.get("id", -1))
	_defense_active = bool(info.get("active", false))
	_defense_mode = str(info.get("mode", "nearest"))
	_defense_overline.text = "УПРАВЛЕНИЕ ЗАЩИТОЙ · СЛОТ %d" % int(info.get("slot", 0))
	_defense_title.text = str(info.get("title", ""))
	_defense_status.text = str(info.get("status", ""))
	_defense_status.add_theme_color_override("font_color", UiKit.GOLD_BRIGHT if _defense_active else UiKit.MUTED)
	_defense_target.text = str(info.get("target_text", ""))
	_defense_toggle.text = "Выключить" if _defense_active else "Включить"
	_defense_hint.text = str(DEFENSE_MODE_HINTS.get(_defense_mode, ""))
	var ability_available := bool(info.get("ability_available", false))
	if _defense_ability_button != null:
		_defense_ability_button.text = "Способность: %s" % str(info.get("ability_label", ""))
		_defense_ability_button.disabled = not ability_available
		_defense_ability_button.call(
			"set_cooldown_info", float(info.get("ability_cooldown_seconds", 0.0)),
			float(info.get("ability_total_seconds", 0.0)), ability_available, false
		)
	if _defense_ability_note != null:
		_defense_ability_note.text = str(info.get("ability_hint", ""))
	_defense_panel.visible = true
	if _defense_mode_style != _defense_mode:
		_refresh_defense_mode_styles()
	if not _defense_toggle_style_ready or _defense_toggle_style_active != _defense_active:
		_defense_toggle_style_active = _defense_active
		_defense_toggle_style_ready = true
		UiKit.style_button(
			_defense_toggle,
			Color(0.085, 0.12, 0.095, 0.97) if _defense_active else Color(0.39, 0.28, 0.12, 0.98),
			Color(0.906, 0.745, 0.427, 0.42) if _defense_active else Color(0.94, 0.82, 0.58, 0.76),
			UiKit.CREAM if _defense_active else Color(1.0, 0.94, 0.8, 1.0),
			8, 12.0, 5.0, UiKit.FONT_BOLD, 14
		)


func hide_defense_panel() -> void:
	if _defense_panel != null:
		_defense_panel.visible = false
	_defense_id = -1


func get_defense_panel_id() -> int:
	if _defense_panel != null and _defense_panel.visible:
		return _defense_id
	return -1


func _refresh_defense_mode_styles() -> void:
	_defense_mode_style = _defense_mode
	for mode in ["manual", "nearest", "until_end"]:
		var button: Button = _defense_mode_buttons.get(mode)
		if button == null:
			continue
		if mode == _defense_mode:
			UiKit.style_button(
				button, Color(0.5, 0.355, 0.155, 0.99), Color(1.0, 0.9, 0.68, 0.95),
				Color(1.0, 0.95, 0.82, 1.0), 8, 8.0, 4.0, UiKit.FONT_BOLD, 13
			)
		else:
			UiKit.style_button(
				button, Color(0.09, 0.125, 0.1, 0.97), Color(0.906, 0.745, 0.427, 0.3),
				UiKit.CREAM, 8, 8.0, 4.0, UiKit.FONT_MEDIUM, 13
			)


func refresh_attack_abilities(infos: Dictionary) -> void:
	## Состояние кнопок способностей воинов: готовность и круг перезарядки.
	for kind in BattleState.TRAINABLE_KINDS:
		var button: Button = _attack_ability_buttons.get(kind)
		if button == null:
			continue
		_refresh_one_attack_ability_button(kind, button, infos.get(kind, {}) as Dictionary, _attack_ability_styles)
	if _hero_ability_button != null:
		var hero_info: Dictionary = infos.get(BattleState.ATTACK_HERO_KIND, {}) as Dictionary
		# Без Алтаря героя в атаке нет — не показываем и его способность.
		# Если Алтарь есть, кнопка видна сразу, но disabled до высадки героя.
		var hero_visible := bool(hero_info.get("hero_available", false)) or int(hero_info.get("alive", 0)) > 0
		_hero_ability_button.visible = hero_visible
		if hero_visible:
			_refresh_one_attack_ability_button(
				BattleState.ATTACK_HERO_KIND, _hero_ability_button, hero_info, _hero_ability_styles
			)


func _refresh_one_attack_ability_button(
	kind: String, button: Button, info: Dictionary, styles: Dictionary
) -> void:
	var ability_id := str(info.get("ability_id", ""))
	# У Кирилла способности больше нет — его кнопка не занимает место в HUD.
	button.visible = ability_id != ""
	if ability_id == "":
		button.disabled = true
		button.call("set_cooldown_info", 0.0, 0.0, false, false)
		return
	var fighter: Dictionary = (GameData.balance.get("fighters", {}) as Dictionary).get(kind, {}) as Dictionary
	var fighter_name := str(fighter.get("label", kind))
	var unlocked := bool(info.get("unlocked", true))
	var unlock_level := int(info.get("unlock_brewery_level", 1))
	if unlocked:
		button.text = "%s: %s" % [fighter_name, AbilityTexts.label(GameData.balance, kind)]
		button.tooltip_text = "%s — %s" % [fighter_name, AbilityTexts.fighter_hint(GameData.balance, kind)]
	else:
		button.text = "%s: %s (Пивоварня %d)" % [
			fighter_name, AbilityTexts.label(GameData.balance, kind), unlock_level
		]
		button.tooltip_text = (
			"%s — %s. Откроется на %d уровне Пивоварни."
			% [fighter_name, AbilityTexts.fighter_hint(GameData.balance, kind), unlock_level]
		)
	var alive_count := int(info.get("alive", 0))
	var ready := bool(info.get("ready", false))
	if not unlocked or alive_count <= 0:
		button.disabled = true
		button.call("set_cooldown_info", 0.0, 0.0, false, false)
		var empty_style := "locked" if not unlocked else "empty"
		if str(styles.get(kind, "")) != empty_style:
			styles[kind] = empty_style
			UiKit.style_button(
				button, Color(0.13, 0.14, 0.12, 0.55), Color(1.0, 1.0, 1.0, 0.08),
				UiKit.MUTED, 8, 8.0, 4.0, UiKit.FONT_MEDIUM, 13
			)
		return
	button.disabled = not ready
	button.call(
		"set_cooldown_info", float(info.get("cooldown_seconds", 0.0)),
		float(info.get("cooldown_total_seconds", 0.0)), ready, false
	)
	var style_key := "ready" if ready else "cooling"
	if str(styles.get(kind, "")) == style_key:
		return
	styles[kind] = style_key
	match style_key:
		"ready":
			UiKit.style_button(
				button, Color(0.085, 0.12, 0.095, 0.97), Color(0.906, 0.745, 0.427, 0.36),
				UiKit.CREAM, 8, 8.0, 4.0, UiKit.FONT_MEDIUM, 13
			)
		_:
			UiKit.style_button(
				button, Color(0.11, 0.13, 0.11, 0.6), Color(1.0, 1.0, 1.0, 0.07),
				UiKit.MUTED, 8, 8.0, 4.0, UiKit.FONT_MEDIUM, 13
			)


func refresh_reserve(battle: BattleState) -> void:
	var balance_data: Dictionary = battle.balance
	for kind in BattleState.TRAINABLE_KINDS:
		var button: Button = _deploy_buttons.get(kind)
		if button == null:
			continue
		var count := int(battle.reserve.get(kind, 0))
		var fighter_name := str(balance_data["fighters"][kind].get("label", kind))
		var text := "%s  ×%d" % [fighter_name, count]
		if button.text != text:
			button.text = text
		button.disabled = count <= 0
	if _hero_deploy_button != null:
		_hero_available = battle.attacker_artem_available and not battle.attacker_artem_deployed
		var hero_text := "Артём  ×%d" % (1 if _hero_available else 0)
		if _hero_deploy_button.text != hero_text:
			_hero_deploy_button.text = hero_text
		_hero_deploy_button.disabled = not _hero_available
		if not battle.attacker_artem_available:
			_hero_deploy_button.tooltip_text = "Нужен Алтарь Артёма в атакующей деревне"
		elif battle.attacker_artem_deployed:
			_hero_deploy_button.tooltip_text = "Артём уже высажен в этом бою"
		else:
			_hero_deploy_button.tooltip_text = "Герой атаки: здоровье 1800, урон 220, высадка на зелёной клетке вдали от зданий"
	_refresh_button_styles()


func _refresh_button_styles() -> void:
	for kind in BattleState.TRAINABLE_KINDS:
		var button: Button = _deploy_buttons.get(kind)
		if button == null:
			continue
		if kind == _deploy_kind:
			UiKit.style_button(
				button, Color(0.5, 0.355, 0.155, 0.99), Color(1.0, 0.9, 0.68, 0.95),
				Color(1.0, 0.95, 0.82, 1.0), 9, 10.0, 5.0, UiKit.FONT_BOLD, 14
			)
		else:
			UiKit.style_button(
				button, Color(0.095, 0.13, 0.105, 0.97), Color(0.906, 0.745, 0.427, 0.32),
				UiKit.CREAM, 9, 10.0, 5.0, UiKit.FONT_MEDIUM, 14
			)
	if _hero_deploy_button != null:
		if _deploy_kind == BattleState.ATTACK_HERO_KIND:
			UiKit.style_button(
				_hero_deploy_button, Color(0.5, 0.355, 0.155, 0.99), Color(1.0, 0.9, 0.68, 0.95),
				Color(1.0, 0.95, 0.82, 1.0), 9, 10.0, 5.0, UiKit.FONT_BOLD, 14
			)
		elif _hero_available:
			UiKit.style_button(
				_hero_deploy_button, Color(0.095, 0.13, 0.105, 0.97), Color(0.906, 0.745, 0.427, 0.32),
				UiKit.CREAM, 9, 10.0, 5.0, UiKit.FONT_MEDIUM, 14
			)
		else:
			UiKit.style_button(
				_hero_deploy_button, Color(0.13, 0.14, 0.12, 0.55), Color(1.0, 1.0, 1.0, 0.08),
				UiKit.MUTED, 9, 10.0, 5.0, UiKit.FONT_MEDIUM, 14
			)


func set_selection_info(text_value: String) -> void:
	if _selection_label != null and _selection_label.text != text_value:
		_selection_label.text = text_value


func set_selection_box(rect: Rect2, visible_now: bool) -> void:
	_selection_box.position = rect.position
	_selection_box.size = rect.size
	_selection_box.visible = visible_now and rect.size.x > 1.0 and rect.size.y > 1.0


func show_message(text_value: String, tone: String = "info", hold_seconds: float = 2.4) -> void:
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
	UiKit.apply_panel(_message_panel, Color(0.035, 0.055, 0.043, 0.975), border, 12, 1, 16.0, 6.0, 8)
	_message_label.text = text_value
	_message_label.add_theme_color_override("font_color", text_color)
	_message_panel.visible = true
	get_tree().create_timer(hold_seconds).timeout.connect(_hide_message.bind(serial))


func _hide_message(serial: int) -> void:
	if serial == _message_serial and is_instance_valid(_message_panel):
		_message_panel.visible = false


func show_result(title_value: String, text_value: String) -> void:
	_result_title.text = title_value
	_result_text.text = text_value
	_result_overlay.visible = true


func is_result_visible() -> bool:
	return _result_overlay != null and _result_overlay.visible


func is_pointer_over_ui(screen_pos: Vector2) -> bool:
	if _result_overlay != null and _result_overlay.visible:
		return true
	for panel in _panels:
		if is_instance_valid(panel) and panel.visible and panel.get_global_rect().has_point(screen_pos):
			return true
	return false
