extends "res://tests/test_case.gd"
## Изометрия 2:1: проекция, обратное преобразование, границы карты.

const GRID := Vector2i(40, 40)
const TILE := Vector2i(64, 32)


func test_center_and_corners():
	check_vec(IsoMath.cell_to_world(Vector2i(19, 19), GRID, TILE), Vector2(0, -16), 0.0001, "клетка 19:19")
	check_vec(IsoMath.cell_to_world(Vector2i(20, 20), GRID, TILE), Vector2(0, 16), 0.0001, "клетка 20:20")
	check_vec(IsoMath.cell_to_world(Vector2i(0, 0), GRID, TILE), Vector2(0, -624), 0.0001, "верхний угол")
	check_vec(IsoMath.cell_to_world(Vector2i(39, 39), GRID, TILE), Vector2(0, 624), 0.0001, "нижний угол")
	check_vec(IsoMath.cell_to_world(Vector2i(39, 0), GRID, TILE), Vector2(1248, 0), 0.0001, "правый угол")
	check_vec(IsoMath.cell_to_world(Vector2i(0, 39), GRID, TILE), Vector2(-1248, 0), 0.0001, "левый угол")


func test_cell_steps_are_two_to_one():
	var base := IsoMath.cell_to_world(Vector2i(10, 10), GRID, TILE)
	var right_down := IsoMath.cell_to_world(Vector2i(11, 10), GRID, TILE)
	var left_down := IsoMath.cell_to_world(Vector2i(10, 11), GRID, TILE)
	check_vec(right_down - base, Vector2(32, 16), 0.0001, "шаг +X")
	check_vec(left_down - base, Vector2(-32, 16), 0.0001, "шаг +Y")
	check_approx(64.0 / 32.0, 2.0, 0.0001, "соотношение сторон ромба 2:1")


func test_roundtrip_all_1600_cells():
	var mismatches := 0
	for y in range(GRID.y):
		for x in range(GRID.x):
			var cell := Vector2i(x, y)
			if IsoMath.world_to_cell(IsoMath.cell_to_world(cell, GRID, TILE), GRID, TILE) != cell:
				mismatches += 1
	check_eq(mismatches, 0, "все 1600 центров клеток должны возвращаться в свою клетку")


func test_clicks_inside_cells_hit_the_right_cell():
	# Точки внутри ромба: |dx|/32 + |dy|/16 <= 1.
	var offsets: Array[Vector2] = [
		Vector2.ZERO, Vector2(20, 5), Vector2(-20, -5), Vector2(10, -6), Vector2(-10, 6), Vector2(0, 12),
	]
	var mismatches := 0
	var tested := 0
	for y in range(GRID.y):
		for x in range(GRID.x):
			var cell := Vector2i(x, y)
			var center := IsoMath.cell_to_world(cell, GRID, TILE)
			for offset in offsets:
				tested += 1
				if IsoMath.world_to_cell(center + offset, GRID, TILE) != cell:
					mismatches += 1
	check_eq(mismatches, 0, "точки внутри ромбов должны попадать в свою клетку")
	check_eq(tested, 1600 * 6, "число проверенных точек клика")


func test_points_outside_map_are_outside_bounds():
	for point in [Vector2(0, -650), Vector2(0, 650), Vector2(1300, 0), Vector2(-1300, 0)]:
		var cell := IsoMath.world_to_cell(point, GRID, TILE)
		check_true(not GridMath.in_bounds(cell, GRID), "точка %s должна быть вне поля" % str(point))


func test_grid_world_bounds():
	var bounds := IsoMath.grid_world_bounds(GRID, TILE)
	check_vec(bounds.position, Vector2(-1280, -640), 0.0001, "левый верхний угол границ")
	check_vec(bounds.size, Vector2(2560, 1280), 0.0001, "размер границ 2560×1280")
