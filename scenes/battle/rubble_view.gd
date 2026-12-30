extends Node2D
## Обломки разрушенной постройки: 3D-спрайты, отрендеренные в Blender.
## На месте здания остаются земляная проплешина, янтарная пивная лужа с пеной,
## битый камень, черепица, доски, балки, бочка и низкий обломок стены.
## Спрайт выбирается по размеру следа (1x1 стена, 2x2, 3x3, 4x4) и по id
## постройки (два варианта), поэтому руины детерминированы и переживают
## перезапуск. Камера и якорь (128, 171 в логическом растре 256 x 256) те же,
## что у построек; текстуры 512 x 512 для чёткости при приближении.

const ANCHOR_PX := Vector2(128.0, 171.0)
const SPRITE_SIZE := Vector2(256.0, 256.0)
const RUBBLE_TEXTURES := {
	1: [preload("res://assets/decor/rubble_1_1.png"), preload("res://assets/decor/rubble_1_2.png")],
	2: [preload("res://assets/decor/rubble_2_1.png"), preload("res://assets/decor/rubble_2_2.png")],
	3: [preload("res://assets/decor/rubble_3_1.png"), preload("res://assets/decor/rubble_3_2.png")],
	4: [preload("res://assets/decor/rubble_4_1.png"), preload("res://assets/decor/rubble_4_2.png")],
}

var _width := 0.0
var _height := 0.0
var _seed := 1
var _wall := false
var _size_class := 1
var _variant := 0
var has_beer_puddle := true


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func setup(building: Dictionary, grid: Vector2i, tile: Vector2i) -> void:
	var origin: Vector2i = building["origin"]
	var size: Vector2i = building["size"]
	_width = float(size.x + size.y) * float(tile.x) * 0.5
	_height = float(size.x + size.y) * float(tile.y) * 0.5
	_seed = int(building["id"]) * 7919 + 17
	_wall = bool(building.get("is_wall", false))
	# Размерная ступень спрайта: 1x1 (стена), 2x2, 3x3, 4x4.
	_size_class = clampi(maxi(size.x, size.y), 1, 4)
	_variant = absi(int(building["id"])) % 2
	var bottom_cell := origin + size - Vector2i.ONE
	position = IsoMath.cell_to_world(bottom_cell, grid, tile) + Vector2(0.0, float(tile.y) * 0.5)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	queue_redraw()


func get_size_class() -> int:
	return _size_class


func get_variant() -> int:
	return _variant


func get_rubble_texture() -> Texture2D:
	var textures: Array = RUBBLE_TEXTURES[_size_class]
	return textures[_variant % textures.size()] as Texture2D


func _draw() -> void:
	## Руины рисуются с якорем в центре следа: RubbleView стоит в нижней точке
	## ромба, центр следа — на _height / 2 выше. Текстура 512 x 512 вписывается
	## в логический прямоугольник 256 x 256 и масштабируется автоматически.
	var center := Vector2(0.0, -_height * 0.5)
	var textures: Array = RUBBLE_TEXTURES[_size_class]
	var texture: Texture2D = textures[_variant % textures.size()]
	draw_texture_rect(texture, Rect2(center - ANCHOR_PX, SPRITE_SIZE), false)
