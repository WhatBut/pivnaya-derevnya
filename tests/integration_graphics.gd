extends Node
## Обёртка интеграционного теста графики и звука этапа 8. Раннер добавляется
## прямо в root, чтобы переживать пересоздание сцен деревни и боя.
## Запуск:
##   godot --headless --path . --quit-after 6000 res://tests/integration_graphics.tscn

const RUNNER_SCRIPT: Script = preload("res://tests/graphics_scene_runner.gd")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
	var runner = RUNNER_SCRIPT.new()
	runner.name = "GraphicsSceneTestRunner"
	get_tree().root.add_child.call_deferred(runner)
