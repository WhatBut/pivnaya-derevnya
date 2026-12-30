class_name LayoutManager
extends RefCounted
## Модель редактора планировки деревни. Все изменения идут в копии
## VillageState; исходная деревня не меняется до успешного сохранения.
## Снятые постройки и стены лежат в палитре с прежними id, уровнем и
## накоплениями. Ресурсы и лимиты в этом режиме не расходуются.

var balance: Dictionary = {}
var original_state: VillageState = null
var draft: VillageState = null
var active := false
var erase_enabled := false
var walls_visible := true
var scout_view := false
var photo_mode := false
var move_all_active := false
var move_all_anchor_id := -1
var pickup_id := -1
var place_key := ""
var inventory: Array[Dictionary] = []


func begin(original: VillageState) -> bool:
	if original == null:
		return false
	balance = original.balance
	original_state = original
	draft = VillageState.from_dict(balance, original.to_dict())
	if draft == null:
		original_state = null
		return false
	inventory.clear()
	active = true
	erase_enabled = false
	walls_visible = true
	scout_view = false
	photo_mode = false
	move_all_active = false
	move_all_anchor_id = -1
	pickup_id = -1
	place_key = ""
	return true


func finish() -> void:
	active = false
	original_state = null
	draft = null
	inventory.clear()
	erase_enabled = false
	walls_visible = true
	scout_view = false
	photo_mode = false
	move_all_active = false
	move_all_anchor_id = -1
	pickup_id = -1
	place_key = ""


func inventory_count() -> int:
	return inventory.size()


func placed_count() -> int:
	return 0 if draft == null else draft.buildings.size()


func inventory_key(building: Dictionary) -> String:
	return "%s@%d" % [str(building.get("kind", "")), int(building.get("level", 1))]


func inventory_groups() -> Array[Dictionary]:
	## Сводка палитры: одна кнопка на вид и уровень, count — сколько снято.
	var grouped := {}
	var order: Array[String] = []
	for building in inventory:
		var key := inventory_key(building)
		if not grouped.has(key):
			grouped[key] = {
				"key": key,
				"kind": str(building["kind"]),
				"level": int(building["level"]),
				"label": BuildingRules.display_name(balance, str(building["kind"]), int(building["level"])),
				"count": 0,
			}
			order.append(key)
		grouped[key]["count"] = int(grouped[key]["count"]) + 1
	var result: Array[Dictionary] = []
	for key in order:
		result.append(grouped[key])
	return result


func toggle_erase() -> bool:
	erase_enabled = not erase_enabled
	if erase_enabled:
		pickup_id = -1
		place_key = ""
		move_all_active = false
		move_all_anchor_id = -1
		scout_view = false
	return erase_enabled


func toggle_walls() -> bool:
	walls_visible = not walls_visible
	return walls_visible


func toggle_scout() -> bool:
	scout_view = not scout_view
	if scout_view:
		# Разведка всегда начинается с полного вида стен и защиты, даже если
		# перед этим игрок скрыл стены для удобства перестановки.
		walls_visible = true
		pickup_id = -1
		place_key = ""
		move_all_active = false
		move_all_anchor_id = -1
		erase_enabled = false
	return scout_view


func clear_photo() -> void:
	photo_mode = false


func remove_at(cell: Vector2i) -> Dictionary:
	if draft == null:
		return _fail("inactive", "Редактор планировки не открыт")
	var building := draft.building_at(cell)
	if building.is_empty():
		return _fail("empty", "В этой клетке нет постройки")
	var removed := draft.layout_remove_building(int(building["id"]))
	if not bool(removed["ok"]):
		return removed
	var snapshot: Dictionary = (removed.get("building", {}) as Dictionary).duplicate(true)
	inventory.append(snapshot)
	pickup_id = -1
	return _ok({"building": snapshot, "remaining": inventory.size()})


func remove_all() -> Dictionary:
	if draft == null:
		return _fail("inactive", "Редактор планировки не открыт")
	var removed_count := 0
	while not draft.buildings.is_empty():
		var building_id := int(draft.buildings[0]["id"])
		var removed := draft.layout_remove_building(building_id)
		if not bool(removed["ok"]):
			break
		inventory.append((removed.get("building", {}) as Dictionary).duplicate(true))
		removed_count += 1
	pickup_id = -1
	place_key = ""
	move_all_active = false
	move_all_anchor_id = -1
	erase_enabled = false
	return _ok({"count": removed_count, "inventory": inventory.size()})


func pickup_at(cell: Vector2i) -> Dictionary:
	if draft == null:
		return _fail("inactive", "Редактор планировки не открыт")
	var building := draft.building_at(cell)
	if building.is_empty():
		return _fail("empty", "Кликните по постройке, которую нужно перенести")
	pickup_id = int(building["id"])
	place_key = ""
	move_all_active = false
	move_all_anchor_id = -1
	erase_enabled = false
	return _ok({"id": pickup_id, "kind": str(building["kind"])})


func cancel_pickup() -> void:
	pickup_id = -1


func place_pickup(cell: Vector2i) -> Dictionary:
	if pickup_id == -1 or draft == null:
		return _fail("nothing", "Нет переносимой постройки")
	var building := draft.building_by_id(pickup_id)
	if building.is_empty():
		pickup_id = -1
		return _fail("missing", "Переносимая постройка исчезла")
	var origin := draft.cursor_origin(str(building["kind"]), cell)
	var result := draft.move_building(pickup_id, origin)
	if bool(result["ok"]):
		pickup_id = -1
	return result


func pick_inventory(building_key: String) -> Dictionary:
	if building_key == "":
		place_key = ""
		return _ok({"key": "", "count": 0})
	var count := 0
	for building in inventory:
		if inventory_key(building) == building_key:
			count += 1
	if count == 0:
		place_key = ""
		return _fail("empty", "В палитре больше нет таких построек")
	place_key = building_key
	pickup_id = -1
	move_all_active = false
	move_all_anchor_id = -1
	erase_enabled = false
	return _ok({"key": place_key, "count": count})


func place_inventory(cell: Vector2i) -> Dictionary:
	if place_key == "" or draft == null:
		return _fail("nothing", "Сначала выберите постройку в палитре")
	var index := -1
	for cursor in range(inventory.size()):
		if inventory_key(inventory[cursor]) == place_key:
			index = cursor
			break
	if index == -1:
		place_key = ""
		return _fail("empty", "В палитре больше нет таких построек")
	var building := inventory[index]
	var origin := draft.cursor_origin(str(building["kind"]), cell)
	var result := draft.layout_place_building(building, origin)
	if not bool(result["ok"]):
		return result
	inventory.remove_at(index)
	var remaining := 0
	for other in inventory:
		if inventory_key(other) == place_key:
			remaining += 1
	if remaining == 0:
		place_key = ""
	return _ok({
		"building": result["building"], "inventory_left": remaining, "place_key": place_key,
	})


func begin_move_all() -> Dictionary:
	if draft == null:
		return _fail("inactive", "Редактор планировки не открыт")
	if draft.buildings.is_empty():
		return _fail("empty", "На поле нет построек для переноса")
	move_all_active = true
	move_all_anchor_id = -1
	pickup_id = -1
	place_key = ""
	erase_enabled = false
	return _ok({"stage": "anchor"})


func move_all_click(cell: Vector2i) -> Dictionary:
	if not move_all_active or draft == null:
		return _fail("inactive", "Режим переноса всей базы не включён")
	if move_all_anchor_id == -1:
		var anchor := draft.building_at(cell)
		if anchor.is_empty():
			return _fail("no_anchor", "Кликните по постройке, которую нужно перенести вместе со всей базой")
		move_all_anchor_id = int(anchor["id"])
		return _ok({"stage": "anchor", "anchor_id": move_all_anchor_id, "kind": str(anchor["kind"])})
	var anchor_building := draft.building_by_id(move_all_anchor_id)
	if anchor_building.is_empty():
		move_all_active = false
		move_all_anchor_id = -1
		return _fail("missing", "Опорная постройка исчезла")
	var old_origin: Vector2i = anchor_building["origin"]
	var new_origin := draft.cursor_origin(str(anchor_building["kind"]), cell)
	var result := draft.layout_translate_all(new_origin - old_origin)
	if bool(result["ok"]):
		move_all_active = false
		move_all_anchor_id = -1
		result["stage"] = "moved"
		result["anchor_id"] = int(anchor_building["id"])
	return result


func cancel_current_action() -> bool:
	if photo_mode:
		photo_mode = false
		return true
	if move_all_active:
		move_all_active = false
		move_all_anchor_id = -1
		return true
	if pickup_id != -1:
		pickup_id = -1
		return true
	if place_key != "":
		place_key = ""
		return true
	if scout_view:
		scout_view = false
		return true
	if erase_enabled:
		erase_enabled = false
		return true
	return false


func validate_save() -> Dictionary:
	if draft == null or not active:
		return _fail("inactive", "Редактор планировки не открыт")
	if not inventory.is_empty():
		return _fail("unplaced", "Осталось разместить построек: %d" % inventory.size())
	if move_all_active:
		return _fail("move_in_progress", "Завершите перенос всей базы или отмените его")
	if pickup_id != -1:
		return _fail("pickup_in_progress", "Поставьте переносимую постройку или отмените перенос")
	if place_key != "":
		return _fail("place_in_progress", "Поставьте выбранную постройку или отмените выбор")
	if draft.buildings.is_empty():
		return _fail("empty", "Пустой layout нельзя сохранить")
	return _ok({"buildings": draft.buildings.size()})


func _ok(extra: Dictionary = {}) -> Dictionary:
	var result := {"ok": true, "reason": "ok", "message": ""}
	result.merge(extra, true)
	return result


func _fail(reason_code: String, message: String) -> Dictionary:
	return {"ok": false, "reason": reason_code, "message": message}
