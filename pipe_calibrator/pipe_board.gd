extends RefCounted
## Port masks in clockwise order N, E, S, W. The external feed enters cell 0
## from the west. The well supply leaves cell 15 to the east.
const LAYOUTS := [
	{"masks": [10,12,0,7, 3,9,6,6, 9,5,12,5, 0,3,10,9], "fixed": [0,6,11]},
	{"masks": [12,0,3,6, 3,10,12,10, 7,0,6,12, 9,0,9,5], "fixed": [0,5,10]},
	{"masks": [10,10,10,9, 0,3,5,12, 15,10,0,14, 0,9,10,10], "fixed": [0,1,14,15]},
]
const SIDES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
var pipes: Array[int] = []
var fixed: Array
var connected := {} # Cell -> shortest depth. A depth of zero is connected.
var entry := {} # Cell -> incoming direction, including at junctions.
var leaks: Array[Vector2i] = [] # (cell, outgoing direction)
var powered := false


func load_layout(index: int) -> void:
	var layout: Dictionary = LAYOUTS[clampi(index, 0, LAYOUTS.size() - 1)]
	pipes.assign(layout.masks)
	fixed = layout.fixed
	trace()


static func turn(mask: int, direction: int) -> int:
	return ((mask << 1) & 15) | (mask >> 3) if direction > 0 else (mask >> 1) | ((mask & 1) << 3)


static func neighbor(i: int, d: int) -> int:
	var p: Vector2i = Vector2i(i % 4, i >> 2) + SIDES[d]
	return p.y * 4 + p.x if Rect2i(0, 0, 4, 4).has_point(p) else -1


func movable(i: int) -> bool:
	return i >= 0 and i < pipes.size() and pipes[i] != 0 and i not in fixed


func rotate(i: int, direction: int) -> void:
	if movable(i):
		pipes[i] = turn(pipes[i], direction)
		trace()


func trace() -> void:
	connected.clear()
	entry.clear()
	leaks.clear()
	powered = false
	if not pipes[0] & 8:
		return
	var queue: Array[int] = [0]
	connected[0] = 0
	entry[0] = 3
	for i in queue:
		for d in 4:
			if (pipes[i] & (1 << d)) == 0 or (i == 0 and d == 3):
				continue
			if i == 15 and d == 1:
				powered = true
				continue
			var n := neighbor(i, d)
			var incoming := (d + 2) % 4
			if n < 0 or not pipes[n] & (1 << incoming):
				leaks.append(Vector2i(i, d))
			elif not connected.has(n):
				connected[n] = connected[i] + 1
				entry[n] = incoming
				queue.append(n)
