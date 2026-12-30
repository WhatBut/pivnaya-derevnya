extends RefCounted
## Минимальный набор проверок без внешних зависимостей.

var failures: Array[String] = []
var checks := 0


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


func check_approx(actual: float, expected: float, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if absf(actual - expected) > eps:
		failures.append("%s: ожидалось %.4f, получено %.4f" % [
			message if message != "" else "приближённое равенство", expected, actual
		])


func check_vec(actual: Vector2, expected: Vector2, eps: float = 0.001, message: String = "") -> void:
	checks += 1
	if actual.distance_to(expected) > eps:
		failures.append("%s: ожидалось %s, получено %s" % [
			message if message != "" else "вектор", str(expected), str(actual)
		])
