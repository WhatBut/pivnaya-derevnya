extends Node
## Генерирует миниатюры построек для карточек каталога из того же BuildingView
## с 3D-спрайтами, что и на карте. Запуск в обычном (не headless) Godot:
##   godot --path . res://tools/generate_building_previews.tscn

const VIEW_SCRIPT: Script = preload("res://scenes/world/building_view.gd")
const KINDS: Array[String] = [
	"melnik_well", "badlight_well", "melnik_storage", "badlight_storage",
	"bar", "cannon", "crane", "altar", "wall",
]
const VIEWPORT_SIZE := Vector2i(300, 250)
const OUTPUT_DIR := "res://assets/previews/"

var _balance: Dictionary


func _ready() -> void:
	_balance = Balance.load_file()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	for kind in KINDS:
		await _render_kind(kind)
	get_tree().quit(0)


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _render_kind(kind: String) -> void:
	var viewport := SubViewport.new()
	viewport.size = VIEWPORT_SIZE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.disable_3d = true
	add_child(viewport)
	var view = VIEW_SCRIPT.new()
	var dummy := {"id": 1, "kind": kind, "origin": Vector2i(10, 10), "level": 1, "stored": 0.0}
	view.setup(_balance, dummy, Vector2i(40, 40), Vector2i(64, 32))
	view.set("draw_shadow", false)
	view.call("set_show_label", false)
	view.position = Vector2(150.0, 200.0)
	viewport.add_child(view)
	await _frames(3)
	var world_bounds: Rect2 = view.call("get_art_bounds_world")
	var local_bounds := Rect2(world_bounds.position - view.position, world_bounds.size)
	var fit_scale := minf(
		float(VIEWPORT_SIZE.x - 26) / local_bounds.size.x,
		float(VIEWPORT_SIZE.y - 20) / local_bounds.size.y
	)
	fit_scale = clampf(fit_scale, 0.35, 1.65)
	view.scale = Vector2(fit_scale, fit_scale)
	view.position = Vector2(VIEWPORT_SIZE) * 0.5 - local_bounds.get_center() * fit_scale
	await _frames(3)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUTPUT_DIR + kind + ".png")
	var error := image.save_png(path)
	print("ПРЕВЬЮ %s — %dx%d, масштаб %.2f, save_png=%d" % [kind, image.get_width(), image.get_height(), fit_scale, error])
	viewport.queue_free()
	await _frames(1)
