extends Node
## Интеграционный тест этапа 8 (настоящие сцены деревни и боя):
## — декорации: кипарисы, кашпо, мощёная площадь в обеих сценах;
## — Y-сортировка: мир деревни, слой построек, мир боя и слой Actors;
## — музыка: лютневая тема деревни и боевая тема, переключение при смене сцены;
## — анимации: флаги Пивоварни, вид со спины/спереди у бойца, способность, гибель;
## — перекрытие: точка за Пивоварней считается скрытой, перед ней — видимой;
## — звуковые события: способность, разрушение постройки, гибель бойца;
## — обломки с пивной лужей.

const SAVE_PATH := "res://tests/.tmp/integration_graphics.json"
const MAIN_SCENE: PackedScene = preload("res://scenes/main/main.tscn")
const BATTLE_SCENE: PackedScene = preload("res://scenes/battle/battle.tscn")

var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("=== Пивная деревня · интеграционный тест графики и звука (этап 8) ===")
	SaveStore.delete_all(SAVE_PATH)
	VillageService.use_save_path(SAVE_PATH)
	var state: VillageState = VillageService.state
	check_true(state != null, "деревня создана")
	if state == null:
		await _finish()
		return

	# --- Деревня: декорации, Y-сортировка, музыка ---
	var main = MAIN_SCENE.instantiate()
	add_child(main)
	await _frames(5)
	main.set_process(false)
	var decor = main.get_node("World/Decor")
	check_eq(int(decor.get("tree_count")), 16, "в деревне 16 кипарисов")
	check_eq(int(decor.get("pot_count")), 4, "в деревне 4 кашпо на углах площади")
	check_true(float(decor.get("plaza_radius")) > 5.0, "мощёная площадь настроена")
	check_true(bool(main.get_node("World").y_sort_enabled), "мир деревни сортируется по Y")
	check_true(bool(main.get_node("World/Buildings").y_sort_enabled), "слой построек сортируется по Y")
	check_true(int(decor.z_index) < int(main.buildings.z_index), "декор деревни лежит ниже построек")
	check_eq(AudioService.get_music_name(), "village", "в деревне звучит спокойная лютневая тема")
	check_true(AudioService.has_music("village"), "лютневая тема загружена")
	check_true(AudioService.has_music("battle"), "боевая тема загружена")
	check_true(AudioService.has_sfx("click"), "звук клика загружен")
	main.queue_free()
	await _frames(2)

	# --- Готовим деревню с защитами и воином, запускаем тренировочный бой ---
	state.resources = {"melnik": 100000, "badlight": 100000}
	var brewery_up := state.upgrade_building(int(state.brewery()["id"]))
	check_true(bool(brewery_up.get("ok", false)), "Пивоварня улучшена до 2-го уровня")
	var placements := [
		["bar", Vector2i(24, 5)], ["cannon", Vector2i(15, 10)],
		["crane", Vector2i(12, 10)], ["altar", Vector2i(14, 12)],
	]
	for item in placements:
		var placed := state.place_building(str(item[0]), item[1])
		check_true(bool(placed.get("ok", false)), "постройка %s: %s" % [str(item[0]), str(placed.get("message", ""))])
	var trained := state.train_unit("kirill")
	check_true(bool(trained.get("ok", false)), "Кирилл нанят для боя")
	var battle := BattleService.start_training(state.balance, state, 3)
	check_true(battle != null, "тренировочный бой создан")
	var scene = BATTLE_SCENE.instantiate()
	add_child(scene)
	await _frames(4)
	scene.set_process(false)
	check_true(bool(scene.get_node("World").y_sort_enabled), "мир боя сортируется по Y")
	check_true(bool(scene.actors.y_sort_enabled), "слой Actors (постройки и бойцы) сортируется по Y")
	check_true(int(scene.decor.z_index) < int(scene.actors.z_index), "декор боя лежит ниже построек и бойцов")
	check_eq(int(scene.decor.get("tree_count")), 16, "в бою та же ренессансная декорация с кипарисами")
	check_true(scene.occlusion != null, "слой силуэтов скрытых бойцов создан")
	check_eq(AudioService.get_music_name(), "battle", "в бою зазвучала боевая тема")

	var brewery_view: Node2D = null
	var cannon_view: Node2D = null
	var cannon_id := -1
	for building_id in scene._building_views.keys():
		var view: Node2D = scene._building_views[building_id]
		if str(view.get("kind")) == "brewery":
			brewery_view = view
		elif str(view.get("kind")) == "cannon" and cannon_view == null:
			cannon_view = view
			cannon_id = int(building_id)
	check_true(brewery_view != null, "вид Пивоварни создан")
	check_true(cannon_view != null, "вид пушки создан")
	if brewery_view != null:
		var brewery_scene: Node2D = brewery_view.get("_brewery_visual")
		check_true(brewery_scene != null, "у Пивоварни 2-го уровня есть 3D-сцена Brewery")
		var brewery_sprite: Sprite2D = brewery_scene.get_node_or_null("Sprite2D") as Sprite2D if brewery_scene != null else null
		check_true(
			brewery_sprite != null and brewery_sprite.texture != null
			and brewery_sprite.texture.resource_path.ends_with("brewery_lvl2.png"),
			"на 2-м уровне показан отдельный 3D-спрайт с синими баннерами"
		)
		check_true(not bool(brewery_view.get("_animated")), "спрайту Пивоварни не нужна векторная анимация")
		check_true(bool(brewery_view.call("has_animation")), "Пивоварня в бою показывает 3D-анимацию пара и вывески")
		# В headless _draw может не вызываться; задаём верх силуэта для проверки геометрии.
		brewery_view.set("_last_art_top_y", -150.0)
		var base: Vector2 = brewery_view.position
		check_true(
			bool(scene.call("_is_position_occluded", base + Vector2(0.0, -60.0))),
			"точка за Пивоварней считается перекрытой"
		)
		check_true(
			not bool(scene.call("_is_position_occluded", base + Vector2(0.0, 20.0))),
			"точка перед Пивоварней не перекрыта"
		)

	# --- Боец: высадка, вид со спины, способность, гибель ---
	var deployed: Dictionary = scene.battle.deploy_unit("kirill", Vector2i(4, 20))
	check_true(bool(deployed.get("ok", false)), "Кирилл высажен вдали от зданий")
	var unit_id := int(deployed.get("id", -1))
	scene.call("_sync_views", 0.05)
	var unit_view: Node2D = scene._unit_views.get(unit_id)
	check_true(unit_view != null, "вид воина создан в слое Actors")
	if unit_view != null:
		check_true(
			unit_view.get_signal_connection_list("attack_sound").size() > 0,
			"звук удара привязан к анимации воина"
		)
		scene.battle.units[unit_id]["facing"] = Vector2(0, -1)
		scene.call("_sync_views", 0.05)
		check_true(bool(unit_view.get("_back_view")), "воин, идущий в глубину, показан со спины")
		check_true(not bool(unit_view.get("_flip")), "направление вверх-вправо без зеркала")
		scene.battle.units[unit_id]["facing"] = Vector2(0, 1)
		scene.call("_sync_views", 0.05)
		check_true(bool(unit_view.get("_flip")), "направление вниз-влево зеркалится")
		check_true(not bool(unit_view.get("_back_view")), "направление вниз-влево показано спереди")
		AudioService.reset_stats()
		scene.call("_play_ability_event", {
			"side": "attacker", "unit_id": unit_id, "kind": "egor", "ability": "cork_volley",
		})
		check_true(float(unit_view.get("_cast_time")) > 0.0, "способность запускает анимацию воина")
		check_eq(AudioService.get_sfx_count("ability_volley"), 1, "звук Дальнего залпа сыграл по событию")
		check_eq(
			int((scene.effects.get("ability_kinds_spawned") as Dictionary).get("cork_volley", 0)), 1,
			"Дальний залп показывает свою сине-золотую вспышку"
		)
		var attack_effects_before := int(scene.effects.get("unit_attacks_spawned"))
		scene.battle.events.append({
			"type": "unit_attack", "unit_id": unit_id, "kind": "kirill",
			"from": scene.battle.units[unit_id]["pos"], "to": Vector2(4.0, 2.0),
			"target_kind": "building", "target_id": 1, "against_wall": false, "boosted": false,
		})
		scene.call("_process_events")
		check_eq(int(scene.effects.get("unit_attacks_spawned")), attack_effects_before + 1, "сцена показывает отдельный эффект атаки воина")
		check_eq(int((scene.effects.get("attack_kinds_spawned") as Dictionary).get("kirill", 0)), 1, "атака Кирилла получила свой след-таран")

	# --- Анимации зданий в бою: пушка целится, стреляет и перестаёт целиться ---
	if cannon_view != null and unit_view != null and unit_id != -1:
		check_true(bool(cannon_view.call("has_animation")), "у пушки в бою есть анимация башни")
		scene.battle.buildings[cannon_id]["active"] = true
		scene.battle.buildings[cannon_id]["target_unit_id"] = unit_id
		scene.call("_sync_views", 0.05)
		check_true(bool(cannon_view.call("get_anim_is_aiming")), "активная пушка получает цель для поворота башни")
		var yaw_before := int(cannon_view.call("get_anim_yaw_index"))
		for index in range(12):
			scene.call("_sync_views", 0.05)
			cannon_view.call("_process", 0.05)
		check_true(int(cannon_view.call("get_anim_yaw_index")) != yaw_before, "башня доворачивается к выбранной цели")
		scene.battle.buildings[cannon_id]["target_unit_id"] = -1
		scene.call("_sync_views", 0.05)
		check_true(not bool(cannon_view.call("get_anim_is_aiming")), "без цели пушка перестаёт целиться")
		var shots_before := int(scene.effects.get("cannon_shots_spawned"))
		scene.battle.events.append({
			"type": "defense_fire", "defense_id": cannon_id, "defense_kind": "cannon",
			"target_unit_id": unit_id, "from": Vector2(15.0, 10.0), "to": Vector2(4.0, 20.0),
			"splash_radius": 1.0, "salvo": false,
		})
		scene.call("_process_events")
		check_eq(int(scene.effects.get("cannon_shots_spawned")), shots_before + 1, "выстрел пушки показан эффектом")
		check_eq(str(cannon_view.call("get_anim_state")), "fire", "событие defense_fire включает анимацию выстрела пушки")

	# --- Разрушение постройки: звук, обломки и пивная лужа ---
	AudioService.reset_stats()
	var rubble_before := int(scene.get("_rubble_count"))
	if cannon_view != null:
		scene.call("_on_building_destroyed", {"id": cannon_id, "kind": "cannon"})
		check_eq(AudioService.get_sfx_count("building_destroyed"), 1, "звук разрушения сыграл по событию")
		check_eq(int(scene.get("_rubble_count")), rubble_before + 1, "обломки добавлены на поле")
		var found_puddle := false
		for child in scene.actors.get_children():
			var puddle_flag = child.get("has_beer_puddle")
			if puddle_flag != null and bool(puddle_flag):
				found_puddle = true
				break
		check_true(found_puddle, "под обломками есть пивная лужа")
	else:
		check_true(false, "пушка для проверки разрушения не найдена")

	# --- Гибель бойца: анимация падения и звук ---
	if unit_view != null:
		AudioService.reset_stats()
		scene.call("_on_unit_died", {"unit_id": unit_id, "kind": "kirill"})
		check_true(bool(unit_view.get("_dying")), "вид воина запускает анимацию гибели")
		check_true(not scene._unit_views.has(unit_id), "погибший воин убран из активных видов")
		check_eq(AudioService.get_sfx_count("unit_died"), 1, "звук гибели сыграл по событию")

	scene.queue_free()
	await _frames(3)
	BattleService.clear()

	# --- Возврат в деревню переключает музыку обратно ---
	var main_again = MAIN_SCENE.instantiate()
	add_child(main_again)
	await _frames(4)
	main_again.set_process(false)
	check_eq(AudioService.get_music_name(), "village", "после боя снова звучит тема деревни")
	main_again.queue_free()
	await _frames(2)
	VillageService.use_save_path(SAVE_PATH)
	SaveStore.delete_all(SAVE_PATH)
	await _finish()


func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame


func _finish() -> void:
	print("ИТОГ: проверок %d, провалено %d" % [checks, failures.size()])
	if failures.is_empty():
		print("ALL STAGE 8 GRAPHICS CHECKS PASSED.")
	else:
		print("STAGE 8 GRAPHICS CHECKS FAILED:")
		for message in failures:
			print("  [FAIL] %s" % message)
	get_tree().quit(0 if failures.is_empty() else 1)


func check_true(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	checks += 1
	if actual != expected:
		failures.append("%s: ожидалось «%s», получено «%s»" % [
			message if message != "" else "равенство", str(expected), str(actual)
		])
