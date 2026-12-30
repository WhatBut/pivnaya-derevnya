extends "res://tests/test_case.gd"
## Этап 8: звуковой сервис и оригинальные звуковые ассеты.

const AUDIO_SCRIPT: Script = preload("res://audio/audio_service.gd")
const REQUIRED_MUSIC: Array[String] = ["village", "battle"]
const REQUIRED_SFX: Array[String] = [
	"click", "deploy", "cannon_fire", "crane_stream", "hit_melee", "hit_ranged",
	"building_destroyed", "unit_died", "ability_shield", "ability_volley",
	"ability_boost", "ability_salvo", "ability_pressure", "ability_slam",
	"artem_hit", "round_end", "victory", "defeat",
]


func _make_service() -> Node:
	var service: Node = AUDIO_SCRIPT.new()
	service.name = "AudioServiceUnitTest"
	(Engine.get_main_loop() as SceneTree).root.add_child(service)
	return service


func test_all_required_audio_streams_exist_and_load():
	var service := _make_service()
	for track_name in REQUIRED_MUSIC:
		check_true(service.has_music(track_name), "музыкальная тема загружается: %s" % track_name)
	for sfx_name in REQUIRED_SFX:
		check_true(service.has_sfx(sfx_name), "звук загружается: %s" % sfx_name)
	var stream: AudioStream = service._get_stream("village_theme")
	check_true(stream != null, "тема деревни — настоящий поток")
	if stream != null:
		check_true(stream.get_length() > 20.0, "лютневая тема деревни длиннее 20 секунд")
	var battle: AudioStream = service._get_stream("battle_theme")
	check_true(battle != null and battle.get_length() > 10.0, "боевая тема длиннее 10 секунд")
	var cannon: AudioStream = service._get_stream("cannon_fire")
	check_true(cannon != null and cannon.get_length() > 0.2, "выстрел пушки — не пустой поток")
	service.free()


func test_play_sfx_ability_mapping_music_and_mute():
	var service := _make_service()
	service.reset_stats()
	service.set_muted(false)
	check_true(service.play_sfx("cannon_fire", -3.0, 1.0, true), "выстрел пушки ставится в очередь")
	check_eq(service.get_sfx_count("cannon_fire"), 1, "счётчик выстрелов пушки")
	check_eq(service.last_sfx, "cannon_fire", "последний звук — выстрел пушки")
	check_true(not service.play_sfx("no_such_sound", 0.0, 1.0, true), "неизвестный звук отклонён")
	check_true(service.play_ability("lid_shield"), "архивный звук щита ещё загружен")
	check_eq(service.get_sfx_count("ability_shield"), 1, "счётчик архивного щита")
	check_true(service.play_ability("cork_volley"), "«Дальний залп» озвучивается")
	check_true(service.play_ability("foam_salvo"), "«Пенный залп» озвучивается")
	check_true(service.play_ability("full_pressure"), "«Полный напор» озвучивается")
	check_true(not service.play_ability("barrel_boost"), "«Разгон бочки» озвучивает событие lev_boost")
	check_true(not service.play_ability("ground_slam"), "«Удар о землю» озвучивает событие artem_slam")
	service.play_music("village")
	check_eq(service.get_music_name(), "village", "включена тема деревни")
	service.play_music("battle")
	check_eq(service.get_music_name(), "battle", "включена боевая тема")
	service.stop_music()
	check_eq(service.get_music_name(), "", "музыка остановлена")
	service.play_music("village")
	service.set_muted(true)
	check_eq(service.muted, true, "приглушение включается")
	check_true(not service.play_sfx("click", 0.0, 1.0, true), "в приглушении звук не играет")
	service.set_muted(false)
	check_true(service.play_sfx("click", 0.0, 1.0, true), "после снятия приглушения звук снова играет")
	service.free()


func test_crane_stream_pulses_and_fades():
	var service := _make_service()
	service.reset_stats()
	service.set_muted(false)
	service.pulse_crane_stream(false)
	service.pulse_crane_stream(true)
	check_eq(service.stream_pulses, 2, "два импульса струи крана")
	check_eq(service.get_sfx_count("crane_stream"), 1, "зацикленный шум струи запущен один раз")
	check_true(service._stream_hold > 0.0, "звук струи удерживается между тиками")
	service._process(10.0)
	check_approx(service._stream_hold, 0.0, 0.0001, "после паузы удержание струи сброшено")
	service.free()
