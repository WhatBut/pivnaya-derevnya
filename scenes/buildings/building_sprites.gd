extends RefCounted
## Каталог 3D-спрайтов построек. Соответствие «вид + уровень → текстура»
## хранится в assets/buildings/sprites_manifest.json вместе с якорем и
## верхней границей рисунка. Одна текстура может использоваться несколькими
## уровнями (например, хранилище растёт тремя визуальными ступенями).

const MANIFEST_PATH := "res://assets/buildings/sprites_manifest.json"
## Логическая вёрстка спрайтов всегда считается в растре 256 x 256:
## якорь (128, 171), смещение центра текстуры (0, -43), art_top_px в тех же
## пикселях. Игровые текстуры могут быть крупнее (сейчас 512 x 512) — они
## масштабируются этим коэффициентом, чтобы здание занимало прежнее место.
const DESIGN_SIZE := Vector2(256.0, 256.0)
const DESIGN_ANCHOR := Vector2(128.0, 171.0)
const DESIGN_OFFSET_Y := -43.0

static var _cached_manifest: Dictionary = {}
static var _cached_textures: Dictionary = {}


static func _load_manifest() -> Dictionary:
	if not _cached_manifest.is_empty():
		return _cached_manifest
	if not FileAccess.file_exists(MANIFEST_PATH):
		push_error("Не найден каталог спрайтов: %s" % MANIFEST_PATH)
		return {}
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_error("Не удалось открыть каталог спрайтов: %s" % MANIFEST_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Повреждён каталог спрайтов: %s" % MANIFEST_PATH)
		return {}
	_cached_manifest = parsed as Dictionary
	return _cached_manifest


static func resolve_key(kind: String, level: int) -> String:
	var manifest := _load_manifest()
	var kinds: Dictionary = manifest.get("kinds", {}) as Dictionary
	if not kinds.has(kind):
		return ""
	var levels: Dictionary = kinds[kind] as Dictionary
	if levels.is_empty():
		return ""
	var wanted := str(level)
	if levels.has(wanted):
		return str(levels[wanted])
	var sorted_keys: Array = levels.keys()
	sorted_keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) < int(b))
	var chosen := str(sorted_keys[0])
	for key in sorted_keys:
		if int(key) <= level:
			chosen = str(key)
	return str(levels[chosen])


static func entry(kind: String, level: int) -> Dictionary:
	var key := resolve_key(kind, level)
	if key.is_empty():
		return {}
	var manifest := _load_manifest()
	var sprites: Dictionary = manifest.get("sprites", {}) as Dictionary
	return sprites.get(key, {}) as Dictionary


static func texture(kind: String, level: int) -> Texture2D:
	var item := entry(kind, level)
	if item.is_empty():
		return null
	var path := str(item.get("texture", ""))
	if path.is_empty():
		return null
	if not _cached_textures.has(path):
		_cached_textures[path] = load(path)
	return _cached_textures[path] as Texture2D


static func art_top_px(kind: String, level: int) -> float:
	return float(entry(kind, level).get("art_top_px", 0.0))


static func anchor_px() -> Vector2:
	var manifest := _load_manifest()
	var camera: Dictionary = manifest.get("camera", {}) as Dictionary
	var anchor: Array = camera.get("base_anchor_px", [256, 342]) as Array
	return Vector2(float(anchor[0]), float(anchor[1]))


static func texture_size_px() -> Vector2:
	var manifest := _load_manifest()
	var camera: Dictionary = manifest.get("camera", {}) as Dictionary
	var size: Array = camera.get("texture_size_px", [512, 512]) as Array
	return Vector2(float(size[0]), float(size[1]))


static func display_scale() -> float:
	## Во сколько раз игровая текстура больше логического растра 256 x 256.
	## Для Sprite2D это scale, для вычисления верхней точки силуэта — делитель.
	var actual := texture_size_px()
	return DESIGN_SIZE.x / maxf(1.0, actual.x)


static func world_art_top_px(kind: String, level: int) -> float:
	## Верх силуэта в мировых пикселях (логический растр 256 x 256) — его
	## используют подписи, HP и перекрытие бойцов.
	return art_top_px(kind, level) * display_scale()


static func has_kind(kind: String) -> bool:
	var manifest := _load_manifest()
	return (manifest.get("kinds", {}) as Dictionary).has(kind)
