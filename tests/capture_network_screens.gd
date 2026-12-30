extends Node
## Документационный кадр этапа 9: окно сетевой игры по локальной сети в деревне
## (хозяин уже создал игру и ждёт гостя). Использует временный файл сохранения
## и временный UDP-порт; после снимка сервер закрывается.
## Запуск: godot --path . res://tests/capture_network_screens.tscn

const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const REFERENCE_SCRIPT: Script = preload("res://bot/reference_village.gd")
const SAVE_PATH := "res://tests/.tmp/capture_stage9.json"
const SHOT_DIR := "res://docs/screenshots/"
const CAPTURE_PORT := 24691

var main: Node = null


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var reference: VillageState = REFERENCE_SCRIPT.build(GameData.balance)
	VillageService.state = reference
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(6)
	main.set_process(false)
	main.hud._network_button.pressed.emit()
	await _frames(2)
	main.hud._network_port_edit.text = str(CAPTURE_PORT)
	await _frames(1)
	main.hud._network_host_button.pressed.emit()
	await _frames(3)
	main.hud.update_network_state(NetService.get_lobby_view())
	await _frames(2)
	_hide_message()
	await _frames(3)
	print("CAPTURE: сетевая панель — роль %s, состояние %s, порт %s" % [
		NetService.role, NetService.state, str(CAPTURE_PORT),
	])
	await _save("stage9_network.png")
	NetService.leave_session()
	main.queue_free()
	main = null
	await _frames(2)
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	get_tree().quit(0)


func _hide_message() -> void:
	if main != null:
		main.hud._message_serial += 1
		main.hud._message_panel.visible = false


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _save(file_name: String) -> void:
	await _frames(2)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(SHOT_DIR + file_name)
	var error := image.save_png(path)
	print("СНИМОК %s — %dx%d, save_png=%d" % [path, image.get_width(), image.get_height(), error])
