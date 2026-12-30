extends Node
## Обёртка интеграционного теста бота этапа 7. Раннер живёт в root и переживает
## смены сцен «деревня → бой (раунд 1) → бой (раунд 2) → деревня».

const RUNNER_SCRIPT: Script = preload("res://tests/bot_scene_runner.gd")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
	var runner = RUNNER_SCRIPT.new()
	runner.name = "BotSceneTestRunner"
	get_tree().root.add_child.call_deferred(runner)
