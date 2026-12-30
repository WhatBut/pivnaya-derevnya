extends Node
## Этап 9: LAN-матч по локальной сети. Транспорт — ENetMultiplayerPeer и
## высокоуровневые RPC Godot. Хозяин (peer 1) авторитетно ведёт MatchState:
## принимает команды гостя, проверяет их через LanAuthority и рассылает
## снимки состояния. Гость не симулирует бой: его MatchState/BattleState —
## вид, который обновляется из снимков; все действия гостя уходят командами.
##
## Лобби: хозяин слушает один порт (по умолчанию 24567) и ждёт одного гостя.
## Гость подключается по IP, отправляет свою деревню, хозяин после «Начать
## матч» запрашивает свежую копию деревни и создаёт матч «деревня хоста против
## деревни гостя» без бота. После матча сессия закрывается при возврате в
## деревню любой из сторон.

signal lobby_changed
signal session_closed(reason: String)
signal command_result(request_id: int, result: Dictionary)

const AUTHORITY_PEER := 1
const SNAPSHOT_INTERVAL := 0.05

var role := ""                       ## "" | "host" | "client"
var state := "idle"                  ## idle | listening | connecting | connected | match
var last_error := ""
var host_port := 0
var guest_peer_id := 0
var guest_connected := false
var guest_village_received := false
var host_match_active := false
var client_match_active := false
var pending_start := false
var last_notice := ""

var _guest_village_data: Dictionary = {}
var _guest_village: VillageState = null
var _authority: LanAuthority = null
var _start_seed := 1
var _local_address_hint := ""
var _remote_ip := ""
var _snapshot_accum := 0.0
var _last_events_sent := 0
var _final_village_sent := false
var _request_seq := 0
var _client_host_village_data: Dictionary = {}
var _client_seed := 1
var _client_final_village_applied := false
var _leaving_locally := false
var _multiplayer_signals_connected := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_multiplayer_signals()


func _connect_multiplayer_signals() -> void:
	if _multiplayer_signals_connected:
		return
	_multiplayer_signals_connected = true
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func has_session() -> bool:
	return role != ""


func is_network_match() -> bool:
	return host_match_active or client_match_active


func is_host_match() -> bool:
	return role == "host" and host_match_active


func is_client_match() -> bool:
	return role == "client" and client_match_active


func get_authority() -> LanAuthority:
	return _authority


# ---------------------------------------------------------------------------
# Лобби
# ---------------------------------------------------------------------------

func host_game(port: int = LanProtocol.DEFAULT_PORT) -> Dictionary:
	if role != "":
		return {"ok": false, "message": "Уже открыта сетевая сессия"}
	if port < 1024 or port > 65535:
		return {"ok": false, "message": "Порт должен быть в диапазоне 1024–65535"}
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, LanProtocol.MAX_CLIENTS)
	if err != OK:
		last_error = "Не удалось открыть UDP-порт %d (код %d)" % [port, err]
		return {"ok": false, "message": last_error}
	multiplayer.multiplayer_peer = peer
	_reset_lobby_fields()
	role = "host"
	state = "listening"
	host_port = port
	last_error = ""
	last_notice = "Ожидание второго игрока"
	_local_address_hint = _collect_local_addresses()
	lobby_changed.emit()
	return {"ok": true, "message": last_notice}


func join_game(address: String, port: int = LanProtocol.DEFAULT_PORT) -> Dictionary:
	if role != "":
		return {"ok": false, "message": "Уже открыта сетевая сессия"}
	var host_address := address.strip_edges()
	if host_address == "":
		return {"ok": false, "message": "Укажите IP-адрес хозяина"}
	if port < 1024 or port > 65535:
		return {"ok": false, "message": "Порт должен быть в диапазоне 1024–65535"}
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host_address, port)
	if err != OK:
		last_error = "Не удалось начать подключение к %s:%d (код %d)" % [host_address, port, err]
		return {"ok": false, "message": last_error}
	_reset_lobby_fields()
	multiplayer.multiplayer_peer = peer
	role = "client"
	state = "connecting"
	host_port = port
	_remote_ip = host_address
	last_error = ""
	last_notice = "Подключение к %s:%d…" % [host_address, port]
	lobby_changed.emit()
	return {"ok": true, "message": last_notice}


func leave_session() -> void:
	if role == "":
		return
	_leaving_locally = true
	var old_role := role
	# Сначала обнуляем роль, чтобы сигналы закрытия сокета не воспринимались
	# как неожиданный обрыв и не запускали повторную обработку.
	role = ""
	state = "idle"
	_guest_peer_id_reset_before_close()
	_close_peer()
	_reset_lobby_fields()
	host_match_active = false
	client_match_active = false
	host_port = 0
	_remote_ip = ""
	last_notice = "Сетевая сессия закрыта"
	_leaving_locally = false
	lobby_changed.emit()
	# old_role оставлен для отладки/будущего; локальный выход не шлёт
	# session_closed самому себе — сцена, которая его вызвала, уже обрабатывает
	# возврат в деревню.
	if old_role == "":
		return


func _guest_peer_id_reset_before_close() -> void:
	guest_peer_id = 0


func _close_peer() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer != null:
		if peer is ENetMultiplayerPeer:
			(peer as ENetMultiplayerPeer).close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _reset_lobby_fields() -> void:
	guest_peer_id = 0
	guest_connected = false
	guest_village_received = false
	host_match_active = false
	client_match_active = false
	pending_start = false
	_guest_village = null
	_guest_village_data = {}
	_authority = null
	_snapshot_accum = 0.0
	_last_events_sent = 0
	_final_village_sent = false
	_client_final_village_applied = false
	_client_host_village_data = {}
	last_notice = ""


func _lobby_is_active() -> bool:
	return role == "host" or role == "client"


func _reset_after_remote_disconnect() -> void:
	role = ""
	state = "idle"
	_reset_lobby_fields()
	host_port = 0
	_remote_ip = ""
	lobby_changed.emit()


func _on_peer_connected(peer_id: int) -> void:
	if role != "host":
		return
	if guest_peer_id != 0 and peer_id != guest_peer_id:
		# Комната рассчитана на одного гостя; лишнее подключение закрываем.
		var peer := multiplayer.multiplayer_peer
		if peer is ENetMultiplayerPeer:
			(peer as ENetMultiplayerPeer).disconnect_peer(peer_id)
		return
	guest_peer_id = peer_id
	guest_connected = true
	guest_village_received = false
	state = "connected"
	last_notice = "Гость подключился, ожидание данных деревни"
	lobby_changed.emit()


func _on_peer_disconnected(peer_id: int) -> void:
	if _leaving_locally:
		return
	if role != "host" or peer_id != guest_peer_id:
		return
	var was_in_match := host_match_active
	guest_peer_id = 0
	guest_connected = false
	guest_village_received = false
	pending_start = false
	host_match_active = false
	_authority = null
	_guest_village = null
	_guest_village_data = {}
	_final_village_sent = false
	state = "listening"
	last_notice = "Гость отключился"
	_snapshot_accum = 0.0
	_last_events_sent = 0
	lobby_changed.emit()
	if was_in_match:
		session_closed.emit("Соперник отключился")


func _on_connected_to_server() -> void:
	if role != "client":
		return
	state = "connected"
	last_error = ""
	last_notice = "Подключено к хозяину, отправка деревни"
	lobby_changed.emit()
	_send_client_village()


func _on_connection_failed() -> void:
	if role != "client":
		return
	last_error = "Не удалось подключиться к %s:%d" % [_remote_ip, host_port]
	role = ""
	state = "idle"
	_reset_lobby_fields()
	host_port = 0
	_remote_ip = ""
	_close_peer()
	lobby_changed.emit()


func _on_server_disconnected() -> void:
	if _leaving_locally or role != "client":
		return
	var was_in_match := client_match_active
	role = ""
	state = "idle"
	client_match_active = false
	_reset_lobby_fields()
	host_port = 0
	_remote_ip = ""
	last_error = "Хозяин закрыл соединение"
	lobby_changed.emit()
	if was_in_match:
		session_closed.emit("Хозяин отключился")


func get_lobby_view() -> Dictionary:
	return {
		"role": role,
		"state": state,
		"port": host_port,
		"addresses": _local_address_hint if role == "host" else "",
		"remote_ip": _remote_ip,
		"guest_connected": guest_connected,
		"guest_village_received": guest_village_received,
		"pending_start": pending_start,
		"in_session": role != "",
		"in_match": host_match_active or client_match_active,
		"error": last_error,
		"notice": last_notice,
	}


func _collect_local_addresses() -> String:
	var result: Array[String] = []
	for raw_address in IP.get_local_addresses():
		var address := str(raw_address)
		if address.contains(":") or address.begins_with("127.") or address.begins_with("169.254."):
			continue
		if not result.has(address):
			result.append(address)
	if result.is_empty():
		result.append("127.0.0.1")
	return ", ".join(result)


# ---------------------------------------------------------------------------
# Хозяин: запуск матча и приём деревни гостя
# ---------------------------------------------------------------------------

func host_start_match(seed_value: int = 1) -> Dictionary:
	if role != "host":
		return {"ok": false, "message": "Вы не хозяин игры"}
	if host_match_active:
		return {"ok": false, "message": "Сетевой матч уже идёт"}
	if MatchService.match_state != null:
		return {"ok": false, "message": "Сначала завершите текущий матч"}
	if guest_peer_id == 0 or not guest_connected:
		return {"ok": false, "message": "Гость ещё не подключился"}
	if pending_start:
		return {"ok": true, "message": "Подготовка матча уже идёт", "pending": true}
	_start_seed = seed_value
	pending_start = true
	last_error = ""
	last_notice = "Запрос свежей деревни гостя…"
	rpc_id(guest_peer_id, "_rpc_request_village")
	lobby_changed.emit()
	return {"ok": true, "message": last_notice, "pending": true}


@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit_village(payload: Dictionary) -> void:
	if role != "host":
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id != guest_peer_id or sender_id == 0:
		return
	var data: Dictionary = payload.get("village", {}) as Dictionary
	var parsed := VillageState.from_dict(GameData.balance, data)
	if parsed == null:
		last_error = "Гость прислал некорректные данные деревни"
		lobby_changed.emit()
		return
	_guest_village_data = data.duplicate(true)
	_guest_village = parsed
	guest_village_received = true
	guest_connected = true
	state = "connected"
	last_notice = "Деревня гостя получена"
	lobby_changed.emit()
	if pending_start and not host_match_active:
		_begin_host_match.call_deferred()


@rpc("authority", "call_remote", "reliable")
func _rpc_request_village() -> void:
	if role != "client":
		return
	_send_client_village()


func _send_client_village() -> void:
	if role != "client" or VillageService.state == null:
		return
	rpc_id(AUTHORITY_PEER, "_rpc_submit_village", {
		"version": LanProtocol.PROTOCOL_VERSION,
		"village": VillageService.state.to_dict(),
	})


func _begin_host_match() -> void:
	if role != "host" or host_match_active or not pending_start:
		return
	if _guest_village == null:
		pending_start = false
		last_error = "Деревня гостя ещё не получена"
		return
	pending_start = false
	var authority := LanAuthority.new()
	var created := authority.create(GameData.balance, VillageService.state, _guest_village, _start_seed)
	if not bool(created.get("ok", false)):
		last_error = str(created.get("message", "Не удалось создать матч"))
		lobby_changed.emit()
		return
	_authority = authority
	var m: MatchState = authority.match_state
	m.bot_difficulty = ""
	m.bots.clear()
	m.network_role = "host"
	MatchService.match_state = m
	BattleService.battle = m.battle
	host_match_active = true
	client_match_active = false
	state = "match"
	_last_events_sent = 0
	_final_village_sent = false
	_snapshot_accum = 0.0
	last_notice = "Сетевой матч идёт"
	# Страховочная армия хоста (если выдана) уже в его деревне; сохраняем.
	if VillageService.state != null:
		VillageService.save_now()
	var payload := _build_init_payload_for_guest()
	if guest_peer_id != 0:
		rpc_id(guest_peer_id, "_rpc_match_started", payload)
	lobby_changed.emit()
	_change_scene("res://scenes/battle/battle.tscn")


func _build_init_payload_for_guest() -> Dictionary:
	var m := MatchService.match_state
	var base_snapshot := _take_canonical_snapshot(true)
	var guest_snapshot := _orient_snapshot_for_guest(base_snapshot)
	var authority := _authority
	return {
		"version": LanProtocol.PROTOCOL_VERSION,
		"seed": _start_seed,
		"snapshot": guest_snapshot,
		"local_village": m.opponent_village.to_dict(),
		"opponent_village": m.player_village.to_dict(),
		"graphics": "guest",
	}


# ---------------------------------------------------------------------------
# Хозяин: снимки состояния
# ---------------------------------------------------------------------------

func _canonical_snapshot(events_from: int) -> Dictionary:
	var m := MatchService.match_state
	if m == null or m.battle == null:
		return {}
	return {
		"phase": m.phase,
		"round_index": m.round_index,
		"attacker_side": m.attacker_side,
		"defender_side": m.defender_side,
		"prep_seconds_left": m.prep_seconds_left,
		"battle_seconds_left": m.battle_seconds_left,
		"battle_seconds_total": m.battle_seconds_total,
		"round_result": m.round_result.duplicate(true),
		"match_result": m.match_result.duplicate(true),
		"rounds": m.rounds.duplicate(true),
		"rewards": m.rewards.duplicate(true),
		"fallback_granted": m.fallback_granted,
		"fallback_grant": m.fallback_grant.duplicate(true),
		"network_role": "host",
		"battle": m.battle.to_network_snapshot(events_from),
	}


func _take_canonical_snapshot(advance_event_cursor: bool) -> Dictionary:
	var m := MatchService.match_state
	if m == null or m.battle == null:
		return {}
	var snapshot := _canonical_snapshot(_last_events_sent)
	if advance_event_cursor:
		_last_events_sent = m.battle.events.size()
	return snapshot


func _orient_snapshot_for_guest(base_snapshot: Dictionary) -> Dictionary:
	var guest_grant := {}
	var guest_granted := false
	if _authority != null:
		var info := _authority.guest_fallback_info()
		guest_grant = info.get("grant", {}) as Dictionary
		guest_granted = bool(info.get("granted", false))
	return LanProtocol.orient_snapshot_for_guest(base_snapshot, guest_granted, guest_grant)


func _process(delta: float) -> void:
	if role != "host" or not host_match_active:
		return
	if guest_peer_id == 0 or not guest_connected:
		return
	var m := MatchService.match_state
	if m == null or m.battle == null:
		return
	_snapshot_accum += delta
	if _snapshot_accum < SNAPSHOT_INTERVAL:
		return
	_snapshot_accum = fmod(_snapshot_accum, SNAPSHOT_INTERVAL)
	var base := _take_canonical_snapshot(true)
	if base.is_empty():
		return
	var snapshot := _orient_snapshot_for_guest(base)
	if m.phase == "match_over" and not _final_village_sent:
		# Гость получает свою итоговую деревню один раз — с наградами,
		# потерями и израсходованной армией.
		snapshot["local_village"] = m.opponent_village.to_dict()
		_final_village_sent = true
	rpc_id(guest_peer_id, "_rpc_snapshot", snapshot)


# ---------------------------------------------------------------------------
# Хозяин: команды гостя и готовность к следующему раунду
# ---------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_command(request_id: int, command: Dictionary) -> void:
	if role != "host" or not host_match_active or _authority == null:
		_send_command_result(multiplayer.get_remote_sender_id(), request_id, {
			"ok": false, "reason": "no_match", "message": "Матч ещё не идёт",
		})
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if sender_id != guest_peer_id or sender_id == 0:
		return
	var result := _authority.apply_command(LanAuthority.SIDE_GUEST, command)
	_send_command_result(sender_id, request_id, _public_result(result))
	if bool(result.get("started_round", false)):
		_after_authority_started_round()


@rpc("authority", "call_remote", "reliable")
func _rpc_command_result(request_id: int, result: Dictionary) -> void:
	if role != "client":
		return
	command_result.emit(request_id, result)


func _send_command_result(peer_id: int, request_id: int, result: Dictionary) -> void:
	if peer_id == 0:
		return
	rpc_id(peer_id, "_rpc_command_result", request_id, result)


func _public_result(result: Dictionary) -> Dictionary:
	return {
		"ok": bool(result.get("ok", false)),
		"reason": str(result.get("reason", "")),
		"message": str(result.get("message", "")),
		"waiting": bool(result.get("waiting", false)),
		"started_round": bool(result.get("started_round", false)),
		"started_battle": bool(result.get("started_battle", false)),
	}


func host_mark_next_round_ready() -> Dictionary:
	if role != "host" or not host_match_active or _authority == null:
		return {"ok": false, "message": "Сетевой матч не идёт"}
	var result := _authority.apply_command(LanAuthority.SIDE_HOST, {"type": "next_round_ready"})
	if bool(result.get("started_round", false)):
		_after_authority_started_round()
	return _public_result(result)


func _after_authority_started_round() -> void:
	if role != "host" or _authority == null or _authority.match_state == null:
		return
	var m := _authority.match_state
	MatchService.match_state = m
	BattleService.battle = m.battle
	_last_events_sent = 0
	_final_village_sent = false
	_snapshot_accum = 0.0
	if guest_peer_id != 0:
		var base := _take_canonical_snapshot(true)
		var guest_snapshot := _orient_snapshot_for_guest(base)
		rpc_id(guest_peer_id, "_rpc_round_started", {
			"snapshot": guest_snapshot,
			"round_index": m.round_index,
		})
	_change_scene("res://scenes/battle/battle.tscn")


# ---------------------------------------------------------------------------
# Гость: приём старта, снимков и создание клиентского вида
# ---------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_match_started(payload: Dictionary) -> void:
	if role != "client":
		return
	var local_village_data: Dictionary = payload.get("local_village", {}) as Dictionary
	if not VillageService.replace_state_from_dict(local_village_data):
		last_error = "Не удалось применить деревню, присланную хозяином"
		lobby_changed.emit()
		return
	VillageService.save_now()
	_client_host_village_data = (payload.get("opponent_village", {}) as Dictionary).duplicate(true)
	_client_seed = int(payload.get("seed", 1))
	_client_final_village_applied = false
	var snapshot: Dictionary = payload.get("snapshot", {}) as Dictionary
	_build_client_match_view(snapshot)
	client_match_active = true
	state = "match"
	last_notice = "Матч начался"
	lobby_changed.emit()
	_change_scene("res://scenes/battle/battle.tscn")


@rpc("authority", "call_remote", "reliable")
func _rpc_round_started(payload: Dictionary) -> void:
	if role != "client":
		return
	_client_final_village_applied = false
	_build_client_match_view(payload.get("snapshot", {}) as Dictionary)
	client_match_active = true
	state = "match"
	last_notice = "Начался следующий раунд"
	lobby_changed.emit()
	_change_scene("res://scenes/battle/battle.tscn")


func _build_client_match_view(snapshot: Dictionary) -> void:
	var m := MatchState.new()
	m.balance = GameData.balance
	m.player_village = VillageService.state
	m.opponent_village = VillageState.from_dict(GameData.balance, _client_host_village_data)
	if m.opponent_village == null:
		m.opponent_village = VillageState.create_new_game(GameData.balance)
	m.seed_value = _client_seed
	m.bots = {}
	m.bot_difficulty = ""
	m.network_role = "guest"
	m.auto_deploy_placeholder = false
	m.battle = BattleState.create_network_view(GameData.balance, snapshot.get("battle", {}) as Dictionary)
	_apply_match_fields_from_snapshot(m, snapshot)
	MatchService.match_state = m
	BattleService.battle = m.battle


@rpc("authority", "call_remote", "reliable")
func _rpc_snapshot(snapshot: Dictionary) -> void:
	if role != "client" or not client_match_active:
		return
	var m := MatchService.match_state
	if m == null:
		return
	_apply_match_fields_from_snapshot(m, snapshot)
	if m.battle != null and snapshot.has("battle"):
		m.battle.apply_network_snapshot(snapshot.get("battle", {}) as Dictionary, true)
	if snapshot.has("local_village") and m.phase == "match_over":
		_apply_client_final_village(snapshot.get("local_village", {}) as Dictionary)


func _apply_match_fields_from_snapshot(m: MatchState, snapshot: Dictionary) -> void:
	if snapshot.has("phase"):
		m.phase = str(snapshot["phase"])
	if snapshot.has("round_index"):
		m.round_index = int(snapshot["round_index"])
	if snapshot.has("attacker_side"):
		m.attacker_side = str(snapshot["attacker_side"])
	if snapshot.has("defender_side"):
		m.defender_side = str(snapshot["defender_side"])
	if m.attacker_side == MatchState.SIDE_PLAYER:
		m.attacker_village = m.player_village
		m.defender_village = m.opponent_village
	else:
		m.attacker_village = m.opponent_village
		m.defender_village = m.player_village
	if snapshot.has("prep_seconds_left"):
		m.prep_seconds_left = float(snapshot["prep_seconds_left"])
	if snapshot.has("battle_seconds_left"):
		m.battle_seconds_left = float(snapshot["battle_seconds_left"])
	if snapshot.has("battle_seconds_total"):
		m.battle_seconds_total = float(snapshot["battle_seconds_total"])
	if snapshot.has("round_result"):
		m.round_result = (snapshot["round_result"] as Dictionary).duplicate(true)
	if snapshot.has("match_result"):
		m.match_result = (snapshot["match_result"] as Dictionary).duplicate(true)
	if snapshot.has("rewards"):
		m.rewards = (snapshot["rewards"] as Dictionary).duplicate(true)
	if snapshot.has("rounds"):
		var rounds: Array[Dictionary] = []
		for raw_round in (snapshot["rounds"] as Array):
			rounds.append((raw_round as Dictionary).duplicate(true))
		m.rounds = rounds
	if snapshot.has("fallback_granted"):
		m.fallback_granted = bool(snapshot["fallback_granted"])
	if snapshot.has("fallback_grant"):
		m.fallback_grant = (snapshot["fallback_grant"] as Dictionary).duplicate(true)
	m.network_role = "guest"
	m.bot_difficulty = ""
	m.bots.clear()


func _apply_client_final_village(local_village_data: Dictionary) -> void:
	if _client_final_village_applied:
		return
	if not VillageService.replace_state_from_dict(local_village_data):
		last_error = "Не удалось применить итоговую деревню"
		return
	_client_final_village_applied = true
	var m := MatchService.match_state
	if m != null:
		m.player_village = VillageService.state
		if m.attacker_side == MatchState.SIDE_PLAYER:
			m.attacker_village = m.player_village
		else:
			m.defender_village = m.player_village
	VillageService.save_now()


func client_send_command(command: Dictionary) -> int:
	## Отправляет команду хосту. Возвращает request_id; -1, если сессии нет.
	if role != "client" or not client_match_active:
		return -1
	_request_seq += 1
	var request_id := _request_seq
	rpc_id(AUTHORITY_PEER, "_rpc_command", request_id, command)
	return request_id


func client_request_next_round() -> void:
	client_send_command({"type": "next_round_ready"})


func _change_scene(scene_path: String) -> void:
	## Вызывается из RPC/autoload; переключение сцены откладываем на конец
	## текущего кадра, чтобы не освобождать узлы внутри обработчика сигнала.
	_change_scene_deferred.call_deferred(scene_path)


func _change_scene_deferred(scene_path: String) -> void:
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree != null and tree.current_scene != null:
		tree.change_scene_to_file(scene_path)
