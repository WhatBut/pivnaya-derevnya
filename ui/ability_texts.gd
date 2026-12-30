class_name AbilityTexts
extends RefCounted
## Короткие описания способностей для подсказок интерфейса. Все числа —
## из data/balance.json; здесь только формулировки.


static func number_text(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	var text := ("%.2f" % value).rstrip("0").rstrip(".")
	return text.replace(".", ",")


static func label(balance: Dictionary, fighter_kind: String, defense_kind: String = "") -> String:
	if defense_kind != "":
		var defense: Dictionary = (balance.get("defenses", {}) as Dictionary).get(defense_kind, {}) as Dictionary
		return str((defense.get("ability", {}) as Dictionary).get("label", ""))
	var fighter: Dictionary = (balance.get("fighters", {}) as Dictionary).get(fighter_kind, {}) as Dictionary
	return str((fighter.get("ability", {}) as Dictionary).get("label", ""))


static func fighter_hint(balance: Dictionary, kind: String) -> String:
	var fighter: Dictionary = (balance.get("fighters", {}) as Dictionary).get(kind, {}) as Dictionary
	var ability: Dictionary = fighter.get("ability", {}) as Dictionary
	match str(ability.get("id", "")):
		"cork_volley":
			return "Следующие выстрелы: %s, дальность %s клеток." % [
				number_text(float(ability.get("long_shots", 0))),
				number_text(float(ability.get("long_range", 0))),
			]
		"barrel_boost":
			return "Ускоряется в %s раза и таранит следующую цель: %s урона в радиусе %s." % [
				number_text(float(ability.get("speed_multiplier", 1))),
				number_text(float(ability.get("damage", 0))),
				number_text(float(ability.get("radius", 0))),
			]
		"ground_slam":
			return "%s урона постройкам в радиусе %s; Артём противника оглушается на %s с." % [
				number_text(float(ability.get("damage", 0))),
				number_text(float(ability.get("radius", 0))),
				number_text(float(ability.get("stun_seconds", 0))),
			]
	return ""


static func defense_hint(balance: Dictionary, kind: String) -> String:
	var defense: Dictionary = (balance.get("defenses", {}) as Dictionary).get(kind, {}) as Dictionary
	var ability: Dictionary = defense.get("ability", {}) as Dictionary
	match str(ability.get("id", "")):
		"foam_salvo":
			return "Следующий выстрел: радиус %s, замедление на %s%% на %s с." % [
				number_text(float(ability.get("next_shot_splash_radius", 0))),
				number_text(float(ability.get("slow_percent", 0))),
				number_text(float(ability.get("slow_seconds", 0))),
			]
		"full_pressure":
			return "Урон ×%s на %s с, затем %s с перегрева без урона." % [
				number_text(float(ability.get("damage_multiplier", 1))),
				number_text(float(ability.get("duration_seconds", 0))),
				number_text(float(ability.get("overheat_seconds", 0))),
			]
		"ground_slam":
			return "%s урона в радиусе %s, оглушение на %s с." % [
				number_text(float(ability.get("damage", 0))),
				number_text(float(ability.get("radius", 0))),
				number_text(float(ability.get("stun_seconds", 0))),
			]
	return ""
