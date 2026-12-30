extends RefCounted
## Чистый расчёт связности стен по клеткам: маски соседей и выбор узлов,
## в которых показывается тумба с кристаллом. Не зависит от сцены и потому
## одинаково используется деревней и боем.
##
## Маска: +x = 1, -x = 2, +y = 4, -y = 8. «Прямой» называется клетка с двумя
## противоположными соседями (маска 3 или 12): в ней тумба скрывается, а пролёт
## рисуется цельной плитой. Узел — любая другая клетка стены.
## Если два узла стоят вплотную, тумбу получает только один из них — с большей
## степенью (Т/крест важнее угла, угол важнее конца). При равной степени
## выигрывает клетка с меньшим индексом y * 1000 + x. Поэтому две тумбы никогда
## не стоят рядом, а у обычного угла или Т-разветвления тумба одна.

const CARDINALS := [
	[Vector2i(1, 0), 1], [Vector2i(-1, 0), 2], [Vector2i(0, 1), 4], [Vector2i(0, -1), 8],
]


static func is_straight(mask: int) -> bool:
	return mask == 3 or mask == 12


static func masks_for(walls: Dictionary) -> Dictionary:
	## walls: клетка -> id стены. Возвращает клетка -> маска.
	var masks: Dictionary = {}
	for cell in walls.keys():
		var mask := 0
		for entry in CARDINALS:
			if walls.has(cell + entry[0]):
				mask |= int(entry[1])
		masks[cell] = mask
	return masks


static func node_priority(mask: int, cell: Vector2i) -> int:
	var degree := 0
	for entry in CARDINALS:
		if (mask & int(entry[1])) != 0:
			degree += 1
	return degree * 100000 - (cell.y * 1000 + cell.x)


static func post_visibility(masks: Dictionary) -> Dictionary:
	## Возвращает клетка -> bool (показывать ли тумбу). Прямые клетки всегда false.
	var result: Dictionary = {}
	for cell in masks.keys():
		var mask: int = int(masks[cell])
		if is_straight(mask):
			result[cell] = false
			continue
		var show := true
		for entry in CARDINALS:
			var neighbor: Vector2i = cell + entry[0]
			if not masks.has(neighbor):
				continue
			var neighbor_mask: int = int(masks[neighbor])
			if is_straight(neighbor_mask):
				continue
			if node_priority(neighbor_mask, neighbor) > node_priority(mask, cell):
				show = false
				break
		result[cell] = show
	return result


static func build(walls: Dictionary) -> Dictionary:
	var masks := masks_for(walls)
	return {"masks": masks, "posts": post_visibility(masks)}
