extends Node
## Автозагрузка «GameData»: остальные сцены читают числа только отсюда.


var balance: Dictionary = {}
## Показывать ли круглую площадь в центре деревни. Переключается кнопкой в HUD;
## значение живёт до перезапуска игры и общее для деревни, боя и матча.
var plaza_circle_enabled := true


func _ready() -> void:
	balance = Balance.load_file()
	if balance.is_empty():
		push_error("GameData: баланс не загружен — игра не сможет продолжить работу.")
		return
	var problems := Balance.validate(balance)
	for problem in problems:
		push_error("GameData: %s" % problem)


func world_config() -> Dictionary:
	return balance.get("world", {}) as Dictionary


func resources_config() -> Dictionary:
	return balance.get("resources", {}) as Dictionary
