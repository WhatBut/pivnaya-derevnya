extends "res://tests/test_case.gd"
## Новые 3D-воины: спрайт-листы по направлениям и состояниям, переключение
## кадров в UnitView, отдельные визуализации каждой атаки и каждой способности.

const UNIT_VIEW_SCRIPT: Script = preload("res://scenes/battle/unit_view.gd")
const UNIT_SPRITES: Script = preload("res://scenes/battle/unit_sprites.gd")
const BATTLE_EFFECTS_SCRIPT: Script = preload("res://scenes/battle/battle_effects.gd")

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


func test_warrior_sprite_manifest_has_all_animations():
	UNIT_SPRITES.clear_cache()
	var manifest: Dictionary = UNIT_SPRITES.manifest()
	check_eq((manifest.get("warriors", {}) as Dictionary).size(), 4, "в каталоге четыре воина")
	check_eq(UNIT_SPRITES.STATES, ["idle", "walk", "attack", "ability", "death"], "пять состояний анимации")
	var expected_frames := {"idle": 4, "walk": 6, "attack": 6, "ability": 6, "death": 6}
	for state in expected_frames.keys():
		check_eq(UNIT_SPRITES.frame_count(str(state)), int(expected_frames[state]), "кадров в ленте %s" % state)
	var frame_size: Vector2 = UNIT_SPRITES.frame_size_px()
	check_eq(frame_size, Vector2(512.0, 512.0), "кадры анимации 512 × 512")
	check_vec(UNIT_SPRITES.anchor_px(), Vector2(256.0, 342.0), 0.001, "якорь основания как у построек 512 px")
	check_true(is_equal_approx(UNIT_SPRITES.display_scale(), 0.5), "кадры масштабируются вдвое, как постройки")
	var seen_paths := {}
	for kind in UNIT_SPRITES.WARRIOR_KINDS:
		check_true(UNIT_SPRITES.has_warrior(str(kind)), "есть спрайты воина %s" % kind)
		for direction in range(4):
			for state in UNIT_SPRITES.STATES:
				var path: String = UNIT_SPRITES.sheet_path(str(kind), direction, str(state))
				check_true(not path.is_empty(), "лента %s: направление %d, %s" % [kind, direction, state])
				seen_paths[path] = true
				var texture: Texture2D = load(path) as Texture2D
				check_true(texture != null, "текстура %s загружается" % path)
				if texture != null:
					var frames: int = UNIT_SPRITES.frame_count(str(state))
					check_vec(texture.get_size(), Vector2(frame_size.x * float(frames), frame_size.y), 0.001, "размер ленты %s: %d кадров" % [kind, frames])
	check_eq(seen_paths.size(), 80, "80 уникальных лент: 4 воина × 4 направления × 5 состояний")


func test_unit_view_switches_direction_states_and_frames():
	for kind in UNIT_SPRITES.WARRIOR_KINDS:
		var view: Node2D = UNIT_VIEW_SCRIPT.new()
		_root().add_child(view)
		view.call("setup", data, _unit_dictionary(str(kind), Vector2(1, 0)))
		var facings: Array[Vector2] = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
		for index in range(4):
			view.call("sync_visual", _unit_dictionary(str(kind), facings[index]), false, 0.05)
			check_eq(int(view.call("get_direction_index")), index, "%s: направление %d" % [kind, index])
			var idle_texture: Texture2D = view.call("get_sprite_texture")
			check_true(idle_texture != null, "%s: текстура покоя для направления %d" % [kind, index])
			if idle_texture != null:
				check_true(idle_texture.resource_path.ends_with("%s_d%d_idle.png" % [kind, index]), "%s: лента покоя направления %d" % [kind, index])
		# Ходьба: кадр меняется по мере движения.
		view.call("sync_visual", _unit_dictionary(str(kind), Vector2(1, 0), "moving"), false, 0.12)
		check_eq(str(view.call("get_sprite_state")), "walk", "%s: состояние ходьбы показывает ленту walk" % kind)
		var walk_frame_before := int(view.call("get_sprite_frame"))
		view.call("sync_visual", _unit_dictionary(str(kind), Vector2(1, 0), "moving"), false, 0.30)
		var walk_frame_after := int(view.call("get_sprite_frame"))
		check_true(walk_frame_after != walk_frame_before, "%s: кадр ходьбы сменился" % kind)
		var walk_texture: Texture2D = view.call("get_sprite_texture")
		check_true(walk_texture != null and walk_texture.resource_path.ends_with("%s_d0_walk.png" % kind), "%s: лента ходьбы" % kind)
		# Атака: отдельная лента.
		view.call("sync_visual", _unit_dictionary(str(kind), Vector2(1, 0), "attacking"), false, 0.12)
		check_eq(str(view.call("get_sprite_state")), "attack", "%s: атака показывает ленту attack" % kind)
		var attack_texture: Texture2D = view.call("get_sprite_texture")
		check_true(attack_texture != null and attack_texture.resource_path.ends_with("%s_d0_attack.png" % kind), "%s: лента атаки" % kind)
		var attack_frame_before := int(view.call("get_sprite_frame"))
		view.call("sync_visual", _unit_dictionary(str(kind), Vector2(1, 0), "attacking"), false, 0.35)
		check_true(int(view.call("get_sprite_frame")) != attack_frame_before, "%s: кадр атаки сменился" % kind)
		# Способность: лента ability, потом возврат к покою.
		view.call("play_ability")
		check_eq(str(view.call("get_sprite_state")), "ability", "%s: способность показывает ленту ability" % kind)
		var ability_texture: Texture2D = view.call("get_sprite_texture")
		check_true(ability_texture != null and ability_texture.resource_path.ends_with("%s_d0_ability.png" % kind), "%s: лента способности" % kind)
		view.call("sync_visual", _unit_dictionary(str(kind), Vector2(1, 0), "idle"), false, 0.30)
		check_eq(str(view.call("get_sprite_state")), "ability", "%s: способность ещё проигрывается" % kind)
		view.call("sync_visual", _unit_dictionary(str(kind), Vector2(1, 0), "idle"), false, 0.40)
		check_eq(str(view.call("get_sprite_state")), "idle", "%s: после способности возвращается покой" % kind)
		# Гибель: лента death и фаза падения.
		view.call("play_death")
		check_eq(str(view.call("get_sprite_state")), "death", "%s: гибель показывает ленту death" % kind)
		view.call("_process", 0.30)
		var death_texture: Texture2D = view.call("get_sprite_texture")
		check_true(death_texture != null and death_texture.resource_path.ends_with("%s_d0_death.png" % kind), "%s: лента гибели" % kind)
		check_true(int(view.call("get_sprite_frame")) > 0, "%s: кадр гибели продвинулся" % kind)
		view.free()


func test_each_attack_and_ability_gets_its_own_effect():
	var effects: Node2D = BATTLE_EFFECTS_SCRIPT.new()
	_root().add_child(effects)
	effects.call("configure", Vector2i(70, 70), Vector2i(64, 32))
	var attack_index := 0
	for kind in ["kirill", "egor", "lev", "artem"]:
		effects.call("spawn_unit_attack", kind, Vector2(4.0, 4.0), Vector2(6.0, 4.0))
		attack_index += 1
		check_eq(int(effects.get("unit_attacks_spawned")), attack_index, "каждая атака увеличивает счётчик эффектов")
		check_eq(int((effects.get("attack_kinds_spawned") as Dictionary).get(kind, 0)), 1, "атака %s имеет свой эффект" % kind)
	check_eq(int(effects.get("unit_attacks_spawned")), 4, "четыре разных вида атаки создают эффекты")
	check_eq((effects.get("_projectiles") as Array).size(), 1, "только Егор стреляет снарядом-пробкой")
	check_eq((effects.get("_strikes") as Array).size(), 3, "ближние бойцы создают следы удара")
	check_true(bool(effects.call("has_active_effects")), "эффекты атак активны")
	effects.call("_process", 2.0)
	check_true(not bool(effects.call("has_active_effects")), "эффекты атак завершаются")
	check_true(int(effects.get("splashes_spawned")) >= 4, "каждая атака дошла до вспышки попадания")
	for ability in ["lid_shield", "cork_volley", "barrel_boost", "ground_slam", "foam_salvo", "full_pressure"]:
		effects.call("spawn_ability_burst", ability, Vector2(4.0, 4.0), "")
		check_eq(int((effects.get("ability_kinds_spawned") as Dictionary).get(ability, 0)), 1, "способность %s имеет свою вспышку" % ability)
	check_eq(int(effects.get("ability_bursts_spawned")), 6, "все шесть способностей визуализированы")
	effects.call("spawn_ground_slam", Vector2(4.0, 4.0), 2.0, "artem")
	effects.call("spawn_ground_slam", Vector2(5.0, 4.0), 1.5, "lev")
	check_eq(int(effects.get("slams_spawned")), 2, "удары по области Артёма и Льва создают эффекты")
	effects.call("_process", 2.0)
	check_true(not bool(effects.call("has_active_effects")), "вспышки способностей завершаются")
	effects.free()


func _make_battle(army_kind: String) -> BattleState:
	var state := VillageState.create_new(data)
	state.army = {"kirill": 0, "egor": 0, "lev": 0}
	state.army[army_kind] = 1
	var battle := BattleState.create_training(data, state, 9)
	battle.buildings.clear()
	battle._occupancy.clear()
	battle.units.clear()
	battle.artem.clear()
	battle.events.clear()
	battle.command_log.clear()
	battle.ticks = 0
	battle.outcome = "ongoing"
	battle.next_unit_id = 1
	# Сцена проверяет события атак; бойцы ставятся вплотную к Бару служебно.
	battle.deploy_buffer_radius = 0.0
	battle.reserve = {"kirill": 0, "egor": 0, "lev": 0}
	battle.reserve[army_kind] = 1
	var fp := BuildingRules.footprint(data, "bar")
	var hp := 100000
	battle.buildings[1] = {
		"id": 1, "kind": "bar", "origin": Vector2i(1, 1), "size": fp, "level": 1,
		"hp": hp, "max_hp": hp, "alive": true, "is_wall": false,
	}
	for dy in range(fp.y):
		for dx in range(fp.x):
			battle._occupancy[Vector2i(1 + dx, 1 + dy)] = 1
	battle._ensure_defense_data()
	return battle


func test_basic_attacks_emit_visual_events():
	for kind in ["kirill", "egor", "lev"]:
		var battle := _make_battle(str(kind))
		var deployed: Dictionary = battle.deploy_unit(str(kind), Vector2i(4, 3))
		check_true(bool(deployed.get("ok", false)), "%s высажен для проверки события атаки" % kind)
		battle.advance_ticks(25)
		var attack_event: Dictionary = {}
		for event in battle.events:
			if str(event.get("type", "")) == "unit_attack" and str(event.get("kind", "")) == kind:
				attack_event = event
				break
		check_true(not attack_event.is_empty(), "%s: базовая атака сообщает сцене отдельное событие" % kind)
		if not attack_event.is_empty():
			check_eq(str(attack_event.get("target_kind", "")), "building", "%s: событие указывает цель-постройку" % kind)
			check_true(attack_event.has("from") and attack_event.has("to"), "%s: у события есть точки для эффекта" % kind)
			check_eq(bool(attack_event.get("boosted", true)), false, "%s: обычная атака не усилена" % kind)
