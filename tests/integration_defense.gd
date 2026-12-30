extends Node
## Обёртка интеграционного теста защиты этапа 4. Раннер добавляется прямо в
## root и переживает смену сцен (деревня → бой → деревня).
## Запуск:
##   godot --headless --path . --quit-after 9000 res://tests/integration_defense.tscn

const RUNNER_SCRIPT: Script = preload("res://tests/defense_scene_runner.gd")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
	var runner = RUNNER_SCRIPT.new()
	runner.name = "DefenseSceneTestRunner"
	get_tree().root.add_child.call_deferred(runner)
