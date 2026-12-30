extends SceneTree
## Этап 9: запуск двух настоящих процессов Godot (хозяин и гость) на одном
## компьютере и проверка LAN-матча через 127.0.0.1. Это позволяет проверить
## сеть без второго компьютера.
## Запуск: godot --headless --path . -s res://tests/lan_launcher.gd

const HOST_SCENE := "res://tests/lan_host_check.tscn"
const CLIENT_SCENE := "res://tests/lan_client_check.tscn"
const HOST_RESULT := "res://tests/.tmp/lan_host_result.json"
const CLIENT_RESULT := "res://tests/.tmp/lan_client_result.json"
const HOST_READY := "res://tests/.tmp/lan_host_ready.flag"
const GUEST_ROUND1 := "res://tests/.tmp/lan_guest_round1.flag"
const GUEST_FINAL := "res://tests/.tmp/lan_guest_final.flag"
const HOST_SAVE := "res://tests/.tmp/lan_host_village.json"
const CLIENT_SAVE := "res://tests/.tmp/lan_client_village.json"
const START_TIMEOUT_MSEC := 20000
const RUN_TIMEOUT_MSEC := 95000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · LAN-матч в двух процессах (этап 9) ===")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/.tmp"))
	for path in [HOST_RESULT, CLIENT_RESULT, HOST_READY, GUEST_ROUND1, GUEST_FINAL, HOST_SAVE, CLIENT_SAVE]:
		SaveStore.delete_all(path)
	var executable := OS.get_executable_path()
	var project_dir := ProjectSettings.globalize_path("res://")
	var host_args := PackedStringArray([
		"--headless", "--path", project_dir, HOST_SCENE, "--",
		"--save-path=" + HOST_SAVE,
	])
	var host_pid := OS.create_process(executable, host_args)
	if host_pid <= 0:
		print("LAN: не удалось запустить процесс-хозяин (код %d)" % host_pid)
		quit(1)
		return
	print("LAN: процесс-хозяин запущен (pid %d), ожидание готовности порта…" % host_pid)
	var ready_deadline := Time.get_ticks_msec() + START_TIMEOUT_MSEC
	while Time.get_ticks_msec() < ready_deadline and not FileAccess.file_exists(HOST_READY):
		await create_timer(0.1).timeout
	if not FileAccess.file_exists(HOST_READY):
		print("LAN: хозяин не открыл порт за %d с" % (START_TIMEOUT_MSEC / 1000))
		_kill_if_running(host_pid)
		quit(1)
		return
	var client_args := PackedStringArray([
		"--headless", "--path", project_dir, CLIENT_SCENE, "--",
		"--save-path=" + CLIENT_SAVE,
	])
	var client_pid := OS.create_process(executable, client_args)
	if client_pid <= 0:
		print("LAN: не удалось запустить процесс-гостя (код %d)" % client_pid)
		_kill_if_running(host_pid)
		quit(1)
		return
	print("LAN: процесс-гость запущен (pid %d), идёт матч…" % client_pid)
	var deadline := Time.get_ticks_msec() + RUN_TIMEOUT_MSEC
	var host_running := true
	var client_running := true
	while Time.get_ticks_msec() < deadline:
		host_running = OS.is_process_running(host_pid)
		client_running = OS.is_process_running(client_pid)
		if not host_running and not client_running:
			break
		await create_timer(0.2).timeout
	if Time.get_ticks_msec() >= deadline:
		print("LAN: таймаут %d с — процессы не завершились" % (RUN_TIMEOUT_MSEC / 1000))
		_kill_if_running(host_pid)
		_kill_if_running(client_pid)
		_print_result("ХОЗЯИН", _read_result(HOST_RESULT))
		_print_result("ГОСТЬ", _read_result(CLIENT_RESULT))
		quit(1)
		return
	var host_result := _read_result(HOST_RESULT)
	var client_result := _read_result(CLIENT_RESULT)
	_print_result("ХОЗЯИН", host_result)
	_print_result("ГОСТЬ", client_result)
	var ok := (
		not host_result.is_empty() and bool(host_result.get("passed", false))
		and not client_result.is_empty() and bool(client_result.get("passed", false))
	)
	print("")
	print("LAN TEST: " + ("PASSED" if ok else "FAILED"))
	quit(0 if ok else 1)


func _read_result(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


func _print_result(label: String, result: Dictionary) -> void:
	if result.is_empty():
		print("LAN %s: файл результата не создан" % label)
		return
	print("LAN %s: проверок %s, провалено %s" % [
		label, str(result.get("checks", 0)), str((result.get("failures", []) as Array).size()),
	])
	for failure in (result.get("failures", []) as Array):
		print("  [FAIL] %s" % str(failure))


func _kill_if_running(pid: int) -> void:
	if pid > 0 and OS.is_process_running(pid):
		OS.kill(pid)
