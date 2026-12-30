extends "res://tests/test_case.gd"
## Этап 8: четыре диагональных направления бойца, анимации способности и
## гибели, геометрия перекрытия бойца постройкой, пивная лужа под обломками,
## декорации деревни (кипарисы, кашпо, площадь).

const UNIT_VIEW_SCRIPT: Script = preload("res://scenes/battle/unit_view.gd")
const BUILDING_VIEW_SCRIPT: Script = preload("res://scenes/world/building_view.gd")
const RUBBLE_VIEW_SCRIPT: Script = preload("res://scenes/battle/rubble_view.gd")
const DECOR_SCRIPT: Script = preload("res://scenes/world/decor_layer.gd")
const BREWERY_SCENE: PackedScene = preload("res://scenes/buildings/brewery.tscn")
const BUILDING_SPRITES = preload("res://scenes/buildings/building_sprites.gd")
const BUILDINGS_LAYER_SCRIPT: Script = preload("res://scenes/world/buildings_layer.gd")
const WALL_CONNECTIONS_SCRIPT: Script = preload("res://scenes/world/wall_connections.gd")

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


func _unit_dictionary(kind: String, facing: Vector2, state: String = "idle") -> Dictionary:
	var fighter: Dictionary = (data["fighters"] as Dictionary)[kind] as Dictionary
	return {
		"id": 1, "kind": kind, "hp": int(fighter["hp"]), "max_hp": int(fighter["hp"]),
		"state": state, "facing": facing, "shield_ticks": 0, "volley_ticks": 0, "long_shots_left": 0,
		"boost_ready": false, "slow_ticks": 0, "stun_ticks": 0, "ability_cooldown": 0,
		"windup_ticks": 0,
	}


func _unit_view(kind: String, facing: Vector2, state: String = "idle") -> Node2D:
	var view: Node2D = UNIT_VIEW_SCRIPT.new()
	_root().add_child(view)
	view.call("setup", data, _unit_dictionary(kind, facing, state))
	return view


func test_fighter_has_four_distinct_diagonal_directions():
	var view := _unit_view("kirill", Vector2(1, 0))
	var cases: Array = [
		[Vector2(1, 0), false, false, "вниз-вправо"],
		[Vector2(0, 1), true, false, "вниз-влево"],
		[Vector2(-1, 0), true, true, "вверх-влево"],
		[Vector2(0, -1), false, true, "вверх-вправо"],
	]
	var seen: Dictionary = {}
	for item in cases:
		var unit := _unit_dictionary("kirill", item[0])
		view.call("sync_visual", unit, false, 0.1)
		var flip := bool(view.get("_flip"))
		var back := bool(view.get("_back_view"))
		check_eq(flip, bool(item[1]), "зеркало для направления %s" % str(item[3]))
		check_eq(back, bool(item[2]), "вид со спины для направления %s" % str(item[3]))
		seen["%s%s" % [str(flip), str(back)]] = true
	check_eq(seen.size(), 4, "четыре различных диагональных вида")
	for kind in ["kirill", "egor", "lev", "artem"]:
		var other := _unit_view(kind, Vector2(0, -1))
		check_true(bool(other.get("_back_view")), "%s умеет вид со спины" % kind)
		check_true(other.has_method("play_ability"), "%s имеет анимацию способности" % kind)
		check_true(other.has_method("play_death"), "%s имеет анимацию гибели" % kind)
		other.free()
	view.free()


func test_animations_move_attack_cast_and_death():
	var view := _unit_view("kirill", Vector2(1, 0), "moving")
	var before := float(view.get("_walk_phase"))
	var moving_unit := _unit_dictionary("kirill", Vector2(1, 0), "moving")
	view.call("sync_visual", moving_unit, false, 0.1)
	check_true(float(view.get("_walk_phase")) > before, "ходьба двигает фазу шага")
	check_true((view.call("add_offset") as Vector2).length() > 0.01, "ходьба смещает фигуру")
	var attacking_unit := _unit_dictionary("kirill", Vector2(1, 0), "attacking")
	view.call("sync_visual", attacking_unit, false, 0.1)
	check_eq(str(view.get("unit_state")), "attacking", "состояние атаки передано виду")
	check_true((view.call("add_offset") as Vector2).length() > 0.01, "атака выдвигает фигуру вперёд")
	view.call("play_ability")
	check_true(float(view.get("_cast_time")) > 0.0, "способность запускает анимацию")
	var cast_before := float(view.get("_cast_time"))
	view.call("sync_visual", attacking_unit, false, 0.15)
	check_true(float(view.get("_cast_time")) < cast_before, "анимация способности затухает")
	view.call("play_death")
	check_true(bool(view.get("_dying")), "гибель запускает анимацию падения")
	view.call("_process", 0.3)
	check_true(float(view.modulate.a) < 0.999 and float(view.modulate.a) > 0.0, "падающий воин становится полупрозрачным")
	view.free()


func test_building_occludes_body_point_behind_and_keeps_front_visible():
	var view: Node2D = BUILDING_VIEW_SCRIPT.new()
	_root().add_child(view)
	view.position = Vector2(100.0, 200.0)
	view.set("_a", 100.0)
	view.set("_last_art_top_y", -160.0)
	check_true(bool(view.call("is_occluding_body", Vector2(100.0, 150.0))), "боец за постройкой перекрыт")
	check_true(not bool(view.call("is_occluding_body", Vector2(100.0, 240.0))), "боец перед постройкой виден")
	check_true(not bool(view.call("is_occluding_body", Vector2(220.0, 150.0))), "боец далеко сбоку не перекрыт")
	check_true(not bool(view.call("is_occluding_body", Vector2(100.0, 30.0))), "точка выше силуэта не перекрыта")
	check_true(not bool(view.call("is_occluding_body", Vector2(100.0, 202.0))), "точка перед основанием не перекрыта")
	view.free()


func test_rubble_has_beer_puddle_and_decor_counts():
	var rubble: Node2D = RUBBLE_VIEW_SCRIPT.new()
	_root().add_child(rubble)
	rubble.call("setup", {
		"id": 7, "kind": "bar", "origin": Vector2i(10, 10), "size": Vector2i(2, 2),
		"is_wall": false,
	}, Vector2i(40, 40), Vector2i(64, 32))
	check_true(bool(rubble.get("has_beer_puddle")), "под обломками есть пивная лужа")
	check_true(rubble.position.y != 0.0, "обломки стоят на клетке постройки")
	check_eq(int(rubble.call("get_size_class")), 2, "для Бара 2×2 выбран спрайт руин 2×2")
	check_eq(int(rubble.call("get_variant")), 1, "вариант руин зависит от id постройки")
	var rubble_texture: Texture2D = rubble.call("get_rubble_texture")
	check_true(rubble_texture != null, "3D-спрайт руин загружается")
	if rubble_texture != null:
		check_eq(rubble_texture.get_size(), Vector2(512.0, 512.0), "руины — текстура 512×512")
		check_true(rubble_texture.resource_path.ends_with("rubble_2_2.png"), "выбран sprite руин rubble_2_2")
	rubble.free()
	var decor: Node2D = DECOR_SCRIPT.new()
	_root().add_child(decor)
	decor.call("configure", Vector2i(70, 70), Vector2i(64, 32), Vector2i(60, 60))
	check_eq(int(decor.get("tree_count")), 16, "кипарисы расставлены")
	check_eq(int(decor.get("olive_count")), 32, "оливковые рощи расставлены по внешней полосе")
	check_eq(int(decor.get("pot_count")), 4, "кашпо на углах площади")
	check_approx(float(decor.get("plaza_radius")), 7.6, 0.001, "радиус мощёной площади")
	decor.free()


func test_brewery_sprite_scene_anchor_size_and_y_sort():
	var brewery: Node2D = BREWERY_SCENE.instantiate()
	_root().add_child(brewery)
	check_eq(str(brewery.name), "Brewery", "сцена называется Brewery")
	check_true(brewery.y_sort_enabled, "Y-сортировка включена на корне Brewery")
	var sprite: Sprite2D = brewery.get_node_or_null("Sprite2D") as Sprite2D
	check_true(sprite != null, "в сцене есть Sprite2D")
	if sprite != null:
		check_true(sprite.texture != null, "у Sprite2D есть текстура пивоварни")
		if sprite.texture != null:
			check_eq(sprite.texture.get_size(), Vector2(512.0, 512.0), "игровой спрайт высокого разрешения 512 × 512")
		check_eq(int(sprite.texture_filter), CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "включена линейная фильтрация с мипмапами")
		var anchor_px: Vector2 = brewery.get_meta("base_anchor_px", Vector2.ZERO)
		check_vec(anchor_px, Vector2(256.0, 342.0), 0.01, "якорь — центр основания в текстуре 512 × 512")
		check_vec(sprite.get_rect().position + anchor_px, Vector2.ZERO, 0.01, "центр основания спрайта совпадает с опорной точкой (0, 0)")
		check_vec(brewery.get_meta("base_footprint_px", Vector2.ZERO), Vector2(512.0, 256.0), 0.01, "основание занимает ромб 4 × 4 клетки (512 × 256 px)")
		check_approx(float(brewery.get_meta("art_top_px", 0.0)), BUILDING_SPRITES.art_top_px("brewery", 1), 0.01, "верх спрайта для подписей и HP")
	brewery.free()


func test_brewery_level_two_uses_its_own_3d_sprite():
	var view: Node2D = BUILDING_VIEW_SCRIPT.new()
	_root().add_child(view)
	var building := {
		"id": 1, "kind": "brewery", "level": 1, "origin": Vector2i(18, 18),
	}
	view.call("setup", data, building, Vector2i(40, 40), Vector2i(64, 32))
	check_true(view.get("_brewery_visual") != null, "на 1-м уровне создан спрайтовый вид Brewery")
	check_true(view.get_node_or_null("Brewery/Sprite2D") != null, "спрайт Пивоварни — дочерний узел вида")
	check_true(not bool(view.get("_animated")), "у спрайтовой Пивоварни 1-го уровня нет векторной анимации")
	var expected_level_one_top := -235.0 + BUILDING_SPRITES.world_art_top_px("brewery", 1)
	check_approx(float(view.get("_brewery_art_top_y")), expected_level_one_top, 0.01, "верх спрайта пересчитан для подписей и HP")
	var level_one_sprite: Sprite2D = view.get_node("Brewery/Sprite2D") as Sprite2D
	check_true(level_one_sprite.texture.resource_path.ends_with("brewery_lvl1.png"), "на 1-м уровне — текстура brewery_lvl1.png")
	var level_one_texture: Texture2D = level_one_sprite.texture

	building["level"] = 2
	view.call("setup", data, building, Vector2i(40, 40), Vector2i(64, 32))
	check_true(view.get("_brewery_visual") != null, "после улучшения остаётся та же 3D-сцена Brewery")
	var level_two_sprite: Sprite2D = view.get_node_or_null("Brewery/Sprite2D") as Sprite2D
	check_true(level_two_sprite != null and level_two_sprite.texture != null, "у 2-го уровня есть текстура с синими баннерами")
	if level_two_sprite != null and level_two_sprite.texture != null:
		check_true(level_two_sprite.texture.resource_path.ends_with("brewery_lvl2.png"), "на 2-м уровне — отдельный спрайт brewery_lvl2.png")
		check_true(level_two_sprite.texture != level_one_texture, "текстура Пивоварни меняется при улучшении")
	var expected_top := -235.0 + BUILDING_SPRITES.world_art_top_px("brewery", 2)
	check_approx(float(view.get("_brewery_art_top_y")), expected_top, 0.01, "верх спрайта 2-го уровня берётся из каталога")
	check_approx(float(view.get("_last_art_top_y")), expected_top, 0.01, "подписи и HP используют новый верх спрайта")
	check_true(not bool(view.get("_animated")), "у Пивоварни 2-го уровня нет отдельной векторной анимации")

	building["level"] = 1
	view.call("setup", data, building, Vector2i(40, 40), Vector2i(64, 32))
	var returned_sprite: Sprite2D = view.get_node("Brewery/Sprite2D") as Sprite2D
	check_true(returned_sprite.texture.resource_path.ends_with("brewery_lvl1.png"), "при возврате на 1-й уровень текстура снова brewery_lvl1.png")
	check_true(not bool(view.get("_animated")), "после возврата на 1-й уровень анимация не включается")
	view.free()


func test_all_other_building_views_use_3d_sprites():
	var kinds: Array[String] = [
		"melnik_well", "badlight_well", "melnik_storage", "badlight_storage",
		"bar", "cannon", "crane", "altar", "wall",
	]
	for kind in kinds:
		var view: Node2D = BUILDING_VIEW_SCRIPT.new()
		_root().add_child(view)
		var building := {"id": 1, "kind": kind, "level": 1, "origin": Vector2i(18, 18)}
		view.call("setup", data, building, Vector2i(40, 40), Vector2i(64, 32))
		var sprite: Sprite2D = view.get_node_or_null("BuildingSprite") as Sprite2D
		check_true(sprite != null, "%s: создан дочерний спрайт BuildingSprite" % kind)
		if sprite != null:
			check_true(sprite.texture != null, "%s: текстура загружена" % kind)
			if sprite.texture != null:
				check_eq(sprite.texture.get_size(), Vector2(512.0, 512.0), "%s: текстура 512 × 512" % kind)
				check_true(sprite.texture == BUILDING_SPRITES.texture(kind, 1), "%s: выбрана текстура из каталога" % kind)
			check_vec(
				sprite.offset,
				Vector2(0.0, BUILDING_SPRITES.DESIGN_OFFSET_Y * sprite.texture.get_size().x / BUILDING_SPRITES.DESIGN_SIZE.x),
				0.01, "%s: смещение спрайта для якоря (масштабировано под 512 px)" % kind
			)
			check_eq(int(sprite.texture_filter), CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "%s: фильтрация с мипмапами" % kind)
			var center: Vector2 = view.get("_c")
			var anchor: Vector2 = BUILDING_SPRITES.anchor_px()
			check_vec(sprite.position + sprite.get_rect().position + anchor, center, 0.01, "%s: якорь в центре основания" % kind)
		check_true(not bool(view.get("_animated")), "%s: спрайт не требует векторной анимации" % kind)
		check_approx(float(view.get("_last_art_top_y")), float(view.get("_building_art_top_y")), 0.01, "%s: верх силуэта рассчитан сразу" % kind)
		check_true(view.get("_brewery_visual") == null, "%s: не используется сцена Brewery" % kind)
		view.free()


func test_wall_modules_connect_to_neighbours():
	var state := VillageState.create_new(data)
	state.resources = {"melnik": 1000000, "badlight": 1000000}
	check_true(bool(state.upgrade_building(int(state.brewery()["id"]))["ok"]), "Пивоварня 2 для синих стен")
	var cells: Array[Vector2i] = [
		Vector2i(29, 31), Vector2i(30, 31), Vector2i(31, 31), Vector2i(31, 32),
	]
	var ids: Array[int] = []
	for cell in cells:
		var placed := state.place_building("wall", cell)
		check_true(bool(placed.get("ok", false)), "стена в %s поставлена" % str(cell))
		ids.append(int(placed.get("id", -1)))
	var layer: Node2D = BUILDINGS_LAYER_SCRIPT.new()
	_root().add_child(layer)
	layer.call("configure", data, Vector2i(70, 70), Vector2i(64, 32))
	layer.call("sync", state)
	var expected_masks := {0: 1, 1: 3, 2: 6, 3: 8}
	# Узел (31,31) — угол, его сосед (31,32) — конец. У угла степень выше, поэтому
	# тумба остаётся на углу, а у соседнего конца скрывается.
	var expected_posts := {0: true, 1: false, 2: true, 3: false}
	for index in range(cells.size()):
		var view: Node2D = layer.call("view_for", ids[index])
		check_true(view != null, "вид стены %s создан" % str(cells[index]))
		if view == null:
			continue
		check_eq(int(view.call("get_wall_mask")), expected_masks[index], "маска соединений стены %s" % str(cells[index]))
		var post: Sprite2D = view.get_node_or_null("BuildingSprite") as Sprite2D
		check_true(post != null, "у стены есть центральная тумба")
		if post != null:
			check_vec(post.scale, Vector2(0.5, 0.5), 0.001, "тумба стены масштабирована под 512 px")
			check_true(post.texture != null and post.texture.resource_path.ends_with("wall_lvl1.png"), "тумба использует wall_lvl1")
			check_eq(
				post.visible, expected_posts[index],
				"тумба %s: на прямом участке скрыта, вплотную к углу остаётся одна" % str(cells[index])
			)
		var straight_sprite: Sprite2D = view.get_node_or_null("WallStraight") as Sprite2D
		if expected_masks[index] == 3:
			check_true(straight_sprite != null and straight_sprite.visible, "на прямой стене %s видна цельная плита" % str(cells[index]))
			if straight_sprite != null:
				check_true(straight_sprite.texture != null and straight_sprite.texture.resource_path.ends_with("wall_straight_x_lvl1.png"), "прямой пролёт использует wall_straight_x")
				check_vec(straight_sprite.scale, Vector2(0.5, 0.5), 0.001, "прямая плита масштабирована под 512 px")
	# Угловая стена (31,31) соединяется влево и вниз по сетке; секции +x и -y скрыты.
	var corner: Node2D = layer.call("view_for", ids[2])
	var corner_arm_xpos := corner.get_node_or_null("WallArmXPos") as Sprite2D
	var corner_arm_xneg := corner.get_node_or_null("WallArmXNeg") as Sprite2D
	var corner_arm_ypos := corner.get_node_or_null("WallArmYPos") as Sprite2D
	var corner_arm_yneg := corner.get_node_or_null("WallArmYNeg") as Sprite2D
	check_true(corner_arm_xpos != null and corner_arm_ypos != null, "у стены созданы секции четырёх направлений")
	if corner_arm_xpos != null and corner_arm_ypos != null:
		check_true(not corner_arm_xpos.visible, "секция +x у угловой стены скрыта — соседа справа нет")
		check_true(corner_arm_xneg.visible, "секция -x видна — сосед слева есть")
		check_true(corner_arm_ypos.visible, "секция +y видна — сосед снизу по сетке есть")
		check_true(not corner_arm_yneg.visible, "секция -y скрыта — соседа сверху нет")
		check_true(corner_arm_ypos.texture != null and corner_arm_ypos.texture.resource_path.ends_with("wall_arm_yp_lvl1.png"), "для +y используется отдельный спрайт секции")
		check_vec(corner_arm_ypos.scale, Vector2(0.5, 0.5), 0.001, "секция стены масштабирована под 512 px")
	# На прямом участке (30,31) секции скрыты: рисоваться должна одна цельная плита.
	var middle_view: Node2D = layer.call("view_for", ids[1])
	for arm_name in ["WallArmXPos", "WallArmXNeg", "WallArmYPos", "WallArmYNeg"]:
		var straight_arm := middle_view.get_node_or_null(arm_name) as Sprite2D
		check_true(straight_arm == null or not straight_arm.visible, "на прямой стене не рисуются полусекции (%s)" % arm_name)
	# Секция -y — собственный рендер: без зеркальных поворотов, с тем же якорем.
	var top_wall: Node2D = layer.call("view_for", ids[3])
	var top_yneg := top_wall.get_node_or_null("WallArmYNeg") as Sprite2D
	check_true(top_yneg != null and top_yneg.visible, "у верхней стены видна секция -y")
	if top_yneg != null:
		check_true(not top_yneg.flip_h and not top_yneg.flip_v, "секция -y не зеркалится — это отдельный рендер")
		check_true(top_yneg.texture != null and top_yneg.texture.resource_path.ends_with("wall_arm_yn_lvl1.png"), "секция -y использует собственную текстуру yn")
		check_vec(top_yneg.offset, Vector2(0.0, -86.0), 0.01, "у секции общее смещение якоря")
	# После улучшения средней стены её тумба и секции меняются на синие.
	var upgraded := state.upgrade_building(ids[1])
	check_true(bool(upgraded.get("ok", false)), "средняя стена улучшена до синей")
	layer.call("sync", state)
	var middle: Node2D = layer.call("view_for", ids[1])
	var middle_post: Sprite2D = middle.get_node("BuildingSprite") as Sprite2D
	check_true(middle_post.texture.resource_path.ends_with("wall_lvl2.png"), "тумба средней стены стала синей")
	var middle_arm: Sprite2D = middle.get_node("WallArmXPos") as Sprite2D
	check_true(middle_arm.texture != null and middle_arm.texture.resource_path.ends_with("wall_arm_xp_lvl2.png"), "секции средней стены тоже стали синими")
	var middle_straight: Sprite2D = middle.get_node("WallStraight") as Sprite2D
	check_true(middle_straight.visible and middle_straight.texture != null and middle_straight.texture.resource_path.ends_with("wall_straight_x_lvl2.png"), "прямой пролёт после улучшения стал синей цельной плитой")
	check_true(not middle_post.visible, "на прямом пролёте тумба остаётся скрытой")
	check_eq(int(middle.call("get_wall_mask")), 3, "после улучшения маска соединений сохранилась")
	layer.free()
	state = null


func test_wall_connection_rules_avoid_adjacent_posts():
	# Прямая из трёх клеток с Т-разветвлением на правом конце.
	var walls := {
		Vector2i(10, 10): 1, Vector2i(11, 10): 2, Vector2i(12, 10): 3,
		Vector2i(12, 11): 4, Vector2i(12, 9): 5,
	}
	var connection: Dictionary = WALL_CONNECTIONS_SCRIPT.build(walls)
	var masks: Dictionary = connection["masks"]
	var posts: Dictionary = connection["posts"]
	check_eq(int(masks[Vector2i(10, 10)]), 1, "конец линии имеет одного соседа")
	check_eq(int(masks[Vector2i(11, 10)]), 3, "середина прямой — маска 3")
	check_eq(int(masks[Vector2i(12, 10)]), 14, "Т-узел имеет три направления: -x, +y, -y")
	check_true(bool(posts[Vector2i(10, 10)]), "тумба на свободном конце видна")
	check_true(not bool(posts[Vector2i(11, 10)]), "на прямой клетке тумбы нет")
	check_true(bool(posts[Vector2i(12, 10)]), "тумба на Т-развилке видна")
	check_true(not bool(posts[Vector2i(12, 11)]) and not bool(posts[Vector2i(12, 9)]), "соседние с Т-узлом концы уступают ему тумбу")
	# Квадрат 2×2: все четыре клетки — углы, но тумба должна остаться только одна.
	var square := {
		Vector2i(20, 20): 1, Vector2i(21, 20): 2, Vector2i(20, 21): 3, Vector2i(21, 21): 4,
	}
	var square_connection: Dictionary = WALL_CONNECTIONS_SCRIPT.build(square)
	var square_posts: Dictionary = square_connection["posts"]
	var shown := 0
	for cell in square_posts.keys():
		if bool(square_posts[cell]):
			shown += 1
	check_eq(shown, 1, "в квадрате 2×2 остаётся ровно одна тумба")
	for first in square.keys():
		for second in square.keys():
			if first == second:
				continue
			check_true(not (bool(square_posts[first]) and bool(square_posts[second])), "две соседние клетки не показывают тумбы одновременно")
	# Проверка прямых и узлов на большой сетке: соседние узлы не бывают оба с тумбой.
	var big := {}
	for x in range(0, 12):
		big[Vector2i(x, 5)] = x + 1
		if x in [3, 4, 8]:
			big[Vector2i(x, 6)] = 100 + x
	var big_connection: Dictionary = WALL_CONNECTIONS_SCRIPT.build(big)
	var big_posts: Dictionary = big_connection["posts"]
	for cell in big.keys():
		for neighbor in WALL_CONNECTIONS_SCRIPT.CARDINALS:
			if big_posts.has(cell + neighbor[0]):
				check_true(not (bool(big_posts[cell]) and bool(big_posts[cell + neighbor[0]])), "соседние узлы %s и %s не показывают две тумбы" % [str(cell), str(cell + neighbor[0])])


func test_sprite_manifest_covers_all_buildings_and_levels():
	var expected := {
		"brewery": [1, 2], "bar": [1, 2],
		"melnik_storage": [1, 2, 3, 4, 5, 6, 7, 8],
		"badlight_storage": [1, 2, 3, 4, 5, 6, 7, 8],
		"melnik_well": [1, 2, 3, 4], "badlight_well": [1, 2, 3, 4],
		"cannon": [1, 2], "crane": [1, 2], "altar": [1], "wall": [1, 2],
	}
	var unique_textures := {}
	for kind in expected.keys():
		for level in expected[kind]:
			var item: Dictionary = BUILDING_SPRITES.entry(kind, level)
			check_true(not item.is_empty(), "%s ур. %d: запись в каталоге есть" % [kind, level])
			var texture: Texture2D = BUILDING_SPRITES.texture(kind, level)
			check_true(texture != null, "%s ур. %d: текстура загружается" % [kind, level])
			if texture != null:
				check_eq(texture.get_size(), Vector2(512.0, 512.0), "%s ур. %d: размер 512 × 512" % [kind, level])
				unique_textures[texture.resource_path] = true
			check_approx(float(item.get("art_top_px", -1.0)), BUILDING_SPRITES.art_top_px(kind, level), 0.01, "%s ур. %d: верх спрайта в каталоге" % [kind, level])
			check_vec(BUILDING_SPRITES.anchor_px(), Vector2(256.0, 342.0), 0.01, "%s ур. %d: общий якорь" % [kind, level])
	check_eq(unique_textures.size(), 21, "в наборе 21 уникальный спрайт")
	check_eq(BUILDING_SPRITES.texture_size_px(), Vector2(512.0, 512.0), "манифест описывает текстуры 512 × 512")
	check_approx(BUILDING_SPRITES.display_scale(), 0.5, 0.0001, "логический растр 256 × 256 при текстуре 512 × 512")
	check_approx(BUILDING_SPRITES.world_art_top_px("brewery", 1), BUILDING_SPRITES.art_top_px("brewery", 1) * 0.5, 0.0001, "верх силуэта переводится в мировые пиксели")
	# Визуальные ступени: уровень меняет модель только там, где это задумано.
	check_true(BUILDING_SPRITES.resolve_key("bar", 1) != BUILDING_SPRITES.resolve_key("bar", 2), "Бар: два уровня — две модели")
	check_true(BUILDING_SPRITES.resolve_key("cannon", 1) != BUILDING_SPRITES.resolve_key("cannon", 2), "Пушка: два уровня — две модели")
	check_true(BUILDING_SPRITES.resolve_key("crane", 1) != BUILDING_SPRITES.resolve_key("crane", 2), "Кран: два уровня — две модели")
	check_true(BUILDING_SPRITES.resolve_key("wall", 1) != BUILDING_SPRITES.resolve_key("wall", 2), "Стены: жёлтая и синяя — разные модели")
	for resource in ["melnik", "badlight"]:
		var kind: String = resource + "_storage"
		check_eq(BUILDING_SPRITES.resolve_key(kind, 1), BUILDING_SPRITES.resolve_key(kind, 3), "%s: ур. 1–3 — первая ступень" % kind)
		check_eq(BUILDING_SPRITES.resolve_key(kind, 4), BUILDING_SPRITES.resolve_key(kind, 6), "%s: ур. 4–6 — вторая ступень" % kind)
		check_eq(BUILDING_SPRITES.resolve_key(kind, 7), BUILDING_SPRITES.resolve_key(kind, 8), "%s: ур. 7–8 — третья ступень" % kind)
		check_true(BUILDING_SPRITES.resolve_key(kind, 1) != BUILDING_SPRITES.resolve_key(kind, 4), "%s: вторая ступень отличается" % kind)
		check_true(BUILDING_SPRITES.resolve_key(kind, 4) != BUILDING_SPRITES.resolve_key(kind, 7), "%s: третья ступень отличается" % kind)
		var well_kind: String = resource + "_well"
		check_eq(BUILDING_SPRITES.resolve_key(well_kind, 1), BUILDING_SPRITES.resolve_key(well_kind, 2), "%s: ур. 1–2 — первая ступень" % well_kind)
		check_true(BUILDING_SPRITES.resolve_key(well_kind, 1) != BUILDING_SPRITES.resolve_key(well_kind, 3), "%s: ур. 3–4 — вторая ступень" % well_kind)
