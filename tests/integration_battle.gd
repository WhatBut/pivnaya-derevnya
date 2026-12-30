extends Node
## Обёртка интеграционного теста боя. Сам раннер добавляется прямо в root и
## поэтому переживает смену сцен (деревня → бой → деревня).
## Запуск:
##   godot --headless --path . --quit-after 9000 res://tests/integration_battle.tscn

const RUNNER_SCRIPT: Script = preload("res://tests/battle_scene_runner.gd")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
	var runner = RUNNER_SCRIPT.new()
	runner.name = "BattleSceneTestRunner"
	get_tree().root.add_child.call_deferred(runner)
