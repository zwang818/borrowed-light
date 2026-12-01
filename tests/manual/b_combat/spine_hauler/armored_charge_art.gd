extends Node2D
## Attach the authored exhaust, recoil and impact effects to the first-encounter rig.

const EFFECTS := preload("art/armored_charge/effects.png")
const MOUNTS := preload("art/armored_charge/timing_and_mounts.json")
const PARTICLES := preload("res://bracket_pulse_fx/particles.gd")
const NOZZLES := [
	Vector2(44, 69), Vector2(62, 51), Vector2(80, 44), Vector2(102, 51),
	Vector2(116, 69), Vector2(100, 90), Vector2(80, 95), Vector2(60, 90),
]
const TAIL_FLAME := Rect2(-130, -24, 147, 112)
const TAIL_EMBER := Rect2(-27, -17, 42, 41)
const VALVE_SPARKS := Rect2(-45, -43, 113, 95)
const RECOIL_WEIGHTS := [1.0, 0.25, 0.1]

var boss
var nozzle := Vector2.ZERO
var exhaust_axis := Vector2.LEFT
var ignition_seconds: float
var contact_at := Vector2.INF

var _frames: Array
var _timing: Dictionary
var _fps: float
var _reference_axis: Vector2
var _recoil: float
var _recoil_seconds: float
var _recoil_offsets := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _contact_age := -1.0
var _afterburn_age := -1.0
var _ignition_age := 0.0
var _contact_bearing := Vector2.RIGHT
var _frontal := false
var _dashing := false
var _tail_flame: Sprite2D
var _contact_sparks: Sprite2D
var _exhaust_sparks: GPUParticles2D


func _ready() -> void:
	var data: Dictionary = MOUNTS.data
	_frames = data.sampled_keyframes
	_timing = data.timing_0based
	_fps = float(data.fps)
	_reference_axis = Vector2.from_angle(deg_to_rad(data.preview.route_heading_degrees))
	ignition_seconds = (_timing.dash - _timing.tail_ignition) / _fps
	_recoil_seconds = (_timing.latch_open - _timing.valve_hit) / _fps
	_recoil = _mount(7, "contact").distance_to(_mount(6, "contact"))
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_as_relative = false
	z_index = boss.visual.DECK_Z + 1
	_tail_flame = _new_effect(boss.visual.DECK_Z - 1)
	_contact_sparks = _new_effect(z_index + 1)

	_exhaust_sparks = PARTICLES.make(24, 0.30, Vector2.RIGHT, 58.0, 145.0, PARTICLES.COPPER, 741)
	add_child(_exhaust_sparks)
	_exhaust_sparks.z_index = -1
	reset()


func reset() -> void:
	clear_recoil()
	_dashing = false
	_contact_age = -1.0
	_afterburn_age = -1.0
	_ignition_age = 0.0
	contact_at = Vector2.INF
	_tail_flame.hide()
	_contact_sparks.hide()
	_exhaust_sparks.restart(true)
	_exhaust_sparks.emitting = false


func clear_recoil() -> void:
	for i in _recoil_offsets.size():
		if not _recoil_offsets[i].is_zero_approx():
			boss.visual.sprites[i].position -= _recoil_offsets[i]
			_recoil_offsets[i] = Vector2.ZERO


func obstacle_contact(at: Vector2, bearing: Vector2, frontal: bool) -> void:
	contact_at = at
	_contact_bearing = bearing
	_contact_age = 0.0
	_frontal = frontal


func update_after_movement(dt: float) -> void:
	var fight = boss.first_fight
	var armored: bool = fight.state == fight.Step.ARMORED
	var active: bool = not boss.player.is_dead and boss.encounter.stage == boss.encounter.Stage.QUIET
	var winding: bool = active and armored and boss.phase == boss.Phase.WINDUP
	var dashing: bool = active and armored and boss.phase == boss.Phase.DASH
	if _dashing and not dashing:
		_afterburn_age = 0.0
	_dashing = dashing

	if active and (armored or fight.state == fight.Step.BREAK) and _frontal and _contact_age >= 0.0 and _contact_age < _recoil_seconds:
		_apply_recoil()
	_update_exhaust(dt, winding, dashing)
	_update_collision_effects()
	if _contact_age >= 0.0:
		_contact_age += dt


func _apply_recoil() -> void:
	var rebound := sin(PI * smoothstep(0.0, _recoil_seconds, _contact_age)) * _recoil
	var shift := -(0.65 * _recoil + rebound) * _contact_bearing
	for i in RECOIL_WEIGHTS.size():
		var sprite: Sprite2D = boss.visual.sprites[i]
		_recoil_offsets[i] = sprite.get_parent().to_local(sprite.global_position + shift * RECOIL_WEIGHTS[i]) - sprite.position
		sprite.position += _recoil_offsets[i]
	for i in range(1, RECOIL_WEIGHTS.size() + 1):
		boss.visual.draw_link(i, boss.visual.connection(i - 1, false), boss.visual.connection(i, true), boss.visual.DECK_Z - 1)


func _update_exhaust(dt: float, winding: bool, dashing: bool) -> void:
	var ignition: bool = winding and boss.phase_time <= ignition_seconds
	var frame := 0
	var crop := TAIL_FLAME
	var alpha := 1.0
	if dashing:
		frame = _run_frame()
		_afterburn_age = -1.0
		_ignition_age = 0.0
	elif ignition:
		frame = 1
		_ignition_age += dt
		alpha = smoothstep(0.0, ignition_seconds * 0.60, _ignition_age)
	elif _afterburn_age >= 0.0 and _afterburn_age < 0.24:
		frame = _sample(float(_timing.valve_hit) + _afterburn_age * _fps, 6, 8)
		crop = TAIL_EMBER
		alpha = 1.0 - smoothstep(0.09, 0.24, _afterburn_age)
		_afterburn_age += dt
	else:
		_afterburn_age = -1.0
		_ignition_age = 0.0

	var tail_index: int = boss.parts.size() - 1
	var tail: Sprite2D = boss.visual.sprites[tail_index]
	var tail_bearing: Vector2 = boss.axes[tail_index]
	var column: int = boss.visual.columns[tail_index]
	var delta_angle := _reference_axis.angle_to(tail_bearing)
	var reference_shift := _mount(frame, "muzzle") - _mount(0, "muzzle")
	nozzle = tail.to_global(NOZZLES[column] - boss.visual.active_pivot()) + reference_shift.rotated(delta_angle)
	exhaust_axis = -tail_bearing
	_exhaust_sparks.global_position = nozzle
	_exhaust_sparks.global_rotation = exhaust_axis.angle()
	_exhaust_sparks.emitting = dashing or ignition
	if frame == 0 or not tail.is_visible_in_tree():
		_tail_flame.hide()
	else:
		_place_effect(_tail_flame, frame, "muzzle", crop, nozzle, delta_angle, alpha, 0.84)


func _run_frame() -> int:
	var start: Vector2 = boss.dash_start
	var finish: Vector2 = boss.dash_end
	var head: Vector2 = boss.parts[0].global_position
	# Fit the sampled thrust poses to the distance locked for this charge.
	var travel := clampf(1.0 - head.distance_to(finish) / maxf(1.0, start.distance_to(finish)), 0.0, 1.0)
	return _sample(lerpf(float(_timing.dash), float(_timing.valve_hit), travel), 2, 5)


func _update_collision_effects() -> void:
	var duration := 0.28 if _frontal else 0.12
	if _contact_age >= 0.0 and _contact_age < duration:
		var frame := _sample(float(_timing.valve_hit) + _contact_age * _fps, 6, 9)
		var alpha := (1.0 if _frontal else 0.60) * (1.0 - smoothstep(duration * 0.3, duration, _contact_age))
		_place_effect(_contact_sparks, frame, "contact", VALVE_SPARKS, contact_at,
			_reference_axis.angle_to(_contact_bearing), alpha, 0.88 if _frontal else 0.48)
	else:
		_contact_sparks.hide()
		_contact_age = -1.0


func _new_effect(layer: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture = EFFECTS
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.z_as_relative = false
	sprite.z_index = layer
	sprite.hide()
	add_child(sprite)
	return sprite


func _place_effect(sprite: Sprite2D, frame: int, mount: String, crop: Rect2, at: Vector2,
		rotation: float, alpha: float, size: float) -> void:
	var anchor := _mount(frame, mount)
	var frame_rect := _rect(frame)
	var tile := Rect2((anchor + crop.position).floor(), crop.size).intersection(Rect2(Vector2.ZERO, frame_rect.size))
	sprite.region_rect = Rect2(frame_rect.position + tile.position, tile.size)
	sprite.offset = tile.position - anchor
	sprite.global_position = at
	sprite.global_rotation = rotation
	sprite.scale = Vector2.ONE * size
	sprite.modulate.a = alpha
	sprite.show()


func _sample(reference_frame: float, from: int, to: int) -> int:
	var frame := from
	while frame < to and reference_frame >= float(_frames[frame + 1].source_frame_0based):
		frame += 1
	return frame


func _mount(frame: int, key: String) -> Vector2:
	return _point(_frames[frame][key])


func _rect(frame: int) -> Rect2:
	var region: Array = _frames[frame].rect
	return Rect2(region[0], region[1], region[2], region[3])


func _point(point: Array) -> Vector2:
	return Vector2(point[0], point[1])
