extends Node2D
## Сцена тренировочного боя этапов 3–5. Связывает BattleState с картой, видами
## построек и воинов, камерой, боевым HUD и эффектами. Вся логика — в BattleState.
## Управление атакой: ЛКМ — выбор воина / приказ по зданию / приказ идти в
## свободную клетку / высадка выбранного типа; рамка — выделение группы;
## Ctrl+A — все; Esc или ПКМ — снять выбор.
## Управление защитой: клик по защитному сооружению — панель (вкл/выкл, режим),
## клавиши 1–5 — включить/выключить слот; в ручном режиме клик по воину — цель.
## Этап 5: кнопки способностей/Q — затем клик по своему воину; Пробел — способность
## выбранной защиты. Артём — отдельный герой защиты у алтаря.

const BUILDING_VIEW_SCRIPT: Script = preload("res://scenes/world/building_view.gd")
const UNIT_VIEW_SCRIPT: Script = preload("res://scenes/battle/unit_view.gd")
const RUBBLE_VIEW_SCRIPT: Script = preload("res://scenes/battle/rubble_view.gd")
const WALL_CONNECTIONS: Script = preload("res://scenes/world/wall_connections.gd")
const MATCH_HUD_SCRIPT: Script = preload("res://ui/match_hud.gd")
const DRAG_THRESHOLD := 6.0
const CLICK_RADIUS := 28.0
const MAX_TICKS_PER_FRAME := 5
const RESULT_TEXT := "Тренировочный штурм завершён. Воины, оставшиеся в резерве, вернулись в деревню. Постройки деревни не пострадали."
const DEFEAT_TEXT := "В поле не осталось воинов, и резерв пуст. Защита деревни устояла; её постройки не пострадали."

@onready var backdrop = $World/Backdrop
@onready var field_backdrop = $World/FieldBackdrop
@onready var terrain = $World/Terrain
@onready var roads = $World/Roads
@onready var decor = $World/Decor
@onready var actors = $World/Actors
@onready var markers = $World/Markers
@onready var effects = $World/Effects
@onready var occlusion = $World/Occlusion
@onready var camera = $Camera
@onready var hud = $BattleHUD

var battle: BattleState = null
var match_state: MatchState = null
var match_hud: CanvasLayer = null
var grid_size := Vector2i.ZERO
var tile_size := Vector2i.ZERO
var village_size := Vector2i.ZERO

var _building_views: Dictionary = {}
var _unit_views: Dictionary = {}
var _selected: Array[int] = []
var _selected_defense_id := -1
var _artem_view: Node2D = null
var _deploy_kind := ""
var _finished := false
var _accumulated := 0.0
var _events_seen := 0
var _last_zoom := -1.0
var _rubble_count := 0
var _net_finish_in_progress := false

var _drag_active := false
var _drag_moved := false
var _drag_start := Vector2.ZERO
var _drag_current := Vector2.ZERO
var _pointer_screen := Vector2.ZERO
var _pointer_known := false
var _hovered_cell := GridMath.INVALID_CELL
var _hovered_unit_id := -1
var _hovered_building_id := -1


func _ready() -> void:
	# Этап 6: если идёт матч, сцена показывает его текущий раунд. Иначе —
	# прежняя тренировка со снимком своей деревни.
	match_state = MatchService.match_state if MatchService.has_match() else null
	battle = match_state.battle if match_state != null else BattleService.battle
	if battle == null and match_state == null and VillageService.state != null:
		# Сцену запустили напрямую (например, из инструмента): собираем бой сами.
		battle = BattleService.start_training(GameData.balance, VillageService.state)
	if battle == null:
		push_error("BattleService не создал бой")
		return
	grid_size = battle.grid_size
	tile_size = battle.tile_size
	village_size = battle.village_size
	field_backdrop.configure(grid_size, tile_size, village_size)
	backdrop.configure(grid_size, tile_size, village_size)
	terrain.build(grid_size, tile_size, village_size)
	decor.configure(grid_size, tile_size, village_size, GameData.plaza_circle_enabled)
	roads.configure(grid_size, tile_size, village_size, decor.get_blocked_cells(), GameData.plaza_circle_enabled)
	markers.configure(grid_size, tile_size)
	effects.configure(grid_size, tile_size)
	camera.left_drag_pans = false
	camera.configure(IsoMath.grid_world_bounds(grid_size, tile_size))
	camera.camera_secondary_clicked.connect(_on_camera_secondary_clicked)
	_events_seen = 0
	for building in battle.buildings.values():
		_create_building_view(building)
	_sync_roads()
	_update_wall_connections()
	hud.deploy_type_selected.connect(_on_deploy_type_selected)
	hud.exit_requested.connect(_exit_to_village)
	hud.defense_toggle_requested.connect(_on_defense_toggle_requested)
	hud.defense_mode_selected.connect(_on_defense_mode_requested)
	hud.defense_close_requested.connect(_on_defense_close_requested)
	hud.attack_ability_requested.connect(_on_attack_ability_requested)
	hud.defense_ability_requested.connect(_on_defense_ability_requested)
	hud.refresh_reserve(battle)
	_refresh_selection_ui()
	_last_zoom = camera.zoom.x
	# На старте бой ещё не тикал — забираем стартовые события, если они были.
	_process_events()
	_sync_views(0.0)
	_update_paths()
	_refresh_hover()
	_refresh_defense_ui()
	_refresh_attack_ability_ui()
	_setup_match_ui()
	if NetService.is_network_match():
		NetService.session_closed.connect(_on_net_session_closed)
		if NetService.is_client_match():
			NetService.command_result.connect(_on_net_command_result)
	AudioService.play_music("battle")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and VillageService.state != null:
		VillageService.save_now()


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_pointer_screen = (event as InputEventMouse).position
		_pointer_known = true


func _current_pointer_screen() -> Vector2:
	if _pointer_known:
		return _pointer_screen
	return get_viewport().get_mouse_position()


func update_pointer(screen_pos: Vector2) -> void:
	## Для тестов и инструментов: задать позицию курсора и обновить наведение.
	_pointer_screen = screen_pos
	_pointer_known = true
	_refresh_hover()


# ----------------------------------------------------------------------------
# Кадр боя
# ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if battle == null:
		return
	if match_state != null:
		_process_match(delta)
	elif not _finished and battle.outcome == "ongoing":
		_accumulated += delta
		var ticks_this_frame := 0
		while _accumulated >= battle.tick_seconds and ticks_this_frame < MAX_TICKS_PER_FRAME:
			battle.tick()
			_accumulated -= battle.tick_seconds
			ticks_this_frame += 1
			if battle.outcome != "ongoing":
				break
		# Если кадр был очень долгим, не догоняем бой пачкой тиков.
		_accumulated = minf(_accumulated, battle.tick_seconds)
		_process_events()
	if not is_equal_approx(camera.zoom.x, _last_zoom):
		_last_zoom = camera.zoom.x
		for view in _building_views.values():
			view.call("set_view_zoom", _last_zoom)
	_prune_selection()
	_refresh_hover()
	_sync_views(delta)
	_update_occlusion()
	_update_paths()
	_refresh_defense_ui()
	_refresh_attack_ability_ui()
	# В LAN-клиенте резерв и герой приходят снимками сервера — обновляем
	# подписи и доступность кнопок, не дожидаясь локальной высадки.
	hud.refresh_reserve(battle)


# ----------------------------------------------------------------------------
# Матч этапа 6: подготовка, таймер боя, роли и переходы между раундами
# ----------------------------------------------------------------------------

func _process_match(delta: float) -> void:
	if match_state == null:
		return
	if NetService.is_client_match():
		# Клиент не симулирует бой: состояние приходит снимками от хозяина.
		_process_events()
		if match_state.phase == "round_over" or match_state.phase == "match_over":
			if not _finished:
				_finish_match_view()
		else:
			_finished = false
		if match_hud != null:
			match_hud.call("refresh", match_state)
		return
	if match_state.phase == "preparation":
		match_state.advance_preparation(delta)
		_accumulated = 0.0
	elif match_state.phase == "battle":
		_accumulated += delta
		var ticks_this_frame := 0
		while (
			_accumulated >= battle.tick_seconds
			and ticks_this_frame < MAX_TICKS_PER_FRAME
			and match_state.phase == "battle"
		):
			match_state.tick()
			_accumulated -= battle.tick_seconds
			ticks_this_frame += 1
		_accumulated = minf(_accumulated, battle.tick_seconds)
	_process_events()
	if match_state.phase == "round_over" or match_state.phase == "match_over":
		if not _finished:
			_finish_match_view()
	else:
		_finished = false
	if match_hud != null:
		match_hud.call("refresh", match_state)


func _finish_match_view() -> void:
	## Раунд/матч окончен: снимаем выбор и показываем итог силами MatchHud.
	_finished = true
	_drag_active = false
	hud.set_selection_box(Rect2(), false)
	_selected.clear()
	_refresh_selection_ui()
	_clear_defense_selection()
	markers.clear_deploy()
	markers.clear_paths()
	_set_deploy_kind("")
	_sync_views(0.0)
	_refresh_defense_ui()
	hud.set_selection_info("Бой окончен")
	if match_state != null and match_state.phase == "match_over":
		var winner := str(match_state.match_result.get("winner", ""))
		if winner == MatchState.SIDE_PLAYER:
			AudioService.play_sfx("victory", -2.0)
		elif winner == MatchState.SIDE_OPPONENT:
			AudioService.play_sfx("defeat", -2.0)
		else:
			AudioService.play_sfx("round_end", -3.0)


func _setup_match_ui() -> void:
	if match_state == null:
		return
	hud.set_match_mode(true, match_state.player_role())
	match_hud = MATCH_HUD_SCRIPT.new()
	match_hud.name = "MatchHUD"
	add_child(match_hud)
	match_hud.connect("start_battle_requested", _on_match_start_requested)
	match_hud.connect("next_round_requested", _on_match_next_round_requested)
	match_hud.connect("finish_requested", _on_match_finish_requested)
	_finished = match_state.phase == "round_over" or match_state.phase == "match_over"
	if match_state.fallback_granted and not match_state.fallback_grant.is_empty():
		var pieces: Array[String] = []
		for kind in match_state.fallback_grant.keys():
			var fighter: Dictionary = (match_state.balance.get("fighters", {}) as Dictionary).get(str(kind), {}) as Dictionary
			pieces.append("%s ×%d" % [str(fighter.get("label", kind)), int(match_state.fallback_grant[kind])])
		if not pieces.is_empty():
			hud.show_message("Бесплатно выдана стартовая армия: %s" % ", ".join(pieces), "info", 4.5)
	match_hud.call("refresh", match_state)


func _on_match_start_requested() -> void:
	if match_state == null or match_state.phase != "preparation":
		return
	if NetService.is_client_match():
		NetService.client_send_command({"type": "begin_battle"})
		hud.show_message("Начало боя запрошено у хозяина", "info", 1.6)
		return
	match_state.begin_battle()
	_accumulated = 0.0
	_finished = false
	if match_hud != null:
		match_hud.call("refresh", match_state)


func _on_match_next_round_requested() -> void:
	if match_state == null or match_state.phase != "round_over":
		return
	if NetService.is_client_match():
		NetService.client_request_next_round()
		hud.show_message("Готовность к следующему раунду отправлена", "info", 1.8)
		return
	if NetService.is_host_match():
		var network_result := NetService.host_mark_next_round_ready()
		if not bool(network_result.get("ok", false)):
			hud.show_message(str(network_result.get("message", "Следующий раунд сейчас недоступен")), "error")
		elif bool(network_result.get("waiting", false)):
			hud.show_message("Ожидаем подтверждения второго игрока", "info", 1.8)
		return
	var result := MatchService.start_next_round()
	if not bool(result.get("ok", false)):
		return
	match_state = MatchService.match_state
	get_tree().change_scene_to_file("res://scenes/battle/battle.tscn")


func _on_match_finish_requested() -> void:
	if match_state == null or match_state.phase != "match_over":
		return
	_net_finish_in_progress = true
	var was_network := NetService.is_network_match()
	MatchService.finish_match()
	match_state = null
	if was_network:
		NetService.leave_session()
	get_tree().change_scene_to_file("res://scenes/main/main.tscn")


func _on_net_command_result(_request_id: int, result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		var message := str(result.get("message", "Команда отклонена хозяином"))
		hud.show_message(message if message != "" else "Команда отклонена хозяином", "error", 2.2)
	elif bool(result.get("waiting", false)):
		hud.show_message("Ожидаем подтверждения второго игрока", "info", 1.8)


func _on_net_session_closed(_reason: String) -> void:
	if _net_finish_in_progress:
		return
	if match_state == null or str(match_state.network_role) == "":
		return
	_net_finish_in_progress = true
	if match_state.phase == "match_over":
		MatchService.finish_match()
	else:
		MatchService.clear()
		BattleService.clear()
	match_state = null
	NetService.leave_session()
	get_tree().change_scene_to_file("res://scenes/main/main.tscn")


func _pointer_over_ui(screen_pos: Vector2) -> bool:
	if hud.is_pointer_over_ui(screen_pos):
		return true
	if match_hud != null:
		return bool(match_hud.call("is_pointer_over_ui", screen_pos))
	return false


func _player_can_attack() -> bool:
	if match_state == null:
		return true
	return match_state.player_role() == "attacker" and match_state.phase == "battle"


func _player_can_defend(allow_preparation: bool = true) -> bool:
	if match_state == null:
		return true
	if match_state.player_role() != "defender":
		return false
	if match_state.phase == "battle":
		return true
	return allow_preparation and match_state.phase == "preparation"


# ----------------------------------------------------------------------------
# Создание и синхронизация видов
# ----------------------------------------------------------------------------

func _create_building_view(building: Dictionary) -> void:
	var building_id := int(building["id"])
	var view = BUILDING_VIEW_SCRIPT.new()
	view.name = "Building_%d" % building_id
	view.setup(battle.balance, building, grid_size, tile_size)
	actors.add_child(view)
	view.call("set_show_label", false)
	view.call("set_labels_suppressed", true)
	view.call("set_view_zoom", camera.zoom.x)
	view.call("set_hp_values", int(building["hp"]), int(building["max_hp"]))
	_building_views[building_id] = view


func _sync_roads() -> void:
	## Дорожки в бою и матче строятся по тем же правилам, что и в деревне:
	## от дверей живых построек к площади, авеню или уже проложенным дорожкам.
	## Разрушенная постройка исчезает из списка, и маршруты пересобираются.
	var alive_buildings: Array = []
	for building in battle.buildings.values():
		if bool(building.get("alive", false)):
			alive_buildings.append(building)
	roads.sync_snapshot(alive_buildings, battle.balance)


func _update_wall_connections() -> void:
	## Стеновая сеть в бою: соседи и ответственные тумбы считаются только среди
	## живых стен, тем же чистым расчётом, что и в деревне.
	var walls: Dictionary = {}
	for building in battle.buildings.values():
		if bool(building.get("alive", false)) and str(building.get("kind", "")) == "wall":
			walls[building["origin"]] = int(building["id"])
	var connection: Dictionary = WALL_CONNECTIONS.build(walls)
	var masks: Dictionary = connection["masks"]
	var posts: Dictionary = connection["posts"]
	for cell in walls.keys():
		var view = _building_views.get(int(walls[cell]))
		if view != null:
			view.call("set_wall_mask", int(masks[cell]), bool(posts[cell]))


func _sync_views(delta: float) -> void:
	for building_id in _building_views.keys():
		var building := battle.building_by_id(int(building_id))
		if building.is_empty() or not bool(building["alive"]):
			continue
		var view = _building_views[building_id]
		view.call("set_hp_values", int(building["hp"]), int(building["max_hp"]))
		view.call("set_hovered", int(building_id) == _hovered_building_id)
		view.call("set_selected", _building_is_focused(int(building_id)) or int(building_id) == _selected_defense_id)
		if battle.is_defense_kind(str(building["kind"])):
			var active_defense := bool(building.get("active", false))
			view.call("set_defense_slot", battle.defense_slot_of(int(building_id)), active_defense)
			if str(building["kind"]) == "cannon":
				var target_id := int(building.get("target_unit_id", -1))
				var target_unit: Dictionary = battle.unit_by_id(target_id) if target_id != -1 else {}
				if active_defense and not target_unit.is_empty() and bool(target_unit.get("alive", false)):
					view.call("set_aim_target", target_unit["pos"])
				else:
					view.call("clear_aim_target")
			# Выключенные защиты затемнены; активные — обычного цвета.
			view.modulate = Color(1.0, 1.0, 1.0, 1.0) if active_defense else Color(0.62, 0.6, 0.57, 1.0)
	_sync_artem_view(delta)
	for unit_id in battle.units.keys():
		var unit: Dictionary = battle.units[unit_id]
		if not bool(unit["alive"]):
			continue
		var unit_view = _unit_views.get(unit_id)
		if unit_view == null:
			unit_view = UNIT_VIEW_SCRIPT.new()
			unit_view.name = "Unit_%d" % int(unit_id)
			unit_view.setup(battle.balance, unit)
			unit_view.connect("attack_sound", Callable(self, "_on_unit_attack_sound"))
			actors.add_child(unit_view)
			_unit_views[unit_id] = unit_view
		unit_view.position = IsoMath.flat_to_world(unit["pos"], grid_size, tile_size)
		unit_view.sync_visual(unit, _selected.has(int(unit_id)), delta)
		unit_view.set_hovered(int(unit_id) == _hovered_unit_id and not _selected.has(int(unit_id)))


func _building_is_focused(building_id: int) -> bool:
	for unit in battle.units.values():
		if bool(unit["alive"]) and int(unit["target_id"]) == building_id:
			return true
	return false


func _sync_artem_view(delta: float) -> void:
	if battle == null:
		return
	if battle.artem.is_empty() or not bool(battle.artem.get("alive", false)):
		_remove_artem_view()
		return
	if _artem_view == null or not is_instance_valid(_artem_view):
		_artem_view = UNIT_VIEW_SCRIPT.new()
		_artem_view.name = "Artem"
		_artem_view.setup(battle.balance, battle.artem)
		actors.add_child(_artem_view)
	_artem_view.position = IsoMath.flat_to_world(battle.artem["pos"], grid_size, tile_size)
	_artem_view.sync_visual(battle.artem, false, delta)
	_artem_view.set_hovered(false)


func _remove_artem_view(play_death_anim: bool = false) -> void:
	if _artem_view != null and is_instance_valid(_artem_view):
		if play_death_anim and _artem_view.has_method("play_death"):
			_artem_view.call("play_death")
		else:
			_artem_view.queue_free()
	_artem_view = null


func _update_occlusion() -> void:
	## Передаёт слою силуэтов бойцов, которые живы, но перекрыты постройкой,
	## стоящей ближе к камере (по Y-сортировке).
	if occlusion == null or battle == null:
		return
	var entries: Array = []
	for unit_id in _unit_views.keys():
		var unit: Dictionary = battle.units.get(unit_id, {})
		if unit.is_empty() or not bool(unit.get("alive", false)):
			continue
		var view: Node2D = _unit_views[unit_id]
		if not is_instance_valid(view) or bool(view.get("_dying")):
			continue
		var pos: Vector2 = view.position
		if not _is_position_occluded(pos):
			continue
		var facing: Vector2 = unit["facing"]
		var screen_dir := Vector2(facing.x - facing.y, facing.x + facing.y)
		var unit_kind := str(unit["kind"])
		entries.append({
			"pos": pos, "kind": unit_kind,
			"height": {"artem": 80.0, "kirill": 65.0, "egor": 70.0, "lev": 72.0}.get(unit_kind, 64.0),
			"width": 19.0 if unit_kind == "lev" or unit_kind == "artem" else 15.0,
			"flip": screen_dir.x < -0.05,
		})
	if (
		_artem_view != null and is_instance_valid(_artem_view)
		and not battle.artem.is_empty() and bool(battle.artem.get("alive", false))
		and not bool(_artem_view.get("_dying"))
	):
		var artem_pos: Vector2 = _artem_view.position
		if _is_position_occluded(artem_pos):
			entries.append({
				"pos": artem_pos, "kind": "artem", "height": 80.0, "width": 19.0,
				"flip": false,
			})
	occlusion.call("set_occluded", entries)


func _is_position_occluded(position_value: Vector2) -> bool:
	for view in _building_views.values():
		if not is_instance_valid(view):
			continue
		if bool(view.call("is_occluding_body", position_value)):
			return true
	return false


func _on_unit_attack_sound(kind: String) -> void:
	## Звук удара привязан к анимации бойца; Артём озвучивается событием artem_hit.
	match kind:
		"egor":
			AudioService.play_sfx("hit_ranged", -3.0, 1.0)
		"lev":
			AudioService.play_sfx("hit_melee", -1.0, 0.78)
		_:
			AudioService.play_sfx("hit_melee", -3.0, 1.0)


func _update_paths() -> void:
	if _finished or _selected.is_empty():
		markers.clear_paths()
		return
	var paths: Array = []
	for unit_id in _selected:
		var unit := battle.unit_by_id(int(unit_id))
		if unit.is_empty() or not bool(unit["alive"]):
			continue
		var path_cells: Array = unit["path"]
		if path_cells.is_empty():
			continue
		var points := PackedVector2Array()
		points.append(IsoMath.flat_to_world(unit["pos"], grid_size, tile_size))
		for path_point in path_cells:
			points.append(IsoMath.flat_to_world(path_point, grid_size, tile_size))
		paths.append(points)
	markers.set_paths(paths)


func _prune_selection() -> void:
	var changed := false
	for index in range(_selected.size() - 1, -1, -1):
		var unit := battle.unit_by_id(_selected[index])
		if unit.is_empty() or not bool(unit["alive"]):
			_selected.remove_at(index)
			changed = true
	if changed:
		_refresh_selection_ui()


# ----------------------------------------------------------------------------
# События симуляции
# ----------------------------------------------------------------------------

func _process_events() -> void:
	while _events_seen < battle.events.size():
		var event: Dictionary = battle.events[_events_seen]
		_events_seen += 1
		match str(event.get("type", "")):
			"unit_deployed":
				AudioService.play_sfx("deploy", -3.0, 1.0)
			"unit_attack":
				effects.spawn_unit_attack(
					str(event.get("kind", "")), event["from"], event["to"],
					bool(event.get("boosted", false)), bool(event.get("against_wall", false))
				)
			"building_destroyed":
				_on_building_destroyed(event)
			"unit_died":
				_on_unit_died(event)
			"defense_fire":
				effects.spawn_cannon_shot(
					event["from"], event["to"], float(event.get("splash_radius", 1.0)),
					bool(event.get("salvo", false))
				)
				var cannon_view = _building_views.get(int(event.get("defense_id", -1)))
				if cannon_view != null and is_instance_valid(cannon_view):
					cannon_view.call("play_fire")
				var salvo := bool(event.get("salvo", false))
				AudioService.play_sfx("cannon_fire", 0.0 if salvo else -3.0, 0.86 if salvo else 1.0)
			"defense_spray":
				effects.spawn_spray(event["from"], event["to"], bool(event.get("boosted", false)))
				var crane_view = _building_views.get(int(event.get("defense_id", -1)))
				if crane_view != null and is_instance_valid(crane_view):
					crane_view.call("play_work", 0.32)
				AudioService.pulse_crane_stream(bool(event.get("boosted", false)))
			"ability_used":
				_play_ability_event(event)
			"artem_hit":
				effects.spawn_unit_attack("artem", event["from"], event["to"])
				AudioService.play_sfx("artem_hit", -2.0, 1.0)
			"artem_slam":
				effects.spawn_ground_slam(event["center"], float(event.get("radius", 2.0)), "artem")
				var altar_view = _building_views.get(int(event.get("altar_id", -1)))
				if altar_view != null and is_instance_valid(altar_view):
					altar_view.call("play_work", 0.95)
				if _artem_view != null and is_instance_valid(_artem_view):
					_artem_view.call("play_ability")
				AudioService.play_sfx("ability_slam", -1.0, 1.0)
			"attack_artem_slam":
				effects.spawn_ground_slam(event["center"], float(event.get("radius", 2.0)), "artem")
				AudioService.play_sfx("ability_slam", -1.0, 1.0)
			"lev_boost":
				effects.spawn_ground_slam(event["center"], float(event.get("radius", 1.5)), "lev")
				var lev_view = _unit_views.get(int(event.get("unit_id", -1)))
				if lev_view != null and is_instance_valid(lev_view):
					lev_view.call("play_ability")
				AudioService.play_sfx("ability_boost", -2.0, 1.0)
			"artem_died":
				_remove_artem_view(true)
				AudioService.play_sfx("unit_died", -2.0, 0.7)
				hud.show_message("Артём пал! Алтарь больше не работает", "error", 2.4)
			"defense_toggled":
				AudioService.play_sfx("click", -4.0, 0.75 if bool(event.get("active", false)) else 0.62)
			"outcome":
				_on_outcome(event)


func _play_ability_event(event: Dictionary) -> void:
	var ability := str(event.get("ability", ""))
	AudioService.play_ability(ability)
	var side := str(event.get("side", ""))
	if side == "attacker":
		var unit_id := int(event.get("unit_id", -1))
		var view = _unit_views.get(unit_id)
		if view != null and is_instance_valid(view):
			view.call("play_ability")
		var unit: Dictionary = battle.unit_by_id(unit_id) if battle != null else {}
		if not unit.is_empty():
			effects.call(
				"spawn_ability_burst", ability, unit["pos"], str(event.get("kind", ""))
			)
	elif side == "defender":
		var defense_kind := str(event.get("kind", ""))
		var defense_id := int(event.get("defense_id", -1))
		var defense: Dictionary = battle.building_by_id(defense_id) if battle != null else {}
		if not defense.is_empty():
			effects.call(
				"spawn_ability_burst", ability, battle.call("_building_center", defense), defense_kind
			)
			var defense_view = _building_views.get(defense_id)
			if defense_view != null and is_instance_valid(defense_view):
				defense_view.call("play_work", 0.95)
		if defense_kind == "altar" and _artem_view != null and is_instance_valid(_artem_view):
			_artem_view.call("play_ability")


func _on_building_destroyed(event: Dictionary) -> void:
	var building_id := int(event["id"])
	var building := battle.building_by_id(building_id)
	if not building.is_empty():
		var view = _building_views.get(building_id)
		if view != null:
			view.queue_free()
			_building_views.erase(building_id)
		var rubble = RUBBLE_VIEW_SCRIPT.new()
		rubble.name = "Rubble_%d" % building_id
		rubble.setup(building, grid_size, tile_size)
		actors.add_child(rubble)
		_rubble_count += 1
		var pitch := 1.0
		if str(building["kind"]) == "brewery":
			pitch = 0.8
		elif bool(building.get("is_wall", false)):
			pitch = 1.2
		AudioService.play_sfx("building_destroyed", 0.0, pitch)
		hud.show_message("Разрушено: %s" % BuildingRules.display_name(battle.balance, str(building["kind"]), int(building["level"])), "success", 2.0)
	_sync_roads()
	_update_wall_connections()
	if building_id == _hovered_building_id:
		_hovered_building_id = -1
	if building_id == _selected_defense_id:
		_clear_defense_selection()
		_sync_views(0.0)


func _on_unit_died(event: Dictionary) -> void:
	var unit_id := int(event.get("unit_id", event.get("id", -1)))
	var view = _unit_views.get(unit_id)
	if view != null:
		if view.has_method("play_death"):
			view.call("play_death")
		else:
			view.queue_free()
		_unit_views.erase(unit_id)
	if _hovered_unit_id == unit_id:
		_hovered_unit_id = -1
	if _selected.has(unit_id):
		_selected.erase(unit_id)
		_refresh_selection_ui()
		_update_paths()
	var kind := str(event.get("kind", ""))
	var pitch := 1.0
	if kind == "lev":
		pitch = 0.78
	elif kind == "egor":
		pitch = 1.08
	AudioService.play_sfx("unit_died", -2.0, pitch)
	hud.show_message("Погиб: %s" % _fighter_name(kind), "error", 1.6)


func _on_outcome(event: Dictionary) -> void:
	if match_state != null:
		# В матче исход раунда и итог показывает MatchHud; тренировочный
		# оверлей здесь не нужен.
		AudioService.play_sfx("round_end", -4.0)
		return
	var result := str(event.get("outcome", ""))
	if result != "victory" and result != "defeat":
		return
	_finished = true
	_drag_active = false
	hud.set_selection_box(Rect2(), false)
	_selected.clear()
	_refresh_selection_ui()
	_clear_defense_selection()
	markers.clear_deploy()
	markers.clear_paths()
	_set_deploy_kind("")
	_sync_views(0.0)
	_refresh_defense_ui()
	hud.set_selection_info("Бой окончен")
	if result == "victory":
		hud.show_result("Все постройки разрушены", RESULT_TEXT)
		AudioService.play_sfx("victory", -2.0)
	else:
		hud.show_result("Воины погибли", DEFEAT_TEXT)
		AudioService.play_sfx("defeat", -2.0)


# ----------------------------------------------------------------------------
# Защита: сводка, панель выбранного сооружения, переключение и режимы
# ----------------------------------------------------------------------------

func _fighter_name(kind: String) -> String:
	return str((battle.balance["fighters"] as Dictionary).get(kind, {}).get("label", kind))


func _refresh_defense_ui() -> void:
	if battle == null:
		return
	var summary_parts: Array[String] = []
	for building_id in battle.defense_ids():
		var building := battle.building_by_id(building_id)
		var display_name := BuildingRules.display_name(battle.balance, str(building["kind"]), int(building["level"]))
		var state_text := "разрушено"
		if bool(building["alive"]):
			state_text = "ВКЛ" if bool(building.get("active", false)) else "выкл"
		summary_parts.append("%d %s %s" % [battle.defense_slot_of(building_id), display_name, state_text])
	if summary_parts.is_empty():
		hud.set_defense_summary("")
	else:
		hud.set_defense_summary("ЗАЩИТА %d / %d  ·  %s" % [
			battle.active_defense_count(), battle.max_active_defenses(), "  ·  ".join(summary_parts),
		])
	if _selected_defense_id != -1:
		var selected := battle.building_by_id(_selected_defense_id)
		if selected.is_empty() or not bool(selected["alive"]):
			_clear_defense_selection()
		else:
			hud.update_defense_panel(_defense_info(_selected_defense_id))
			markers.set_defense_range(battle.defense_center(selected), battle.defense_range_for(selected))
	else:
		markers.clear_defense_range()


func _defense_info(defense_id: int) -> Dictionary:
	var building := battle.building_by_id(defense_id)
	var kind := str(building["kind"])
	var level := int(building["level"])
	var active := bool(building.get("active", false))
	var display_name := BuildingRules.display_name(battle.balance, kind, level)
	var status := "Выключено — нажмите «Включить» или клавишу слота"
	if active:
		if kind == "altar" and not battle._artem_can_serve(building):
			status = "Артём погиб — алтарь до конца боя не работает"
		elif int(building.get("arm_ticks_left", 0)) > 0:
			var seconds := float(int(building["arm_ticks_left"])) * battle.tick_seconds
			if kind == "altar":
				status = ("Включено · Артём выйдет через %.1f с" % seconds).replace(".", ",")
			else:
				status = ("Включено · стрельба через %.1f с" % seconds).replace(".", ",")
		elif kind == "altar":
			status = "Включено · Артём в бою"
		elif kind == "crane" and int(building.get("overheat_ticks", 0)) > 0:
			status = "Включено · перегрев, урона нет"
		elif kind == "crane" and int(building.get("pressure_ticks", 0)) > 0:
			status = "Включено · полный напор"
		elif kind == "cannon" and bool(building.get("salvo_ready", false)):
			status = "Включено · пенный залп заряжен"
		else:
			status = "Включено · готово к стрельбе"
	if match_state != null and match_state.phase == "preparation":
		if active:
			var delay_seconds := float(battle.defense_activation_delay_ticks()) * battle.tick_seconds
			status = ("Включено · зарядка %.1f с после начала боя" % delay_seconds).replace(".", ",")
		else:
			status = "Выключено — выберите защиту к бою"
	var mode := str(building.get("aim_mode", "nearest"))
	var target_text := "Цель: —"
	if active:
		var target_id := int(building.get("target_unit_id", -1))
		if target_id != -1:
			var target_unit := battle.unit_by_id(target_id)
			if not target_unit.is_empty() and bool(target_unit["alive"]):
				target_text = "Цель: %s" % _fighter_name(str(target_unit["kind"]))
				if mode == "manual" and int(building.get("manual_target_id", -1)) == target_id:
					target_text += " · ручной приказ"
		elif mode == "manual":
			target_text = "Цель: нет — работает как «Ближайший»"
		else:
			target_text = "Цель: нет в радиусе"
	var ability_definition: Dictionary = battle._defense_ability(kind)
	var ability_available := bool(battle.defense_ability_state(defense_id).get("ok", false))
	if match_state != null and (match_state.phase != "battle" or match_state.player_role() != "defender"):
		ability_available = false
	return {
		"id": defense_id, "slot": battle.defense_slot_of(defense_id),
		"title": "%s · ур. %d" % [display_name, level], "active": active,
		"status": status, "mode": mode, "target_text": target_text,
		"ability_label": AbilityTexts.label(battle.balance, "", kind),
		"ability_hint": AbilityTexts.defense_hint(battle.balance, kind),
		"ability_available": ability_available,
		"ability_cooldown_seconds": float(int(building.get("ability_cooldown", 0))) * battle.tick_seconds,
		"ability_total_seconds": float(ability_definition.get("cooldown_seconds", 0.0)),
	}


func _select_defense(defense_id: int) -> void:
	if match_state != null and not _player_can_defend(true):
		return
	_selected.clear()
	_refresh_selection_ui()
	markers.clear_paths()
	_set_deploy_kind("")
	_selected_defense_id = defense_id
	_sync_views(0.0)
	_refresh_defense_ui()


func _clear_defense_selection() -> void:
	if _selected_defense_id == -1:
		markers.clear_defense_range()
		return
	_selected_defense_id = -1
	hud.hide_defense_panel()
	markers.clear_defense_range()


func _on_defense_close_requested() -> void:
	if _selected_defense_id == -1:
		return
	_clear_defense_selection()
	_sync_views(0.0)
	_refresh_defense_ui()


func _on_defense_toggle_requested(defense_id: int) -> void:
	_toggle_defense(defense_id)


func _on_defense_mode_requested(defense_id: int, mode: String) -> void:
	if battle == null or _finished:
		return
	if match_state != null and not _player_can_defend(true):
		return
	if NetService.is_client_match():
		NetService.client_send_command({"type": "defense_mode", "defense_id": defense_id, "mode": mode})
		return
	var result := battle.set_defense_aim_mode(defense_id, mode)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Режим недоступен")), "error")
		return
	_refresh_defense_ui()
	_refresh_hover()


func _toggle_defense(defense_id: int) -> void:
	if battle == null or _finished:
		return
	if match_state != null and not _player_can_defend(true):
		return
	var building := battle.building_by_id(defense_id)
	if building.is_empty():
		return
	var kind := str(building["kind"])
	var display_name := BuildingRules.display_name(battle.balance, kind, int(building["level"]))
	if NetService.is_client_match():
		NetService.client_send_command({"type": "toggle_defense", "defense_id": defense_id})
		return
	var result := battle.toggle_defense(defense_id)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Защиту переключить нельзя")), "error")
		return
	if bool(result["active"]):
		if kind == "altar":
			hud.show_message("Включено: %s · Артём вступает в бой через 3,0 с" % display_name, "info", 2.0)
		else:
			var seconds := float(int(battle.building_by_id(defense_id).get("arm_ticks_left", 0))) * battle.tick_seconds
			hud.show_message(("Включено: %s · стрельба через %.1f с" % [display_name, seconds]).replace(".", ","), "info", 1.8)
	else:
		hud.show_message("Выключено: %s" % display_name, "info", 1.4)
	_sync_views(0.0)
	_refresh_defense_ui()
	_refresh_hover()


func _toggle_defense_by_slot(slot: int) -> void:
	if battle == null:
		return
	var building := battle.defense_by_slot(slot)
	if building.is_empty():
		return
	_toggle_defense(int(building["id"]))


# ----------------------------------------------------------------------------
# Наведение
# ----------------------------------------------------------------------------

func _refresh_hover() -> void:
	if battle == null:
		return
	var screen_pos := _current_pointer_screen()
	var over_ui: bool = _pointer_over_ui(screen_pos)
	if over_ui or _finished:
		_hovered_cell = GridMath.INVALID_CELL
		_hovered_unit_id = -1
		_hovered_building_id = -1
		markers.clear_deploy()
		return
	_hovered_unit_id = _unit_at_screen(screen_pos)
	_hovered_cell = terrain.cell_at_world(camera.screen_to_world(screen_pos))
	_hovered_building_id = -1
	if _hovered_cell != GridMath.INVALID_CELL and _hovered_unit_id == -1:
		var building := battle.building_at(_hovered_cell)
		if not building.is_empty():
			_hovered_building_id = int(building["id"])
	if _deploy_kind == "" or _hovered_cell == GridMath.INVALID_CELL:
		markers.clear_deploy()
	else:
		var check := battle.can_deploy(_deploy_kind, _hovered_cell)
		markers.set_deploy(_hovered_cell, bool(check["ok"]))


func _unit_at_screen(screen_pos: Vector2) -> int:
	var best_id := -1
	var best_distance := INF
	for unit in battle.units.values():
		if not bool(unit["alive"]):
			continue
		var world_pos := IsoMath.flat_to_world(unit["pos"], grid_size, tile_size)
		var screen: Vector2 = camera.world_to_screen(world_pos)
		# Проверяем корпус воина (примерно на 18 px выше ног в мировых координатах).
		var body_point: Vector2 = screen - Vector2(0.0, 18.0 * camera.zoom.x)
		var distance := screen_pos.distance_to(body_point)
		var radius := maxf(CLICK_RADIUS, 30.0 * camera.zoom.x)
		if distance <= radius and distance < best_distance:
			best_distance = distance
			best_id = int(unit["id"])
	return best_id


# ----------------------------------------------------------------------------
# Ввод: рамка, выбор, приказ, высадка
# ----------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if battle == null:
		return
	if event is InputEventKey:
		if _finished:
			return
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.keycode == KEY_ESCAPE:
			_clear_selection()
			_set_deploy_kind("")
			get_viewport().set_input_as_handled()
		elif key_event.ctrl_pressed and key_event.keycode == KEY_A:
			_select_all()
			get_viewport().set_input_as_handled()
		elif not key_event.ctrl_pressed and not key_event.alt_pressed and key_event.keycode == KEY_Q:
			_quick_activate_attack_ability()
			get_viewport().set_input_as_handled()
		elif not key_event.ctrl_pressed and not key_event.alt_pressed and key_event.keycode == KEY_SPACE:
			if _selected_defense_id != -1:
				_on_defense_ability_requested(_selected_defense_id)
			get_viewport().set_input_as_handled()
		elif not key_event.ctrl_pressed and not key_event.alt_pressed:
			var slot := _defense_slot_from_key(key_event)
			if slot > 0:
				_toggle_defense_by_slot(slot)
				get_viewport().set_input_as_handled()
		return
	if _finished:
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return
		if _input_blocked_by_ui(mouse_button.position):
			return
		if mouse_button.pressed:
			_drag_active = true
			_drag_moved = false
			_drag_start = mouse_button.position
			_drag_current = mouse_button.position
			get_viewport().set_input_as_handled()
		elif _drag_active:
			_drag_active = false
			_drag_current = mouse_button.position
			hud.set_selection_box(Rect2(), false)
			if _drag_moved:
				_finish_box_selection(mouse_button.shift_pressed)
			else:
				_handle_click(mouse_button.position, mouse_button.shift_pressed)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if not _drag_active:
			return
		_drag_current = (event as InputEventMouseMotion).position
		if not _drag_moved and _drag_current.distance_to(_drag_start) >= DRAG_THRESHOLD:
			_drag_moved = true
		if _drag_moved:
			hud.set_selection_box(_selection_rect(), true)
		get_viewport().set_input_as_handled()


func _input_blocked_by_ui(position: Vector2) -> bool:
	## Нажатие на HUD не должно начинать рамку. Но если рамка уже начата, тянем её.
	if _drag_active:
		return false
	return _pointer_over_ui(position)


func _defense_slot_from_key(key_event: InputEventKey) -> int:
	for index in range(5):
		if key_event.keycode == KEY_1 + index or key_event.physical_keycode == KEY_1 + index:
			return index + 1
	return 0


func _selection_rect() -> Rect2:
	var top_left := Vector2(minf(_drag_start.x, _drag_current.x), minf(_drag_start.y, _drag_current.y))
	var bottom_right := Vector2(maxf(_drag_start.x, _drag_current.x), maxf(_drag_start.y, _drag_current.y))
	return Rect2(top_left, bottom_right - top_left)


func _handle_click(screen_pos: Vector2, additive: bool) -> void:
	var unit_id := _unit_at_screen(screen_pos)
	var cell: Vector2i = terrain.cell_at_world(camera.screen_to_world(screen_pos))
	var building: Dictionary = battle.building_at(cell) if cell != GridMath.INVALID_CELL else {}
	var defense_id := -1
	if not building.is_empty() and battle.is_defense_kind(str(building["kind"])):
		defense_id = int(building["id"])
	if match_state != null:
		if match_state.player_role() == "defender":
			# Защитник не выбирает и не командует вражескими воинами: клик по
			# врагу нужен только для ручной цели выбранного сооружения.
			if _order_manual_defense_target(unit_id):
				return
			if defense_id != -1:
				if _selected_defense_id == defense_id:
					_clear_defense_selection()
					_sync_views(0.0)
					_refresh_defense_ui()
				else:
					_select_defense(defense_id)
				return
			if unit_id != -1:
				return
			if cell == GridMath.INVALID_CELL and not additive:
				_clear_selection()
			return
		# Атакующий в матче: только бой, только свои воины; панель чужой
		# защиты не открывается, но клик по постройке при выбранных воинах — приказ.
		if match_state.phase != "battle":
			return
		if unit_id != -1:
			if additive:
				if _selected.has(unit_id):
					_selected.erase(unit_id)
				else:
					_selected.append(unit_id)
			else:
				_selected.clear()
				_selected.append(unit_id)
			_refresh_selection_ui()
			return
		if not _selected.is_empty() and not building.is_empty():
			_order_attack_on(int(building["id"]))
			return
		if _deploy_kind != "":
			_try_deploy(cell)
			return
		if not _selected.is_empty() and cell != GridMath.INVALID_CELL:
			_order_move_to_cell(cell)
			return
		if cell == GridMath.INVALID_CELL and not additive:
			_clear_selection()
		return
	# 1. В ручном режиме выбранная защита ждёт клика по воину-цели.
	if _order_manual_defense_target(unit_id):
		return
	# 2. Клик по воину — выбор отряда (вне ручного наведения защиты).
	if unit_id != -1:
		_clear_defense_selection()
		if additive:
			if _selected.has(unit_id):
				_selected.erase(unit_id)
			else:
				_selected.append(unit_id)
		else:
			_selected.clear()
			_selected.append(unit_id)
		_refresh_selection_ui()
		return
	# 3. При выбранных воинах клик по любой постройке (включая защиту) — приказ.
	if not _selected.is_empty() and not building.is_empty():
		_order_attack_on(int(building["id"]))
		return
	# 4. Режим высадки важнее выбора защиты: клик идёт на высадку.
	if _deploy_kind != "":
		_try_deploy(cell)
		return
	# 4. С выбранным отрядом пустая клетка — приказ идти и остановиться в ней.
	if not _selected.is_empty() and cell != GridMath.INVALID_CELL:
		_order_move_to_cell(cell)
		return
	# 5. Клик по защитному сооружению открывает панель (повторный — закрывает).
	if defense_id != -1:
		if _selected_defense_id == defense_id:
			_clear_defense_selection()
			_sync_views(0.0)
			_refresh_defense_ui()
		else:
			_select_defense(defense_id)
		return
	if cell == GridMath.INVALID_CELL and not additive:
		_clear_selection()


func _order_manual_defense_target(unit_id: int) -> bool:
	## Ручная цель выбранной защиты: общая ветка для тренировки и матча.
	if unit_id == -1 or _selected_defense_id == -1:
		return false
	var selected_defense := battle.building_by_id(_selected_defense_id)
	if (
		selected_defense.is_empty() or not bool(selected_defense["alive"])
		or str(selected_defense.get("aim_mode", "")) != "manual"
	):
		return false
	if NetService.is_client_match():
		NetService.client_send_command({
			"type": "defense_target", "defense_id": _selected_defense_id, "unit_id": unit_id,
		})
		return true
	var order := battle.order_defense_target(_selected_defense_id, unit_id)
	if bool(order["ok"]):
		hud.show_message("Цель защиты: %s" % _fighter_name(str(battle.unit_by_id(unit_id)["kind"])), "info", 1.6)
	else:
		hud.show_message(str(order.get("message", "Нельзя назначить цель")), "error")
	_refresh_defense_ui()
	return true


func _finish_box_selection(additive: bool) -> void:
	if match_state != null and not _player_can_attack():
		return
	var rect := _selection_rect()
	_clear_defense_selection()
	if not additive:
		_selected.clear()
	var zoom_value: float = camera.zoom.x
	for unit in battle.units.values():
		if not bool(unit["alive"]):
			continue
		var world_pos := IsoMath.flat_to_world(unit["pos"], grid_size, tile_size)
		var screen: Vector2 = camera.world_to_screen(world_pos) - Vector2(0.0, 14.0 * zoom_value)
		if rect.has_point(screen) and not _selected.has(int(unit["id"])):
			_selected.append(int(unit["id"]))
	_refresh_selection_ui()


func _select_all() -> void:
	if match_state != null and not _player_can_attack():
		return
	_clear_defense_selection()
	_selected.clear()
	for unit in battle.alive_units():
		_selected.append(int(unit["id"]))
	_refresh_selection_ui()


func _clear_selection() -> void:
	var changed := false
	if _selected_defense_id != -1:
		_clear_defense_selection()
		changed = true
		if battle != null and not _finished:
			_sync_views(0.0)
	if not _selected.is_empty():
		_selected.clear()
		_refresh_selection_ui()
		changed = true
	if changed:
		_update_paths()


func _refresh_selection_ui() -> void:
	hud.set_selection_info("Выбрано: %d" % _selected.size())


# ----------------------------------------------------------------------------
# Способности воинов и защит (этап 5)
# ----------------------------------------------------------------------------

func _refresh_attack_ability_ui() -> void:
	if battle == null:
		return
	var infos: Dictionary = {}
	for kind in BattleState.TRAINABLE_KINDS:
		var info: Dictionary = battle.attack_ability_type_info(kind)
		info["cooldown_seconds"] = float(int(info.get("cooldown_ticks", 0))) * battle.tick_seconds
		info["cooldown_total_seconds"] = float(int(info.get("cooldown_total_ticks", 0))) * battle.tick_seconds
		infos[kind] = info
	var hero_info: Dictionary = battle.attack_ability_type_info(BattleState.ATTACK_HERO_KIND)
	hero_info["hero_available"] = battle.attacker_artem_available
	hero_info["cooldown_seconds"] = float(int(hero_info.get("cooldown_ticks", 0))) * battle.tick_seconds
	hero_info["cooldown_total_seconds"] = float(int(hero_info.get("cooldown_total_ticks", 0))) * battle.tick_seconds
	infos[BattleState.ATTACK_HERO_KIND] = hero_info
	hud.refresh_attack_abilities(infos)


func _on_attack_ability_requested(kind: String) -> void:
	if battle == null or _finished:
		return
	if match_state != null and not _player_can_attack():
		return
	_activate_attack_ability_of_kind(kind, true)


func _quick_activate_attack_ability() -> void:
	## Q сразу применяет первую готовую способность подходящему воину.
	if battle == null or _finished:
		return
	if match_state != null and not _player_can_attack():
		return
	for kind in BattleState.ATTACK_UNIT_KINDS:
		if _activate_attack_ability_of_kind(kind, false):
			return
	hud.show_message("Нет готовых способностей воинов", "error", 1.8)


func _activate_attack_ability_of_kind(kind: String, announce_errors: bool) -> bool:
	## Кнопка способности и Q не ждут клика по воину: выбираем выбранного
	## готового воина нужного типа, иначе первого готового. Для LAN-клиента
	## сразу отправляем серверу команду с конкретным unit_id.
	var info: Dictionary = battle.attack_ability_type_info(kind)
	if str(info.get("ability_id", "")) == "":
		if announce_errors:
			hud.show_message("У этого воина нет способности", "error", 1.8)
		return false
	if not bool(info.get("unlocked", true)):
		if announce_errors:
			hud.show_message(
				"Способность откроется на %d уровне Пивоварни" % int(info.get("unlock_brewery_level", 2)),
				"error", 1.8
			)
		return false
	if int(info.get("alive", 0)) <= 0:
		if announce_errors:
			hud.show_message("Нет живых воинов этого типа", "error", 1.8)
		return false
	if not bool(info.get("ready", false)):
		if announce_errors:
			hud.show_message("Способность перезаряжается", "error", 1.8)
		return false
	var ability_label := AbilityTexts.label(battle.balance, kind)
	var candidates := _ready_attack_ability_units(kind)
	if candidates.is_empty():
		if announce_errors:
			hud.show_message("Воин оглушён и не может применить способность", "error", 1.8)
		return false
	var unit_id := candidates[0]
	if NetService.is_client_match():
		NetService.client_send_command({"type": "attack_ability", "unit_id": unit_id})
		hud.show_message("Способность: %s" % ability_label, "success", 1.6)
		_refresh_attack_ability_ui()
		_refresh_hover()
		return true
	var last_message := ""
	for candidate_id in candidates:
		var result := battle.activate_attack_ability(candidate_id)
		if bool(result["ok"]):
			hud.show_message("Способность: %s" % ability_label, "success", 1.6)
			_refresh_attack_ability_ui()
			_refresh_hover()
			return true
		last_message = str(result.get("message", "Способность недоступна"))
	if announce_errors and last_message != "":
		hud.show_message(last_message, "error")
	_refresh_attack_ability_ui()
	_refresh_hover()
	return false


func _ready_attack_ability_units(kind: String) -> Array[int]:
	## Сначала выбранные воины (удобно для отряда из нескольких одинаковых),
	## затем остальные живые и не оглушённые бойцы этого типа.
	var result: Array[int] = []
	for unit_id in _selected:
		if result.has(unit_id):
			continue
		if _unit_can_use_attack_ability(unit_id, kind):
			result.append(unit_id)
	var all_ids: Array = battle.units.keys()
	all_ids.sort()
	for raw_id in all_ids:
		var unit_id := int(raw_id)
		if result.has(unit_id):
			continue
		if _unit_can_use_attack_ability(unit_id, kind):
			result.append(unit_id)
	return result


func _unit_can_use_attack_ability(unit_id: int, kind: String) -> bool:
	var unit := battle.unit_by_id(unit_id)
	if unit.is_empty() or not bool(unit["alive"]) or str(unit["kind"]) != kind:
		return false
	if int(unit.get("stun_ticks", 0)) > 0:
		return false
	return battle.unit_ability_ready(unit_id)


func _on_defense_ability_requested(defense_id: int) -> void:
	if battle == null or _finished:
		return
	if match_state != null and not _player_can_defend(false):
		return
	var building := battle.building_by_id(defense_id)
	if building.is_empty():
		return
	var kind := str(building["kind"])
	var ability_label := AbilityTexts.label(battle.balance, "", kind)
	if NetService.is_client_match():
		NetService.client_send_command({"type": "defense_ability", "defense_id": defense_id})
		return
	var result := battle.activate_defense_ability(defense_id)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Способность недоступна")), "error", 1.8)
		_refresh_defense_ui()
		return
	hud.show_message("Способность: %s" % ability_label, "success", 1.6)
	_refresh_defense_ui()
	_refresh_hover()


func _order_attack_on(target_id: int) -> void:
	if NetService.is_client_match():
		if _selected.is_empty():
			hud.show_message("Сначала выберите воинов", "error")
			return
		NetService.client_send_command({
			"type": "order_attack", "units": _selected.duplicate(), "target_id": target_id,
		})
		return
	var result := battle.order_attack(_selected, target_id)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Приказ невозможен")), "error")
		return
	var target := battle.building_by_id(target_id)
	var target_name := BuildingRules.display_name(battle.balance, str(target["kind"]), int(target["level"]))
	hud.show_message("Приказ: атаковать — %s" % target_name, "info", 1.6)


func _order_move_to_cell(cell: Vector2i) -> void:
	if _selected.is_empty():
		return
	if match_state != null and not _player_can_attack():
		return
	if NetService.is_client_match():
		NetService.client_send_command({
			"type": "order_move", "units": _selected.duplicate(), "cell": [cell.x, cell.y],
		})
		return
	var result := battle.order_move(_selected, cell)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Приказ невозможен")), "error")
		return
	hud.show_message("Приказ: идти в клетку (%d; %d)" % [cell.x, cell.y], "info", 1.6)


func _on_camera_secondary_clicked(screen_position: Vector2) -> void:
	if battle == null or _finished or _pointer_over_ui(screen_position):
		return
	_clear_selection()
	_set_deploy_kind("")


func _on_deploy_type_selected(kind: String) -> void:
	if _finished:
		return
	if match_state != null and not _player_can_attack():
		hud.show_message("Высадка доступна только в фазе боя за атакующую сторону", "error", 1.8)
		return
	if kind == BattleState.ATTACK_HERO_KIND and (battle == null or not battle.attacker_artem_pending()):
		hud.show_message("Артём уже высажен или недоступен: нужен Алтарь Артёма", "error", 2.0)
		return
	if _deploy_kind == kind:
		_set_deploy_kind("")
	else:
		_clear_defense_selection()
		_set_deploy_kind(kind)
		if _deploy_kind != "":
			var fighter_name := str(battle.balance["fighters"][kind].get("label", kind))
			hud.show_message("%s: кликните зелёную клетку не ближе 4 клеток к зданиям и стенам" % fighter_name, "info", 2.0)


func _set_deploy_kind(kind: String) -> void:
	_deploy_kind = kind
	hud.set_deploy_type(kind)
	if kind == "":
		markers.clear_deploy()


func _try_deploy(cell: Vector2i) -> void:
	if _deploy_kind == "":
		return
	if match_state != null and not _player_can_attack():
		return
	if cell == GridMath.INVALID_CELL:
		hud.show_message("Кликните по клетке на карте", "error")
		return
	if NetService.is_client_match():
		NetService.client_send_command({
			"type": "deploy", "kind": _deploy_kind, "cell": [cell.x, cell.y],
		})
		return
	var check := battle.can_deploy(_deploy_kind, cell)
	if not bool(check["ok"]):
		hud.show_message(str(check.get("message", "Здесь нельзя высадить воина")), "error")
		return
	var deploying_hero := _deploy_kind == BattleState.ATTACK_HERO_KIND
	var army_village: VillageState = null
	if not deploying_hero:
		army_village = (
			match_state.attacker_village if match_state != null else VillageService.state
		)
	if not deploying_hero and (army_village == null or int(army_village.army.get(_deploy_kind, 0)) <= 0):
		hud.show_message("В деревне не осталось воинов этого типа", "error")
		return
	var result: Dictionary
	if match_state != null:
		# Матч: единый метод сам расходует воина из армии атакующей стороны.
		result = match_state.deploy_attacker_unit(_deploy_kind, cell)
	else:
		result = battle.deploy_unit(_deploy_kind, cell)
		if bool(result["ok"]) and not deploying_hero:
			# Тренировка: высадка расходует воина из постоянной армии.
			army_village.consume_army_unit(_deploy_kind)
	if not bool(result["ok"]):
		hud.show_message(str(result.get("message", "Высадка не удалась")), "error")
		return
	var kind := _deploy_kind
	var fighter_name := str(battle.balance["fighters"][kind].get("label", kind))
	hud.refresh_reserve(battle)
	hud.show_message("Высажен: %s" % fighter_name, "success", 1.6)
	if deploying_hero or int(battle.reserve.get(kind, 0)) <= 0:
		_set_deploy_kind("")
	else:
		_refresh_hover()


# ----------------------------------------------------------------------------
# Выход в деревню
# ----------------------------------------------------------------------------

func _exit_to_village() -> void:
	if match_state != null:
		# Из матча выходят только через итоговый экран (кнопка в MatchHud).
		return
	BattleService.clear()
	get_tree().change_scene_to_file("res://scenes/main/main.tscn")
