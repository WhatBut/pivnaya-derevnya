extends "res://tests/test_case.gd"
## Плоская сетка: центральная зона 30×30 и внешняя полоса.

const GRID := Vector2i(40, 40)
const VILLAGE := Vector2i(30, 30)


func test_building_origin_is_centered():
	check_eq(GridMath.building_origin(GRID, VILLAGE), Vector2i(5, 5), "центральная зона начинается с клетки 5:5")


func test_zone_corners():
	for cell in [Vector2i(5, 5), Vector2i(34, 5), Vector2i(5, 34), Vector2i(34, 34), Vector2i(20, 20)]:
		check_eq(GridMath.zone_of(cell, GRID, VILLAGE), GridMath.Zone.VILLAGE, "клетка %s внутри зоны" % str(cell))
	for cell in [Vector2i(4, 5), Vector2i(5, 4), Vector2i(35, 5), Vector2i(34, 35), Vector2i(0, 0), Vector2i(39, 39)]:
		check_eq(GridMath.zone_of(cell, GRID, VILLAGE), GridMath.Zone.OUTER, "клетка %s снаружи зоны" % str(cell))


func test_zone_cell_counts():
	var village_cells := 0
	var outer_cells := 0
	for y in range(GRID.y):
		for x in range(GRID.x):
			var cell := Vector2i(x, y)
			if GridMath.zone_of(cell, GRID, VILLAGE) == GridMath.Zone.VILLAGE:
				village_cells += 1
			else:
				outer_cells += 1
	check_eq(village_cells, 900, "клеток в центральной зоне")
	check_eq(outer_cells, 700, "клеток во внешней полосе")
	check_eq(village_cells + outer_cells, 1600, "всего клеток поля 40×40")


func test_in_bounds():
	check_true(GridMath.in_bounds(Vector2i(0, 0), GRID), "0:0 в поле")
	check_true(GridMath.in_bounds(Vector2i(39, 39), GRID), "39:39 в поле")
	check_true(not GridMath.in_bounds(Vector2i(-1, 0), GRID), "-1:0 вне поля")
	check_true(not GridMath.in_bounds(Vector2i(40, 0), GRID), "40:0 вне поля")
	check_true(not GridMath.in_bounds(GridMath.INVALID_CELL, GRID), "служебная клетка вне поля")
