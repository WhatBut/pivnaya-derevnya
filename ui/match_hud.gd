extends CanvasLayer
## HUD матча этапа 6: верхняя панель (раунд, роль, фаза, таймер, звёзды и
## процент разрушения), подсказка защитника, итог раунда и итог матча с
## наградами. Данные только читает из MatchState; действия сообщает сигналами.

signal start_battle_requested
signal next_round_requested
signal finish_requested

const STAR_ROW_SCRIPT: Script = preload("res://ui/star_row.gd")
const DIFFICULTY_LABELS := {"easy": "Лёгкий", "medium": "Средний", "hard": "Сложный"}
const DEFENDER_PREP_HINT := "ПОДГОТОВКА · Клик по сооружению — выбрать · 1–5 — вкл/выкл · режимы — в панели защиты. В ручном режиме клик по врагу назначает цель. Нажмите «Начать бой» или дождитесь конца отсчёта."
const DEFENDER_BATTLE_HINT := "ЗАЩИТА · Клик по сооружению — панель · 1–5 — вкл/выкл · Пробел — способность · в ручном режиме клик по врагу — цель."

var _root: Control
var _header_font: FontVariation
var _bar: PanelContainer
var _round_label: Label
var _role_label: Label
var _phase_label: Label
var _timer_label: Label
var _stars_bar
var _percent_label: Label
var _start_button: Button
var _defender_hint_panel: PanelContainer
var _defender_hint_label: Label
var _round_overlay: ColorRect
var _round_title: Label
var _round_subtitle: Label
var _round_stars
var _round_stats: Label
var _round_note: Label
var _round_button: Button
var _match_overlay: ColorRect
var _match_title: Label
var _match_subtitle: Label
var _player_attack_stars
var _opponent_attack_stars
var _player_attack_label: Label
var _opponent_attack_label: Label
var _match_reward_label: Label
var _match_note_label: Label
var _match_button: Button


func _ready() -> void:
	layer = 20
	_header_font = UiKit.spaced_font(UiKit.FONT_BOLD, 1)
	_root = Control.new()
	_root.name = "MatchHudRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_top_bar()
	_build_defender_hint()
	_build_round_overlay()
	_build_match_overlay()


# ---------------------------------------------------------------------------
# Верхняя панель матча
# ---------------------------------------------------------------------------

func _build_top_bar() -> void:
	_bar = PanelContainer.new()
	_bar.name = "MatchTopBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	UiKit.apply_panel(
		_bar, Color(0.03, 0.05, 0.038, 0.97), Color(0.906, 0.745, 0.427, 0.5),
		14, 1, 16.0, 8.0, 10
	)
	_root.add_child(_bar)
	# Панель слева, правее начинается панель защиты (x ≈ 906), поэтому не
	# перекрываем её кнопкой «Начать бой» и звёздами.
	UiKit.set_rect(_bar, 18.0, 14.0, 898.0, 98.0)
	var row := UiKit.hbox(16)
	_bar.add_child(row)

	var left := UiKit.vbox(0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(left)
	_round_label = UiKit.label("МАТЧ · РАУНД 1 ИЗ 2", _header_font, 11, UiKit.GOLD)
	_round_label.name = "MatchRoundLabel"
	left.add_child(_round_label)
	_role_label = UiKit.label("ВЫ АТАКУЕТЕ", UiKit.FONT_TITLE, 23, UiKit.CREAM)
	_role_label.name = "MatchRoleLabel"
	left.add_child(_role_label)

	var timer_box := UiKit.vbox(0)
	timer_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(timer_box)
	_phase_label = UiKit.label("ПОДГОТОВКА", _header_font, 11, UiKit.GOLD)
	_phase_label.name = "MatchPhaseLabel"
	_phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_box.add_child(_phase_label)
	_timer_label = UiKit.label("00:30", UiKit.FONT_TITLE, 27, UiKit.GOLD_BRIGHT)
	_timer_label.name = "MatchTimerLabel"
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.custom_minimum_size = Vector2(92.0, 0.0)
	timer_box.add_child(_timer_label)

	var score_box := UiKit.vbox(1)
	score_box.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(score_box)
	_stars_bar = STAR_ROW_SCRIPT.new()
	_stars_bar.name = "MatchStars"
	_stars_bar.set_radius(10.0)
	_stars_bar.set_stars(0, 3)
	score_box.add_child(_stars_bar)
	_percent_label = UiKit.label("Разрушено: 0%", UiKit.FONT_MEDIUM, 12, UiKit.MUTED_LIGHT)
	_percent_label.name = "MatchPercentLabel"
	_percent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_box.add_child(_percent_label)

	_start_button = Button.new()
	_start_button.name = "MatchStartButton"
	_start_button.text = "Начать бой"
	_start_button.focus_mode = Control.FOCUS_NONE
	_start_button.custom_minimum_size = Vector2(162.0, 36.0)
	_start_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiKit.style_button(
		_start_button, Color(0.42, 0.3, 0.13, 0.98), Color(0.95, 0.82, 0.58, 0.8),
		Color(1.0, 0.94, 0.8, 1.0), 10, 14.0, 6.0, UiKit.FONT_BOLD, 15
	)
	_start_button.pressed.connect(func() -> void: start_battle_requested.emit())
	row.add_child(_start_button)


func _build_defender_hint() -> void:
	_defender_hint_panel = PanelContainer.new()
	_defender_hint_panel.name = "MatchDefenderHint"
	_defender_hint_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_defender_hint_panel.visible = false
	UiKit.apply_panel(
		_defender_hint_panel, Color(0.035, 0.055, 0.043, 0.96), Color(0.906, 0.745, 0.427, 0.3),
		11, 1, 16.0, 5.0, 0
	)
	_root.add_child(_defender_hint_panel)
	UiKit.set_rect(_defender_hint_panel, -470.0, -60.0, 470.0, -14.0, 0.5, 1.0, 0.5, 1.0)
	_defender_hint_label = UiKit.label("", UiKit.FONT_MEDIUM, 12, UiKit.MUTED_LIGHT)
	_defender_hint_label.name = "MatchDefenderHintLabel"
	_defender_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_defender_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_defender_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_defender_hint_panel.add_child(_defender_hint_label)


# ---------------------------------------------------------------------------
# Оверлеи итогов
# ---------------------------------------------------------------------------

func _make_overlay(node_name: String, dim_alpha: float) -> ColorRect:
	var overlay := ColorRect.new()
	overlay.name = node_name
	overlay.color = Color(0.02, 0.03, 0.025, dim_alpha)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return overlay


func _make_centered_panel(
	parent: Control, left: float, top: float, right: float, bottom: float,
	bg: Color, border: Color, pad: float = 24.0, shadow: int = 16
) -> PanelContainer:
	var panel := PanelContainer.new()
	UiKit.apply_panel(panel, bg, border, 18, 1, pad, 16.0, shadow)
	parent.add_child(panel)
	UiKit.set_rect(panel, left, top, right, bottom, 0.5, 0.5, 0.5, 0.5)
	return panel


func _make_message_button(text_value: String, node_name: String, accent: bool = false) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(260.0, 42.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if accent:
		UiKit.style_button(
			button, Color(0.42, 0.3, 0.13, 0.98), Color(0.95, 0.82, 0.58, 0.8),
			Color(1.0, 0.94, 0.8, 1.0), 10, 16.0, 6.0, UiKit.FONT_BOLD, 16
		)
	else:
		UiKit.style_button(
			button, Color(0.085, 0.12, 0.095, 0.98), Color(0.906, 0.745, 0.427, 0.45),
			UiKit.CREAM, 10, 16.0, 6.0, UiKit.FONT_BOLD, 16
		)
	return button


func _build_round_overlay() -> void:
	_round_overlay = _make_overlay("MatchRoundOverlay", 0.66)
	var panel := _make_centered_panel(
		_round_overlay, -280.0, -175.0, 280.0, 175.0,
		Color(0.03, 0.05, 0.038, 0.99), Color(0.906, 0.745, 0.427, 0.55)
	)
	var column := UiKit.vbox(8)
	panel.add_child(column)
	var overline := UiKit.label("ИТОГ РАУНДА", _header_font, 11, UiKit.GOLD)
	overline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(overline)
	_round_title = UiKit.label("Раунд 1 завершён", UiKit.FONT_TITLE, 32, UiKit.CREAM)
	_round_title.name = "MatchRoundTitle"
	_round_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_round_title)
	_round_subtitle = UiKit.label("", UiKit.FONT_MEDIUM, 15, UiKit.MUTED_LIGHT)
	_round_subtitle.name = "MatchRoundSubtitle"
	_round_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_round_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_round_subtitle)
	_round_stars = STAR_ROW_SCRIPT.new()
	_round_stars.name = "MatchRoundStars"
	_round_stars.set_radius(17.0)
	_round_stars.set_stars(0, 3)
	_round_stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_round_stars)
	_round_stats = UiKit.label("", UiKit.FONT_MEDIUM, 15, UiKit.CREAM)
	_round_stats.name = "MatchRoundStats"
	_round_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_round_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_round_stats)
	_round_note = UiKit.label("", UiKit.FONT_BODY, 13, UiKit.MUTED_LIGHT)
	_round_note.name = "MatchRoundNote"
	_round_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_round_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_round_note)
	_round_button = _make_message_button("Ко второму раунду", "MatchNextRoundButton", true)
	_round_button.pressed.connect(func() -> void: next_round_requested.emit())
	column.add_child(_round_button)


func _build_match_overlay() -> void:
	_match_overlay = _make_overlay("MatchFinalOverlay", 0.78)
	var panel := _make_centered_panel(
		_match_overlay, -390.0, -235.0, 390.0, 235.0,
		Color(0.03, 0.05, 0.038, 0.995), Color(0.906, 0.745, 0.427, 0.62), 24.0, 18
	)
	var column := UiKit.vbox(7)
	panel.add_child(column)
	var overline := UiKit.label("ИТОГ МАТЧА", _header_font, 11, UiKit.GOLD)
	overline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(overline)
	_match_title = UiKit.label("Победа!", UiKit.FONT_TITLE_BOLD, 40, UiKit.GOLD_BRIGHT)
	_match_title.name = "MatchFinalTitle"
	_match_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_match_title)
	_match_subtitle = UiKit.label("", UiKit.FONT_MEDIUM, 14, UiKit.MUTED_LIGHT)
	_match_subtitle.name = "MatchFinalSubtitle"
	_match_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_match_subtitle)

	var attacks_row := UiKit.hbox(18)
	column.add_child(attacks_row)
	var left := UiKit.vbox(3)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attacks_row.add_child(left)
	var left_caption := UiKit.label("ВАША АТАКА", _header_font, 11, UiKit.GOLD)
	left.add_child(left_caption)
	_player_attack_stars = STAR_ROW_SCRIPT.new()
	_player_attack_stars.name = "MatchPlayerAttackStars"
	_player_attack_stars.set_radius(14.0)
	_player_attack_stars.set_stars(0, 3)
	left.add_child(_player_attack_stars)
	_player_attack_label = UiKit.label("", UiKit.FONT_MEDIUM, 13, UiKit.CREAM)
	_player_attack_label.name = "MatchPlayerAttackLabel"
	_player_attack_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_player_attack_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(_player_attack_label)

	var right := UiKit.vbox(3)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attacks_row.add_child(right)
	var right_caption := UiKit.label("АТАКА СОПЕРНИКА", _header_font, 11, UiKit.GOLD)
	right.add_child(right_caption)
	_opponent_attack_stars = STAR_ROW_SCRIPT.new()
	_opponent_attack_stars.name = "MatchOpponentAttackStars"
	_opponent_attack_stars.set_radius(14.0)
	_opponent_attack_stars.set_stars(0, 3)
	right.add_child(_opponent_attack_stars)
	_opponent_attack_label = UiKit.label("", UiKit.FONT_MEDIUM, 13, UiKit.CREAM)
	_opponent_attack_label.name = "MatchOpponentAttackLabel"
	_opponent_attack_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_opponent_attack_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_opponent_attack_label)

	var rewards_caption := UiKit.label("НАГРАДЫ И ПОТЕРИ", _header_font, 11, UiKit.GOLD)
	column.add_child(rewards_caption)
	_match_reward_label = UiKit.label("", UiKit.FONT_MEDIUM, 13, UiKit.CREAM)
	_match_reward_label.name = "MatchRewardLabel"
	_match_reward_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_reward_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_match_reward_label)
	_match_note_label = UiKit.label("", UiKit.FONT_BODY, 12, UiKit.MUTED_LIGHT)
	_match_note_label.name = "MatchNoteLabel"
	_match_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_note_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_match_note_label)
	_match_button = _make_message_button("Вернуться в деревню", "MatchFinishButton", true)
	_match_button.pressed.connect(func() -> void: finish_requested.emit())
	column.add_child(_match_button)


# ---------------------------------------------------------------------------
# Обновление из MatchState
# ---------------------------------------------------------------------------

func refresh(match_state: MatchState) -> void:
	if match_state == null:
		return
	var phase := match_state.phase
	var role := match_state.player_role()
	_bar.visible = phase != "match_over"
	var round_caption := "МАТЧ · РАУНД %d ИЗ %d" % [
		match_state.round_index + 1, match_state.total_rounds(),
	]
	if str(match_state.bot_difficulty) != "":
		round_caption += " · БОТ: %s" % str(
			DIFFICULTY_LABELS.get(str(match_state.bot_difficulty), str(match_state.bot_difficulty))
		).to_upper()
	if str(match_state.network_role) == "host":
		round_caption += " · СЕТЬ: ХОЗЯИН"
	elif str(match_state.network_role) == "guest":
		round_caption += " · СЕТЬ: ГОСТЬ"
	if str(match_state.opponent_label) != "":
		round_caption += " · СОПЕРНИК: %s" % str(match_state.opponent_label).to_upper()
	_round_label.text = round_caption
	_role_label.text = "ВЫ АТАКУЕТЕ" if role == "attacker" else "ВЫ ЗАЩИЩАЕТЕ"
	match phase:
		"preparation":
			_phase_label.text = "ПОДГОТОВКА"
			_timer_label.text = _format_clock(match_state.prep_seconds_left)
		"battle":
			_phase_label.text = "БОЙ"
			_timer_label.text = _format_clock(match_state.battle_seconds_left)
		_:
			_phase_label.text = "ИТОГ"
			_timer_label.text = "00:00"
	_start_button.visible = phase == "preparation"
	_stars_bar.set_stars(match_state.current_stars())
	_percent_label.text = "Разрушено: %d%%" % _percent_int(match_state.current_destruction_percent())
	_defender_hint_panel.visible = role == "defender" and (phase == "preparation" or phase == "battle")
	if _defender_hint_panel.visible:
		_defender_hint_label.text = DEFENDER_PREP_HINT if phase == "preparation" else DEFENDER_BATTLE_HINT

	_round_overlay.visible = phase == "round_over"
	if phase == "round_over" and not match_state.round_result.is_empty():
		_fill_round_result(match_state)
	_match_overlay.visible = phase == "match_over"
	if phase == "match_over" and not match_state.match_result.is_empty():
		_fill_match_result(match_state)


func _fill_round_result(match_state: MatchState) -> void:
	var result := match_state.round_result
	var attacker_side := str(result.get("attacker", ""))
	_round_title.text = "Раунд %d завершён" % int(result.get("round", 1))
	if attacker_side == MatchState.SIDE_PLAYER:
		_round_subtitle.text = "Вы атаковали деревню соперника. Теперь вы защищаете свою."
	else:
		_round_subtitle.text = "Соперник атаковал вашу деревню."
	_round_stars.set_stars(int(result.get("stars", 0)), 3)
	_round_stats.text = _attack_stats_text(result)
	_round_note.text = "Награды за матч будут начислены после второго раунда. Постройки после боя восстанавливаются бесплатно."
	_round_button.text = "Ко второму раунду"


func _fill_match_result(match_state: MatchState) -> void:
	var player_attack: Dictionary = match_state.match_result.get("player_attack", {}) as Dictionary
	var opponent_attack: Dictionary = match_state.match_result.get("opponent_attack", {}) as Dictionary
	var winner := str(match_state.match_result.get("winner", "draw"))
	match winner:
		"player":
			_match_title.text = "Победа!"
			_match_title.add_theme_color_override("font_color", UiKit.GOLD_BRIGHT)
			_match_subtitle.text = "Ваша атака оказалась сильнее: сравнили звёзды, процент разрушения и время до результата."
		"opponent":
			_match_title.text = "Поражение"
			_match_title.add_theme_color_override("font_color", Color(0.9, 0.57, 0.43, 1.0))
			_match_subtitle.text = "Соперник атаковал успешнее по звёздам, проценту разрушения или времени до результата."
		_:
			_match_title.text = "Ничья"
			_match_title.add_theme_color_override("font_color", UiKit.CREAM)
			_match_subtitle.text = "Полное равенство атак: звёзды, процент разрушения и время до результата совпали."
	_player_attack_stars.set_stars(int(player_attack.get("stars", 0)), 3)
	_opponent_attack_stars.set_stars(int(opponent_attack.get("stars", 0)), 3)
	_player_attack_label.text = _attack_columns_text(player_attack)
	_opponent_attack_label.text = _attack_columns_text(opponent_attack)
	var report: Dictionary = match_state.rewards.get("player", {}) as Dictionary
	_match_reward_label.text = _rewards_text(report, match_state.balance)
	_match_note_label.text = _match_note_text(match_state)
	_match_button.text = "Вернуться в деревню"


# ---------------------------------------------------------------------------
# Текстовые помощники
# ---------------------------------------------------------------------------

func _format_clock(seconds: float) -> String:
	var total := maxi(0, ceili(maxf(0.0, seconds)))
	var minutes := int(floor(float(total) / 60.0))
	return "%02d:%02d" % [minutes, total % 60]


func _percent_int(percent: float) -> int:
	return int(floor(clampf(percent, 0.0, 100.0) + 0.0001))


func _seconds_text(seconds: float) -> String:
	return ("%.1f" % maxf(0.0, seconds)).replace(".", ",")


func _attack_stats_text(result: Dictionary) -> String:
	var percent := _percent_int(float(result.get("destruction_percent", 0.0)))
	var destroyed := int(result.get("buildings_destroyed", 0))
	var total := int(result.get("buildings_total", 0))
	var brewery_text := "уничтожена" if bool(result.get("brewery_destroyed", false)) else "цела"
	return "Разрушено: %d%% (%d из %d зданий)\nПивоварня: %s\nВремя до результата: %s с" % [
		percent, destroyed, total, brewery_text,
		_seconds_text(float(result.get("time_to_score_seconds", 0.0))),
	]


func _attack_columns_text(result: Dictionary) -> String:
	var percent := _percent_int(float(result.get("destruction_percent", 0.0)))
	var destroyed := int(result.get("buildings_destroyed", 0))
	var total := int(result.get("buildings_total", 0))
	var brewery_text := "уничтожена" if bool(result.get("brewery_destroyed", false)) else "цела"
	return "Звёзды: %d из 3\nРазрушено: %d%% (%d из %d)\nПивоварня: %s\nВремя до результата: %s с" % [
		int(result.get("stars", 0)), percent, destroyed, total, brewery_text,
		_seconds_text(float(result.get("time_to_score_seconds", 0.0))),
	]


func _resource_label(balance: Dictionary, resource_id: String) -> String:
	var resource: Dictionary = (balance.get("resources", {}) as Dictionary).get(resource_id, {}) as Dictionary
	return str(resource.get("label", resource_id))


func _resource_values_text(
	values: Dictionary, balance: Dictionary, sign_text: String, include_sign: bool = true
) -> String:
	var parts: Array[String] = []
	for resource_id in ["melnik", "badlight"]:
		var label := _resource_label(balance, resource_id)
		var amount := int(values.get(resource_id, 0))
		if include_sign:
			var sign_for_value := sign_text if amount >= 0 else "−"
			parts.append("%s %s%s" % [label, sign_for_value, UiKit.format_int(absi(amount))])
		else:
			parts.append("%s %s%s" % [label, sign_text, UiKit.format_int(absi(amount))])
	return " · ".join(parts)


func _rewards_text(report: Dictionary, balance: Dictionary) -> String:
	var participation: Dictionary = report.get("participation", {}) as Dictionary
	var loot_won: Dictionary = report.get("loot_won", {}) as Dictionary
	var loot_lost: Dictionary = report.get("loot_lost", {}) as Dictionary
	var before: Dictionary = report.get("before", {}) as Dictionary
	var after: Dictionary = report.get("after", {}) as Dictionary
	var net := {
		"melnik": int(after.get("melnik", 0)) - int(before.get("melnik", 0)),
		"badlight": int(after.get("badlight", 0)) - int(before.get("badlight", 0)),
	}
	var lines: Array[String] = []
	lines.append("За участие: " + _resource_values_text(participation, balance, "+"))
	lines.append("Добыча с соперника: " + _resource_values_text(loot_won, balance, "+"))
	lines.append("Потеряно как с защитника: " + _resource_values_text(loot_lost, balance, "−", true))
	lines.append("Итог запасов: " + _resource_values_text(net, balance, "+", true))
	var capped := false
	for resource_id in ["melnik", "badlight"]:
		if int(participation.get(resource_id, 0)) < int((report.get("participation_offered", {}) as Dictionary).get(resource_id, 0)):
			capped = true
		if int(loot_won.get(resource_id, 0)) < int((report.get("loot_offered", {}) as Dictionary).get(resource_id, 0)):
			capped = true
	if capped:
		lines.append("Склад заполнен: часть награды не уместилась, защитник потерял только фактически взятое.")
	return "\n".join(lines)


func _match_note_text(match_state: MatchState) -> String:
	var parts: Array[String] = []
	parts.append("Постройки после боя восстановлены бесплатно. Высаженные воины израсходованы, невысаженные остались в армии.")
	if match_state.fallback_granted and not match_state.fallback_grant.is_empty():
		var pieces: Array[String] = []
		for kind in match_state.fallback_grant.keys():
			var fighter: Dictionary = (match_state.balance.get("fighters", {}) as Dictionary).get(str(kind), {}) as Dictionary
			pieces.append("%s ×%d" % [str(fighter.get("label", kind)), int(match_state.fallback_grant[kind])])
		if not pieces.is_empty():
			parts.append("Перед матчем бесплатно выдана армия: %s." % ", ".join(pieces))
	return " ".join(parts)


# ---------------------------------------------------------------------------
# Ввод
# ---------------------------------------------------------------------------

func is_pointer_over_ui(screen_pos: Vector2) -> bool:
	if _round_overlay != null and _round_overlay.visible:
		return true
	if _match_overlay != null and _match_overlay.visible:
		return true
	for panel in [_bar, _defender_hint_panel]:
		if panel != null and panel.visible and panel.get_global_rect().has_point(screen_pos):
			return true
	return false
