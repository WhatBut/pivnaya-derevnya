extends Node
## Обёртка интеграционного теста способностей и Артёма (этап 5). Раннер живёт
## в root и переживает смену сцен «деревня → бой → деревня».

const RUNNER_SCRIPT: Script = preload("res://tests/abilities_scene_runner.gd")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
	var runner = RUNNER_SCRIPT.new()
	runner.name = "AbilitiesSceneTestRunner"
	get_tree().root.add_child.call_deferred(runner)
