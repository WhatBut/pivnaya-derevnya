extends "res://tests/test_case.gd"
## Сверка data/balance.json с таблицами ТЗ версии 1.1.

var data: Dictionary = {}


func before_each() -> void:
	if data.is_empty():
		data = Balance.load_file()


func test_file_loads_and_validates():
	check_true(not data.is_empty(), "balance.json читается как JSON-объект")
	var problems := Balance.validate(data)
	check_eq(problems.size(), 0, "структура баланса без ошибок: %s" % ", ".join(problems))
	check_eq(str(data["meta"]["spec_version"]), "1.1", "версия ТЗ")


func test_world_and_time():
	var world: Dictionary = data["world"]
	check_eq(int(world["width"]), 70, "ширина поля")
	check_eq(int(world["height"]), 70, "высота поля")
	check_eq(int(world["tile_width"]), 64, "ширина ромба")
	check_eq(int(world["tile_height"]), 32, "высота ромба")
	check_eq(int(world["building_zone"]["width"]), 60, "зона строительства")
	check_eq(int(world["building_zone"]["height"]), 60, "зона строительства")
	check_eq(int(data["time"]["ticks_per_second"]), 20, "тиков в секунду")
	check_approx(float(data["time"]["seconds_per_tick"]), 0.05, 0.00001, "длительность тика")


func test_start_resources_and_brewery():
	check_eq(int(data["resources"]["melnik"]["start"]), 500, "старт Мельника")
	check_eq(int(data["resources"]["badlight"]["start"]), 250, "старт Бадлайта")
	var brewery: Dictionary = data["brewery"]
	check_eq(brewery["size"], [4, 4], "размер Пивоварни")
	check_eq(int(brewery["capacity_per_resource"]["melnik"]), 1000, "вместимость Пивоварни: Мельник")
	check_eq(int(brewery["capacity_per_resource"]["badlight"]), 1000, "вместимость Пивоварни: Бадлайт")
	var level_one := Balance.level_entry(brewery["levels"], 1)
	var level_two := Balance.level_entry(brewery["levels"], 2)
	check_eq(int(level_one["hp"]), 2500, "здоровье Пивоварни 1")
	check_eq(level_one["upgrade_cost"], null, "стартовая Пивоварня бесплатна")
	check_eq(int(level_two["hp"]), 3500, "здоровье Пивоварни 2")
	check_eq(level_two["upgrade_cost"], {"melnik": 5000, "badlight": 2000}, "цена улучшения Пивоварни")


func test_storages_table():
	var storages: Dictionary = data["storages"]
	check_eq(storages["size"], [3, 3], "размер хранилища")
	check_eq(str(storages["types"]["melnik"]["cost_resource"]), "badlight", "хранилище Мельника улучшается за Бадлайт")
	check_eq(str(storages["types"]["badlight"]["cost_resource"]), "melnik", "хранилище Бадлайта улучшается за Мельник")
	var expected_hp := [400, 500, 600, 700, 800, 900, 1000, 1100]
	var expected_capacity := [1000, 1500, 2200, 3000, 4000, 5500, 7000, 9000]
	var expected_cost := [300, 500, 800, 1200, 1800, 2600, 3600, 5000]
	var levels: Array = storages["levels"]
	check_eq(levels.size(), 8, "число уровней хранилища")
	for index in range(levels.size()):
		var entry: Dictionary = levels[index]
		check_eq(int(entry["level"]), index + 1, "номер уровня хранилища")
		check_eq(int(entry["hp"]), expected_hp[index], "здоровье хранилища, уровень %d" % (index + 1))
		check_eq(int(entry["capacity"]), expected_capacity[index], "вместимость хранилища, уровень %d" % (index + 1))
		check_eq(int(entry["cost"]), expected_cost[index], "цена хранилища, уровень %d" % (index + 1))


func test_wells_table():
	var wells: Dictionary = data["wells"]
	check_eq(wells["size"], [2, 2], "размер скважины")
	check_eq(str(wells["types"]["melnik"]["cost_resource"]), "badlight", "скважина Мельника строится за Бадлайт")
	check_eq(str(wells["types"]["badlight"]["cost_resource"]), "melnik", "скважина Бадлайта строится за Мельник")
	check_eq(int(wells["test_production_multiplier"]), 10, "множитель добычи в тестовом режиме")
	var expected := [
		# hp, ёмкость, цена, Мельник/мин, Бадлайт/мин
		[400, 200, 150, 10, 5],
		[480, 200, 300, 15, 8],
		[580, 500, 700, 22, 11],
		[700, 500, 1400, 30, 15],
	]
	var levels: Array = wells["levels"]
	check_eq(levels.size(), 4, "число уровней скважины")
	for index in range(levels.size()):
		var entry: Dictionary = levels[index]
		var want: Array = expected[index]
		check_eq(int(entry["level"]), index + 1, "номер уровня скважины")
		check_eq(int(entry["hp"]), want[0], "здоровье скважины, уровень %d" % (index + 1))
		check_eq(int(entry["capacity"]), want[1], "накопление скважины, уровень %d" % (index + 1))
		check_eq(int(entry["cost"]), want[2], "цена скважины, уровень %d" % (index + 1))
		check_eq(int(entry["rate_per_minute"]["melnik"]), want[3], "Мельник в минуту, уровень %d" % (index + 1))
		check_eq(int(entry["rate_per_minute"]["badlight"]), want[4], "Бадлайт в минуту, уровень %d" % (index + 1))


func test_bar_and_walls():
	var bar: Dictionary = data["bar"]
	check_eq(bar["size"], [3, 3], "размер Бара")
	var bar_one: Dictionary = Balance.level_entry(bar["levels"], 1)
	var bar_two: Dictionary = Balance.level_entry(bar["levels"], 2)
	check_eq(int(bar_one["hp"]), 800, "здоровье Бара 1")
	check_eq(int(bar_one["army_slots"]), 30, "мест в армии, Бар 1")
	check_eq(bar_one["cost"], {"melnik": 400}, "цена Бара 1")
	check_eq(int(bar_two["hp"]), 1100, "здоровье Бара 2")
	check_eq(int(bar_two["army_slots"]), 45, "мест в армии, Бар 2")
	check_eq(bar_two["cost"], {"melnik": 2000, "badlight": 800}, "цена Бара 2")

	var walls: Dictionary = data["walls"]
	check_eq(walls["size"], [1, 1], "размер стены")
	check_eq(int(walls["types"]["yellow"]["hp"]), 400, "здоровье жёлтой стены")
	check_eq(walls["types"]["yellow"]["build_cost"], {"melnik": 50}, "цена жёлтой стены")
	check_eq(int(walls["types"]["blue"]["hp"]), 700, "здоровье синей стены")
	check_eq(walls["types"]["blue"]["upgrade_cost"], {"badlight": 100}, "улучшение синей стены")


func test_availability_by_brewery_level():
	var table: Dictionary = data["availability"]["by_brewery_level"]
	check_eq(table["1"]["walls"]["limit"], 30.0, "на Пивоварне 1 максимум 30 стен")
	check_eq(table["1"]["walls"]["allowed"], ["yellow"], "на Пивоварне 1 только жёлтые стены")
	check_eq(table["2"]["walls"]["limit"], 60.0, "на Пивоварне 2 максимум 60 стен")
	check_eq(table["2"]["walls"]["allowed"], ["yellow", "blue"], "на Пивоварне 2 открываются синие стены")
	var expected := {
		"1": {
			"melnik_wells": [2, 2], "badlight_wells": [2, 2],
			"melnik_storages": [2, 4], "badlight_storages": [2, 4],
			"cannon": [2, 1], "crane": [1, 1], "altar": [0, 0], "bar": [1, 1],
		},
		"2": {
			"melnik_wells": [4, 4], "badlight_wells": [4, 4],
			"melnik_storages": [2, 8], "badlight_storages": [2, 8],
			"cannon": [2, 2], "crane": [2, 2], "altar": [1, 1], "bar": [1, 2],
		},
	}
	for brewery_level in ["1", "2"]:
		for object_id in expected[brewery_level].keys():
			var entry: Dictionary = table[brewery_level][object_id]
			var want: Array = expected[brewery_level][object_id]
			check_eq(int(entry["limit"]), want[0], "%s, Пивоварня %s: лимит" % [object_id, brewery_level])
			check_eq(int(entry["max_level"]), want[1], "%s, Пивоварня %s: максимальный уровень" % [object_id, brewery_level])


func test_defenses_table():
	var defenses: Dictionary = data["defenses"]
	var cannon_one: Dictionary = Balance.level_entry(defenses["cannon"]["levels"], 1)
	var cannon_two: Dictionary = Balance.level_entry(defenses["cannon"]["levels"], 2)
	check_eq(defenses["cannon"]["size"], [2, 2], "размер пушки")
	check_eq(int(cannon_one["hp"]), 600, "здоровье пушки 1")
	check_eq(int(cannon_one["damage_per_shot"]), 90, "урон пушки 1 за выстрел")
	check_eq(int(cannon_one["shot_interval_ticks"]), 30, "интервал выстрела пушки")
	check_eq(int(cannon_one["damage_per_second"]), 60, "урон пушки 1 в секунду")
	check_eq(int(cannon_one["range"]), 8, "дальность пушки")
	check_eq(int(cannon_one["splash_radius"]), 1, "радиус взрыва пушки")
	check_eq(cannon_one["cost"], {"melnik": 500}, "цена пушки 1")
	check_eq(int(cannon_two["hp"]), 800, "здоровье пушки 2")
	check_eq(int(cannon_two["damage_per_shot"]), 120, "урон пушки 2 за выстрел")
	check_eq(int(cannon_two["damage_per_second"]), 80, "урон пушки 2 в секунду")
	check_eq(cannon_two["cost"], {"melnik": 1500}, "цена пушки 2")

	var crane_one: Dictionary = Balance.level_entry(defenses["crane"]["levels"], 1)
	var crane_two: Dictionary = Balance.level_entry(defenses["crane"]["levels"], 2)
	check_eq(defenses["crane"]["size"], [2, 2], "размер крана")
	check_eq(int(crane_one["hp"]), 500, "здоровье крана 1")
	check_eq(int(crane_one["damage_per_tick"]), 2, "урон крана 1 за тик")
	check_eq(int(crane_one["damage_per_second"]), 40, "урон крана 1 в секунду")
	check_eq(int(crane_one["range"]), 6, "дальность крана")
	check_eq(crane_one["cost"], {"melnik": 600}, "цена крана 1")
	check_eq(int(crane_two["hp"]), 700, "здоровье крана 2")
	check_eq(int(crane_two["damage_per_tick"]), 3, "урон крана 2 за тик")
	check_eq(int(crane_two["damage_per_second"]), 60, "урон крана 2 в секунду")
	check_eq(crane_two["cost"], {"melnik": 1800}, "цена крана 2")

	var altar_one: Dictionary = Balance.level_entry(defenses["altar"]["levels"], 1)
	check_eq(defenses["altar"]["size"], [3, 3], "размер алтаря")
	check_eq(int(altar_one["hp"]), 1200, "здоровье алтаря")
	check_eq(int(altar_one["range"]), 6, "зона алтаря")
	check_eq(str(altar_one["hero"]), "artem", "на алтаре стоит Артём")
	check_eq(altar_one["cost"], {"badlight": 1500}, "цена алтаря")


func test_defense_abilities_and_rules():
	var defenses: Dictionary = data["defenses"]
	var cannon_ability: Dictionary = defenses["cannon"]["ability"]
	check_eq(str(cannon_ability["label"]), "Пенный залп", "название способности пушки")
	check_eq(int(cannon_ability["next_shot_splash_radius"]), 2, "радиус следующего выстрела")
	check_eq(int(cannon_ability["slow_percent"]), 30, "замедление Пенного залпа")
	check_eq(int(cannon_ability["slow_seconds"]), 3, "длительность замедления")
	check_eq(int(cannon_ability["cooldown_seconds"]), 30, "перезарядка Пенного залпа")
	var crane_ability: Dictionary = defenses["crane"]["ability"]
	check_eq(str(crane_ability["label"]), "Полный напор", "название способности крана")
	check_approx(float(crane_ability["damage_multiplier"]), 1.5, 0.0001, "множитель урона крана")
	check_eq(int(crane_ability["duration_seconds"]), 4, "длительность Полного напора")
	check_eq(int(crane_ability["overheat_seconds"]), 2, "перегрев крана")
	check_eq(int(crane_ability["cooldown_seconds"]), 30, "перезарядка Полного напора")
	for defense_id in ["altar"]:
		var slam: Dictionary = defenses[defense_id]["ability"]
		check_eq(str(slam["label"]), "Удар о землю", "название способности алтаря")
		check_eq(int(slam["damage"]), 150, "урон Удара о землю")
		check_eq(int(slam["radius"]), 2, "радиус Удара о землю")
		check_eq(int(slam["stun_seconds"]), 1, "оглушение Удара о землю")
		check_eq(int(slam["cooldown_seconds"]), 25, "перезарядка Удара о землю")
	var rules: Dictionary = data["defense_rules"]
	check_eq(int(rules["max_active"]), 2, "одновременно активны не более двух сооружений")
	check_eq(int(rules["activation_delay_seconds"]), 3, "включение сооружения через 3 секунды")
	check_eq(rules["aim_modes"], ["manual", "nearest", "until_end"], "три режима прицеливания")


func test_fighters_table():
	var fighters: Dictionary = data["fighters"]
	var kirill: Dictionary = fighters["kirill"]
	check_eq(int(kirill["hp"]), 900, "здоровье Кирилла")
	check_eq(int(kirill["damage"]), 40, "урон Кирилла")
	check_eq(int(kirill["attack_interval_ticks"]), 20, "интервал атаки Кирилла — 1 секунда")
	check_eq(int(kirill["range"]), 1, "дальность Кирилла")
	check_eq(float(kirill["speed_cells_per_second"]), 2.0, "скорость Кирилла")
	check_eq(int(kirill["army_slots"]), 5, "мест Кирилла")
	check_eq(kirill["cost"], {"melnik": 80}, "цена Кирилла")
	check_true(not kirill.has("ability"), "Кирилл — обычный атакующий, без особой способности")
	check_eq(str(kirill["role"]), "обычный атакующий", "роль Кирилла")

	var egor: Dictionary = fighters["egor"]
	check_eq(int(egor["hp"]), 350, "здоровье Егора")
	check_eq(int(egor["damage"]), 35, "урон Егора")
	check_eq(int(egor["range"]), 4, "дальность Егора")
	check_eq(float(egor["speed_cells_per_second"]), 2.5, "скорость Егора")
	check_eq(int(egor["army_slots"]), 4, "мест Егора")
	check_eq(egor["cost"], {"melnik": 60}, "цена Егора")

	var lev: Dictionary = fighters["lev"]
	check_eq(int(lev["hp"]), 650, "здоровье Льва")
	check_eq(int(lev["damage"]), 60, "урон Льва")
	check_eq(int(lev["attack_interval_ticks"]), 30, "интервал атаки Льва — 1,5 секунды")
	check_eq(int(lev["damage_multiplier_vs_walls"]), 4, "урон Льва по стенам ×4")
	check_eq(float(lev["speed_cells_per_second"]), 2.2, "скорость Льва")
	check_eq(int(lev["army_slots"]), 6, "мест Льва")
	check_eq(lev["cost"], {"melnik": 100, "badlight": 40}, "цена Льва")
	check_eq(int(lev["unlock_brewery_level"]), 2, "Лев открывается на Пивоварне 2")
	check_eq(int(kirill["unlock_brewery_level"]), 1, "Кирилл доступен на Пивоварне 1")
	check_eq(int(egor["unlock_brewery_level"]), 1, "Егор доступен на Пивоварне 1")

	var artem: Dictionary = fighters["artem"]
	check_eq(int(artem["hp"]), 1800, "здоровье Артёма")
	check_eq(int(artem["damage"]), 220, "урон Артёма")
	check_eq(int(artem["attack_interval_ticks"]), 40, "Артём бьёт раз в 40 тиков")
	check_eq(float(artem["range"]), 1.5, "дальность Артёма")
	check_eq(float(artem["speed_cells_per_second"]), 1.8, "скорость Артёма")
	check_eq(int(artem["attack_windup_ticks"]), 10, "замах Артёма 10 тиков")
	check_true(bool(artem["attack_damage_on_contact"]), "урон Артёма наносится в момент касания")
	check_eq(int(artem["defense_zone"]), 6, "зона обороны Артёма")
	check_eq(artem["army_slots"], 0, "Артём не занимает мест в армии")
	check_eq(artem["cost"], null, "Артём входит в алтарь")
	var unique_speeds := {}
	for kind in ["kirill", "egor", "lev", "artem"]:
		unique_speeds[float(fighters[kind]["speed_cells_per_second"])] = true
	check_eq(unique_speeds.size(), 4, "у всех четырёх воинов разная скорость движения")


func test_fighter_abilities():
	var fighters: Dictionary = data["fighters"]
	check_true(not (fighters["kirill"] as Dictionary).has("ability"), "у Кирилла нет способности")
	var volley: Dictionary = fighters["egor"]["ability"]
	check_eq(str(volley["label"]), "Дальний залп", "способность Егора")
	check_eq(int(volley["long_shots"]), 3, "Егор получает три дальних выстрела")
	check_eq(int(volley["long_range"]), 10, "дальность дальнего выстрела Егора")
	check_true(int(volley["long_range"]) > int(Balance.level_entry(data["defenses"]["cannon"]["levels"], 1)["range"]), "дальность Егора больше дальности пушки 1-го уровня")
	check_true(int(volley["long_range"]) > int(Balance.level_entry(data["defenses"]["cannon"]["levels"], 2)["range"]), "дальность Егора больше дальности пушки 2-го уровня")
	check_eq(int(volley["cooldown_seconds"]), 18, "перезарядка Дальнего залпа")
	check_eq(int(volley["unlock_brewery_level"]), 2, "Дальний залп открывается на Пивоварне 2")
	var boost: Dictionary = fighters["lev"]["ability"]
	check_eq(str(boost["label"]), "Разгон бочки", "способность Льва")
	check_eq(int(boost["damage"]), 300, "урон Разгона бочки")
	check_eq(float(boost["radius"]), 1.5, "радиус Разгона бочки")
	check_approx(float(boost["speed_multiplier"]), 2.5, 0.001, "Разгон ускоряет Льва в 2,5 раза")
	check_eq(int(boost["cooldown_seconds"]), 25, "перезарядка Разгона бочки")
	check_eq(int(boost["unlock_brewery_level"]), 2, "Разгон бочки открывается на Пивоварне 2")
	var slam: Dictionary = fighters["artem"]["ability"]
	check_eq(str(slam["label"]), "Удар о землю", "способность Артёма")
	check_eq(int(slam["damage"]), 150, "урон Удара о землю Артёма")
	check_eq(int(slam["radius"]), 2, "радиус Удара о землю Артёма")
	check_eq(int(slam["stun_seconds"]), 1, "оглушение Удара о землю Артёма")
	check_eq(int(slam["cooldown_seconds"]), 25, "перезарядка Удара о землю Артёма")
	check_eq(int(slam["unlock_brewery_level"]), 2, "Удар о землю открывается на Пивоварне 2")


func test_match_rules_stars_and_rewards():
	var match_cfg: Dictionary = data["match"]
	check_eq(int(match_cfg["preparation_seconds"]), 30, "подготовка 30 секунд")
	check_eq(int(match_cfg["battle_seconds"]), 180, "бой 180 секунд")
	check_eq(int(match_cfg["rounds"]), 2, "два раунда со сменой ролей")
	check_eq(int(match_cfg["stars"]["one_star_min_destroyed_percent"]), 50, "одна звезда с 50%")
	check_true(bool(match_cfg["stars"]["two_stars_requires_brewery"]), "вторая звезда требует Пивоварню")
	check_eq(int(match_cfg["stars"]["brewery_destroyed_min_stars"]), 1, "за Пивоварню минимум одна звезда")
	check_eq(int(match_cfg["stars"]["three_stars_destroyed_percent"]), 100, "три звезды за 100%")
	check_eq(match_cfg["tiebreakers"], ["stars", "destruction_percent", "time_to_score"], "порядок тай-брейков")
	check_eq(match_cfg["fallback_army"]["grant"], {"kirill": 2, "egor": 2}, "бесплатная армия при нехватке")
	var rewards: Dictionary = data["rewards"]
	check_eq(rewards["participation"], {"melnik": 100, "badlight": 40}, "награда за участие")
	check_eq(int(rewards["loot_max_percent_of_defender_stock"]), 10, "добыча до 10% запасов")
	check_true(bool(rewards["loot_scaled_by_destruction_percent"]), "добыча умножается на процент разрушения")
	check_true(bool(rewards["defender_loses_same_loot"]), "защитник теряет столько же")
	check_true(bool(rewards["buildings_restore_free"]), "здания восстанавливаются бесплатно")
	check_true(bool(rewards["deployed_warriors_consumed"]), "высаженные воины расходуются")
	check_true(bool(rewards["undeployed_warriors_kept"]), "невысаженные воины остаются")


func test_bots_and_balance_targets():
	var bots: Dictionary = data["bots"]
	check_approx(float(bots["reaction_delay_seconds"]["easy"]), 2.0, 0.0001, "реакция лёгкого бота")
	check_approx(float(bots["reaction_delay_seconds"]["medium"]), 1.0, 0.0001, "реакция среднего бота")
	check_approx(float(bots["reaction_delay_seconds"]["hard"]), 0.3, 0.0001, "реакция сложного бота")
	check_eq(int(bots["self_play_battles"]), 1000, "1000 боёв бот против бота")
	check_eq(int(bots["attack_ability_health_below_percent"]), 50, "бот применяет способность при здоровье ниже 50%")
	check_eq(int(bots["attack_ability_min_nearby_targets"]), 2, "бот применяет способность при двух целях рядом")
	var targets: Dictionary = data["balance_targets"]
	check_eq(int(targets["target_average_destruction_percent"]["min"]), 50, "нижняя граница среднего разрушения")
	check_eq(int(targets["target_average_destruction_percent"]["max"]), 70, "верхняя граница среднего разрушения")
	check_eq(int(targets["max_three_star_rate_percent"]), 15, "доля трёх звёзд не выше 15%")
	check_eq(int(targets["hp_adjustment_percent"]), 10, "шаг изменения здоровья 10%")
	check_eq(str(targets["if_above_target"]), "increase_defense_hp", "при превышении растёт здоровье защиты")
	check_eq(str(targets["if_below_target"]), "increase_fighter_hp", "при отставании растёт здоровье воинов")
