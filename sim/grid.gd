class_name GridMath
extends RefCounted
## Логика плоской сетки: границы поля и зоны. Всё считается в клетках.


const INVALID_CELL := Vector2i(-1, -1)


enum Zone {
	OUTER,    ## внешняя полоса, свободная от деревни
	VILLAGE,  ## центральная зона строительства
}


static func in_bounds(cell: Vector2i, grid_size: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


static func building_origin(grid_size: Vector2i, building_size: Vector2i) -> Vector2i:
	## Центральная зона: отступ по каждой оси делится поровну.
	return Vector2i(
		floori((grid_size.x - building_size.x) / 2.0),
		floori((grid_size.y - building_size.y) / 2.0)
	)


static func centered_origin(zone_origin: Vector2i, zone_size: Vector2i, footprint_size: Vector2i) -> Vector2i:
	## Ставит постройку по центру зоны (например, стартовую Пивоварню 4×4).
	return zone_origin + Vector2i(
		floori((zone_size.x - footprint_size.x) / 2.0),
		floori((zone_size.y - footprint_size.y) / 2.0)
	)


static func zone_of(cell: Vector2i, grid_size: Vector2i, building_size: Vector2i) -> Zone:
	var origin := building_origin(grid_size, building_size)
	if (
		cell.x >= origin.x and cell.y >= origin.y
		and cell.x < origin.x + building_size.x
		and cell.y < origin.y + building_size.y
	):
		return Zone.VILLAGE
	return Zone.OUTER
