extends Node
## Автозагрузка AudioService этапа 8: оригинальные звуки и музыка «Пивной
## деревни». Все WAV-файлы синтезированы tools/generate_audio.py из проекта,
## внешних сэмплов нет. Сервис не влияет на симуляцию боя: он только слушает
## события и играет звук, поэтому тесты и self-play остаются детерминированными.
##
## Музыка: спокойная лютня в деревне (village), более собранная тема с лютней
## и мягкой перкуссией в бою (battle). Шум струи крана — отдельный зацикленный
## голос, который включается импульсами от событий и сам затихает.

const AUDIO_DIR := "res://assets/audio/"
const MUSIC_TRACKS := {
	"village": "village_theme",
	"battle": "battle_theme",
}
const SFX_FILES := {
	"click": "click",
	"deploy": "deploy",
	"cannon_fire": "cannon_fire",
	"crane_stream": "crane_stream",
	"hit_melee": "hit_melee",
	"hit_ranged": "hit_ranged",
	"building_destroyed": "building_destroyed",
	"unit_died": "unit_died",
	"ability_shield": "ability_shield",
	"ability_volley": "ability_volley",
	"ability_boost": "ability_boost",
	"ability_salvo": "ability_salvo",
	"ability_pressure": "ability_pressure",
	"ability_slam": "ability_slam",
	"artem_hit": "artem_hit",
	"round_end": "round_end",
	"victory": "victory",
	"defeat": "defeat",
}
## Способность → звук. "barrel_boost" и "ground_slam" озвучиваются событиями
## lev_boost и artem_slam, чтобы не дублировать звук в одном кадре.
const ABILITY_SFX := {
	"lid_shield": "ability_shield",
	"cork_volley": "ability_volley",
	"foam_salvo": "ability_salvo",
	"full_pressure": "ability_pressure",
}
const VOICE_COUNT := 12
const MUSIC_VOLUME_DB := -9.0
const SFX_VOLUME_DB := -3.0
const STREAM_VOLUME_DB := -8.0
const STREAM_HOLD_SECONDS := 0.22
const CLICK_VOLUME_DB := -9.0

var muted := false
var music_name := ""
var last_sfx := ""
var played_counts: Dictionary = {}
var stream_pulses := 0

var _music_player: AudioStreamPlayer
var _stream_player: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _streams: Dictionary = {}
var _missing: Dictionary = {}
var _last_played_msec: Dictionary = {}
var _stream_hold := 0.0
var _stream_boosted := false


func _ready() -> void:
	## Сервис живёт и в паузе, чтобы музыка и звуки не обрывались.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "Music"
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished)
	_stream_player = AudioStreamPlayer.new()
	_stream_player.name = "CraneStream"
	add_child(_stream_player)
	_stream_player.finished.connect(_on_stream_finished)
	for index in range(VOICE_COUNT):
		var voice := AudioStreamPlayer.new()
		voice.name = "Voice_%d" % index
		add_child(voice)
		_voices.append(voice)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			play_sfx("click", CLICK_VOLUME_DB)


func _process(delta: float) -> void:
	if _stream_hold > 0.0:
		_stream_hold -= delta
		if _stream_hold <= 0.0:
			_stream_hold = 0.0
			if _stream_player.playing:
				_stream_player.stop()


func _get_stream(file_name: String) -> AudioStream:
	## Загружает WAV один раз и кэширует. Ошибки не роняют игру: без файла
	## просто не будет звука, а тесты смогут проверить наличие через has_stream.
	if _streams.has(file_name):
		return _streams[file_name] as AudioStream
	var path := AUDIO_DIR + file_name + ".wav"
	if not ResourceLoader.exists(path):
		_missing[file_name] = true
		return null
	var stream := load(path) as AudioStream
	if stream == null:
		_missing[file_name] = true
		return null
	_streams[file_name] = stream
	return stream


func has_stream(file_name: String) -> bool:
	return _get_stream(file_name) != null


func has_sfx(sfx_name: String) -> bool:
	if not SFX_FILES.has(sfx_name):
		return false
	return has_stream(str(SFX_FILES[sfx_name]))


func has_music(track_name: String) -> bool:
	if not MUSIC_TRACKS.has(track_name):
		return false
	return has_stream(str(MUSIC_TRACKS[track_name]))


func known_sfx_names() -> Array:
	return SFX_FILES.keys()


func play_sfx(sfx_name: String, volume_offset_db: float = 0.0, pitch_scale: float = 1.0, force: bool = false) -> bool:
	## Короткий звук. Повторы одного имени в пределах 30 мс подавляются, чтобы
	## очередь событий (например, 20 тиков крана в секунду) не забивала голоса.
	if muted:
		return false
	if not SFX_FILES.has(sfx_name):
		return false
	var file_name := str(SFX_FILES[sfx_name])
	if file_name == "crane_stream":
		return false
	var now := Time.get_ticks_msec()
	if not force and _last_played_msec.has(sfx_name):
		if now - int(_last_played_msec[sfx_name]) < 30:
			return false
	var stream := _get_stream(file_name)
	if stream == null or _voices.is_empty():
		return false
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = SFX_VOLUME_DB + volume_offset_db
	voice.pitch_scale = maxf(0.05, pitch_scale)
	voice.play()
	_last_played_msec[sfx_name] = now
	last_sfx = sfx_name
	played_counts[sfx_name] = int(played_counts.get(sfx_name, 0)) + 1
	return true


func play_ability(ability_id: String) -> bool:
	## Звук способности по её id из data/balance.json.
	var sfx_name := str(ABILITY_SFX.get(ability_id, ""))
	if sfx_name == "":
		return false
	return play_sfx(sfx_name)


func play_music(track_name: String) -> void:
	## Переключает музыку. Повторный вызов той же темы не запускает её заново.
	if track_name == music_name and _music_player != null and _music_player.playing:
		return
	music_name = track_name
	if _music_player == null:
		return
	if track_name == "":
		_music_player.stop()
		return
	var file_name := str(MUSIC_TRACKS.get(track_name, ""))
	if file_name == "":
		music_name = ""
		return
	var stream := _get_stream(file_name)
	if stream == null:
		music_name = ""
		return
	_music_player.stream = stream
	_music_player.volume_db = MUSIC_VOLUME_DB
	if not muted:
		_music_player.play()


func stop_music() -> void:
	music_name = ""
	if _music_player != null:
		_music_player.stop()


func pulse_crane_stream(boosted: bool = false) -> void:
	## Каждый тик струи крана продлевает звучание зацикленного шума. Когда
	## струя прекращается, звук гаснет через STREAM_HOLD_SECONDS.
	if muted:
		return
	stream_pulses += 1
	_stream_hold = STREAM_HOLD_SECONDS
	_stream_boosted = boosted
	if _stream_player == null:
		return
	if not _stream_player.playing:
		var stream := _get_stream("crane_stream")
		if stream == null:
			return
		_stream_player.stream = stream
		_stream_player.volume_db = STREAM_VOLUME_DB + (3.0 if boosted else 0.0)
		_stream_player.play()
		played_counts["crane_stream"] = int(played_counts.get("crane_stream", 0)) + 1


func stop_all_sfx() -> void:
	for voice in _voices:
		if voice.playing:
			voice.stop()
	if _stream_player != null:
		_stream_player.stop()
	_stream_hold = 0.0


func set_muted(value: bool) -> void:
	## Без отдельного меню настроек: приглушение доступно из кода и тестов.
	muted = value
	if muted:
		if _music_player != null:
			_music_player.stop()
		if _stream_player != null:
			_stream_player.stop()
		stop_all_sfx()
	elif music_name != "" and _music_player != null and _music_player.stream != null:
		_music_player.play()


func is_stream_active() -> bool:
	return _stream_player != null and _stream_player.playing


func get_music_name() -> String:
	return music_name


func get_sfx_count(sfx_name: String) -> int:
	return int(played_counts.get(sfx_name, 0))


func reset_stats() -> void:
	played_counts.clear()
	last_sfx = ""
	stream_pulses = 0


func _on_music_finished() -> void:
	## Зацикливаем музыку без настройки loop_mode у импортированного WAV.
	if music_name != "" and not muted and _music_player != null and _music_player.stream != null:
		_music_player.play()


func _on_stream_finished() -> void:
	if _stream_hold > 0.0 and not muted and _stream_player != null and _stream_player.stream != null:
		_stream_player.play()
