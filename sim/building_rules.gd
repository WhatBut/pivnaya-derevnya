class_name BuildingRules
extends RefCounted
## Перевод данных balance.json в правила построек.
## Здесь нет самих чисел баланса: только имена видов и поиск нужной таблицы.

const BUILDABLE_KINDS: Array[String] = [
	"melnik_well", "badlight_well", "melnik_storage", "badlight_storage", "bar",
	"cannon", "crane", "altar", "wall",
]
const WELL_KINDS: Array[String] = ["melnik_well", "badlight_well"]
const STORAGE_KINDS: Array[String] = ["melnik_storage", "badlight_storage"]
const DEFENSE_KINDS: Array[String] = ["cannon", "crane", "altar"]
const KIND_SUBTYPE := {
	"melnik_well": "melnik",
	"badlight_well": "badlight",
	"melnik_storage": "melnik",
	"badlight_storage": "badlight",
}
const KIND_AVAILABILITY := {
	"wall": "walls",
	"melnik_well": "melnik_wells",
	"badlight_well": "badlight_wells",
	"melnik_storage": "melnik_storages",
	"badlight_storage": "badlight_storages",
	"bar": "bar",
	"cannon": "cannon",
	"crane": "crane",
	"altar": "altar",
}


static func is_buildable(kind: String) -> bool:
	return kind in BUILDABLE_KINDS


static func is_well(kind: String) -> bool:
	return kind in WELL_KINDS


static func is_storage(kind: String) -> bool:
	return kind in STORAGE_KINDS


static func is_defense(kind: String) -> bool:
	return kind in DEFENSE_KINDS


static func footprint(balance: Dictionary, kind: String) -> Vector2i:
	var size: Array = []
	match kind:
		"brewery":
			size = balance["brewery"]["size"]
		"bar":
			size = balance["bar"]["size"]
		"wall":
			size = balance["walls"]["size"]
		"melnik_well", "badlight_well":
			size = balance["wells"]["size"]
		"melnik_storage", "badlight_storage":
			size = balance["storages"]["size"]
		"cannon", "crane", "altar":
			size = balance["defenses"][kind]["size"]
		_:
			return Vector2i.ZERO
	return Vector2i(int(size[0]), int(size[1]))


static func wall_type_for_level(balance: Dictionary, level: int) -> String:
	var types: Dictionary = balance["walls"]["types"]
	for type_id in types.keys():
		if int((types[type_id] as Dictionary).get("level", 0)) == level:
			return str(type_id)
	return ""


static func display_name(balance: Dictionary, kind: String, level: int = 1) -> String:
	match kind:
		"brewery":
			return str(balance["brewery"]["label"])
		"bar":
			return str(balance["bar"]["label"])
		"wall":
			var wall_type := wall_type_for_level(balance, level)
			return str((balance["walls"]["types"] as Dictionary).get(wall_type, {}).get("label", "Стена"))
		"melnik_well", "badlight_well":
			return str(balance["wells"]["types"][KIND_SUBTYPE[kind]]["label"])
		"melnik_storage", "badlight_storage":
			return str(balance["storages"]["types"][KIND_SUBTYPE[kind]]["label"])
		_:
			if (balance["defenses"] as Dictionary).has(kind):
				return str(balance["defenses"][kind]["label"])
	return kind


static func max_level(balance: Dictionary, kind: String) -> int:
	match kind:
		"brewery":
			return (balance["brewery"]["levels"] as Array).size()
		"bar":
			return (balance["bar"]["levels"] as Array).size()
		"wall":
			return (balance["walls"]["types"] as Dictionary).size()
		"melnik_well", "badlight_well":
			return (balance["wells"]["levels"] as Array).size()
		"melnik_storage", "badlight_storage":
			return (balance["storages"]["levels"] as Array).size()
		"cannon", "crane", "altar":
			return (balance["defenses"][kind]["levels"] as Array).size()
	return 0


static func level_entry(balance: Dictionary, kind: String, level: int) -> Dictionary:
	match kind:
		"brewery":
			return Balance.level_entry(balance["brewery"]["levels"], level)
		"bar":
			return Balance.level_entry(balance["bar"]["levels"], level)
		"wall":
			var wall_type := wall_type_for_level(balance, level)
			if wall_type == "":
				return {}
			return balance["walls"]["types"][wall_type] as Dictionary
		"melnik_well", "badlight_well":
			return Balance.level_entry(balance["wells"]["levels"], level)
		"melnik_storage", "badlight_storage":
			return Balance.level_entry(balance["storages"]["levels"], level)
		"cannon", "crane", "altar":
			return Balance.level_entry(balance["defenses"][kind]["levels"], level)
	return {}


static func availability_for(balance: Dictionary, kind: String, brewery_level: int) -> Dictionary:
	var availability_key := str(KIND_AVAILABILITY.get(kind, ""))
	if availability_key == "":
		return {}
	var table: Dictionary = balance["availability"]["by_brewery_level"].get(str(brewery_level), {})
	return table.get(availability_key, {}) as Dictionary


static func limit_at_brewery(balance: Dictionary, kind: String, brewery_level: int) -> int:
	return int(availability_for(balance, kind, brewery_level).get("limit", 0))


static func max_level_at_brewery(balance: Dictionary, kind: String, brewery_level: int) -> int:
	return int(availability_for(balance, kind, brewery_level).get("max_level", 0))


static func required_brewery_level(balance: Dictionary, kind: String, target_level: int) -> int:
	var by_level: Dictionary = balance["availability"]["by_brewery_level"]
	var levels := by_level.keys()
	levels.sort()
	for brewery_level in levels:
		var avail := availability_for(balance, kind, int(brewery_level))
		if int(avail.get("limit", 0)) <= 0:
			continue
		if int(avail.get("max_level", 0)) < target_level:
			continue
		if kind == "wall":
			var wall_type := wall_type_for_level(balance, target_level)
			if not wall_type in (avail.get("allowed", []) as Array):
				continue
		return int(brewery_level)
	return 0


static func _typed_cost(balance: Dictionary, kind: String, group: String, level: int) -> Dictionary:
	var group_data: Dictionary = balance[group]
	var subtype := str(KIND_SUBTYPE.get(kind, ""))
	var cost_resource := str((group_data["types"] as Dictionary).get(subtype, {}).get("cost_resource", ""))
	if cost_resource == "":
		return {}
	var entry := Balance.level_entry(group_data["levels"], level)
	if entry.is_empty():
		return {}
	return {cost_resource: int(entry.get("cost", 0))}


static func build_cost(balance: Dictionary, kind: String) -> Dictionary:
	match kind:
		"wall":
			var entry := level_entry(balance, kind, 1)
			var cost: Dictionary = entry.get("build_cost", {}) as Dictionary
			return cost.duplicate()
		"bar", "cannon", "crane", "altar":
			var entry := level_entry(balance, kind, 1)
			var cost: Dictionary = entry.get("cost", {}) as Dictionary
			return cost.duplicate()
		"melnik_well", "badlight_well":
			return _typed_cost(balance, kind, "wells", 1)
		"melnik_storage", "badlight_storage":
			return _typed_cost(balance, kind, "storages", 1)
	return {}


static func upgrade_cost(balance: Dictionary, kind: String, current_level: int) -> Dictionary:
	var target_level := current_level + 1
	if target_level > max_level(balance, kind):
		return {}
	match kind:
		"brewery", "wall":
			var entry := level_entry(balance, kind, target_level)
			var cost: Dictionary = entry.get("upgrade_cost", {}) as Dictionary
			return cost.duplicate()
		"bar", "cannon", "crane", "altar":
			var entry := level_entry(balance, kind, target_level)
			var cost: Dictionary = entry.get("cost", {}) as Dictionary
			return cost.duplicate()
		"melnik_well", "badlight_well":
			return _typed_cost(balance, kind, "wells", target_level)
		"melnik_storage", "badlight_storage":
			return _typed_cost(balance, kind, "storages", target_level)
	return {}


static func well_resource(balance: Dictionary, kind: String) -> String:
	if not is_well(kind):
		return ""
	return str(balance["wells"]["types"][KIND_SUBTYPE[kind]]["resource"])


static func well_capacity(balance: Dictionary, kind: String, level: int) -> int:
	return int(level_entry(balance, kind, level).get("capacity", 0))


static func well_rate_per_minute(balance: Dictionary, kind: String, level: int) -> float:
	var resource := well_resource(balance, kind)
	var rates: Dictionary = level_entry(balance, kind, level).get("rate_per_minute", {}) as Dictionary
	return float(rates.get(resource, 0.0))


static func storage_resource(balance: Dictionary, kind: String) -> String:
	if not is_storage(kind):
		return ""
	return str(balance["storages"]["types"][KIND_SUBTYPE[kind]]["capacity_resource"])
