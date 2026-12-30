extends RefCounted
## Каталог спрайт-листов воинов. Кадры отрендерены в Blender из 3D-моделей
## (4 этапа, как у построек) по четырём диагональным направлениям и собраны
## в горизонтальные ленты: одно состояние + одно направление = один PNG.
## Логическая вёрстка, как у построек: растр 256 x 256, якорь (128, 171).
## Кадры могут быть крупнее (сейчас 512 x 512), поэтому вид масштабирует их
## на display_scale(), сохраняя прежний размер воина в мире.

const MANIFEST_PATH := "res://assets/units/unit_sprites_manifest.json"
const DESIGN_SIZE := Vector2(256.0, 256.0)
const DESIGN_ANCHOR := Vector2(128.0, 171.0)
const STATES: Array[String] = ["idle", "walk", "attack", "ability", "death"]
const WARRIOR_KINDS: Array[String] = ["kirill", "egor", "lev", "artem"]

static var _manifest: Dictionary = {}
static var _textures: Dictionary = {}


static func _load_manifest() -> Dictionary:
	if not _manifest.is_empty():
		return _manifest
	if not FileAccess.file_exists(MANIFEST_PATH):
		push_error("Не найден каталог спрайтов воинов: %s" % MANIFEST_PATH)
		return {}
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_error("Не удалось открыть каталог спрайтов воинов")
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Повреждён каталог спрайтов воинов")
		return {}
	_manifest = parsed as Dictionary
	return _manifest


static func manifest() -> Dictionary:
	return _load_manifest()


static func warrior(kind: String) -> Dictionary:
	return (_load_manifest().get("warriors", {}) as Dictionary).get(kind, {}) as Dictionary


static func has_warrior(kind: String) -> bool:
	return not warrior(kind).is_empty()


static func state_frames(state: String) -> int:
	return int((_load_manifest().get("state_frames", {}) as Dictionary).get(state, 0))


static func frame_count(state: String) -> int:
	return maxi(1, state_frames(state))


static func frame_size_px() -> Vector2:
	var camera: Dictionary = _load_manifest().get("camera", {}) as Dictionary
	var size: Array = camera.get("frame_size_px", [512, 512]) as Array
	return Vector2(float(size[0]), float(size[1]))


static func anchor_px() -> Vector2:
	var camera: Dictionary = _load_manifest().get("camera", {}) as Dictionary
	var anchor: Array = camera.get("frame_anchor_px", [256, 342]) as Array
	return Vector2(float(anchor[0]), float(anchor[1]))


static func display_scale() -> float:
	## Во сколько раз кадр больше логического растра 256 x 256.
	return DESIGN_SIZE.x / maxf(1.0, frame_size_px().x)


static func sheet_path(kind: String, direction: int, state: String) -> String:
	var sheets: Dictionary = warrior(kind).get("sheets", {}) as Dictionary
	return str(sheets.get("d%d_%s" % [direction, state], ""))


static func texture(kind: String, direction: int, state: String) -> Texture2D:
	if not STATES.has(state):
		return null
	var path := sheet_path(kind, direction, state)
	if path.is_empty():
		return null
	if not _textures.has(path):
		_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _textures[path] as Texture2D


static func clear_cache() -> void:
	_manifest = {}
	_textures = {}


static func direction_for_facing(facing: Vector2) -> int:
	## Четыре диагональных вида. Модель в Blender смотрит в +X, камера — из
	## (+X, −Y): 0 — вниз-вправо, 1 — вниз-влево, 2 — вверх-влево, 3 — вверх-вправо.
	if absf(facing.x) >= absf(facing.y):
		return 0 if facing.x >= 0.0 else 2
	return 1 if facing.y >= 0.0 else 3


static func direction_label(direction: int) -> String:
	var directions: Array = _load_manifest().get("directions", []) as Array
	for entry in directions:
		if int((entry as Dictionary).get("index", -1)) == direction:
			return str((entry as Dictionary).get("label", ""))
	return ""
