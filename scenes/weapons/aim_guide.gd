extends Node2D
## Animated muzzle sight. Physics supplies the visible centerline; drawing is cosmetic.

const TRACE := preload("res://scenes/weapons/laser_trace.gd")
const WALL_CLIP := preload("res://bracket_pulse_fx/wall_clip.gdshader")
const PULSE := Color("80e7bd")
const COPPER := Color("ffb863")
const CORE := Color("fff5cd")
const INK := Color("171c1b")
const HINT_SECONDS := 0.32
const FADE_SECONDS := 0.10
const AIM_MOVE_PIXELS := 12.0
const PULSE_CLEAR_SECONDS := 0.32
const SCATTER_CLEAR_SECONDS := 0.46

var player: Node2D
var reach := 0.0
var blocked := false
var scatter := false
var charge := 0.0
var phase := 0.0
var strength := 1.0
var wall_clip := ShaderMaterial.new()
var hint_time := 0.0
var shot_time := 0.0
var last_cursor := Vector2.INF
var last_mode := 0
var was_charging := false


func _ready() -> void:
	player = get_parent() as Node2D
	process_physics_priority = 2 # Sample the arm after the player and pose have updated.
	z_index = 7
	wall_clip.shader = WALL_CLIP
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		hint_time = 0.0
		hide()


func reset_hint() -> void:
	hint_time = 0.0
	shot_time = 0.0
	last_cursor = Vector2.INF
	last_mode = 0
	was_charging = false
	hide()


func suppress_for_shot(scatter_shot := false) -> void:
	shot_time = SCATTER_CLEAR_SECONDS if scatter_shot else PULSE_CLEAR_SECONDS
	hint_time = 0.0
	last_cursor = get_viewport().get_mouse_position()
	hide()


func _physics_process(delta: float) -> void:
	hint_time = maxf(0.0, hint_time - delta)
	shot_time = maxf(0.0, shot_time - delta)
	var mode: int = player.attack_mode
	var gun = player.pulse_gun
	scatter = mode == player.AttackMode.SCATTER
	if (player.is_dead or player.has_protocol or not player.controls_enabled
			or mode == player.AttackMode.UNARMED or not player.has_arm_module(int(scatter))
			or (scatter and not player.has_scatter_ammo())):
		last_mode = 0
		was_charging = false
		hint_time = 0.0
		hide()
		return
	var charging: bool = gun.state == gun.State.CHARGING
	# Use screen-space movement so walking and camera drift do not renew the cue.
	var cursor := get_viewport().get_mouse_position()
	if mode != last_mode or (charging and not was_charging) or cursor.distance_squared_to(last_cursor) >= AIM_MOVE_PIXELS * AIM_MOVE_PIXELS:
		hint_time = HINT_SECONDS
		last_cursor = cursor
	last_mode = mode
	was_charging = charging
	if hint_time <= 0.0 or shot_time > 0.0 or gun.state == gun.State.FIRING:
		hide()
		return
	var muzzle: Dictionary = player.get_shot_origin(mode)
	var at: Vector2 = muzzle.position
	var heading: Vector2 = player.mouse_facing if scatter else player.aim_direction
	var axis := TRACE.direction_from_muzzle(at, player.get_global_mouse_position(), heading)
	if axis.is_zero_approx() or not gun.map_bounds.has_area():
		hide()
		return
	charge = clampf(1.0 - gun.remaining / gun.CHARGE_DURATION, 0.0, 1.0) if charging else 0.0
	strength = smoothstep(0.0, FADE_SECONDS, hint_time) * (0.54 if scatter and player.scatter_remaining > 0.0 else 1.0)
	phase = fposmod(phase + delta * (1.35 + charge * 1.6), 1.0)
	global_transform = Transform2D(axis.angle(), at)
	blocked = muzzle.blocked and not is_instance_valid(muzzle.target)
	var normal: Vector2 = muzzle.get("normal", Vector2.ZERO) if blocked else Vector2.ZERO
	reach = 0.0
	if not muzzle.blocked:
		var length := minf(lerpf(86.0, 138.0, charge), TRACE.distance_to_boundary(at, axis, gun.map_bounds))
		var path := TRACE.trace(get_world_2d().direct_space_state, at, axis, length)
		reach = at.distance_to(path.points[-1])
		blocked = (path.hit and not is_instance_valid(path.target)) or length < 0.1
		if blocked:
			normal = path.get("normal", -axis)
	if blocked:
		if normal.is_zero_approx():
			normal = -axis
		var contact := at + axis * reach
		wall_clip.set_shader_parameter("pfx_clip_plane", Vector3(normal.x, normal.y, -contact.dot(normal)))
	material = wall_clip if blocked else null
	show()
	queue_redraw()


func _draw() -> void:
	var paint := COPPER if scatter else PULSE
	if reach > 18.0:
		_draw_rail(reach - 13.0, paint)
	if blocked:
		var stop := Vector2(reach - 3.0, 0)
		for offset in [0.0, -4.0]:
			var at := stop + Vector2(offset, 0)
			_stroke(at + Vector2(-2, -4), at + Vector2(2, 4), COPPER, 2.0)
	elif reach > 21.0:
		_draw_lens(Vector2(reach - 10.0, 0), paint)


func _draw_rail(end: float, paint: Color) -> void:
	for i in range(5):
		var x := lerpf(6.0, end, i / 5.0)
		var tip := minf(x + 8.0, end)
		_stroke(Vector2(x, 0), Vector2(tip, 0), Color(paint, 0.59 + i * 0.07), 1.5 + charge)
	if end <= 18.0:
		return
	# Two staggered pulses travel outwards, keeping the direction readable in motion.
	for i in range(2):
		var travel := fposmod(phase + i * 0.52, 1.0)
		var x := lerpf(12.0, end, travel)
		var fade := sin(travel * PI) * strength
		var span := 3.0 + 3.0 * charge
		for side in [-1.0, 1.0]:
			var drift: float = side * span
			draw_line(Vector2(x - 9, drift), Vector2(x, drift * 0.49), Color(paint, fade * 0.62), 2.0)
			draw_rect(Rect2(Vector2(x - 2, drift * 0.49).round(), Vector2(2, 1)), Color(CORE, fade))


func _draw_lens(at: Vector2, paint: Color) -> void:
	var flare := 0.77 + 0.12 * sin(phase * TAU) + charge * 0.11
	var aperture := 6.2 + charge * 2.0
	for side in [-1.0, 1.0]:
		var y: float = side * aperture
		_stroke(at + Vector2(-8, y * 0.23), at + Vector2(-2, y), paint, 1.7)
		_stroke(at + Vector2(1, y), at + Vector2(7, y * 0.23), Color(CORE, flare), 1.7)
		var run := fposmod(phase + (0.25 if side > 0 else 0.75), 1.0)
		var spark := (at + Vector2(lerpf(-8.0, 5.0, run), y + side * 3.0)).round()
		draw_rect(Rect2(spark, Vector2(3, 1)), Color(paint, flare * strength * sin(run * PI)))
	_stroke(at - Vector2(2, 0), at + Vector2(2, 0), CORE, 1.4)


func _stroke(from: Vector2, to: Vector2, paint: Color, width: float) -> void:
	draw_line(from, to, Color(INK, 0.75 * strength), width + 2.0)
	draw_line(from, to, Color(paint, paint.a * strength), width)
