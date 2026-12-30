extends Node2D
## Слой построек с Y-сортировкой: дочерние BuildingView сортируются по нижней
## точке основания, поэтому ближние постройки перекрывают дальние.

const VIEW_SCRIPT: Script = preload("res://scenes/world/building_view.gd")
const WALL_CONNECTIONS := preload("res://scenes/world/wall_connections.gd")

var _views: Dictionary = {}
var _balance: Dictionary = {}
var _grid_size := Vector2i.ZERO
var _tile_size := Vector2i.ZERO
var _hovered_id := -1
var _selected_id := -1
var _hidden_ids: Dictionary = {}
var _view_zoom := 0.62


func configure(balance_data: Dictionary, grid: Vector2i, tile: Vector2i) -> void:
	_balance = balance_data
	_grid_size = grid
	_tile_size = tile


func sync(state: VillageState) -> void:
	_balance = state.balance
	_grid_size = state.grid_size
	_tile_size = state.tile_size
	var seen: Dictionary = {}
	for building in state.buildings:
		var id := int(building["id"])
		seen[id] = true
		var view: Node2D = _views.get(id)
		if view == null:
			view = VIEW_SCRIPT.new()
			view.name = "Building_%d" % id
			_views[id] = view
			add_child(view)
		view.call("setup", _balance, building, _grid_size, _tile_size)
		view.call("set_view_zoom", _view_zoom)
	for id in _views.keys():
		if not seen.has(id):
			var stale: Node = _views[id]
			_views.erase(id)
			stale.queue_free()
			if _hovered_id == id:
				_hovered_id = -1
			if _selected_id == id:
				_selected_id = -1
	_sync_wall_connections(state)
	_refresh_states()


func _sync_wall_connections(state: VillageState) -> void:
	## Соседи и узлы считаются по всей деревне, поэтому после сноса/переноса
	## стены соседние виды получают новую маску, новый прямой пролёт или новую
	## ответственную тумбу (см. wall_connections.gd).
	var walls: Dictionary = {}
	for building in state.buildings:
		if str(building["kind"]) == "wall":
			walls[building["origin"]] = int(building["id"])
	var connection: Dictionary = WALL_CONNECTIONS.build(walls)
	var masks: Dictionary = connection["masks"]
	var posts: Dictionary = connection["posts"]
	for cell in walls.keys():
		var view: Node2D = _views.get(int(walls[cell]))
		if view != null:
			view.call("set_wall_mask", int(masks[cell]), bool(posts[cell]))


func view_for(building_id: int) -> Node2D:
	return _views.get(building_id)


func get_view_count() -> int:
	return _views.size()


func set_hovered(building_id: int) -> void:
	if _hovered_id == building_id:
		return
	if _hovered_id != -1 and _views.has(_hovered_id):
		(_views[_hovered_id] as Node2D).call("set_hovered", false)
	_hovered_id = building_id
	if _hovered_id != -1 and _views.has(_hovered_id):
		(_views[_hovered_id] as Node2D).call("set_hovered", true)


func set_selected(building_id: int) -> void:
	if _selected_id == building_id:
		return
	if _selected_id != -1 and _views.has(_selected_id):
		(_views[_selected_id] as Node2D).call("set_selected", false)
	_selected_id = building_id
	if _selected_id != -1 and _views.has(_selected_id):
		(_views[_selected_id] as Node2D).call("set_selected", true)


func set_hidden(building_id: int, hidden: bool) -> void:
	if hidden:
		_hidden_ids[building_id] = true
	else:
		_hidden_ids.erase(building_id)
	if _views.has(building_id):
		(_views[building_id] as Node2D).visible = not hidden


func clear_hidden() -> void:
	## Возвращает видимость всех построек. Нужно при выходе из Layout Manager:
	## там временно скрываются стены, лишние постройки в разведке и переносимая.
	_hidden_ids.clear()
	_refresh_states()


func set_view_zoom(zoom_value: float) -> void:
	if is_equal_approx(zoom_value, _view_zoom):
		return
	_view_zoom = zoom_value
	for view in _views.values():
		(view as Node2D).call("set_view_zoom", _view_zoom)


func _process(_delta: float) -> void:
	# Подписи не должны налезать друг на друга или на чужие постройки.
	# Активная (наведённая/выбранная) подпись показывается всегда.
	if _views.is_empty():
		return
	_update_label_visibility()


func _label_priority(building_id: int) -> float:
	if building_id == _selected_id:
		return 10000.0
	if building_id == _hovered_id:
		return 9000.0
	if not _views.has(building_id):
		return 0.0
	var view: Node2D = _views[building_id]
	if str(view.get("kind")) == "wall":
		return 0.0
	var footprint_size: Vector2i = view.get("footprint")
	return 100.0 + float(footprint_size.x * footprint_size.y) + float(building_id) * 0.001


func _update_label_visibility() -> void:
	var ids: Array = _views.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return _label_priority(a) > _label_priority(b))
	var bounds: Dictionary = {}
	var rects: Dictionary = {}
	for building_id in ids:
		var view: Node2D = _views[building_id]
		if not view.visible:
			continue
		bounds[building_id] = view.call("get_art_bounds_world")
		rects[building_id] = view.call("get_label_rect_world")
	var accepted: Array[Rect2] = []
	for building_id in ids:
		var view: Node2D = _views[building_id]
		if not view.visible:
			view.call("set_show_label", false)
			continue
		var forced: bool = building_id == _selected_id or building_id == _hovered_id
		var kind := str(view.get("kind"))
		var visible_label := false
		var candidate: Rect2 = (rects[building_id] as Rect2).grow(3.0)
		if kind == "wall":
			visible_label = forced
		elif forced:
			visible_label = true
		elif candidate.size.x > 0.01:
			var collides := false
			for other_id in bounds.keys():
				if other_id == building_id:
					continue
				var other_bounds: Rect2 = bounds[other_id]
				if other_bounds.size.y > 0.01 and candidate.intersects(other_bounds):
					collides = true
					break
			if not collides:
				for used in accepted:
					if candidate.intersects(used):
						collides = true
						break
			visible_label = not collides
		else:
			# Подпись ещё не измерена (первый кадр) — показываем, как есть.
			visible_label = true
		view.call("set_show_label", visible_label)
		if visible_label and candidate.size.x > 0.01:
			accepted.append(candidate)


func _refresh_states() -> void:
	for id in _views.keys():
		var view: Node2D = _views[id]
		view.visible = not _hidden_ids.has(id)
		view.call("set_hovered", id == _hovered_id)
		view.call("set_selected", id == _selected_id)
