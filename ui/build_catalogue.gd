extends PanelContainer
## Компактная нижняя панель строительства: вкладки и ряд небольших карточек
## с миниатюрами. Описание каждой постройки открывается кнопкой «i».

signal chosen(kind: String)
signal info_requested(kind: String)
signal cancel_requested
signal tab_selected(tab_id: String)

const BUILD_CARD_SCRIPT: Script = preload("res://ui/build_card.gd")
const CATEGORIES := [
	{
		"id": "economy", "title": "Экономика",
		"kinds": ["melnik_well", "badlight_well", "melnik_storage", "badlight_storage", "bar"],
	},
	{
		"id": "defense", "title": "Защита",
		"kinds": ["cannon", "crane", "altar"],
	},
	{
		"id": "walls", "title": "Стены",
		"kinds": ["wall"],
	},
]

var _state: VillageState = null
var _active_tab := "economy"
var _selected_kind := ""
var _header_font: FontVariation
var _tab_buttons: Dictionary = {}
var _cards_row: HBoxContainer
var _cards: Dictionary = {}
var _tabs_row: HBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_header_font = UiKit.spaced_font(UiKit.FONT_BOLD, 1)
	UiKit.apply_panel(
		self, Color(0.035, 0.055, 0.043, 0.982), Color(0.906, 0.745, 0.427, 0.32),
		16, 1, 18.0, 11.0, 12
	)
	var column := UiKit.vbox(8)
	add_child(column)

	var header := UiKit.hbox(8)
	column.add_child(header)
	var heading := UiKit.label("СТРОИТЕЛЬСТВО", _header_font, 11, UiKit.GOLD)
	header.add_child(heading)
	var header_spacer := Control.new()
	header_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_spacer)

	_tabs_row = UiKit.hbox(5)
	header.add_child(_tabs_row)
	for category in CATEGORIES:
		var tab_button := Button.new()
		tab_button.name = "Tab_%s" % str(category["id"])
		tab_button.text = str(category["title"])
		tab_button.focus_mode = Control.FOCUS_NONE
		tab_button.pressed.connect(_on_tab_pressed.bind(str(category["id"])))
		_tabs_row.add_child(tab_button)
		_tab_buttons[str(category["id"])] = tab_button
	header.add_child(UiKit.gap(4.0))
	var cancel_button := Button.new()
	cancel_button.name = "Cancel"
	cancel_button.text = "Отмена · Esc"
	cancel_button.focus_mode = Control.FOCUS_NONE
	UiKit.style_button(
		cancel_button, Color(1.0, 1.0, 1.0, 0.055), Color(1.0, 1.0, 1.0, 0.13),
		UiKit.MUTED_LIGHT, 8, 10.0, 4.0, UiKit.FONT_MEDIUM, 13
	)
	cancel_button.pressed.connect(func() -> void: cancel_requested.emit())
	header.add_child(cancel_button)

	_cards_row = UiKit.hbox(8)
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_cards_row)
	_refresh_tab_styles()


func refresh(state: VillageState) -> void:
	_state = state
	if _cards.is_empty() and _cards_row.get_child_count() == 0:
		_rebuild_cards()
	for card in _cards.values():
		card.refresh(state)


func open_for(state: VillageState, kind: String = "") -> void:
	_state = state
	if kind != "":
		var category := _category_of(kind)
		if category != "" and category != _active_tab:
			_active_tab = category
			_refresh_tab_styles()
		_selected_kind = kind
	else:
		_selected_kind = ""
	_rebuild_cards()


func set_selected_kind(kind: String) -> void:
	_selected_kind = kind
	if kind != "":
		var category := _category_of(kind)
		if category != "" and category != _active_tab:
			_active_tab = category
			_refresh_tab_styles()
			_rebuild_cards()
			return
	for card_kind in _cards.keys():
		(_cards[card_kind] as Control).call("set_selected", card_kind == kind)


func get_active_tab() -> String:
	return _active_tab


func get_selected_kind() -> String:
	return _selected_kind


func _category_of(kind: String) -> String:
	for category in CATEGORIES:
		if kind in (category["kinds"] as Array):
			return str(category["id"])
	return ""


func _kinds_for_active_tab() -> Array:
	for category in CATEGORIES:
		if str(category["id"]) == _active_tab:
			return category["kinds"] as Array
	return []


func _rebuild_cards() -> void:
	for child in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	_cards.clear()
	if _state == null:
		return
	for kind_value in _kinds_for_active_tab():
		var kind := str(kind_value)
		var card = BUILD_CARD_SCRIPT.new()
		card.setup(kind, _state.balance)
		card.refresh(_state)
		card.set_selected(kind == _selected_kind)
		card.chosen.connect(_on_card_chosen)
		card.info_requested.connect(_on_info_requested)
		_cards_row.add_child(card)
		_cards[kind] = card


func _refresh_tab_styles() -> void:
	for category in CATEGORIES:
		var tab_id := str(category["id"])
		var tab_button: Button = _tab_buttons[tab_id]
		if tab_id == _active_tab:
			UiKit.style_button(
				tab_button, Color(0.24, 0.19, 0.1, 0.92), Color(0.94, 0.82, 0.58, 0.72),
				UiKit.GOLD_BRIGHT, 8, 11.0, 4.0, UiKit.FONT_BOLD, 13
			)
		else:
			UiKit.style_button(
				tab_button, Color(1.0, 1.0, 1.0, 0.035), Color(1.0, 1.0, 1.0, 0.085),
				UiKit.MUTED_LIGHT, 8, 11.0, 4.0, UiKit.FONT_MEDIUM, 13
			)


func _on_tab_pressed(tab_id: String) -> void:
	if _active_tab == tab_id:
		return
	_active_tab = tab_id
	_selected_kind = ""
	_refresh_tab_styles()
	_rebuild_cards()
	tab_selected.emit(tab_id)


func _on_card_chosen(kind: String) -> void:
	chosen.emit(kind)


func _on_info_requested(kind: String) -> void:
	info_requested.emit(kind)
