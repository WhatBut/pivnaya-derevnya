extends PanelContainer
## Компактная панель армии деревни (этап 3): три карточки воинов, счётчик мест
## из Бара, найм за ресурсы. Все числа и тексты ролей — из data/balance.json.

signal train_requested(kind: String)
signal close_requested

var _header_font: FontVariation
var _slots_label: Label
var _cards: Dictionary = {}
var _state: VillageState = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_header_font = UiKit.spaced_font(UiKit.FONT_BOLD, 1)
	UiKit.apply_panel(
		self, Color(0.035, 0.055, 0.043, 0.988), Color(0.906, 0.745, 0.427, 0.42),
		16, 1, 18.0, 12.0, 14
	)
	var column := UiKit.vbox(8)
	add_child(column)

	var header := UiKit.hbox(8)
	column.add_child(header)
	var overline := UiKit.label("АРМИЯ · НАЙМ ВОИНОВ", _header_font, 11, UiKit.GOLD)
	overline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(overline)
	_slots_label = UiKit.label("Мест: 0 / 0", UiKit.FONT_MEDIUM, 14, UiKit.CREAM)
	_slots_label.name = "ArmySlotsLabel"
	header.add_child(_slots_label)
	var close_button := Button.new()
	close_button.name = "CloseArmy"
	close_button.text = "×"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.custom_minimum_size = Vector2(24.0, 22.0)
	UiKit.style_button(
		close_button, Color(1.0, 1.0, 1.0, 0.045), Color(1.0, 1.0, 1.0, 0.1),
		UiKit.MUTED_LIGHT, 6, 4.0, 0.0, UiKit.FONT_TITLE_BOLD, 18
	)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close_button)

	var cards_row := UiKit.hbox(8)
	column.add_child(cards_row)
	var balance_data: Dictionary = GameData.balance
	for kind in VillageState.TRAINABLE_KINDS:
		_build_card(cards_row, kind, balance_data)

	var hint := UiKit.label(
		"Воины хранятся в деревне и расходуются из армии при высадке в бою. Лимит мест задаёт Бар и его уровень.",
		UiKit.FONT_BODY, 13, UiKit.MUTED
	)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)


func _build_card(parent: HBoxContainer, kind: String, balance_data: Dictionary) -> void:
	var fighter: Dictionary = balance_data["fighters"][kind]
	var card := PanelContainer.new()
	card.name = "ArmyCard_%s" % kind
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.apply_panel(card, Color(0.075, 0.108, 0.087, 0.92), Color(1, 1, 1, 0.09), 12, 1, 12.0, 8.0, 0)
	parent.add_child(card)
	var column := UiKit.vbox(3)
	card.add_child(column)

	var top := UiKit.hbox(6)
	column.add_child(top)
	var title := UiKit.label(str(fighter.get("label", kind)), UiKit.FONT_TITLE, 22, UiKit.CREAM)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var count_label := UiKit.label("0", UiKit.FONT_BOLD, 16, UiKit.GOLD_BRIGHT)
	count_label.tooltip_text = "В армии"
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(count_label)

	var role := UiKit.label(str(fighter.get("role", "")), UiKit.FONT_BODY, 13, UiKit.MUTED_LIGHT)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(role)

	var slots := int(fighter.get("army_slots", 0))
	var cost: Dictionary = fighter.get("cost", {}) as Dictionary
	var cost_text := _cost_string(cost)
	var details := UiKit.label("%d мест · %s" % [slots, cost_text], UiKit.FONT_MEDIUM, 13, UiKit.GOLD)
	column.add_child(details)

	var status := UiKit.label("", UiKit.FONT_BODY, 12, UiKit.MUTED)
	status.name = "ArmyStatus"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.clip_text = true
	column.add_child(status)

	var button := Button.new()
	button.name = "Train_%s" % kind
	button.text = "Нанять"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0.0, 32.0)
	UiKit.style_button(
		button, Color(0.39, 0.28, 0.12, 0.98), Color(0.94, 0.82, 0.58, 0.76),
		Color(1.0, 0.94, 0.8, 1.0), 8, 12.0, 4.0, UiKit.FONT_BOLD, 14
	)
	button.pressed.connect(func() -> void: train_requested.emit(kind))
	column.add_child(button)
	_cards[kind] = {"button": button, "count": count_label, "status": status}


func _cost_string(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource_id in VillageState.RESOURCE_IDS:
		var amount := int(cost.get(resource_id, 0))
		if amount > 0:
			parts.append("%s %s" % [VillageState.format_int(amount), str(UiKit.RESOURCE_GENITIVE.get(resource_id, resource_id))])
	return " · ".join(parts) if not parts.is_empty() else "бесплатно"


func show_for(state: VillageState) -> void:
	refresh(state)
	visible = true


func hide_panel() -> void:
	visible = false


func refresh(state: VillageState) -> void:
	_state = state
	if state == null:
		return
	_slots_label.text = "Мест: %d / %d" % [state.army_slots_used(), state.army_slots_total()]
	for kind in VillageState.TRAINABLE_KINDS:
		var entry: Dictionary = _cards.get(kind, {})
		if entry.is_empty():
			continue
		var check := state.check_train(kind)
		var ok := bool(check["ok"])
		(entry["button"] as Button).disabled = not ok
		(entry["count"] as Label).text = "В армии: %d" % int(state.army.get(kind, 0))
		var status_label: Label = entry["status"]
		if ok:
			status_label.text = "Готов к найму"
			status_label.add_theme_color_override("font_color", UiKit.SUCCESS)
		else:
			status_label.text = str(check.get("message", "Найм недоступен"))
			status_label.add_theme_color_override("font_color", Color(0.95, 0.67, 0.58, 1.0))
