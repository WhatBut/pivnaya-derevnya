extends Node2D
## Дальний план деревни: фермерская округа вокруг игрового поля.
## Один запечённый изометрический кадр из Blender (все четыре этапа
## блокинг → инстансы → PBR → свет) лежит под игровым полем и закрывает
## чёрные пустоты при отдалении и круговом обзоре камеры.
##
## Радиус кадра в плоских клетках равен 200: изображение занимает мировой
## прямоугольник 12 800 × 6 400 px, а его центральный ромб соответствует
## плоскому ромбу |x| + |y| ≤ 200. Координаты игрового поля и всех объектов
## остаются прежними — фон только рисуется.

const TEXTURE_PATH := "res://assets/field/field_backdrop.png"
const FIELD_RADIUS := 200.0
## Размеры клетки в мировых пикселях; совпадают с data/balance.json.
const CELL_WORLD := Vector2(64.0, 32.0)

var texture: Texture2D = null
var world_bounds := Rect2()
var field_radius := FIELD_RADIUS


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture = load(TEXTURE_PATH) as Texture2D
	if texture == null:
		push_error("Не найден фон поля: %s" % TEXTURE_PATH)
	_update_bounds()


func configure(_grid: Vector2i, _tile: Vector2i, _village: Vector2i) -> void:
	_update_bounds()
	queue_redraw()


func _update_bounds() -> void:
	# 1 плоская клетка = 64 px по горизонтали в изометрии 2:1. Ромб радиуса R
	# занимает по X диапазон ±32R, по Y — ±16R.
	var half := Vector2(FIELD_RADIUS * 32.0, FIELD_RADIUS * 16.0)
	world_bounds = Rect2(-half, half * 2.0)


func _draw() -> void:
	if texture == null:
		return
	draw_texture_rect(texture, world_bounds, false)
