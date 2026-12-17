extends RefCounted
## A pose in the work bay uses deck (x,y), with positive z up. The single
## orientation-independent cable guide remains over the swivel bearing.
const PUZZLE := preload("res://scenes/levels/thorax/gantry/gantry_puzzle.gd")
const GUIDE := Vector2(36, 30)
const WEST_LIMIT := 1788.0
const EAST_LIMIT := 2324.0
const MAX_STEP := 1.0
const STOPPERS := [Rect2(1942, 542, 34, 8), Rect2(2032, 542, 34, 8)]


static func shape(id: String) -> Vector2:
	# D's overhanging rust lip is not a supporting foot.
	return Vector2(88, 40) if id == "D" else Vector2(PUZZLE.SIZE[id])


static func bounds(center: Vector2, size: Vector2, yaw: float) -> Rect2:
	var c := absf(cos(yaw))
	var s := absf(sin(yaw))
	var extent := Vector2(size.x * c + size.y * s, size.x * s + size.y * c)
	return Rect2(center - extent * 0.5, extent)


static func overlap(box: Rect2, center: Vector2, size: Vector2, yaw: float) -> bool:
	# Separating axes of an oriented payload and a stationary rectangle.
	if not box.intersects(bounds(center, size, yaw)):
		return false
	var ab := box.get_center() - center
	var u := Vector2.from_angle(yaw)
	var v := u.orthogonal()
	return (2.0 * absf(ab.dot(u)) < size.x + box.size.dot(u.abs()) - 0.0001 and
			2.0 * absf(ab.dot(v)) < size.y + box.size.dot(v.abs()) - 0.0001)


static func on_deck(center: Vector2, size: Vector2, yaw: float) -> bool:
	# Surveyed west edge of Floors/Deck and the east tower foot. The west
	# slope is a boundary, not a rectangular extension into empty space.
	var u := Vector2.from_angle(yaw) * size.x * 0.5
	var v := u.normalized().orthogonal() * size.y * 0.5
	for corner: Vector2 in [center + u + v, center - u + v, center - u - v, center + u - v]:
		if corner.x < WEST_LIMIT or corner.x > EAST_LIMIT:
			return false
		if corner.y < 569.64 and corner.x < 1981.52:
			var edge := 1812.32 + (569.64 - corner.y) * (169.2 / 127.84)
			if corner.x < edge:
				return false
	return true


static func resting_rect(id: String, center: Vector2, turns: int) -> Rect2:
	return bounds(center, shape(id), turns * PI * 0.5)
