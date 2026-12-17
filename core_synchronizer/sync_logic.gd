extends RefCounted
## Zero is the upper brush. The right axle arrives early in rounds 2 and 3.
## A periodic cam speeds up and slows down without accumulating phase drift.
var timing: Dictionary
var round_index := 0
var clock := 0.0
var misses := 0
var angle := Vector2.ZERO


func configure(settings: Dictionary) -> void:
	timing = settings
	start_round(0)


func start_round(index: int) -> void:
	round_index = index
	misses = 0
	clock = 0.0
	advance(0.0)


func period() -> float:
	return timing.period[round_index]


func window_seconds() -> float:
	var assist: float = timing.assist_scale if misses >= timing.assist_after else 1.0
	return timing.overlap[round_index] * assist


func half_angle() -> float:
	# Each brush spans its share of the phase difference plus the common window.
	return PI * window_seconds() / period() + _offset()


func _offset() -> float:
	return [0.0, 0.10, 0.14][round_index]


func advance(seconds: float) -> void:
	clock += seconds
	var t := (clock - float(timing.opening[round_index])) / period()
	var mean_angle := t * TAU
	var a := wrapf(mean_angle - _offset(), -PI, PI)
	var b := wrapf(mean_angle + _offset(), -PI, PI)
	if round_index > 0:
		# Smooth periodic gear variation, monotone for both amplitudes. The cam
		# returns to neutral at +/- half_angle and at the top brush.
		var strength := 0.115 if round_index == 1 else 0.165
		b += strength * (cos(b) - cos(half_angle())) * (sin(b) + 0.6 * (1.0 - cos(b)))
		b = wrapf(b, -PI, PI)
	angle = Vector2(a, -b)


func in_slot(side: int) -> bool:
	return absf(angle[side]) <= half_angle() + 0.0000001


func aligned() -> bool:
	return in_slot(0) and in_slot(1)
