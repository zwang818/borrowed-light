extends "../attacks.gd"
## The maintenance head has its own clock. The encounter poses the helmet
## before sampling the lens, so the tell and hit region share a single origin.
const FIRST_DELAY := 0.25
const TRACK_TIME := 0.50
const LOCK_TIME := 0.72
const REST_TIME := 3.75
const FIRE_AT := TRACK_TIME + LOCK_TIME

var _age := 0.0
var _delay := FIRST_DELAY
var _last_foot := Vector2.ZERO
var _spent := false


func cancel(delay: float = FIRST_DELAY) -> void:
	clear()
	_delay = delay
	_age = 0.0
	_spent = false


func ready_to_track() -> bool:
	return name_id == &"" and _delay <= 0.00001


func step(boss: Node2D, delta: float, busy: bool) -> void:
	var foot: Vector2 = boss.player.global_position
	if name_id == &"":
		_delay = maxf(0.0, _delay - delta)
		if not ready_to_track() or busy or boss.player.is_paralyzed():
			return
		_last_foot = foot
		boss.effects.sound(&"warning", 1.48, -14.0)
	else:
		_age += delta
	if not locked:
		var lens: Vector2 = boss.rig.anchor(&"lens")
		prepare(&"service_laser", foot, lens, Vector2.ZERO, 0)
		if _age + 0.00001 >= TRACK_TIME:
			warn(true, 0.0)
			boss.effects.trigger(&"optic_charge", lens, 1.12)
			boss.effects.sound(&"lock", 1.35)
			boss.effects.windup(&"service_laser", LOCK_TIME)
		else:
			warn(false, _age / TRACK_TIME)
	if locked and not firing:
		warn(true, (_age - TRACK_TIME) / LOCK_TIME)
	if _age + 0.00001 >= FIRE_AT:
		if not firing:
			boss.effects.sound(&"beam")
			boss.room.request_shake(1.9, 0.11)
		strike(time, maxf(0.0, _age - FIRE_AT))
		if not _spent and crosses(_last_foot, foot):
			_spent = true
			boss.player.apply_damage(B.skill_damage(name_id))
			if boss.player.is_dead:
				return
		if time + 0.00001 >= length:
			cancel(REST_TIME)
	_last_foot = foot
