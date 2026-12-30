extends Node2D
## Главная сцена деревни этапа 2.
## Связывает чистую модель VillageState с картой, камерой, постройками и HUD.
## Действия игрока: построить, выбрать, улучшить, переместить, собрать скважину.

enum Mode { NORMAL, BUILD, MOVE }

## Ссылка через preload не зависит от обновления глобального кеша классов
## Godot: тесты можно запускать сразу после появления нового скрипта.
const LayoutManagerScript = preload("res://sim/layout_manager.gd")

## ВРЕМЕННО (для проверки игры): клавиша P добавляет по столько ресурсов.
## Убрать вместе с _debug_grant_resources(), когда необходимость отпадёт.
const DEBUG_GRANT_AMOUNT := 500

@onready var backdrop = $World/Backdrop
@onready var field_backdrop = $World/FieldBackdrop
@onready var terrain = $World/Terrain
@onready var decor = $World/Decor
@onready var roads = $World/Roads
@onready var buildings = $World/Buildings
@onready var markers = $World/Markers
@onready var camera = $Camera
@onready var hud = $HUD

var state: VillageState = null
var layout: LayoutManagerScript = null
var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO
var plaza_circle_enabled := true

var mode: int = Mode.NORMAL
var build_kind := ""
var moving_id := -1
var ghost_origin := GridMath.INVALID_CELL
var last_ghost_result: Dictionary = {}
var ghost_active := false
var selected_cell := GridMath.INVALID_CELL
var selected_building_id := -1
var hovered_cell := GridMath.INVALID_CELL

var _pointer_screen_pos := Vector2.ZERO
var _pointer_known := false
var _last_zoom := -1.0


func _ready() -> void:
	layout = LayoutManagerScript.new()
	state = VillageService.state
	if state == null:
		push_error("VillageService не создал состояние деревни")
		return
	var balance := state.balance
	grid_size = state.grid_size
	tile_size = state.tile_size
	village_size = state.village_size
	plaza_circle_enabled = GameData.plaza_circle_enabled
	field_backdrop.configure(grid_size, tile_size, village_size)
	backdrop.configure(grid_size, tile_size, village_size)
	terrain.build(grid_size, tile_size, village_size)
	decor.configure(grid_size, tile_size, village_size, plaza_circle_enabled)
	roads.configure(grid_size, tile_size, village_size, decor.get_blocked_cells(), plaza_circle_enabled)
	markers.configure(grid_size, tile_size)
	buildings.configure(balance, grid_size, tile_size)
	buildings.sync(state)
	roads.sync(state)
	# Дальний план поля становится границей обзора: камера может безопасно
	# отдаляться и обходить деревню по кругу, не выходя в чёрную пустоту.
	camera.configure(field_backdrop.world_bounds)
	camera.min_zoom = 0.18
	camera.keep_view_inside_bounds = true
	camera.orbit_enabled = true
	camera.enforce_zoom_limits()
	buildings.set_view_zoom(camera.zoom.x)
	camera.camera_clicked.connect(_on_camera_clicked)
	camera.camera_secondary_clicked.connect(_on_camera_secondary_clicked)
	hud.action_requested.connect(_on_hud_action)
	hud.update_live(state)
	hud.set_zoom(camera.zoom.x)
	hud.set_plaza_circle_enabled(plaza_circle_enabled)
	_last_zoom = camera.zoom.x
	hud.set_hover(GridMath.INVALID_CELL, "")
	hud.set_selected(GridMath.INVALID_CELL, "")
	hud.hide_inspector()
	hud.set_catalogue_open(false)
	hud.set_layout_mode(false)
	AudioService.play_music("village")
	_show_load_status()


func _show_load_status() -> void:
	match VillageService.load_status:
		"loaded":
			hud.show_message("Деревня загружена", "neutral", 2.0)
		"recovered":
			hud.show_message("Основное сохранение повреждено — загружена резервная копия", "error", 5.0)
		"corrupt":
			hud.show_message("Сохранение повреждено — создана новая деревня", "error", 5.0)
		_:
			hud.show_message("Постройте скважины — они сами пополняют запас", "info", 4.5)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_pointer_screen_pos = Vector2(-100000.0, -100000.0)
		_pointer_known = true
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if state != null:
			VillageService.save_now()


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer_screen_pos = (event as InputEventMouse).position
		_pointer_known = true


func _process(delta: float) -> void:
	if state == null:
		return
	if layout != null and layout.active:
		# Экономика исходной деревни на паузе, пока игрок планирует базу.
		hud.update_live(state, 0.0)
	else:
		VillageService.advance(delta)
		hud.update_live(state, delta)
	hud.update_network_state(NetService.get_lobby_view())
	if not is_equal_approx(camera.zoom.x, _last_zoom):
		_last_zoom = camera.zoom.x
		hud.set_zoom(_last_zoom)
		buildings.set_view_zoom(_last_zoom)
	_refresh_hover()


func get_mode_name() -> String:
	if layout != null and layout.active:
		return "layout"
	match mode:
		Mode.BUILD:
			return "build"
		Mode.MOVE:
			return "move"
	return "normal"


# ----------------------------------------------------------------------------
# Наведение, призрак, выбор
# ----------------------------------------------------------------------------

func _current_pointer_screen() -> Vector2:
	if _pointer_known:
		return _pointer_screen_pos
	return get_viewport().get_mouse_position()


func _refresh_hover() -> void:
	update_hover_at(_current_pointer_screen())


func update_hover_at(screen_pos: Vector2) -> void:
	## Обновляет всё, что зависит от положения курсора: клетку, подсветку
	## постройки, призрак размещения/переноса и карточку координат.
	if state == null:
		return
	var over_ui: bool = hud.is_pointer_over_ui(screen_pos)
	var cell := GridMath.INVALID_CELL
	var note := ""
	if not over_ui:
		cell = terrain.cell_at_world(camera.screen_to_world(screen_pos))
		if cell == GridMath.INVALID_CELL:
			note = "вне карты"
	hovered_cell = cell

	if layout != null and layout.active:
		_layout_update_hover(cell, over_ui, note)
		return

	if mode == Mode.NORMAL:
		markers.clear_ghost()
		ghost_active = false
		last_ghost_result = {}
		var hovered_building: Dictionary = {}
		if cell != GridMath.INVALID_CELL:
			hovered_building = state.building_at(cell)
		if hovered_building.is_empty():
			buildings.set_hovered(-1)
			markers.set_hover(cell)
			hud.set_hover(cell, _zone_label(cell) if cell != GridMath.INVALID_CELL else note)
		else:
			buildings.set_hovered(int(hovered_building["id"]))
			markers.set_hover(GridMath.INVALID_CELL)
			var building_name := BuildingRules.display_name(
				state.balance, str(hovered_building["kind"]), int(hovered_building["level"])
			)
			hud.set_hover(cell, "%s · ур. %d" % [building_name, int(hovered_building["level"])])
		return

	# Режимы BUILD / MOVE: вместо подсветки клетки — след будущей постройки.
	buildings.set_hovered(-1)
	markers.set_hover(GridMath.INVALID_CELL)
	hud.set_hover(cell, _zone_label(cell) if cell != GridMath.INVALID_CELL else note)
	var ghost_kind := ""
	if mode == Mode.BUILD:
		ghost_kind = build_kind
	else:
		var moving_building := state.building_by_id(moving_id)
		if not moving_building.is_empty():
			ghost_kind = str(moving_building["kind"])
	if ghost_kind == "" or cell == GridMath.INVALID_CELL or over_ui:
		markers.clear_ghost()
		ghost_active = false
		last_ghost_result = {}
		return
	var origin := state.cursor_origin(ghost_kind, cell)
	var result: Dictionary
	if mode == Mode.BUILD:
		result = state.check_new_build(ghost_kind, origin)
	else:
		result = state.check_move(moving_id, origin)
	ghost_origin = origin
	ghost_active = true
	last_ghost_result = result
	markers.set_ghost(origin, BuildingRules.footprint(state.balance, ghost_kind), bool(result["ok"]))


func select_cell(cell: Vector2i) -> void:
	selected_cell = cell
	markers.set_selected(cell)
	hud.set_selected(cell, _zone_label(cell))


func _handle_normal_click(cell: Vector2i) -> void:
	if hud.catalogue.visible:
		_close_catalogue_only()
	if cell == GridMath.INVALID_CELL:
		_deselect_all()
		return
	var building := state.building_at(cell)
	if building.is_empty():
		_clear_building_selection()
		select_cell(cell)
		return
	var id := int(building["id"])
	selected_cell = GridMath.INVALID_CELL
	markers.set_selected(GridMath.INVALID_CELL)
	selected_building_id = id
	buildings.set_selected(id)
	hud.show_inspector(state, id)
	_refresh_selected_building_ui()
	if BuildingRules.is_well(str(building["kind"])):
		_collect_building(id, true)


func _clear_building_selection() -> void:
	if selected_building_id != -1:
		buildings.set_selected(-1)
		selected_building_id = -1
	hud.hide_inspector()


func _deselect_all() -> void:
	_clear_building_selection()
	selected_cell = GridMath.INVALID_CELL
	markers.set_selected(GridMath.INVALID_CELL)
	hud.set_selected(GridMath.INVALID_CELL, "")


func _refresh_selected_building_ui() -> void:
	if selected_building_id == -1:
		return
	var building := state.building_by_id(selected_building_id)
	if building.is_empty():
		return
	var display_name := BuildingRules.display_name(state.balance, str(building["kind"]), int(building["level"]))
	hud.set_selected_building("%s · ур. %d" % [display_name, int(building["level"])])


func _after_state_changed() -> void:
	buildings.sync(state)
	roads.sync(state)
	hud.refresh_after_change(state)
	if mode == Mode.NORMAL and selected_building_id != -1:
		if state.building_by_id(selected_building_id).is_empty():
			_deselect_all()
		else:
			buildings.set_selected(selected_building_id)
			_refresh_selected_building_ui()


# ----------------------------------------------------------------------------
# Клики камеры: клетка под курсором
# ----------------------------------------------------------------------------

func _on_camera_clicked(screen_position: Vector2) -> void:
	if hud.is_pointer_over_ui(screen_position) or state == null:
		return
	var cell: Vector2i = terrain.cell_at_world(camera.screen_to_world(screen_position))
	if layout != null and layout.active:
		_layout_handle_click(cell)
		return
	# Клик по карте заодно закрывает открытый профиль или окно описания.
	hud.dismiss_overlay()
	match mode:
		Mode.BUILD:
			_try_place_at(cell)
		Mode.MOVE:
			_try_move_at(cell)
		_:
			_handle_normal_click(cell)


func _on_camera_secondary_clicked(screen_position: Vector2) -> void:
	if hud.is_pointer_over_ui(screen_position) or state == null:
		return
	if layout != null and layout.active:
		_layout_handle_secondary()
		return
	if hud.dismiss_overlay():
		return
	_handle_escape_or_cancel()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.keycode == KEY_P or key_event.physical_keycode == KEY_P:
			if layout != null and layout.active:
				get_viewport().set_input_as_handled()
				return
			_debug_grant_resources()
			get_viewport().set_input_as_handled()
		elif key_event.keycode == KEY_ESCAPE:
			_handle_escape_or_cancel()
			get_viewport().set_input_as_handled()


func _debug_grant_resources() -> void:
	## ВРЕМЕННО: +500 Мельника и +500 Бадлайта по клавише P (в пределах
	## вместимости хранилищ). Ресурсы не могут превысить вместимость, поэтому
	## при заполненных хранилищах добавляется только свободная часть.
	if state == null:
		return
	var before := {}
	for resource_id in VillageState.RESOURCE_IDS:
		before[resource_id] = int(state.resources.get(resource_id, 0))
	state.add_resources("melnik", DEBUG_GRANT_AMOUNT)
	state.add_resources("badlight", DEBUG_GRANT_AMOUNT)
	var parts: Array[String] = []
	for resource_id in VillageState.RESOURCE_IDS:
		var added := int(state.resources.get(resource_id, 0)) - int(before[resource_id])
		if added > 0:
			parts.append("+%s %s" % [
				VillageState.format_int(added),
				str(UiKit.RESOURCE_GENITIVE.get(resource_id, resource_id)),
			])
	if parts.is_empty():
		hud.show_message("Хранилища полны: добавлять некуда", "error")
		return
	_after_state_changed()
	hud.show_message("Добавлено: %s" % " · ".join(parts), "success", 2.4)


func _handle_escape_or_cancel() -> void:
	if layout != null and layout.active:
		_layout_handle_escape()
		return
	if hud.dismiss_overlay():
		return
	if mode != Mode.NORMAL:
		_cancel_active_mode()
	elif hud.catalogue.visible:
		_close_catalogue_only()
	else:
		_deselect_all()


func _close_catalogue_only() -> void:
	hud.set_catalogue_open(false)
	hud.select_catalogue_kind("")
	hud.set_hints_mode("normal")


func _cancel_active_mode() -> void:
	if mode == Mode.MOVE:
		if moving_id != -1:
			buildings.set_hidden(moving_id, false)
		moving_id = -1
		mode = Mode.NORMAL
		markers.clear_ghost()
		ghost_active = false
		last_ghost_result = {}
		hud.set_hints_mode("normal")
		if selected_building_id != -1:
			hud.show_inspector(state, selected_building_id)
			buildings.set_selected(selected_building_id)
			_refresh_selected_building_ui()
		_refresh_hover()
		return
	if mode == Mode.BUILD:
		mode = Mode.NORMAL
		build_kind = ""
		markers.clear_ghost()
		ghost_active = false
		last_ghost_result = {}
		hud.set_hints_mode("normal")
		_close_catalogue_only()
		selected_cell = GridMath.INVALID_CELL
		selected_building_id = -1
		markers.set_selected(GridMath.INVALID_CELL)
		buildings.set_selected(-1)
		hud.set_selected(GridMath.INVALID_CELL, "")
		hud.hide_inspector()
		_refresh_hover()


# ----------------------------------------------------------------------------
# Действия HUD
# ----------------------------------------------------------------------------

func _on_hud_action(action: StringName, payload: Variant) -> void:
	if state == null:
		return
	if action == &"toggle_layout":
		_layout_open()
		return
	if str(action).begins_with("layout_"):
		if layout != null and layout.active:
			_on_layout_action(action, payload)
		return
	if layout != null and layout.active:
		# Обычные команды деревни на время планировки недоступны.
		return
	match action:
		&"toggle_build":
			_toggle_build_menu()
		&"choose_build":
			_choose_build(str(payload))
		&"cancel_mode":
			_handle_escape_or_cancel()
		&"catalogue_tab":
			_on_catalogue_tab(str(payload))
		&"upgrade":
			_request_upgrade()
		&"move":
			_request_move()
		&"collect":
			if selected_building_id != -1:
				_collect_building(selected_building_id, false)
		&"deselect":
			_deselect_all()
		&"toggle_army":
			_toggle_army()
		&"toggle_plaza_circle":
			_toggle_plaza_circle()
		&"train_unit":
			_train_unit(str(payload))
		&"start_battle":
			_start_training_battle()
		&"start_match":
			var match_setup: Dictionary = payload as Dictionary if payload is Dictionary else {}
			_start_match_battle(
				str(match_setup.get("difficulty", "medium")),
				str(match_setup.get("opponent", "medium"))
			)
		&"network_host":
			_on_network_host_requested(int(payload) if payload != null else LanProtocol.DEFAULT_PORT)
		&"network_join":
			_on_network_join_requested(payload)
		&"network_start":
			_on_network_start_requested()
		&"network_leave":
			_on_network_leave_requested()


func _toggle_plaza_circle() -> void:
	## Круг площади — чисто визуальный слой. При выключении он исчезает, а
	## дорожки пересобираются уже без него: постройки в центре получают
	## маршруты к авеню, а не считаются стоящими на мостовой.
	plaza_circle_enabled = not plaza_circle_enabled
	GameData.plaza_circle_enabled = plaza_circle_enabled
	decor.set_circle_enabled(plaza_circle_enabled)
	roads.set_circle_enabled(plaza_circle_enabled)
	roads.sync(state)
	hud.set_plaza_circle_enabled(plaza_circle_enabled)
	hud.show_message("Круг площади включён" if plaza_circle_enabled else "Круг площади выключен", "neutral", 1.8)


func _toggle_build_menu() -> void:
	if mode == Mode.MOVE:
		_cancel_active_mode()
	elif mode == Mode.BUILD:
		_cancel_active_mode()
		return
	if hud.catalogue.visible:
		_close_catalogue_only()
		return
	_deselect_all()
	hud.open_catalogue(state)
	hud.set_hints_mode("normal")


func _toggle_army() -> void:
	if mode != Mode.NORMAL:
		_cancel_active_mode()
	if hud.catalogue.visible:
		_close_catalogue_only()
	_deselect_all()
	hud.toggle_army_panel(state)


func _train_unit(kind: String) -> void:
	var result := state.train_unit(kind)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Нанять воина не удалось")), "error")
		return
	_after_state_changed()
	var fighter_name := str(state.balance["fighters"].get(kind, {}).get("label", kind))
	hud.show_message("Нанят: %s" % fighter_name, "success")


func _start_training_battle() -> void:
	if NetService.has_session():
		hud.show_message("Сначала завершите или отмените сетевой сеанс (кнопка «Сеть»)", "error", 3.2)
		return
	if state.army_total() <= 0:
		hud.show_message("Сначала наймите воинов в разделе «Армия»", "error")
		return
	if MatchService.has_match():
		MatchService.clear()
	BattleService.start_training(state.balance, state)
	get_tree().change_scene_to_file("res://scenes/battle/battle.tscn")


func _start_match_battle(difficulty: String = "medium", opponent_preset: String = "medium") -> void:
	## Этап 6: матч из двух раундов. Страховочную армию и чужую эталонную
	## деревню готовит MatchService; деревня игрока сохраняется при изменениях
	## армии и наградах и остаётся его собственной во втором раунде.
	if NetService.has_session():
		hud.show_message("Сначала завершите или отмените сетевой сеанс (кнопка «Сеть»)", "error", 3.2)
		return
	var result := MatchService.start_match(state.balance, state, 1, difficulty, true, opponent_preset)
	if not bool(result.get("ok", false)):
		hud.show_message(str(result.get("message", "Матч сейчас недоступен")), "error")
		return
	get_tree().change_scene_to_file("res://scenes/battle/battle.tscn")


# ----------------------------------------------------------------------------
# Этап 9: локальная сеть
# ----------------------------------------------------------------------------

func _on_network_host_requested(port: int) -> void:
	var result := NetService.host_game(port)
	if not bool(result.get("ok", false)):
		hud.show_message(str(result.get("message", "Не удалось создать сетевую игру")), "error", 3.2)
	hud.update_network_state(NetService.get_lobby_view())


func _on_network_join_requested(payload: Variant) -> void:
	var data: Dictionary = payload as Dictionary if payload is Dictionary else {}
	var result := NetService.join_game(
		str(data.get("ip", "")), int(data.get("port", LanProtocol.DEFAULT_PORT))
	)
	if not bool(result.get("ok", false)):
		hud.show_message(str(result.get("message", "Не удалось подключиться")), "error", 3.2)
	hud.update_network_state(NetService.get_lobby_view())


func _on_network_start_requested() -> void:
	var result := NetService.host_start_match()
	if not bool(result.get("ok", false)):
		hud.show_message(str(result.get("message", "Не удалось начать сетевой матч")), "error", 3.2)
	hud.update_network_state(NetService.get_lobby_view())


func _on_network_leave_requested() -> void:
	NetService.leave_session()
	hud.update_network_state(NetService.get_lobby_view())
	hud.show_message("Сетевая сессия закрыта", "neutral", 2.2)


func _on_catalogue_tab(_tab_id: String) -> void:
	if mode == Mode.BUILD:
		# Переключение вкладки отменяет только размещение, каталог остаётся открыт.
		mode = Mode.NORMAL
		build_kind = ""
		markers.clear_ghost()
		ghost_active = false
		last_ghost_result = {}
		buildings.set_hovered(-1)
		hud.select_catalogue_kind("")
		hud.set_hints_mode("normal")
		_refresh_hover()


func _start_build_problem(kind: String) -> String:
	if not BuildingRules.is_buildable(kind):
		return "Эту постройку нельзя возвести"
	var balance := state.balance
	var brewery_lvl := state.brewery_level()
	var avail := BuildingRules.availability_for(balance, kind, brewery_lvl)
	if avail.is_empty() or int(avail.get("limit", 0)) <= 0 or int(avail.get("max_level", 0)) < 1:
		var required := BuildingRules.required_brewery_level(balance, kind, 1)
		if required > 0:
			return "Доступно на Пивоварне %d" % required
		return "Постройка пока недоступна"
	var limit := int(avail.get("limit", 0))
	var built := state.count_buildings(kind)
	if built >= limit:
		return "Достигнут лимит: %d из %d" % [built, limit]
	var cost := BuildingRules.build_cost(balance, kind)
	if not state.can_afford(cost):
		return state.missing_cost_message(cost)
	return ""


func _choose_build(kind: String) -> void:
	var problem := _start_build_problem(kind)
	if problem != "":
		hud.show_message(problem, "error")
		return
	if mode == Mode.MOVE:
		_cancel_active_mode()
	build_kind = kind
	mode = Mode.BUILD
	selected_cell = GridMath.INVALID_CELL
	selected_building_id = -1
	markers.set_selected(GridMath.INVALID_CELL)
	buildings.set_selected(-1)
	buildings.set_hovered(-1)
	hud.hide_inspector()
	hud.set_selected(GridMath.INVALID_CELL, "")
	hud.select_catalogue_kind(kind)
	hud.set_hints_mode("build")
	_refresh_hover()


func _try_place_at(cell: Vector2i) -> void:
	if mode != Mode.BUILD or build_kind == "":
		return
	if cell == GridMath.INVALID_CELL:
		hud.show_message("Выберите клетку на карте", "error")
		return
	var origin := state.cursor_origin(build_kind, cell)
	var result := state.place_building(build_kind, origin)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Здесь нельзя строить")), "error")
		return
	var kind_name := BuildingRules.display_name(state.balance, build_kind, 1)
	_after_state_changed()
	hud.show_message("Построено: %s" % kind_name, "success", 1.8)
	_refresh_hover()


func _request_upgrade() -> void:
	if mode != Mode.NORMAL or selected_building_id == -1:
		return
	var result := state.upgrade_building(selected_building_id)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Улучшение недоступно")), "error")
		return
	var building := state.building_by_id(selected_building_id)
	var level_now := int(building["level"])
	_after_state_changed()
	hud.show_message("Улучшено: %s · уровень %d" % [BuildingRules.display_name(state.balance, str(building["kind"]), level_now), level_now], "success")
	_refresh_hover()


func _request_move() -> void:
	if mode != Mode.NORMAL or selected_building_id == -1:
		return
	var building := state.building_by_id(selected_building_id)
	if building.is_empty():
		return
	moving_id = selected_building_id
	mode = Mode.MOVE
	buildings.set_hidden(moving_id, true)
	buildings.set_hovered(-1)
	hud.hide_inspector()
	hud.set_hints_mode("move")
	_refresh_hover()


func _try_move_at(cell: Vector2i) -> void:
	if mode != Mode.MOVE or moving_id == -1:
		return
	if cell == GridMath.INVALID_CELL:
		hud.show_message("Выберите клетку на карте", "error")
		return
	var building := state.building_by_id(moving_id)
	if building.is_empty():
		_cancel_active_mode()
		return
	var origin := state.cursor_origin(str(building["kind"]), cell)
	var result := state.move_building(moving_id, origin)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Здесь нельзя разместить постройку")), "error")
		return
	var id := moving_id
	buildings.set_hidden(id, false)
	moving_id = -1
	mode = Mode.NORMAL
	markers.clear_ghost()
	ghost_active = false
	last_ghost_result = {}
	hud.set_hints_mode("normal")
	_after_state_changed()
	selected_building_id = id
	buildings.set_selected(id)
	hud.show_inspector(state, id)
	_refresh_selected_building_ui()
	hud.show_message("Постройка перенесена", "success", 1.8)
	_refresh_hover()


func _collect_building(building_id: int, from_map_click: bool) -> void:
	var building := state.building_by_id(building_id)
	if building.is_empty() or not BuildingRules.is_well(str(building["kind"])):
		return
	var result := state.collect(building_id)
	if bool(result["ok"]):
		var amount := int(result["amount"])
		var resource_id := str(result["resource"])
		_after_state_changed()
		hud.show_message(
			"+%s %s" % [VillageState.format_int(amount), str(UiKit.RESOURCE_GENITIVE.get(resource_id, resource_id))],
			"success", 2.0
		)
	elif not from_map_click or str(result.get("reason", "")) == "storage_full":
		if str(result.get("reason", "")) != "empty":
			hud.show_message(str(result.get("message", "Собрать не удалось")), "error")


# ----------------------------------------------------------------------------
# Layout Manager
# ----------------------------------------------------------------------------

func _layout_info() -> Dictionary:
	if layout == null:
		return {"active": false}
	return {
		"active": layout.active,
		"erase": layout.erase_enabled,
		"scout": layout.scout_view,
		"walls_visible": layout.walls_visible,
		"placed": layout.placed_count(),
		"inventory_count": layout.inventory_count(),
		"pickup_id": layout.pickup_id,
		"place_key": layout.place_key,
		"move_all_active": layout.move_all_active,
		"move_all_anchor_id": layout.move_all_anchor_id,
		"inventory": layout.inventory_groups(),
	}


func _layout_building_visible(building: Dictionary) -> bool:
	if building.is_empty():
		return false
	var kind := str(building["kind"])
	if layout.scout_view:
		return kind == "wall" or BuildingRules.is_defense(kind)
	if not layout.walls_visible and kind == "wall":
		return false
	return true


func _layout_clear_ghost() -> void:
	markers.clear_ghost()
	ghost_active = false
	ghost_origin = GridMath.INVALID_CELL
	last_ghost_result = {}


func _layout_clear_selection() -> void:
	selected_cell = GridMath.INVALID_CELL
	selected_building_id = -1
	moving_id = -1
	markers.set_selected(GridMath.INVALID_CELL)
	markers.set_hover(GridMath.INVALID_CELL)
	buildings.set_selected(-1)
	buildings.set_hovered(-1)
	_layout_clear_ghost()
	hud.set_selected(GridMath.INVALID_CELL, "")
	hud.set_hover(GridMath.INVALID_CELL, "")
	hud.hide_inspector()


func _layout_sync_visuals() -> void:
	buildings.sync(state)
	roads.sync(state)
	for building in state.buildings:
		var hidden := false
		var kind := str(building["kind"])
		if int(building["id"]) == layout.pickup_id:
			hidden = true
		elif not layout.walls_visible and kind == "wall":
			hidden = true
		elif layout.scout_view and kind != "wall" and not BuildingRules.is_defense(kind):
			hidden = true
		buildings.set_hidden(int(building["id"]), hidden)
	decor.visible = not layout.scout_view
	roads.visible = not layout.scout_view


func _layout_apply_state() -> void:
	if layout == null or not layout.active:
		return
	_layout_sync_visuals()
	hud.refresh_layout(_layout_info())
	_refresh_hover()


func _layout_refresh_after_fail() -> void:
	if layout == null or not layout.active:
		return
	hud.refresh_layout(_layout_info())
	_refresh_hover()


func _layout_restore_visuals() -> void:
	buildings.clear_hidden()
	decor.visible = true
	roads.visible = true
	_layout_clear_selection()


func _layout_open() -> void:
	if layout == null or state == null or layout.active:
		return
	if NetService.has_session():
		hud.show_message("Сначала завершите или отмените сетевой сеанс (кнопка «Сеть»)", "error", 3.2)
		return
	hud.dismiss_overlay()
	_cancel_active_mode()
	_close_catalogue_only()
	_deselect_all()
	if not layout.begin(state):
		hud.show_message("Не удалось открыть Layout Manager", "error", 3.0)
		return
	state = layout.draft
	mode = Mode.NORMAL
	buildings.clear_hidden()
	_layout_sync_visuals()
	_layout_clear_selection()
	hud.set_layout_mode(true, _layout_info())
	hud.set_layout_photo_mode(false)
	hud.show_message(
		"Layout Manager: переставляйте постройки и стены, затем «Сохранить». Отмена вернёт исходную деревню.",
		"info", 4.0
	)
	_refresh_hover()


func _layout_exit_photo() -> void:
	if layout == null or not layout.active:
		return
	layout.clear_photo()
	hud.set_layout_photo_mode(false)
	hud.refresh_layout(_layout_info())
	_refresh_hover()


func _layout_save() -> void:
	if layout == null or not layout.active:
		return
	var check := layout.validate_save()
	if not bool(check["ok"]):
		hud.show_message(str(check.get("message", "Layout нельзя сохранить")), "error", 3.2)
		return
	var data: Dictionary = layout.draft.to_dict()
	if not VillageService.replace_state_from_dict(data):
		hud.show_message("Не удалось применить layout — деревня не изменена", "error", 3.4)
		return
	state = VillageService.state
	var saved := VillageService.save_now()
	layout.finish()
	mode = Mode.NORMAL
	hud.set_layout_photo_mode(false)
	hud.set_layout_mode(false)
	hud.set_hints_mode("normal")
	_layout_restore_visuals()
	buildings.sync(state)
	roads.sync(state)
	hud.refresh_after_change(state)
	if saved:
		hud.show_message("Layout сохранён — постройки и стены на новых местах", "success", 3.2)
	else:
		hud.show_message("Layout применён, но файл сохранения записать не удалось", "error", 4.5)
	_refresh_hover()


func _layout_cancel() -> void:
	if layout == null or not layout.active:
		return
	var original := layout.original_state
	layout.finish()
	state = original
	mode = Mode.NORMAL
	hud.set_layout_photo_mode(false)
	hud.set_layout_mode(false)
	hud.set_hints_mode("normal")
	_layout_restore_visuals()
	buildings.sync(state)
	roads.sync(state)
	hud.refresh_after_change(state)
	hud.show_message("Layout отменён — деревня осталась прежней", "neutral", 2.8)
	_refresh_hover()


func _layout_inventory_label(building_key: String) -> String:
	if layout == null:
		return building_key
	for group in layout.inventory_groups():
		if str(group.get("key", "")) == building_key:
			return "%s ×%d" % [str(group.get("label", building_key)), int(group.get("count", 0))]
	return building_key


func _layout_handle_click(cell: Vector2i) -> void:
	if layout == null or not layout.active or layout.photo_mode:
		return
	if cell == GridMath.INVALID_CELL:
		hud.show_message("Кликните клетку на карте", "error", 2.0)
		return
	if layout.scout_view:
		hud.show_message("В разведке редактирование недоступно. Выключите «Разведка», чтобы продолжить.", "info", 2.8)
		return
	var target := layout.draft.building_at(cell)
	if layout.erase_enabled:
		if target.is_empty():
			hud.show_message("В этой клетке нет постройки", "error", 2.0)
			return
		if not _layout_building_visible(target):
			hud.show_message("Стена скрыта. Нажмите «Показать стены», чтобы стереть её.", "error", 2.8)
			return
		var erased := layout.remove_at(cell)
		if not bool(erased["ok"]):
			_layout_refresh_after_fail()
			hud.show_message(str(erased.get("message", "Не удалось стереть постройку")), "error", 2.4)
			return
		var erased_building: Dictionary = erased.get("building", {})
		var erased_name := BuildingRules.display_name(
			layout.draft.balance, str(erased_building.get("kind", "wall")), int(erased_building.get("level", 1))
		)
		_layout_apply_state()
		hud.show_message("Снято в палитру: %s. Всего снято: %d" % [erased_name, layout.inventory_count()], "success", 2.4)
		return
	if layout.move_all_active:
		if layout.move_all_anchor_id == -1 and not target.is_empty() and not _layout_building_visible(target):
			hud.show_message("Эта стена скрыта. Нажмите «Показать стены», чтобы выбрать её опорой.", "error", 2.8)
			return
		var moved := layout.move_all_click(cell)
		if not bool(moved["ok"]):
			_layout_apply_state()
			hud.show_message(str(moved.get("message", "Не удалось сдвинуть базу")), "error", 2.8)
			return
		_layout_apply_state()
		if str(moved.get("stage", "")) == "anchor":
			var anchor := layout.draft.building_by_id(layout.move_all_anchor_id)
			var anchor_name := BuildingRules.display_name(
				layout.draft.balance, str(anchor.get("kind", "brewery")), int(anchor.get("level", 1))
			)
			hud.show_message(
				"Опорная постройка: %s. Теперь кликните новое место — вся база сдвинется целиком." % anchor_name,
				"info", 3.2
			)
		else:
			hud.show_message("Вся база сдвинута: %d построек" % int(moved.get("buildings", 0)), "success", 2.6)
		return
	if layout.pickup_id != -1:
		var moved_building := layout.draft.building_by_id(layout.pickup_id)
		var moved_name := BuildingRules.display_name(
			layout.draft.balance, str(moved_building.get("kind", "wall")), int(moved_building.get("level", 1))
		)
		var placed_existing := layout.place_pickup(cell)
		if not bool(placed_existing["ok"]):
			_layout_refresh_after_fail()
			hud.show_message(str(placed_existing.get("message", "Здесь нельзя разместить постройку")), "error", 2.8)
			return
		_layout_apply_state()
		hud.show_message("Постройка перенесена: %s" % moved_name, "success", 2.2)
		return
	if layout.place_key != "":
		var placed_new := layout.place_inventory(cell)
		if not bool(placed_new["ok"]):
			_layout_refresh_after_fail()
			hud.show_message(str(placed_new.get("message", "Здесь нельзя разместить постройку")), "error", 2.8)
			return
		var new_building: Dictionary = placed_new.get("building", {})
		var new_name := BuildingRules.display_name(
			layout.draft.balance, str(new_building.get("kind", "wall")), int(new_building.get("level", 1))
		)
		var left := int(placed_new.get("inventory_left", 0))
		var left_text := " · в палитре ещё %d" % left if left > 0 else ""
		_layout_apply_state()
		hud.show_message("Поставлено из палитры: %s%s" % [new_name, left_text], "success", 2.2)
		return
	if target.is_empty() or not _layout_building_visible(target):
		if not target.is_empty():
			hud.show_message("Стена скрыта. Нажмите «Показать стены», чтобы выбрать её.", "error", 2.8)
		else:
			hud.show_message("Кликните постройку, которую нужно перенести", "error", 2.2)
		return
	var picked := layout.pickup_at(cell)
	if not bool(picked["ok"]):
		_layout_refresh_after_fail()
		hud.show_message(str(picked.get("message", "Не удалось взять постройку")), "error", 2.4)
		return
	var picked_name := BuildingRules.display_name(
		layout.draft.balance, str(picked.get("kind", "wall")), int(target.get("level", 1))
	)
	_layout_apply_state()
	hud.show_message(
		"Перенос: %s. Кликните новое место; ПКМ / Esc — вернуть на прежнее." % picked_name,
		"info", 2.8
	)


func _layout_handle_secondary() -> void:
	if layout == null or not layout.active:
		return
	if layout.photo_mode:
		_layout_exit_photo()
		return
	if layout.cancel_current_action():
		_layout_apply_state()


func _layout_handle_escape() -> void:
	if layout == null or not layout.active:
		return
	if layout.photo_mode:
		_layout_exit_photo()
		return
	if layout.cancel_current_action():
		_layout_apply_state()
		return
	_layout_cancel()


func _layout_update_hover(cell: Vector2i, over_ui: bool, note: String) -> void:
	if layout == null or not layout.active:
		return
	if layout.photo_mode:
		markers.set_hover(GridMath.INVALID_CELL)
		buildings.set_hovered(-1)
		_layout_clear_ghost()
		hud.set_hover(GridMath.INVALID_CELL, "")
		return
	markers.set_hover(GridMath.INVALID_CELL)
	if over_ui or cell == GridMath.INVALID_CELL:
		buildings.set_hovered(-1)
		_layout_clear_ghost()
		hud.set_hover(cell, note)
		return
	var ghost_kind := ""
	var ghost_origin_candidate := GridMath.INVALID_CELL
	var ghost_result: Dictionary = {}
	var ghost_label := ""
	if layout.pickup_id != -1:
		var pickup := layout.draft.building_by_id(layout.pickup_id)
		if not pickup.is_empty():
			ghost_kind = str(pickup["kind"])
			ghost_origin_candidate = layout.draft.cursor_origin(ghost_kind, cell)
			ghost_result = layout.draft.check_move(layout.pickup_id, ghost_origin_candidate)
			var pickup_level := int(pickup.get("level", 1))
			ghost_label = "Перенос: %s · ур. %d" % [
				BuildingRules.display_name(layout.draft.balance, ghost_kind, pickup_level), pickup_level,
			]
	elif layout.place_key != "":
		var inventory_item: Dictionary = {}
		for entry in layout.inventory:
			if layout.inventory_key(entry) == layout.place_key:
				inventory_item = entry
				break
		if not inventory_item.is_empty():
			ghost_kind = str(inventory_item["kind"])
			var inventory_level := int(inventory_item.get("level", 1))
			ghost_origin_candidate = layout.draft.cursor_origin(ghost_kind, cell)
			ghost_result = layout.draft.layout_check_placement(inventory_item, ghost_origin_candidate)
			ghost_label = "Размещение: %s · ур. %d" % [
				BuildingRules.display_name(layout.draft.balance, ghost_kind, inventory_level), inventory_level,
			]
	if ghost_kind != "":
		ghost_origin = ghost_origin_candidate
		ghost_active = true
		last_ghost_result = ghost_result
		markers.set_ghost(
			ghost_origin, BuildingRules.footprint(layout.draft.balance, ghost_kind), bool(ghost_result.get("ok", false))
		)
		buildings.set_hovered(-1)
		hud.set_hover(cell, ghost_label)
		return
	_layout_clear_ghost()
	var target := layout.draft.building_at(cell)
	if not target.is_empty() and _layout_building_visible(target):
		buildings.set_hovered(int(target["id"]))
		var target_name := BuildingRules.display_name(
			layout.draft.balance, str(target["kind"]), int(target["level"])
		)
		hud.set_hover(cell, "%s · ур. %d" % [target_name, int(target["level"])])
	else:
		buildings.set_hovered(-1)
		hud.set_hover(cell, _zone_label(cell))


func _on_layout_action(action: StringName, payload: Variant) -> void:
	if layout == null or not layout.active:
		return
	match action:
		&"layout_erase":
			var erase_on := layout.toggle_erase()
			_layout_apply_state()
			hud.show_message(
				"Стирание включено: кликните постройку, чтобы снять её в палитру." if erase_on else "Стирание выключено.",
				"info", 2.4
			)
		&"layout_remove_all":
			var removed := layout.remove_all()
			if not bool(removed["ok"]):
				_layout_refresh_after_fail()
				hud.show_message(str(removed.get("message", "Не удалось убрать постройки")), "error", 2.6)
				return
			_layout_apply_state()
			hud.show_message(
				"Все постройки сняты в палитру: %d. Выберите их внизу и расставьте заново." % int(removed.get("count", 0)),
				"success", 3.2
			)
		&"layout_move_all":
			var move_all := layout.begin_move_all()
			if not bool(move_all["ok"]):
				_layout_refresh_after_fail()
				hud.show_message(str(move_all.get("message", "Не удалось начать перенос базы")), "error", 2.6)
				return
			_layout_apply_state()
			hud.show_message(
				"Переместить всё: сначала кликните по опорной постройке, затем по новому месту для неё.", "info", 3.4
			)
		&"layout_walls":
			var walls_on := layout.toggle_walls()
			_layout_apply_state()
			hud.show_message(
				"Стены показаны." if walls_on else "Стены скрыты для обзора. Их можно вернуть кнопкой «Показать стены».",
				"info", 2.4
			)
		&"layout_scout":
			var scout_on := layout.toggle_scout()
			_layout_apply_state()
			hud.show_message(
				"Разведка включена: видны только стены и защита." if scout_on else "Разведка выключена — можно редактировать.",
				"info", 2.4
			)
		&"layout_photo":
			if layout.photo_mode:
				return
			layout.photo_mode = true
			hud.set_layout_photo_mode(true)
			_refresh_hover()
		&"layout_photo_exit":
			_layout_exit_photo()
		&"layout_pick":
			var picked_key := str(payload)
			var picked := layout.pick_inventory(picked_key)
			hud.refresh_layout(_layout_info())
			_refresh_hover()
			if not bool(picked["ok"]):
				hud.show_message(str(picked.get("message", "В палитре больше нет таких построек")), "error", 2.4)
				return
			if layout.place_key != "":
				hud.show_message(
					"Выбрано: %s. Кликните свободную клетку на карте." % _layout_inventory_label(layout.place_key),
					"info", 2.2
				)
		&"layout_save":
			_layout_save()
		&"layout_cancel":
			_layout_cancel()


func _zone_label(cell: Vector2i) -> String:
	if cell == GridMath.INVALID_CELL:
		return ""
	if GridMath.zone_of(cell, grid_size, village_size) == GridMath.Zone.VILLAGE:
		return "Центральная зона"
	return "Внешняя полоса"
