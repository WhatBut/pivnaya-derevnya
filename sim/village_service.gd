extends Node
## Автозагрузка «VillageService»: хранит состояние деревни, сама его загружает
## при старте, сохраняет после каждого действия и периодически — во время добычи.

const DEFAULT_SAVE_PATH := "user://village_save.json"
const AUTOSAVE_INTERVAL_SECONDS := 3.0

var state: VillageState = null
var save_path := DEFAULT_SAVE_PATH
var load_status := "new"       ## new | loaded | recovered | corrupt
var last_save_ok := true
var last_save_error := ""

var _autosave_elapsed := 0.0
var _dirty := false
var _balance: Dictionary = {}


func _ready() -> void:
	_balance = GameData.balance
	save_path = _path_from_environment()
	load_or_create()


func _path_from_environment() -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--save-path="):
			return argument.substr("--save-path=".length())
	var env_path := OS.get_environment("BEER_VILLAGE_SAVE_PATH")
	if env_path != "":
		return env_path
	return DEFAULT_SAVE_PATH


func use_save_path(path: String, starter_wells: bool = false) -> void:
	## Переключает деревню на другой файл (нужно тестам и инструментам).
	## Без сохранения создаёт базовую деревню без стартовых скважин, чтобы
	## тесты и инструменты получали предсказуемый чистый холст. Боевой запуск
	## идёт через _ready() → load_or_create() и получает стартовые скважины.
	_disconnect_state()
	save_path = path
	load_or_create(starter_wells)


func replace_state_from_dict(data: Dictionary) -> bool:
	## Этап 9: заменить деревню авторитетной копией сервера (LAN-матч). Старый
	## объект отключается от автосохранения, новый подключается к нему; файл
	## сохраняется вызывающей стороной после успешной замены.
	var balance_data: Dictionary = _balance if not _balance.is_empty() else GameData.balance
	var loaded := VillageState.from_dict(balance_data, data)
	if loaded == null:
		return false
	_disconnect_state()
	state = loaded
	load_status = "loaded"
	_dirty = false
	_autosave_elapsed = 0.0
	state.mutated.connect(_on_state_mutated)
	return true


func load_or_create(starter_wells: bool = true) -> void:
	_disconnect_state()
	_balance = GameData.balance
	_autosave_elapsed = 0.0
	_dirty = false
	state = null
	load_status = "new"
	# Основной файл, затем резервная копия.
	for source in ["main", "backup"]:
		var candidate := save_path if source == "main" else save_path + SaveStore.BACKUP_SUFFIX
		if not FileAccess.file_exists(SaveStore.absolute_path(candidate)):
			continue
		var read_result := SaveStore.read_json(candidate)
		if not bool(read_result["ok"]):
			continue
		var loaded := VillageState.from_dict(_balance, read_result["data"])
		if loaded != null:
			state = loaded
			load_status = "loaded" if source == "main" else "recovered"
			break
	if state == null:
		if FileAccess.file_exists(SaveStore.absolute_path(save_path)):
			load_status = "corrupt"
		state = VillageState.create_new_game(_balance) if starter_wells else VillageState.create_new(_balance)
	state.mutated.connect(_on_state_mutated)


func _disconnect_state() -> void:
	if state != null and state.mutated.is_connected(_on_state_mutated):
		state.mutated.disconnect(_on_state_mutated)


func _on_state_mutated() -> void:
	# Действия игрока (постройка, улучшение, перемещение, сбор излишка) сохраняем сразу.
	save_now()


func advance(delta_seconds: float) -> void:
	if state == null:
		return
	if state.advance(delta_seconds):
		_dirty = true
	if _dirty:
		_autosave_elapsed += delta_seconds
		if _autosave_elapsed >= AUTOSAVE_INTERVAL_SECONDS:
			save_now()


func save_now() -> bool:
	if state == null:
		return false
	var data := state.to_dict()
	data["saved_at_unix"] = int(Time.get_unix_time_from_system())
	var result := SaveStore.write_json(save_path, data)
	last_save_ok = bool(result["ok"])
	last_save_error = str(result.get("error", ""))
	if last_save_ok:
		_dirty = false
		_autosave_elapsed = 0.0
	return last_save_ok


func _exit_tree() -> void:
	if state != null:
		save_now()
