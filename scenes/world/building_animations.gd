extends RefCounted
## Каталог анимаций зданий. Кадры отрендерены из финальных lighting-сцен
## Blender той же камерой, что и статичные спрайты: растр 512 × 512, якорь
## (256, 342), логический масштаб 0,5. Лист — сетка «кадры × направления
## поворота»: у обычных зданий одна строка, у пушки 16 строк (башня).
## Ключи совпадают с ключами статичных спрайтов (brewery_lvl1, …).

const MANIFEST_PATH := "res://assets/building_anims/building_animations_manifest.json"
const DESIGN_SIZE := Vector2(256.0, 256.0)

static var _manifest: Dictionary = {}
static var _textures: Dictionary = {}


static func _load_manifest() -> Dictionary:
	if not _manifest.is_empty():
		return _manifest
	if not FileAccess.file_exists(MANIFEST_PATH):
		push_error("Не найден каталог анимаций зданий: %s" % MANIFEST_PATH)
		return {}
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_error("Не удалось открыть каталог анимаций зданий")
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Повреждён каталог анимаций зданий")
		return {}
	_manifest = parsed as Dictionary
	return _manifest


static func manifest() -> Dictionary:
	return _load_manifest()


static func asset(sprite_key: String) -> Dictionary:
	return (_load_manifest().get("assets", {}) as Dictionary).get(sprite_key, {}) as Dictionary


static func has_asset(sprite_key: String) -> bool:
	return not asset(sprite_key).is_empty()


static func state(sprite_key: String, state_name: String) -> Dictionary:
	return (asset(sprite_key).get("states", {}) as Dictionary).get(state_name, {}) as Dictionary


static func has_state(sprite_key: String, state_name: String) -> bool:
	return not state(sprite_key, state_name).is_empty()


static func sheet_path(sprite_key: String, state_name: String) -> String:
	return str(state(sprite_key, state_name).get("sheet", ""))


static func texture(sprite_key: String, state_name: String) -> Texture2D:
	var path := sheet_path(sprite_key, state_name)
	if path.is_empty():
		return null
	if not _textures.has(path):
		_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _textures[path] as Texture2D


static func frame_count(sprite_key: String, state_name: String) -> int:
	return maxi(1, int(state(sprite_key, state_name).get("frames", 1)))


static func yaw_count(sprite_key: String, state_name: String) -> int:
	return maxi(1, int(state(sprite_key, state_name).get("yaws", 1)))


static func fps(sprite_key: String, state_name: String) -> float:
	return float(state(sprite_key, state_name).get("fps", 8.0))


static func frame_size_px() -> Vector2:
	var camera: Dictionary = _load_manifest().get("camera", {}) as Dictionary
	var size: Array = camera.get("frame_size_px", [512, 512]) as Array
	return Vector2(float(size[0]), float(size[1]))


static func anchor_px() -> Vector2:
	var camera: Dictionary = _load_manifest().get("camera", {}) as Dictionary
	var anchor: Array = camera.get("frame_anchor_px", [256, 342]) as Array
	return Vector2(float(anchor[0]), float(anchor[1]))


static func display_scale() -> float:
	return DESIGN_SIZE.x / maxf(1.0, frame_size_px().x)


static func clear_cache() -> void:
	_manifest = {}
	_textures = {}
