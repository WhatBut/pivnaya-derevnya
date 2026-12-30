extends Node
## Обёртка процесса-хозяина LAN-теста этапа 9. Раннер живёт в root и переживает
## смены сцен «деревня → бой → бой (раунд 2) → деревня».

const RUNNER_SCRIPT: Script = preload("res://tests/lan_host_runner.gd")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1280, 720)
		await get_tree().process_frame
	var runner = RUNNER_SCRIPT.new()
	runner.name = "LanHostRunner"
	get_tree().root.add_child.call_deferred(runner)
