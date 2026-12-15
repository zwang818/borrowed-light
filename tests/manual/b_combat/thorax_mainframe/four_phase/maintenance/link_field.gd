extends Node2D
## One attack shared by two live, revealed cleaners. Ground damage only comes
## from the locked outline. The leads from the batons are visual conductors.
const FX := preload("../../combat_art/conductor_fx.gd")
const FIRST_DELAY := 0.78
const LIFT := 0.46
const WARNING := 1.18
const STRIKE_AT := LIFT + WARNING
const DISCHARGE := 0.46
const REST := 2.60
const RADIUS := Vector2(395, 150)
const SECTORS := 48

var name_id := &"双机电场"
var target := Vector2.ZERO
var tips := [Vector2.ZERO, Vector2.ZERO]
var outline := PackedVector2Array()
var age := 0.0
var locked := false
var firing := false
var fx := FX.new()
var _host
var _actors: Array
var _delay := FIRST_DELAY
var _previous := Vector2.ZERO
var _spent := false
var _deck := PackedVector2Array()


func setup(boss: Node2D, units: Array) -> void:
	name = "ConductorField"
	_host = boss
	_actors = units
	var deck: Rect2 = _host.room.arena_bounds
	_deck = PackedVector2Array([deck.position, Vector2(deck.end.x, deck.position.y),
		deck.end, Vector2(deck.position.x, deck.end.y)])
	add_child(fx)
	fx.setup(self, boss)


func reset() -> void:
	_delay = FIRST_DELAY
	age = 0.0
	locked = false
	firing = false
	_spent = false
	outline.clear()
	fx.reset()


func is_displaying() -> bool:
	return not outline.is_empty()


func prompt() -> String:
	if not is_displaying():
		return ""
	if firing:
		return "双机放电"
	return "电场锁定 %.1f 秒" % maxf(0, STRIKE_AT - age) if locked else "双机蓄电"


func warning_regions() -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	if is_displaying():
		result.append(outline.duplicate())
	return result


func active_regions() -> Array[PackedVector2Array]:
	if firing:
		return warning_regions()
	return []


func break_link() -> void:
	if not is_displaying():
		return
	fx.break_arc()
	_host.effects.sound(&"fracture", 1.22, -14.0)
	_finish()


func _finish() -> void:
	outline.clear()
	locked = false
	firing = false
	age = 0.0
	_delay = REST
	for unit in _actors:
		unit.end_channel()
	fx.queue_redraw()


func _aim(foot: Vector2) -> void:
	target = foot
	var ring := PackedVector2Array()
	for i in SECTORS:
		ring.append(target + Vector2.from_angle(TAU * i / SECTORS) * RADIUS)
	var clipped := Geometry2D.intersect_polygons(_deck, ring)
	outline = clipped[0] if not clipped.is_empty() else PackedVector2Array()


func _can_start() -> bool:
	for unit in _actors:
		if unit.health <= 0 or not unit.exposed or unit.get_encounter_state() != unit.STALK:
			return false
	return true


func _touches_field(foot: Vector2) -> bool:
	if Geometry2D.is_point_in_polygon(foot, outline):
		return true
	for i in outline.size():
		if Geometry2D.segment_intersects_segment(_previous, foot, outline[i], outline[(i + 1) % outline.size()]) != null:
			return true
	return false


func step(delta: float, can_start: bool) -> bool:
	fx.advance(delta)
	_delay = maxf(0.0, _delay - delta)
	var player = _host.player
	var foot: Vector2 = player.global_position
	if not is_displaying():
		if _delay > 0.00001 or not can_start or player.is_paralyzed() or not _can_start():
			return false
		_aim(foot)
		if not is_displaying():
			return false
		_spent = false
		age = 0.0
		_host.room.show_intro_line("它们在联手！击倒任意一台，切断电场。", 1.62)
		_host.effects.sound(&"coil")
	else:
		age += delta
	if not locked:
		_aim(foot)
		if age + 0.00001 >= LIFT:
			locked = true
			_host.effects.sound(&"lock", 1.30, -11.0)
	var discharge := age - STRIKE_AT
	for i in 2:
		var other: Vector2 = _actors[1-i].global_position
		tips[i] = _actors[i].channel_baton(other, age, discharge, delta)
	if locked and discharge >= -0.00001:
		if not firing:
			firing = true
			_previous = foot
			fx.flash_floor()
			_host.room.request_shake(3.8, 0.12)
			_host.effects.sound(&"discharge", 1.0, -9.0)
		if not _spent and _touches_field(foot):
			# One attempt per discharge, including invulnerable frames.
			_spent = true
			if player.apply_night_cleaner_hit() and not player.is_dead:
				fx.paralyze()
				_host.room.request_shake(5.0, 0.14)
			if player.is_dead:
				return true
		_previous = foot
		if discharge >= DISCHARGE:
			_finish()
	fx.queue_redraw()
	return true
