extends "first_combat.gd"

signal durability_changed(before: int, after: int, maximum: int)
signal scatter_contact(at: Vector2, normal: Vector2, damage: int)

const CLAW_ATTACK := preload("heavy_claw_attack.gd")
const RECOVERY_TURN_RADII := [128.0, 108.0, 80.0, 64.0]
const RECOVERY_SAMPLE := 8.0
const PULSE_IMPACT := preload("second_pulse_impact.gd")
const CORE_HEALTH_FLASH_SECONDS := 0.40

@export_range(1, 3, 1) var claw_damage := 2
@export var opening_claw_script: Script = CLAW_ATTACK
var opening_claw: CLAW_ATTACK
var recovery_target := -1.0
var recovery_origin := PackedVector2Array()
var recovery_translation := Vector2.ZERO
var recovery_pivot := Vector2.ZERO
var recovery_rotation := 0.0
var deck_rails: Array[RID] = []
var core_health_flash := 0.0
var core_health_before := 0
var core_health_after := 0


func _ready() -> void:
	super._ready()
	opening_claw = opening_claw_script.new()
	add_child(opening_claw)
	set_process(false)


func hit_shell(part: Node2D, damage: int, burst: int) -> void:
	var before := health
	super.hit_shell(part, damage, burst)
	if health != before:
		durability_changed.emit(before, health, combat_health)

func hit_scatter_contact(part: Node2D, damage: int, burst: int, at: Vector2, normal: Vector2) -> void:
	if not vulnerable or not part.solid or health <= 0:
		return
	var before := health
	hit_shell(part, damage, burst)
	# Each pellet strikes metal. Only the first contact of a burst takes a pip and rings.
	var impact := PULSE_IMPACT.new()
	fx.add_child(impact)
	impact.play(at, normal, false, false, before > health)
	if before > health:
		scatter_contact.emit(at, normal, before - health)

func hit_pulse_contact(part: Node2D, damage: int, at: Vector2, normal: Vector2, core: bool) -> int:
	if damage <= 0:
		return 0
	var before := health
	hit_shell(part, damage + 1 if core else 1, 0)
	var dealt := before - health
	if dealt > 0:
		var heavy := core and damage > 1
		var impact := PULSE_IMPACT.new()
		fx.add_child(impact)
		impact.play(at, normal, core, heavy)
		if core:
			part.impact_visual(normal, heavy)
			if heavy:
				part.get_parent().room.play_core_hitstop(normal)
			core_health_before = before
			core_health_after = health
			core_health_flash = CORE_HEALTH_FLASH_SECONDS
			set_process(true)
	return dealt


func _process(dt: float) -> void:
	core_health_flash = maxf(0.0, core_health_flash - dt)
	health_bar.queue_redraw()
	if core_health_flash <= 0.0:
		set_process(false)


func _draw_health_bar() -> void:
	super._draw_health_bar()
	if core_health_flash <= 0.0 or not vulnerable:
		return
	# The same four-pixel pips and five-pixel spacing used by the shell health bar.
	var corner := Vector2(-((combat_health - 1) * 5.0 + 4.0) * 0.5, 0.0)
	var flash := Color(1.0, 0.78, 0.42, core_health_flash / CORE_HEALTH_FLASH_SECONDS)
	for i in range(core_health_after, core_health_before):
		var elapsed := 1.0 - core_health_flash / CORE_HEALTH_FLASH_SECONDS
		var trail := Color(1.0, 0.56, 0.20, flash.a * 0.6)
		health_bar.draw_rect(Rect2(corner + Vector2(i * 5.0, 2.0 + roundf(4.0 * elapsed)), Vector2(4, 3)), trail)
		health_bar.draw_rect(Rect2(corner + Vector2(i * 5.0, 0.0), Vector2(4, 4)), flash)


func reset() -> void:
	super.reset()
	core_health_flash = 0.0
	set_process(false)
	opening_claw.reset()
	recovery_target = -1.0
	recovery_origin.clear()
	recovery_translation = Vector2.ZERO
	recovery_rotation = 0.0


func begin_from_landing(room) -> void:
	deck_rails.clear()
	for rail in room.map.get_node("Boundaries").get_children():
		if rail is StaticBody2D:
			deck_rails.append(rail.get_rid())
	health = combat_health
	vulnerable = true
	set_seals(true)
	boss.modulate.a = 0.0
	boss._enter_phase(boss.Phase.WATCH)
	_after_recovery = Step.PURSUE
	_enter(Step.OPENING_CLAW)
	opening_claw.begin(room, self)


func advance(dt: float) -> void:
	if retreat_requested and state != Step.OPENING_CLAW:
		retreat_requested = false
		opening_claw.reset()
		clear_effects()
		set_seals(false)
		for part in boss.parts:
			part.set_solid(false)
			part.update_bridge(null, 0.0)
		boss.hp = 0
		_enter(Step.DONE)
		boss._enter_phase(boss.Phase.DONE)
		boss.encounter_finished.emit()
		return
	if state == Step.OPENING_CLAW:
		if opening_claw.advance(dt):
			opening_claw.room._resume_after_claw(opening_claw.recovered_route())
			_enter(Step.DECK_RECOVERY if _plan_deck_recovery() else Step.REST)
		return
	opening_claw.fade(dt)
	if state == Step.DECK_RECOVERY:
		_recover_onto_deck(dt)
		return
	super.advance(dt)


func _plan_deck_recovery() -> bool:
	if _chassis_fits(boss.route, boss.progress):
		return false
	# A small valve overlap can clear without disturbing the settled shape.
	var on_deck: bool = boss.parts.all(func(part): return boss._has_floor(part.global_position, part.radius))
	if on_deck and _plan_clearance_shift():
		return true
	var original: Curve2D = boss.route
	var reversed := _reverse_trail(original)
	return _plan_roll_in(original, false) or _plan_roll_in(reversed, true) or _plan_clearance_shift(true)


func _plan_roll_in(trail: Curve2D, backwards: bool) -> bool:
	var start := trail.get_baked_length()
	var lead := trail.sample_baked(start)
	var heading := trail.sample_baked(start - 3.0).direction_to(lead)
	var local := to_local(lead)
	var forward := -1.0 if heading.dot(global_transform.x) < 0.0 else 1.0
	var limit := deg_to_rad(pursuit_turn_degrees)
	for radius: float in RECOVERY_TURN_RADII:
		for direction: float in [forward, -forward]:
			for y: float in [25.0, -35.0, 85.0, -100.0, 125.0]:
				for reach: float in [510.0, 365.0, 660.0]:
					var x := clampf(local.x + direction * reach, pursuit_near.position.x + 85.0,
						pursuit_far.position.x - 85.0)
					var goal := to_global(Vector2(x, y))
					for side: float in [-1.0, 1.0]:
						var turn := _turn_to_goal(trail, lead, heading, goal, radius, side, limit)
						if turn.is_empty():
							continue
						var end := _first_grounded_station(turn.path, start, backwards)
						if not is_finite(end):
							continue
						if backwards:
							boss.route = _reverse_trail(turn.path)
							boss.progress = boss.route.get_baked_length()
							recovery_target = boss.progress - (end - start)
						else:
							boss.route = turn.path
							recovery_target = end
						return true
	return false


func _reverse_trail(trail: Curve2D) -> Curve2D:
	var reversed := Curve2D.new()
	reversed.bake_interval = trail.bake_interval
	for i in range(trail.point_count - 1, -1, -1):
		reversed.add_point(trail.get_point_position(i), trail.get_point_out(i), trail.get_point_in(i))
	return reversed


func _first_grounded_station(path: Curve2D, start: float, backwards: bool) -> float:
	var count: int = boss.parts.size()
	var grounded := PackedByteArray()
	grounded.resize(count)
	for i in count:
		var part = boss.parts[count - 1 - i if backwards else i]
		grounded[i] = int(body_fits(part.global_position, part.radius))
	var length := path.get_baked_length() - start
	for step in range(1, ceili(length / RECOVERY_SAMPLE) + 1):
		var station := start + minf(step * RECOVERY_SAMPLE, length)
		var all_grounded := true
		for i in count:
			var part = boss.parts[count - 1 - i if backwards else i]
			var at := path.sample_baked(station - boss.section_spacing * i)
			if body_fits(at, part.radius):
				grounded[i] = 1
			elif grounded[i] != 0 or not opening_claw._wall_sweep(at, at, part.radius, deck_rails).is_empty():
				return INF
			else:
				all_grounded = false
		if all_grounded:
			return station
	return INF


func _plan_clearance_shift(allow_pivot := false) -> bool:
	var from := PackedVector2Array()
	recovery_pivot = Vector2.ZERO
	for part in boss.parts:
		from.append(part.global_position)
		recovery_pivot += part.global_position
	recovery_pivot /= from.size()
	# When the last authored pose straddles both rails, pivot the entire
	# occupied trail together so that the joints keep their distances.
	var angles := [0.0, -12.0, 12.0, -24.0, 24.0, -36.0, 36.0, -52.0, 52.0] if allow_pivot else [0.0]
	var distances := [0.0, 6.0, 12.0, 24.0, 36.0, 56.0, 80.0]
	if allow_pivot:
		distances.append(108.0)
	for degrees: float in angles:
		var angle := deg_to_rad(degrees)
		for distance: float in distances:
			for sector in (1 if distance == 0.0 else 8):
				var offset := global_transform.basis_xform(Vector2.from_angle(sector * PI / 4.0) * distance)
				if _deck_recovery_fits(from, offset, angle):
					recovery_translation = offset
					recovery_rotation = angle
					for i in boss.route.point_count:
						recovery_origin.append(boss.route.get_point_position(i))
					return true
	return false


func _shifted_point(point: Vector2, offset: Vector2, angle: float) -> Vector2:
	return recovery_pivot + (point - recovery_pivot).rotated(angle) + offset


func _deck_recovery_fits(positions: PackedVector2Array, offset: Vector2, angle: float) -> bool:
	for i in positions.size():
		var radius: float = boss.parts[i].radius
		if not body_fits(_shifted_point(positions[i], offset, angle), radius):
			return false
	for i in positions.size():
		var from := positions[i]
		var radius: float = boss.parts[i].radius
		var on_deck: bool = boss._has_floor(from, radius)
		# A hanging section can lift over the deck rail. Valves and arena seals
		# still block the movement, and every endpoint must clear the rail.
		var exclude: Array[RID] = []
		if not on_deck:
			exclude = deck_rails
		var overlap := opening_claw._wall_sweep(from, from, radius, exclude)
		var travel := offset.length() + from.distance_to(recovery_pivot) * absf(angle)
		var samples := maxi(1, ceili(travel / 8.0))
		var first_step := _shifted_point(from, offset / samples, angle / samples) - from
		if not overlap.is_empty() and first_step.dot(overlap.normal) <= 0.0:
			return false
		var previous := from
		for sample in range(1, samples + 1):
			var weight := float(sample) / samples
			var at := _shifted_point(from, offset * weight, angle * weight)
			var has_floor: bool = boss._has_floor(at, radius)
			if on_deck and not has_floor:
				return false
			on_deck = has_floor
			if overlap.is_empty():
				if not opening_claw._wall_sweep(previous, at, radius, exclude).is_empty():
					return false
			else:
				var contact := opening_claw._wall_sweep(at, at, radius, exclude)
				if not contact.is_empty() and contact.collider != overlap.collider:
					return false
				overlap = contact
			previous = at
	return true


func _recover_onto_deck(dt: float) -> void:
	var finished: bool
	if recovery_target >= 0.0:
		boss.progress = move_toward(boss.progress, recovery_target, lineup_speed * dt)
		finished = is_equal_approx(boss.progress, recovery_target)
	else:
		age += dt
		var turn_travel: float = boss.progress * 0.5 * absf(recovery_rotation)
		var duration := maxf(0.24, (recovery_translation.length() + turn_travel) / lineup_speed)
		var weight := smoothstep(0.0, duration, age)
		for i in recovery_origin.size():
			boss.route.set_point_position(i, _shifted_point(recovery_origin[i],
				recovery_translation * weight, recovery_rotation * weight))
		boss.progress = boss.route.get_baked_length()
		finished = age >= duration
	boss._place_sections(true)
	for part in boss.parts:
		if part.solid and not body_fits(part.global_position, part.radius):
			part.set_solid(false)
	if finished:
		_enter(Step.REST)


func update_health_bar() -> void:
	if state == Step.OPENING_CLAW:
		health_bar.hide()
		return
	super.update_health_bar()


func _plan_pursuit_fallback(trail: Curve2D, start: float, head: Vector2, forward: Vector2) -> void:
	var target: Vector2 = boss.player.global_position
	if forward.dot(head.direction_to(target)) < -0.45:
		var local := to_local(head)
		var deck_direction := signf(forward.dot(global_transform.x))
		var opposite_rail := -signf(local.y) * 108.0
		var turn_x := clampf(local.x - deck_direction * 350.0,
			pursuit_near.position.x + 65.0, pursuit_far.position.x - 65.0)
		if absf(local.y) >= 55.0 and _try_pursuit_path(trail, start, head, forward,
				to_global(Vector2(turn_x, opposite_rail)), false):
			return
		if _back_into_turn_lane():
			return
	super._plan_pursuit_fallback(trail, start, head, forward)


func _back_into_turn_lane() -> bool:
	var reverse := _reverse_trail(_occupied_trail(0.0))
	var start := reverse.get_baked_length()
	var length: float = boss.section_spacing * (boss.parts.size() - 1)
	var tail := reverse.sample_baked(start)
	var heading := reverse.sample_baked(start - 3.0).direction_to(tail)
	var local := to_local(tail)
	var limit := deg_to_rad(pursuit_turn_degrees)
	var deck_direction := signf(heading.dot(global_transform.x))
	var far_x := pursuit_far.position.x - 80.0 if deck_direction > 0.0 else pursuit_near.position.x + 80.0
	if (far_x - local.x) * deck_direction < 210.0:
		return false
	var rail := -108.0 if local.y <= 0.0 else 108.0
	for y: float in [rail, -rail]:
		for radius in pursuit_turn_radii:
			for side: float in [-1.0, 1.0]:
				var turn := _turn_to_goal(reverse, tail, heading, to_global(Vector2(far_x, y)), radius, side, limit)
				if turn.is_empty():
					continue
				var path := _reverse_trail(turn.path)
				if not _outbound_fits(path, length):
					continue
				boss.route = path
				boss.progress = path.get_baked_length()
				back_target = length
				_enter(Step.PURSUE_BACK)
				return true
	return false


func _plan_outbound() -> void:
	# Take a short run along the deck before asking for another turn.
	var trail := _occupied_trail()
	var start := trail.get_baked_length()
	var head := trail.sample_baked(start)
	var heading := trail.sample_baked(start - 3.0).direction_to(head)
	var local := to_local(head)
	var forward := -1.0 if heading.dot(global_transform.x) < 0.0 else 1.0
	_after_recovery = Step.PURSUE
	_pursuit_target = boss.player.global_position
	for direction: float in [forward, -forward]:
		for distance: float in [280.0, 440.0]:
			var x := clampf(local.x + direction * distance, pursuit_near.position.x + 65.0,
				pursuit_far.position.x - 65.0)
			for y: float in [clampf(local.y, -88.0, 88.0), 0.0, -80.0, 80.0]:
				if _try_pursuit_path(trail, start, head, heading, to_global(Vector2(x, y)), false):
					return
	_enter(Step.REST)


func _aim(previous: Vector2) -> Vector2:
	if boss.visual.landing_pose_active():
		return previous
	var desired := super._aim(previous)
	return Vector2.from_angle(rotate_toward(previous.angle(), desired.angle(),
		7.6 * get_physics_process_delta_time()))


func _uses_mouth_core() -> bool:
	return boss.visual.has_recovered_mouth()


func _sync_fire_pose() -> void:
	if _uses_mouth_core():
		boss.visual.sync_fire_head(fire_axis)


func fire_origin(action := -1) -> Vector2:
	if not _uses_mouth_core() or state != Step.FIRE:
		return super.fire_origin(action)
	var edges: PackedVector2Array = boss.visual.mouth_edges()
	return edges[0].lerp(edges[1], 0.5)


func _release_fireball(at: Vector2) -> void:
	if not _uses_mouth_core():
		super._release_fireball(at)
		return
	boss.visual.fire_core.hide()
	fire.launch(at, fire_axis, true, boss.parts[0].global_position)
