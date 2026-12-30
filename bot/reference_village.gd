extends RefCounted
## Эталонная деревня для отчёта «бот против бота» (этап 7).
## Не игровое сохранение: сборка идёт по обычным правилам VillageState, но
## ресурсы для постройки задаются в достаточном объёме. Состав середины игры:
## Пивоварня 2, Бар 2, 2 пушки ур. 2, 2 крана ур. 2, алтарь, 4 скважины,
## 2 хранилища; армия 3 Кирилла + 3 Егора + 2 Льва (39 из 45 мест).
## Стартовые запасы после сборки — 800 Мельника и 600 Бадлайта.
##
## С этапа 10 (доработка матча) здесь же живут ещё две эталонные деревни:
## «Лёгкая» и «Сильная». Средняя (`build`) не меняется, чтобы отчёт self-play
## и его проверки оставались сопоставимыми. Любая из трёх деревень выдаётся
## матчу как свежая независимая копия: игрок атакует чужую деревню, а свою
## защищает во втором раунде.

const ARMY: Array[String] = [
	"kirill", "kirill", "kirill", "egor", "egor", "egor", "lev", "lev",
]
const STRONG_ARMY: Array[String] = [
	"kirill", "kirill", "kirill", "egor", "egor", "egor", "egor", "lev", "lev",
]
const EASY_ARMY: Array[String] = ["kirill", "kirill", "egor"]

const DEFAULT_PRESET := "medium"
const PRESET_IDS: Array[String] = ["easy", "medium", "strong"]
const PRESET_LABELS := {"easy": "Лёгкая", "medium": "Средняя", "strong": "Сильная"}


static func preset_ids() -> Array[String]:
	return PRESET_IDS.duplicate()


static func is_preset(preset_id: String) -> bool:
	return PRESET_LABELS.has(preset_id)


static func preset_label(preset_id: String) -> String:
	return str(PRESET_LABELS.get(preset_id, ""))


static func build_preset(balance_data: Dictionary, preset_id: String) -> VillageState:
	## Возвращает свежую деревню выбранного эталона. Каждая сборка независима:
	## бой меняет только переданную копию, а не шаблон и не деревню игрока.
	match preset_id:
		"easy":
			return _build_light(balance_data)
		"medium":
			return build(balance_data)
		"strong":
			return _build_strong(balance_data)
	push_error("Эталонная деревня: неизвестный образец «%s»" % preset_id)
	return null


static func preset_summary(balance_data: Dictionary, preset_id: String) -> String:
	## Короткая подпись для окна выбора матча.
	var state := build_preset(balance_data, preset_id)
	if state == null:
		return ""
	var defense_count := 0
	for building in state.buildings:
		if str(building["kind"]) in ["cannon", "crane", "altar"]:
			defense_count += 1
	var bar_level := 0
	for building in state.buildings:
		if str(building["kind"]) == "bar":
			bar_level = int(building["level"])
	var melnik_label := str(balance_data["resources"]["melnik"].get("label", "Мельник"))
	var badlight_label := str(balance_data["resources"]["badlight"].get("label", "Бадлайт"))
	return "Пивоварня %d · Бар %d · защит %d · армия %d · старт: %s %s, %s %s" % [
		state.brewery_level(), bar_level, defense_count, state.army_total(),
		melnik_label, VillageState.format_int(int(state.resources["melnik"])),
		badlight_label, VillageState.format_int(int(state.resources["badlight"])),
	]


static func build(balance_data: Dictionary) -> VillageState:
	## Средняя (основная) эталонная деревня отчёта self-play. Не менять состав:
	## на неё опирается docs/self_play_report.txt.
	var state := VillageState.create_new(balance_data)
	state.resources = {"melnik": 9000000, "badlight": 9000000}
	var brewery_id := int(state.brewery()["id"])
	_upgrade(state, brewery_id)
	_place(state, "bar", Vector2i(24, 5), 2)
	_place(state, "cannon", Vector2i(10, 20), 2)
	_place(state, "crane", Vector2i(8, 20), 2)
	_place(state, "cannon", Vector2i(6, 20), 2)
	_place(state, "crane", Vector2i(12, 20), 2)
	_place(state, "altar", Vector2i(14, 12), 1)
	_place(state, "melnik_well", Vector2i(17, 14), 1)
	_place(state, "badlight_well", Vector2i(23, 17), 1)
	_place(state, "melnik_well", Vector2i(17, 25), 1)
	_place(state, "badlight_well", Vector2i(23, 23), 1)
	_place(state, "melnik_storage", Vector2i(25, 14), 1)
	_place(state, "badlight_storage", Vector2i(11, 17), 1)
	for kind in ARMY:
		var trained := state.train_unit(kind)
		if not bool(trained.get("ok", false)):
			push_error("Эталонная деревня: найм %s — %s" % [kind, str(trained.get("message", ""))])
	state.resources = {"melnik": 800, "badlight": 600}
	return state


static func _build_light(balance_data: Dictionary) -> VillageState:
	## Лёгкая деревня: Пивоварня 1, две защиты первого уровня, три воина.
	## Доступные на старте скважины и хранилища дают новичку понятную цель.
	var state := VillageState.create_new(balance_data)
	state.resources = {"melnik": 9000000, "badlight": 9000000}
	_place(state, "bar", Vector2i(24, 5), 1)
	_place(state, "cannon", Vector2i(10, 20), 1)
	_place(state, "crane", Vector2i(8, 20), 1)
	_place(state, "melnik_well", Vector2i(17, 14), 1)
	_place(state, "badlight_well", Vector2i(23, 17), 1)
	_place(state, "melnik_storage", Vector2i(25, 14), 1)
	_place(state, "badlight_storage", Vector2i(11, 17), 1)
	for kind in EASY_ARMY:
		var trained := state.train_unit(kind)
		if not bool(trained.get("ok", false)):
			push_error("Лёгкая эталонная деревня: найм %s — %s" % [kind, str(trained.get("message", ""))])
	state.resources = {"melnik": 250, "badlight": 150}
	return state


static func _build_strong(balance_data: Dictionary) -> VillageState:
	## Сильная деревня: максимальные для Пивоварни 2 защиты, синие стены,
	## скважины и хранилища 3-го уровня, 9 воинов (43 из 45 мест).
	var state := VillageState.create_new(balance_data)
	state.resources = {"melnik": 9000000, "badlight": 9000000}
	var brewery_id := int(state.brewery()["id"])
	_upgrade(state, brewery_id)
	_place(state, "bar", Vector2i(24, 5), 2)
	_place(state, "cannon", Vector2i(10, 20), 2)
	_place(state, "crane", Vector2i(8, 20), 2)
	_place(state, "cannon", Vector2i(6, 20), 2)
	_place(state, "crane", Vector2i(12, 20), 2)
	_place(state, "altar", Vector2i(14, 12), 1)
	for cell in [
		Vector2i(5, 16), Vector2i(5, 17), Vector2i(5, 18), Vector2i(5, 19),
		Vector2i(5, 22), Vector2i(5, 23), Vector2i(5, 24), Vector2i(5, 25),
	]:
		_place(state, "wall", cell, 2)
	_place(state, "melnik_well", Vector2i(17, 14), 3)
	_place(state, "badlight_well", Vector2i(23, 17), 3)
	_place(state, "melnik_well", Vector2i(17, 25), 3)
	_place(state, "badlight_well", Vector2i(23, 23), 3)
	_place(state, "melnik_storage", Vector2i(25, 14), 3)
	_place(state, "badlight_storage", Vector2i(11, 17), 3)
	for kind in STRONG_ARMY:
		var trained := state.train_unit(kind)
		if not bool(trained.get("ok", false)):
			push_error("Сильная эталонная деревня: найм %s — %s" % [kind, str(trained.get("message", ""))])
	state.resources = {"melnik": 1200, "badlight": 900}
	return state


static func _upgrade(state: VillageState, building_id: int) -> void:
	var result := state.upgrade_building(building_id)
	if not bool(result.get("ok", false)):
		push_error("Эталонная деревня: улучшение %d — %s" % [building_id, str(result.get("message", ""))])


static func _place(state: VillageState, kind: String, origin: Vector2i, target_level: int) -> int:
	var result := state.place_building(kind, origin)
	if not bool(result.get("ok", false)):
		push_error("Эталонная деревня: %s в %s — %s" % [kind, str(origin), str(result.get("message", ""))])
		return -1
	var building_id := int(result.get("id", -1))
	for level in range(1, target_level):
		_upgrade(state, building_id)
	return building_id


static func summary(balance_data: Dictionary, state: VillageState) -> String:
	var defense_count := 0
	for building in state.buildings:
		if str(building["kind"]) in ["cannon", "crane", "altar"]:
			defense_count += 1
	var brewery_level := state.brewery_level()
	var bar_level := 0
	for building in state.buildings:
		if str(building["kind"]) == "bar":
			bar_level = int(building["level"])
	return (
		"Пивоварня %d, Бар %d, защит %d, не-стеновых построек %d, армия %s, старт %s"
		% [
			brewery_level, bar_level, defense_count, state.buildings.size(), str(state.army),
			str(state.resources),
		]
	)
