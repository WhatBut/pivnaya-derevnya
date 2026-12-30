extends Node
## Автозагрузка «BattleService»: хранит текущий тренировочный бой этапа 3.
## Деревня в бою не изменяется: бой работает со снимком её построек.

var battle: BattleState = null
var last_seed := 1
var battles_started := 0


func start_training(balance_data: Dictionary, village: VillageState, seed_value: int = 1) -> BattleState:
	last_seed = seed_value
	battles_started += 1
	battle = BattleState.create_training(balance_data, village, seed_value)
	return battle


func has_battle() -> bool:
	return battle != null


func clear() -> void:
	battle = null
