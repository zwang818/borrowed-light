extends Node2D
## Post-valve phase and the closed deck shared by the four first-encounter attacks.

const TIMING := preload("art/first_fight/timing.gd")
const FX := preload("first_fight_fx.gd")
const FIREBALL := preload("first_fight_fire.gd")
const TAIL_FIRE := preload("first_tail_fire.gd")
const ARMORED_CHARGE := preload("first_charge.gd")
const SHELL := preload("shell.gd")
const GOLD := Color("#e6a85d")
const RED := Color("#ca6760")
const LOCK_SPAN := 540.0
const TAIL_SAMPLES := 64
const FIRE_WINDUP := 0.80
const FIRE_RELEASE_POSE := 18
const DASH_BASE_SPEED_A := 588.0
const DASH_BASE_SPEED_B := 550.0
const DASH_PATH_SAMPLE := 16.0
const STRAIGHT_WARNING_SAMPLE := 4.0
const BITE_WARNING_TIME := 0.28
const BITE_LOCK_TIME := 0.58
const BITE_CONTACT_TIME := 0.75
const BITE_MISS_TIME := 0.46
const HEALTH_OFFSET := Vector2(0, -96)
const FIRE_COOLDOWN := 4.0
const FIRE_HEAD_DISTANCE := 360.0
const FIRE_BODY_DISTANCE := 235.0
const BITE_MOUTH_DISTANCE := 86.0
const SIDE_SWEEP_DISTANCE := 125.0
const RECENT_ATTACK_SECONDS := 10.0
const PURSUIT_DASH_LENGTH := 310.0
const PURSUIT_MIN_DASH := 150.0
const PURSUIT_FIRE_DISTANCE := 480.0
const PURSUIT_REPLAN_DISTANCE := 112.0

enum Step {
	ARMORED, BREAK, BACK_UP, APPROACH, WARN_A, DASH_A, PARK, TURN, ALIGN_B, WARN_B, DASH_B,
	AFTER_DASH, TAIL_WARN, TAIL_SWEEP, TAIL_HOLD, TAIL_RETRACT, BITE, FIRE, REST, RETREAT, DONE,
	CROSS_LANE, PURSUE, PURSUE_BACK, WARN_PURSUIT, DASH_PURSUIT, OPENING_CLAW, DECK_RECOVERY,
}
enum Attack { NONE, DASH, TAIL, BITE, FIRE }
signal stage_changed(next: int)

@export_category("暗道出口战斗")
@export var use_large_body := true
@export_range(1, 40) var combat_health := 30
@export var armor_break_on_arena_walls := false
@export var lineup_speed := 310.0
@export var pursuit_turn_radii := PackedFloat32Array([72.0, 108.0])
@export_range(90.0, 270.0, 1.0) var pursuit_turn_degrees := 243.0
@export var recovery_seconds := 0.56
@export_range(0.5, 2.0, 0.01) var dash_speed_multiplier := 1.50
@export_range(0.20, 0.80, 0.01) var dash_warning_a := 0.35
@export_range(0.20, 0.80, 0.01) var dash_warning_b := 0.27
@export_range(0.1, 2.0, 0.01) var dash_turn_seconds := 0.62
@export_range(0.1, 2.0, 0.01) var dash_align_seconds := 0.63
@export var dash_return_turn_speed := 420.0
@export var dash_damage := 2
@export var body_contact_damage := 1
@export var tail_damage := 2
@export_range(85.0, 155.0, 1.0) var tail_sweep_degrees := 144.0
@export_range(0.0, 70.0, 1.0) var tail_extension := 59.0
@export var tail_fixed_spacing := false
@export var tail_scrape_atlas := false
@export var tail_warning := 0.55
@export var tail_sweep_seconds := 0.39
@export var tail_hold := 0.60
@export var tail_burn_seconds := 3.0
@export var tail_burn_damage := 1
@export_range(0.15, 2.0, 0.05) var tail_burn_interval := 0.60
## Reserved for a later encounter.
@export var bite_enabled := false
@export var bite_range := 154.0
@export var bite_half_degrees := 58.0
@export_category("巨型火球")
@export var fireball_speed := 575.0
@export var fireball_range := 1380.0
@export_range(0.0, 1.0, 0.01) var fireball_straight_seconds := 0.20
@export_range(0.0, 1.5, 0.01) var fireball_tracking_seconds := 0.65
@export_range(0.0, 90.0, 1.0) var fireball_turn_rate_degrees := 16.0
@export_range(0.0, 90.0, 1.0) var fireball_max_turn_degrees := 10.0
@export_range(0.0, 180.0, 1.0) var fireball_tracking_half_degrees := 45.0
@export_range(0.0, 500.0, 1.0) var fireball_lock_distance := 180.0
@export var fireball_contact_radius := 28.0
@export var blast_radius := 76.0
@export var blast_damage := 2
@export var burn_radius := 62.0
@export var burn_seconds := 3.4
@export_range(0.15, 4.0, 0.05) var burn_interval := 0.55
@export var burn_damage := 1

@onready var audio := get_node_or_null("../HaulerAudio")
@onready var near_line: Marker2D = $NearLine
@onready var far_line: Marker2D = $FarLine
@onready var first_start: Marker2D = $LaneAStart
@onready var turn_start: Marker2D = $LaneAStop
@onready var turn_nose: Marker2D = $TurnNose
@onready var turn_end: Marker2D = $LaneBEntry
@onready var second_stop: Marker2D = $LaneBStop
@onready var outer_start: Marker2D = $OuterLaneStart
@onready var outer_stop: Marker2D = $OuterLaneStop
@onready var outer_turn_nose: Marker2D = $OuterTurnNose
@onready var outer_turn_end: Marker2D = $OuterLaneBEntry
@onready var pursuit_near: Marker2D = $PursuitNear
@onready var pursuit_far: Marker2D = $PursuitFar

var boss
var fx := FX.new()
var fire := FIREBALL.new()
var tail_fire := TAIL_FIRE.new()
var barriers: Array[StaticBody2D] = []
var boundary_shapes: Array[CollisionShape2D] = []
var deck_locked := false
var preview_near_line := false
var line_y_span := Vector2(-96.0, 224.0)
var state := Step.ARMORED
var age := 0.0
var health := 0
var vulnerable := false
var broken := false
var delivered_bursts: Dictionary = {}
var tracks := Vector2.ZERO
var station_from := 0.0
var station_to := 0.0
var turn_station := 0.0
var lower_station := 0.0
var warn_from := Vector2.ZERO
var warn_to := Vector2.ZERO
var _dash_floor: Array[PackedVector2Array] = []
var back_target := 0.0
var retreat_requested := false
var first_lineup := true
var dash_spent := false
var tail_spent := false
var bite_locked := false
var bite_checked := false
var fire_locked := false
var fire_released := false
var charge_sprite: AnimatedSprite2D
var grabbed := false
var grab_origin := Vector2.ZERO
var grab_sprite: AnimatedSprite2D
var bite_axis := Vector2.LEFT
var fire_axis := Vector2.LEFT
var bite_floor := PackedVector2Array()
var bite_origin := Vector2.ZERO
var fire_guide := PackedVector2Array()
var fire_lane := PackedVector2Array()
var armor_point := Vector2.ZERO
var armor_fx_started := false
var head_art := Sprite2D.new()
var health_bar := Node2D.new()
var show_world_health := true
var shell_probe := CircleShape2D.new()
var shape_query := PhysicsShapeQueryParameters2D.new()
var contact_probe := CircleShape2D.new()
var contact_query := PhysicsShapeQueryParameters2D.new()
var player_radius := 8.0
var _previous_parts := PackedVector2Array()
var _lane_step := Step.WARN_A
var _after_recovery := Step.APPROACH
var _rejoin_lane := false
var _outer_lane := false
var _returning_to_lane_a := false
var _last_attack := Attack.NONE
var _recent_attack_left := 0.0
var _fire_cooldown := 0.0
var _pursuit_target := Vector2.ZERO
var _pursuit_end := 0.0


func _ready() -> void:
	add_child(fx)
	fire.fight = self
	tail_fire.fight = self
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_as_relative = false
	z_index = 6
	shape_query.shape = shell_probe
	shape_query.collision_mask = 1
	contact_query.shape = contact_probe
	contact_query.collision_mask = SHELL.SOLID
	for end in [near_line, far_line]:
		var wall := StaticBody2D.new()
		wall.position = end.position
		wall.collision_layer = 1
		wall.collision_mask = 0
		var seam := RectangleShape2D.new()
		seam.size = Vector2(4, LOCK_SPAN)
		var collision := CollisionShape2D.new()
		collision.shape = seam
		collision.disabled = true
		wall.add_child(collision)
		add_child(wall)
		barriers.append(wall)
		boundary_shapes.append(collision)
	head_art.centered = false
	head_art.z_as_relative = false
	head_art.z_index = 9
	head_art.hide()
	add_child(head_art)
	health_bar.name = "HaulerHealth"
	health_bar.top_level = true
	health_bar.z_as_relative = false
	health_bar.z_index = 20
	health_bar.hide()
	health_bar.draw.connect(_draw_health_bar)
	add_child(health_bar)


func bind(hauler) -> void:
	boss = hauler
	var feet: CollisionShape2D = boss.player.get_node("CollisionShape2D")
	player_radius = (feet.shape as CircleShape2D).radius * boss.player.global_scale.x
	contact_probe.radius = player_radius + boss.player.safe_margin + 0.05
	for part in boss.parts:
		part.first_fight = self
	if audio != null:
		boss.player.died.connect(audio.clear)


func reset() -> void:
	set_seals(false)
	clear_effects()
	health = 0
	vulnerable = false
	broken = false
	health_bar.hide()
	delivered_bursts.clear()
	retreat_requested = false
	first_lineup = true
	_lane_step = Step.WARN_A
	_after_recovery = Step.APPROACH
	_rejoin_lane = false
	_outer_lane = false
	_returning_to_lane_a = false
	_last_attack = Attack.NONE
	_recent_attack_left = 0.0
	_fire_cooldown = 0.0
	_pursuit_target = Vector2.ZERO
	_pursuit_end = 0.0
	armor_fx_started = false
	state = Step.ARMORED
	age = 0.0
	if is_instance_valid(boss):
		if audio != null and boss.player.died.is_connected(audio.clear):
			boss.player.died.disconnect(audio.clear)
		for part in boss.parts:
			part.first_fight = null
	boss = null
	queue_redraw()


func set_seals(value: bool) -> void:
	deck_locked = value
	for shape in boundary_shapes:
		shape.set_deferred("disabled", not value)
	queue_redraw()


func start_break(at: Vector2) -> void:
	if state != Step.ARMORED:
		return
	armor_point = at
	boss._close_latches()
	boss.attack_spent = false
	boss.attack_is_tail = false
	boss._enter_phase(boss.Phase.WATCH)
	_enter(Step.BREAK)


func hit_shell(part: Node2D, damage: int, burst: int) -> void:
	if damage <= 0 or part == null or not part.solid:
		return
	if not vulnerable or health <= 0:
		if state == Step.ARMORED and deck_locked:
			play_audio(&"damage/armor_ping", part.global_position)
		return
	if burst != 0:
		if delivered_bursts.has(burst):
			return
		delivered_bursts[burst] = true
	health = maxi(health - damage, 0)
	play_audio(&"damage/body_hit", part.global_position)
	health_bar.queue_redraw()
	if health == 0:
		vulnerable = false
		health_bar.hide()
		retreat_requested = true


func is_fighting() -> bool:
	return state >= Step.CROSS_LANE or (state > Step.ARMORED and state < Step.RETREAT)


func damage_on_contact() -> void:
	var hero: CharacterBody2D = boss.player
	if not deck_locked or not hero.controls_enabled or hero.invulnerability_remaining > 0.0:
		return
	var armored_combat: bool = state == Step.ARMORED and boss.phase in [boss.Phase.WATCH,
		boss.Phase.WINDUP, boss.Phase.DASH, boss.Phase.RECOVER]
	if not vulnerable and not armored_combat:
		return
	# A slide can hit a section before it moves away. The shape query also
	# catches a section moving into a stationary player, including its coupling.
	for i in hero.get_slide_collision_count():
		var part := hero.get_slide_collision(i).get_collider() as SHELL
		if part in boss.parts and part.solid:
			hit_player_with_body(body_contact_damage)
			return
	contact_query.transform = Transform2D(0.0, hero.global_position)
	for contact in get_world_2d().direct_space_state.intersect_shape(contact_query):
		var part := contact.collider as SHELL
		if part in boss.parts and part.solid:
			hit_player_with_body(body_contact_damage)
			return


func play_audio(cue: StringName, at: Vector2) -> void:
	if audio != null:
		audio.play_cue(cue, at)


func hit_player_with_body(damage: int) -> void:
	var hero: CharacterBody2D = boss.player
	var before: int = hero.health
	hero.apply_damage(damage)
	if hero.health < before and not hero.is_dead:
		play_audio(&"damage/player_contact", hero.global_position)


func _enter(next: Step) -> void:
	var previous := state
	state = next
	age = 0.0
	if audio != null:
		_play_stage_audio(previous)
	stage_changed.emit(next)


func _play_stage_audio(previous: Step) -> void:
	var head: Vector2 = boss.parts[0].global_position
	if previous in [Step.DASH_A, Step.DASH_B, Step.DASH_PURSUIT] and state != Step.RETREAT:
		play_audio(&"dash/brake", head)
	match state:
		Step.WARN_A, Step.WARN_PURSUIT: play_audio(&"dash/outbound_warning", head)
		Step.WARN_B: play_audio(&"dash/return_warning", head)
		Step.DASH_A, Step.DASH_B, Step.DASH_PURSUIT: play_audio(&"dash/release", head)
		Step.TURN: play_audio(&"dash/turn", head)
		Step.TAIL_WARN: play_audio(&"tail/brace_warning", boss.parts[-1].global_position)
		Step.TAIL_SWEEP: play_audio(&"tail/swing_scrape", boss.parts[-1].global_position)
		Step.TAIL_RETRACT: play_audio(&"tail/retract", boss.parts[-1].global_position)
		Step.FIRE: play_audio(&"fireball/charge", fire_origin())
		Step.RETREAT: play_audio(&"retreat/power_drop", head)


func advance(dt: float) -> void:
	if retreat_requested:
		retreat_requested = false
		clear_effects()
		_enter(Step.RETREAT)
		boss.begin_first_retreat()
		return
	fire.advance(dt)
	tail_fire.advance(dt)
	_fire_cooldown = maxf(0.0, _fire_cooldown - dt)
	_recent_attack_left = maxf(0.0, _recent_attack_left - dt)
	if _recent_attack_left <= 0.0:
		_last_attack = Attack.NONE
	age += dt
	match state:
		Step.BREAK:
			_break()
		Step.BACK_UP:
			var next := move_toward(boss.progress, back_target, lineup_speed * dt)
			if _place_track(next) and is_equal_approx(next, back_target):
				_plan_outbound()
		Step.APPROACH:
			var speed := dash_return_turn_speed if _returning_to_lane_a else lineup_speed
			if _travel(dt, speed):
				_choose_attack(Step.WARN_A)
		Step.WARN_A:
			if age >= dash_warning_a:
				_start_dash(Step.DASH_A)
		Step.DASH_A:
			if _dash(DASH_BASE_SPEED_A):
				_enter(Step.PARK)
		Step.PARK:
			if age >= TIMING.at(TIMING.DASH.turn_start) - TIMING.at(TIMING.DASH.full_stop_a):
				_choose_attack(Step.TURN)
		Step.TURN:
			if _drive_over(dash_turn_seconds):
				station_from = turn_station
				station_to = lower_station
				_enter(Step.ALIGN_B)
		Step.ALIGN_B:
			if _drive_over(dash_align_seconds):
				_choose_attack(Step.WARN_B)
		Step.WARN_B:
			if age >= dash_warning_b:
				_start_dash(Step.DASH_B)
		Step.DASH_B:
			if _dash(DASH_BASE_SPEED_B):
				_enter(Step.AFTER_DASH)
		Step.CROSS_LANE:
			if _travel(dt, lineup_speed):
				_enter(Step.PARK if _lane_step == Step.WARN_A else Step.AFTER_DASH)
		Step.PURSUE:
			var player_at: Vector2 = boss.player.global_position
			if age >= 0.30 and player_at.distance_to(_pursuit_target) > PURSUIT_REPLAN_DISTANCE:
				_choose_attack(Step.PURSUE)
			elif _travel(dt, lineup_speed):
				_finish_pursuit()
		Step.PURSUE_BACK:
			var next := move_toward(boss.progress, back_target, lineup_speed * dt)
			if _place_track(next) and is_equal_approx(next, back_target):
				_choose_attack(Step.PURSUE)
		Step.WARN_PURSUIT:
			if age >= dash_warning_a:
				_start_dash(Step.DASH_PURSUIT)
		Step.DASH_PURSUIT:
			if _dash(DASH_BASE_SPEED_A):
				_enter(Step.REST)
		Step.AFTER_DASH:
			if age >= recovery_seconds:
				_choose_attack(Step.APPROACH)
		Step.TAIL_WARN, Step.TAIL_SWEEP, Step.TAIL_HOLD, Step.TAIL_RETRACT:
			_tail()
		Step.BITE:
			_bite()
		Step.FIRE:
			_fire()
		Step.REST:
			if age >= recovery_seconds:
				_continue_route()
	queue_redraw()


func _break() -> void:
	if not armor_fx_started and age >= TIMING.at(TIMING.ARMOR.armor_break):
		armor_fx_started = true
		broken = true
		fx.spawn(FX.ARMOR, armor_point, 0.0, 0.47)
		play_audio(&"damage/plate_crack", armor_point)
	if not vulnerable and age >= TIMING.at(TIMING.ARMOR.vulnerable):
		health = combat_health
		vulnerable = true
		play_audio(&"damage/body_exposed", boss.parts[0].global_position)
		health_bar.queue_redraw()
	if age >= TIMING.at(TIMING.ARMOR.end_frame):
		back_target = maxf(0.0, boss.progress - 83.0)
		_enter(Step.BACK_UP)


func _choose_attack(route_step: Step) -> void:
	var head: Vector2 = boss.parts[0].global_position
	var target: Vector2 = boss.player.global_position
	var pursue := route_step != Step.TURN and _player_in_pursuit_area()
	_after_recovery = Step.PURSUE if pursue else route_step
	if not pursue and route_step == Step.PURSUE:
		_after_recovery = Step.APPROACH
	var sees_player := can_hurt_from(head)
	if bite_enabled and sees_player and _near_mouth(head, target) and _last_attack != Attack.BITE:
		_start_bite()
		return
	if _tail_reaches(target):
		_start_tail()
		return

	var lane := route_step in [Step.WARN_A, Step.WARN_B]
	var reach := head.distance_to(target)
	var tail: Vector2 = boss.parts[-1].global_position
	var nearest := Geometry2D.get_closest_point_to_segment(target, head, tail)
	var fire_position := not pursue or (_in_pursuit_area(head) and reach <= PURSUIT_FIRE_DISTANCE)
	if route_step != Step.TURN and sees_player and reach >= FIRE_HEAD_DISTANCE and reach <= fireball_range \
			and fire_position and nearest.distance_to(target) >= FIRE_BODY_DISTANCE \
			and (pursue or not lane or not _in_charge_lane(route_step, target)) \
			and _fire_cooldown <= 0.0 and not is_instance_valid(fire.shot):
		_start_fire()
		return
	if pursue:
		_plan_pursuit()
		return
	_continue_route()


func _near_mouth(head: Vector2, target: Vector2) -> bool:
	var forward: Vector2 = boss.axes[0]
	var toward := target - head
	if toward.dot(forward) < boss.parts[0].radius * 0.5 or toward.length() > bite_range:
		return false
	var jaw := mouth(forward)
	if boss.visual.large != null:
		jaw = _visible_point(head, boss.visual.head_point_in_pose(forward, boss.visual.Pose.HEAD_OPEN, 12, "mouth"))
	return jaw.distance_to(target) <= BITE_MOUTH_DISTANCE and cast_wall(jaw, target).is_empty()


func _remember_attack(attack: Attack) -> void:
	_last_attack = attack
	_recent_attack_left = RECENT_ATTACK_SECONDS


func _lane_end(lane: Step) -> Vector2:
	if lane == Step.WARN_A:
		return outer_stop.global_position if _outer_lane else turn_start.global_position
	return second_stop.global_position


func _in_charge_lane(lane: Step, target: Vector2) -> bool:
	var head: Vector2 = boss.parts[0].global_position
	var end := _lane_end(lane)
	var direction := head.direction_to(end)
	var rear: Vector2 = head - direction * boss.section_spacing * (boss.parts.size() - 1)
	var nearest := Geometry2D.get_closest_point_to_segment(target, rear, end)
	return nearest.distance_to(target) <= boss.parts[0].radius + player_radius + 9.0


func _continue_route() -> void:
	if _after_recovery == Step.PURSUE:
		_choose_attack(Step.PURSUE)
		return
	if _after_recovery == Step.APPROACH:
		_plan_outbound()
		return
	if _after_recovery == Step.TURN:
		_start_turn()
		return
	_lane_step = _after_recovery
	_finish_lane_route(_lane_step)
	var head: Vector2 = boss.parts[0].global_position
	if can_hurt_from(head):
		warn_from = head
		warn_to = _lane_end(_lane_step)
		_build_dash_floor(boss.route, boss.progress, station_to)
		_remember_attack(Attack.DASH)
		_enter(_lane_step)
		return
	_enter(Step.CROSS_LANE)


func _finish_lane_route(lane: Step) -> void:
	# The return straight was already added when the nose began the far turn.
	if lane == Step.WARN_A:
		boss.route.add_point(_lane_end(lane))
	station_to = boss.route.get_baked_length()


func _plan_outbound() -> void:
	var trail := _occupied_trail()
	var start := trail.get_baked_length()
	var route := trail.duplicate() as Curve2D
	var target: Vector2 = to_local(boss.player.global_position)
	var main_band: float = boss.parts[0].radius + player_radius
	_outer_lane = target.y < first_start.position.y - main_band and target.x >= first_start.position.x - main_band
	var outbound := outer_start if _outer_lane else first_start
	var y_a := outbound.position.y
	var y_b := turn_end.position.y
	var points := PackedVector2Array([Vector2(136, 16), Vector2(126, 42), Vector2(158, y_a),
		Vector2(192, y_a), Vector2(233, y_a), outbound.position]) if first_lineup else PackedVector2Array([
		Vector2(253, y_b), Vector2(200, y_b), Vector2(139, (y_a + y_b) * 0.5),
		Vector2(155, y_a + 16), Vector2(168, y_a), Vector2(188, y_a), Vector2(232, y_a), outbound.position])
	if _outer_lane and not first_lineup:
		points = PackedVector2Array([Vector2(243.0, y_b), Vector2(173.0, 138.0), Vector2(143.0, 64.0),
			Vector2(162.0, -12.0), Vector2(209.0, y_a), Vector2(251.0, y_a), outbound.position])
	if first_lineup and not _rejoin_lane:
		# A successful bait can now approach Valve0 from the opposite side.
		# Rejoin the same post-break lane without crossing the valve on exit.
		var entry := boss.first_charge.route_around(boss.parts[0].global_position, to_global(points[0]), true) as PackedVector2Array
		if entry.size() > 1:
			for i in range(entry.size() - 2, -1, -1):
				points.insert(0, to_local(entry[i]))
	if not _rejoin_lane:
		_append_smooth(route, points)
	_returning_to_lane_a = not first_lineup and not _rejoin_lane
	if _rejoin_lane or not _outbound_fits(route, start):
		_returning_to_lane_a = false
		# The authored turn can cut Valve0's corner when we enter it from the flank.
		# Keep the occupied trail and reconnect to the straight from a clear waypoint.
		var join := to_global(Vector2(233.0, y_a))
		var detour: PackedVector2Array = boss.first_charge.route_around(boss.parts[0].global_position, join, true)
		for point in detour:
			trail.add_point(point)
		trail.add_point(outbound.global_position)
		if detour.is_empty() or not _outbound_fits(trail, start):
			_rejoin_lane = true
			_after_recovery = Step.APPROACH
			_enter(Step.REST)
			return
		route = trail
	boss.route = route
	boss.progress = start
	first_lineup = false
	_rejoin_lane = false
	station_to = route.get_baked_length()
	_enter(Step.APPROACH)


func _occupied_trail(rollback_margin := 9.0) -> Curve2D:
	# Keep the exact path under all seven sections when changing destination.
	var history: Curve2D = boss.route
	var head: float = boss.progress
	var begin := maxf(0.0, head - (boss.parts.size() - 1) * boss.section_spacing - rollback_margin)
	var count := maxi(2, ceili((head - begin) / 3.0))
	var trail := Curve2D.new()
	trail.bake_interval = 2.0
	for i in range(count + 1):
		trail.add_point(history.sample_baked(lerpf(begin, head, float(i) / count)))
	return trail


func _player_in_pursuit_area() -> bool:
	return _in_pursuit_area(boss.player.global_position)


func _in_pursuit_area(at: Vector2) -> bool:
	var area := Rect2(pursuit_near.position, pursuit_far.position - pursuit_near.position)
	return area.has_point(to_local(at)) and _inside(at)


func _plan_pursuit() -> void:
	var trail := _occupied_trail()
	var start := trail.get_baked_length()
	var head := trail.get_point_position(trail.point_count - 1)
	var forward := trail.sample_baked(maxf(0.0, start - 3.0)).direction_to(head)
	if forward.is_zero_approx():
		forward = boss.axes[0]
	_pursuit_target = boss.player.global_position
	var target := to_local(_pursuit_target)
	var radius: float = boss.parts[0].radius
	var near := pursuit_near.position + Vector2(0.0, radius + 6.0)
	var far := pursuit_far.position - Vector2(radius + 8.0, radius + 6.0)
	# Leave a little rail clearance and try a flanking position if the player
	# is too close for the long chassis to turn directly toward them.
	var goal := target.clamp(near, far)
	var flank := maxf(92.0, radius * 2.4)
	for at in [goal, (goal - Vector2(flank, 0)).clamp(near, far),
			(goal + Vector2(flank, 0)).clamp(near, far), Vector2(goal.x, (near.y + far.y) * 0.5)]:
		if _try_pursuit_path(trail, start, head, forward, to_global(at)):
			return
	_plan_pursuit_fallback(trail, start, head, forward)


func _plan_pursuit_fallback(_trail: Curve2D, _start: float, _head: Vector2, _forward: Vector2) -> void:
	# At a rail, roll back along the verified trail to get turning room.
	back_target = maxf(boss.section_spacing * (boss.parts.size() - 1), boss.progress - 176.0)
	if back_target < boss.progress - 12.0 and _chassis_fits(boss.route, back_target):
		_enter(Step.PURSUE_BACK)
		return
	_rejoin_lane = true
	_plan_outbound()


func _try_pursuit_path(trail: Curve2D, start: float, head: Vector2, forward: Vector2, goal: Vector2,
		reserve_dash := true) -> bool:
	if head.distance_to(goal) < 84.0:
		return false
	var path: Curve2D
	var turn_end_at := 0.0
	var shortest := INF
	var limit := deg_to_rad(pursuit_turn_degrees)
	for turn_radius in pursuit_turn_radii:
		for side: float in [-1.0, 1.0]:
			var turn := _turn_to_goal(trail, head, forward, goal, turn_radius, side, limit, shortest)
			if not turn.is_empty() and _outbound_fits(turn.path, start):
				path = turn.path
				shortest = turn.distance
				turn_end_at = turn.end_of_turn
	if path == null:
		return false
	boss.route = path
	boss.progress = start
	_pursuit_end = path.get_baked_length()
	station_to = _pursuit_end
	if reserve_dash and _pursuit_end - turn_end_at >= PURSUIT_MIN_DASH:
		station_to = maxf(turn_end_at, _pursuit_end - PURSUIT_DASH_LENGTH)
	_enter(Step.PURSUE)
	return true


func _turn_to_goal(trail: Curve2D, head: Vector2, forward: Vector2, goal: Vector2,
		radius: float, side: float, limit: float, max_distance := INF) -> Dictionary:
	# The first arc tangent must match the occupied trail's direction.
	var center := head + forward.rotated(PI * 0.5) * radius * side
	var to_goal := goal - center
	if to_goal.length() <= radius:
		return {}
	var normal := (head - center).angle()
	var tangent := to_goal.angle() - side * acos(radius / to_goal.length())
	var angle := fposmod(side * (tangent - normal), TAU)
	if angle > TAU - 0.002:
		angle = 0.0
	if angle >= limit:
		return {}
	var arc_length := angle * radius
	var distance := arc_length + goal.distance_to(center + Vector2.from_angle(tangent) * radius)
	if distance >= max_distance:
		return {}
	var path := trail.duplicate() as Curve2D
	var samples := ceili(arc_length / 8.0)
	for i in range(1, samples + 1):
		path.add_point(center + Vector2.from_angle(normal + side * angle * i / samples) * radius)
	var end_of_turn := path.get_baked_length()
	path.add_point(goal)
	return {"path": path, "end_of_turn": end_of_turn, "distance": distance}


func _finish_pursuit() -> void:
	var player_at: Vector2 = boss.player.global_position
	var head: Vector2 = boss.parts[0].global_position
	if (_pursuit_end - boss.progress < PURSUIT_MIN_DASH or player_at.distance_to(_pursuit_target) > 68.0
			or not _player_in_pursuit_area() or not can_hurt_from(head)):
		_choose_attack(Step.PURSUE)
		return
	station_to = _pursuit_end
	warn_from = head
	warn_to = boss.route.sample_baked(station_to)
	_lane_step = Step.WARN_PURSUIT
	_build_dash_floor(boss.route, boss.progress, station_to)
	_remember_attack(Attack.DASH)
	_enter(Step.WARN_PURSUIT)


func _outbound_fits(track: Curve2D, start: float) -> bool:
	var end := track.get_baked_length()
	var count := maxi(1, ceili((end - start) / 4.0))
	for i in range(1, count + 1):
		if not _chassis_fits(track, lerpf(start, end, float(i) / count)):
			return false
	return true


func _append_smooth(route: Curve2D, local_points: PackedVector2Array) -> void:
	var last := route.point_count - 1
	var previous := route.get_point_position(last)
	var previous_axis := route.get_point_position(last - 1).direction_to(previous)
	route.set_point_out(last, previous_axis * minf(18.0, previous.distance_to(to_global(local_points[0])) * 0.26))
	for i in local_points.size():
		var at := to_global(local_points[i])
		if i == local_points.size() - 1:
			route.add_point(at)
			break
		var after := to_global(local_points[i + 1])
		var incoming := previous.direction_to(at)
		var outgoing := at.direction_to(after)
		var tangent := (incoming + outgoing).normalized()
		route.add_point(at, -tangent * minf(at.distance_to(previous) * 0.26, 25.0),
			tangent * minf(at.distance_to(after) * 0.26, 25.0))
		previous = at


func _travel(dt: float, speed: float) -> bool:
	var next := move_toward(boss.progress, station_to, speed * dt)
	return _place_track(next) and is_equal_approx(next, station_to)


func _drive_over(seconds: float) -> bool:
	var next := lerpf(station_from, station_to, clampf(age / seconds, 0.0, 1.0))
	return _place_track(next) and age >= seconds


func _place_track(next: float) -> bool:
	if not _chassis_fits(boss.route, next):
		_rejoin_lane = true
		_after_recovery = Step.APPROACH
		_enter(Step.REST)
		return false
	boss.progress = next
	boss._place_sections(true)
	return true


func _chassis_fits(track: Curve2D, station: float) -> bool:
	for i in boss.parts.size():
		var at := track.sample_baked(maxf(0.0, station - boss.section_spacing * i))
		if not body_fits(at, boss.parts[i].radius - 0.5):
			return false
	return true


func _start_dash(next: Step) -> void:
	station_from = boss.progress
	dash_spent = false
	_skid()
	_enter(next)


func _skid() -> void:
	fx.spawn(FX.SKID, warn_from, warn_from.angle_to_point(warn_to), 0.49)


func _dash(base_speed: float) -> bool:
	_previous_parts.clear()
	for part in boss.parts:
		_previous_parts.append(part.global_position)
	var action := state
	var seconds := (station_to - station_from) / (base_speed * dash_speed_multiplier)
	var done := _drive_over(seconds)
	if action == state and not dash_spent:
		var player_at: Vector2 = boss.player.global_position
		for i in boss.parts.size():
			var part = boss.parts[i]
			var a := _previous_parts[i]
			var b: Vector2 = part.global_position
			var contact := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(player_at, a, b)
			if part.solid and player_at.distance_to(contact) <= part.radius + player_radius and can_hurt_from(contact):
				dash_spent = true
				hit_player_with_body(dash_damage)
				break
	return done


func _start_turn() -> void:
	var route: Curve2D = boss.route
	var start := outer_stop if _outer_lane else turn_start
	var nose := outer_turn_nose if _outer_lane else turn_nose
	var end := outer_turn_end if _outer_lane else turn_end
	const CONTROL_RATIO := 0.55228475
	var along := global_transform.x.normalized() * CONTROL_RATIO
	var across := global_transform.y.normalized() * ((end.position.y - start.position.y) * 0.5 * CONTROL_RATIO)
	route.set_point_out(route.point_count - 1, along * (nose.position.x - start.position.x))
	route.add_point(nose.global_position, -across, across)
	route.add_point(end.global_position, along * (nose.position.x - end.position.x), Vector2.ZERO)
	turn_station = route.get_baked_length()
	route.add_point(second_stop.global_position)
	station_from = boss.progress
	station_to = turn_station
	lower_station = turn_station + (boss.parts.size() - 1) * boss.section_spacing + 8.0
	_enter(Step.TURN)


func _tail_reaches(target: Vector2) -> bool:
	if _last_attack == Attack.TAIL:
		return false
	boss.tail_joint = boss.parts[3].global_position
	var pivot: Vector2 = boss.tail_joint
	var shoulder: Vector2 = boss.parts[1].global_position
	var tip: Vector2 = boss.parts[-1].global_position
	var reach := pivot.distance_to(tip) + (0.0 if tail_fixed_spacing else tail_extension) + 37.0 + player_radius
	var offset := pivot.direction_to(tip).cross(target - pivot)
	if absf(offset) < player_radius + 10.0 or target.distance_to(pivot) > reach or not can_hurt_from(pivot):
		return false
	var side := signf(offset)
	if _plan_tail(side) and _tail_covers(target):
		return true
	var nearest := Geometry2D.get_closest_point_to_segment(target, shoulder, tip)
	if nearest.distance_to(target) <= SIDE_SWEEP_DISTANCE and _plan_tail(side, true) and _tail_covers(target):
		return true
	boss.heavy.clear()
	return false


func _tail_covers(target: Vector2) -> bool:
	for polygon in boss.heavy.outline:
		if boss.heavy.contains(polygon, target, player_radius):
			return true
	return false


func _plan_tail(side := -1.0, compact := false) -> bool:
	boss.tail_joint = boss.parts[3].global_position
	boss.tail_rest.clear()
	boss.tail_axes.clear()
	var footprints := PackedFloat32Array()
	for i in range(4, boss.parts.size()):
		boss.tail_rest.append(boss.parts[i].global_position - boss.tail_joint)
		boss.tail_axes.append(boss.axes[i])
		footprints.append(boss.parts[i].radius)
	var heading: Vector2 = boss.tail_rest[-1].normalized()
	var desired_turn := deg_to_rad(tail_sweep_degrees)
	# The narrower berths still allow a short sweep toward the occupied side.
	var minimum_turn := deg_to_rad(18.0) if compact else desired_turn * 0.79
	var fits := _tail_section_fits if tail_fixed_spacing else body_fits
	if not boss.heavy.plan(boss.tail_joint, boss.tail_rest, footprints, heading,
			desired_turn, 0.0 if compact else tail_extension, side,
			get_world_2d().direct_space_state, fits, minimum_turn, compact, tail_fixed_spacing):
		boss.heavy.clear()
		return false
	return true


func _tail_section_fits(at: Vector2, radius: float) -> bool:
	if not body_fits(at, radius):
		return false
	# Part 3 is the pivot. Stop the swing before the rear folds over parts 0–2.
	for i in 3:
		var front = boss.parts[i]
		if at.distance_to(front.global_position) < radius + front.radius - 3.0:
			return false
	return true


func _start_tail() -> void:
	_remember_attack(Attack.TAIL)
	tail_spent = false
	_enter(Step.TAIL_WARN)


func _tail() -> void:
	var heavy = boss.heavy
	match state:
		Step.TAIL_WARN:
			var brace := smoothstep(0.0, 1.0, age / tail_warning)
			boss._set_sweep_pose(heavy.poses[0] * brace)
			if age >= tail_warning:
				_enter(Step.TAIL_SWEEP)
		Step.TAIL_SWEEP:
			var fraction := clampf(age / tail_sweep_seconds, 0.0, 1.0)
			var index := floori(fraction * TAIL_SAMPLES)
			for i in range(heavy.last_index, index):
				boss._set_sweep_pose(heavy.poses[i + 1])
				if tail_spent or not can_hurt_from(heavy.pivot):
					continue
				for clip in heavy.slices[i]:
					if heavy.contains(clip, boss.player.global_position, player_radius):
						tail_spent = true
						hit_player_with_body(tail_damage)
						break
			heavy.last_index = index
			if tail_scrape_atlas:
				tail_fire.follow_scrape(heavy, index)
			if fraction >= 1.0:
				if boss.sweep_tip.is_finite():
					boss.visual.heavy_tail_contact(boss.sweep_tip, not tail_scrape_atlas, audio == null)
					play_audio(&"tail/sweep_end", boss.sweep_tip)
				tail_fire.ignite(heavy)
				if not heavy.outline.is_empty():
					var burn_at: Vector2 = boss.sweep_tip if boss.sweep_tip.is_finite() else heavy.pivot
					play_audio(&"tail/ignite", burn_at)
					play_audio(&"tail/ground_fire", burn_at)
				_enter(Step.TAIL_HOLD)
		Step.TAIL_HOLD:
			if age >= tail_hold:
				_enter(Step.TAIL_RETRACT)
		Step.TAIL_RETRACT:
			var remaining := clampf(1.0 - age / boss.sweep_retract, 0.0, 1.0)
			var index := clampi(floori(TAIL_SAMPLES * remaining / 0.75), 0, TAIL_SAMPLES)
			boss._set_sweep_pose(heavy.poses[index] * smoothstep(0.0, 1.0, remaining / 0.25))
			if remaining <= 0.0:
				boss._place_sections(true)
				heavy.clear()
				_enter(Step.REST)


func _start_bite() -> void:
	_remember_attack(Attack.BITE)
	bite_locked = false
	bite_checked = false
	bite_floor.clear()
	bite_axis = boss.axes[0]
	_enter(Step.BITE)


func _bite() -> void:
	if not bite_locked:
		bite_axis = _aim(bite_axis)
		boss.axes[0] = bite_axis
		if age >= BITE_WARNING_TIME:
			bite_floor = _bite_zone()
		if age >= BITE_LOCK_TIME:
			bite_locked = true
	if not bite_checked and age >= BITE_CONTACT_TIME:
		bite_checked = true
		var snap := fx.spawn(FX.CLAMP, visual_mouth(bite_axis), bite_axis.angle(), 0.48)
		var clip_duration := FX.CLAMP.get_frame_count(&"default") / FX.CLAMP.get_animation_speed(&"default")
		snap.speed_scale = maxf(1.0, clip_duration / BITE_MISS_TIME)
		var at: Vector2 = boss.player.global_position
		if bite_floor.size() >= 3 and Geometry2D.is_point_in_polygon(at, bite_floor) \
				and can_hurt_from(bite_origin) and can_hurt_from(boss.parts[0].global_position):
			_begin_grab()
	if grabbed:
		var animation_time := _bite_animation_time()
		if animation_time >= TIMING.at(TIMING.BITE.swallow) and is_instance_valid(grab_sprite):
			grab_sprite.hide()
		if animation_time >= TIMING.at(TIMING.BITE.death):
			_release_grab(false)
			if not boss.player.is_dead:
				boss.player.invulnerability_remaining = 0.0
				boss.player.apply_damage(boss.player.health)
		return
	if age >= BITE_CONTACT_TIME + BITE_MISS_TIME:
		_enter(Step.REST)


func _bite_animation_time() -> float:
	var authored_lock := TIMING.at(TIMING.BITE.aim_lock)
	var authored_contact := TIMING.at(TIMING.BITE.bite_contact)
	if age < BITE_LOCK_TIME:
		return authored_lock * (age / BITE_LOCK_TIME)
	if age <= BITE_CONTACT_TIME:
		return lerpf(authored_lock, authored_contact, inverse_lerp(BITE_LOCK_TIME, BITE_CONTACT_TIME, age))
	var after_contact := age - BITE_CONTACT_TIME
	if grabbed:
		return authored_contact + after_contact
	return lerpf(authored_contact, TIMING.at(TIMING.BITE.end_frame), minf(after_contact / BITE_MISS_TIME, 1.0))


func _start_fire() -> void:
	_remember_attack(Attack.FIRE)
	_fire_cooldown = FIRE_COOLDOWN
	fire_axis = boss.axes[0]
	fire_locked = false
	fire_released = false
	fire_guide.clear()
	fire_lane.clear()
	_enter(Step.FIRE)


func _fire() -> void:
	var charge_time := TIMING.at(TIMING.FIRE.charge_start)
	if not fire_locked:
		fire_axis = _aim(fire_axis)
		boss.axes[0] = fire_axis
		fire_locked = age >= FIRE_WINDUP - 0.30
		if fire_locked:
			play_audio(&"fireball/lock", fire_origin())
	_sync_fire_pose()
	if age >= charge_time and age < FIRE_WINDUP and not _uses_mouth_core():
		if not is_instance_valid(charge_sprite):
			charge_sprite = fx.spawn(FX.CHARGE, visual_mouth(fire_axis), fire_axis.angle(), 0.49)
			charge_sprite.speed_scale = (TIMING.at(TIMING.FIRE.fire) - charge_time) / (FIRE_WINDUP - charge_time)
		charge_sprite.global_position = fire_origin()
		charge_sprite.global_rotation = fire_axis.angle()
	if fire_locked and not fire_released:
		_build_fire_warning(fire_origin(FIRE_RELEASE_POSE))
	if not fire_released and age >= FIRE_WINDUP:
		var launch_at := fire_origin()
		fire_released = true
		if is_instance_valid(charge_sprite):
			charge_sprite.hide()
			charge_sprite.queue_free()
			charge_sprite = null
		_release_fireball(launch_at)
	if age >= TIMING.at(TIMING.FIRE.end_frame):
		_enter(Step.REST)


func _sync_fire_pose() -> void:
	pass


func _uses_mouth_core() -> bool:
	return false


func _release_fireball(at: Vector2) -> void:
	fire.launch(at, fire_axis)


func _build_fire_warning(at: Vector2) -> void:
	var end := _visible_point(at, at + fire_axis * fireball_range)
	var side := fire_axis.orthogonal() * fireball_contact_radius
	fire_guide = PackedVector2Array([to_local(at), to_local(end)])
	fire_lane.clear()
	if end.distance_squared_to(at) < 1.0:
		return
	fire_lane.append(_visible_point(at, at - side))
	for i in range(7):
		var offset := side * lerpf(-1.0, 1.0, i / 6.0)
		var start := _visible_point(at, at + offset)
		fire_lane.append(_visible_point(start, end + offset))
	fire_lane.append(_visible_point(at, at + side))


func _aim(previous: Vector2) -> Vector2:
	var at: Vector2 = boss.parts[0].global_position
	var wanted := at.direction_to(boss.player.global_position)
	return previous if wanted.is_zero_approx() else wanted


func mouth(axis: Vector2) -> Vector2:
	var head: Vector2 = boss.parts[0].global_position
	var end := head + axis * 38.0
	var wall := cast_wall(head, end)
	return end if wall.is_empty() else Vector2(wall.position) - axis * 0.8


func _jaw_lift() -> float:
	if state == Step.BITE:
		return TIMING.BITE_LIFT[clampi(floori(_bite_animation_time() * TIMING.FPS), 0, TIMING.BITE_LIFT.size() - 1)]
	if state == Step.FIRE:
		return 10.0 * smoothstep(0.0, FIRE_WINDUP - 0.13, age) * (1.0 - smoothstep(FIRE_WINDUP + 0.04, FIRE_WINDUP + 0.20, age))
	return 0.0


func visual_mouth(axis: Vector2) -> Vector2:
	if boss.visual.large != null:
		return boss.visual.head_point_in_pose(axis, boss.visual.Pose.HEAD_OPEN, _large_action(), "mouth")
	return mouth(axis) + Vector2.UP * (_jaw_lift() + 8.0)


func fire_origin(action := -1) -> Vector2:
	var head: Vector2 = boss.parts[0].global_position
	if action >= 0 and boss.visual.large != null:
		var socket: Vector2 = boss.visual.head_point_in_pose(fire_axis, boss.visual.Pose.HEAD_OPEN, action, "mouth")
		return _visible_point(head, socket)
	return _visible_point(head, visual_mouth(fire_axis))


func _begin_grab() -> void:
	grabbed = true
	grab_origin = boss.player.global_position - Vector2(0, 11)
	boss.player.controls_enabled = false
	boss.player.velocity = Vector2.ZERO
	boss.player.pulse_gun.cancel()
	boss.player.facing.hide()
	grab_sprite = fx.spawn(FX.GRAB, grab_origin, 0.0, 0.65)
	grab_sprite.flip_h = visual_mouth(bite_axis).x < grab_origin.x


func _release_grab(show_hero: bool) -> void:
	if is_instance_valid(grab_sprite):
		grab_sprite.hide()
		grab_sprite.queue_free()
	grab_sprite = null
	if grabbed and show_hero and is_instance_valid(boss):
		boss.player.facing.show()
		boss.player.controls_enabled = not boss.player.is_dead
	grabbed = false


func clear_effects() -> void:
	_release_grab(true)
	if is_instance_valid(boss):
		boss.player.facing.show()
	head_art.hide()
	fx.clear()
	if audio != null:
		audio.clear()
	fire.reset()
	tail_fire.reset()
	charge_sprite = null
	bite_floor.clear()
	_dash_floor.clear()


func body_fits(at: Vector2, radius: float) -> bool:
	if not _inside(at, radius) or not boss._has_floor(at, radius):
		return false
	shell_probe.radius = radius
	shape_query.transform = Transform2D(0.0, at)
	return get_world_2d().direct_space_state.intersect_shape(shape_query, 1).is_empty()


func _inside(world: Vector2, margin := 0.0) -> bool:
	var at := to_local(world)
	return at.x >= near_line.position.x + margin and at.x <= far_line.position.x - margin and boss.terrain.is_walkable_point(world)


func cast_wall(from: Vector2, to: Vector2) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	query.hit_from_inside = true
	return get_world_2d().direct_space_state.intersect_ray(query)


func can_hurt_from(at: Vector2) -> bool:
	var target: Vector2 = boss.player.global_position
	return _inside(at) and _inside(target) and cast_wall(at, target).is_empty()


func in_area(origin: Vector2, radius: float) -> bool:
	return origin.distance_to(boss.player.global_position) <= radius and can_hurt_from(origin)


func _visible_point(from: Vector2, to: Vector2) -> Vector2:
	var hit := cast_wall(from, to)
	return to if hit.is_empty() else Vector2(hit.position) + Vector2(hit.normal) * 0.35


func area_polygon(at: Vector2, radius: float) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for i in range(48):
		polygon.append(_visible_point(at, at + Vector2.from_angle(TAU * i / 48.0) * radius))
	return polygon


func _bite_zone() -> PackedVector2Array:
	var head: Vector2 = boss.parts[0].global_position
	bite_origin = head
	var reach := bite_range
	if boss.visual.large != null:
		var socket: Vector2 = boss.visual.head_point_in_pose(bite_axis, boss.visual.Pose.HEAD_OPEN, 12, "mouth")
		bite_origin = _visible_point(head, socket)
		reach = maxf(10.0, bite_range - maxf(0.0, (bite_origin - head).dot(bite_axis)))
	var points := PackedVector2Array([bite_origin])
	for i in range(25):
		var angle := deg_to_rad(lerpf(-bite_half_degrees, bite_half_degrees, i / 24.0))
		points.append(_visible_point(bite_origin, bite_origin + bite_axis.rotated(angle) * reach))
	return points


func frame_for(index: int, normal: int) -> int:
	var pose = boss.visual.Pose
	if index == 0:
		if state == Step.RETREAT:
			return pose.HEAD_STOP
		if boss.visual.large != null and state == Step.ARMORED:
			if boss.phase == boss.Phase.WATCH and boss.phase_time > 0.09:
				return pose.HEAD_A
			if boss.phase == boss.Phase.WINDUP and boss.phase_time > ARMORED_CHARGE.WINDUP_SECONDS - 0.055:
				return pose.HEAD_A
		if state in [Step.WARN_A, Step.WARN_B, Step.WARN_PURSUIT, Step.DASH_A, Step.DASH_B, Step.DASH_PURSUIT]:
			return pose.HEAD_BRACE
		if state == Step.BITE:
			return pose.HEAD_OPEN if not bite_checked else pose.HEAD_BRACE
		if state in [Step.BREAK, Step.FIRE]:
			return pose.HEAD_OPEN
	if index == boss.parts.size() - 1:
		if state == Step.TAIL_WARN:
			return pose.TAIL_BRACE
		if sweeping():
			return pose.TAIL_SWEEP
	return normal


func sweeping() -> bool:
	return state in [Step.TAIL_SWEEP, Step.TAIL_HOLD]


func draw_body() -> void:
	if not is_fighting():
		head_art.hide()
		return
	var lift := _jaw_lift() if boss.visual.large == null else 0.0
	for i in range(3):
		var part_sprite: Sprite2D = boss.visual.sprites[i]
		part_sprite.position = Vector2.UP * lift * (1.0 - i / 3.0)
	_render_head()
	if grabbed and is_instance_valid(grab_sprite):
		var at := visual_mouth(bite_axis)
		var pull := smoothstep(TIMING.at(TIMING.BITE.bite_contact), TIMING.at(TIMING.BITE.swallow), _bite_animation_time())
		grab_sprite.global_position = grab_origin.lerp(at, pull)
	for i in range(1, boss.parts.size()):
		boss.visual.draw_link(i, boss.visual.connection(i - 1, false), boss.visual.connection(i, true), boss.visual.DECK_Z - 1)


func _dash_art_frame() -> int:
	var start: int
	var finish: int
	match state:
		Step.WARN_A, Step.WARN_PURSUIT:
			start = 1
			finish = TIMING.DASH.dash_lane_a_start
		Step.DASH_A, Step.DASH_PURSUIT:
			start = TIMING.DASH.dash_lane_a_start
			finish = TIMING.DASH.full_stop_a
		Step.PARK:
			start = TIMING.DASH.full_stop_a
			finish = TIMING.DASH.turn_start
		Step.TURN:
			start = TIMING.DASH.turn_start
			finish = TIMING.DASH.head_enters_lane_b + 1
		Step.ALIGN_B:
			start = TIMING.DASH.head_enters_lane_b + 1
			finish = TIMING.DASH.windup_lane_b
		Step.WARN_B:
			start = TIMING.DASH.windup_lane_b
			finish = TIMING.DASH.dash_lane_b_start
		Step.DASH_B:
			start = TIMING.DASH.dash_lane_b_start
			finish = TIMING.DASH.full_stop_b
		Step.AFTER_DASH:
			start = TIMING.DASH.full_stop_b
			finish = FX.DASH_HEAD.get_frame_count(&"default") + 1
		_:
			return -1
	var frame_rate := TIMING.FPS * dash_speed_multiplier if state in [Step.DASH_A, Step.DASH_B, Step.DASH_PURSUIT] else TIMING.FPS
	if state in [Step.WARN_A, Step.WARN_PURSUIT]:
		frame_rate = (finish - start) / dash_warning_a
	elif state == Step.WARN_B:
		frame_rate = (finish - start) / dash_warning_b
	elif state == Step.TURN:
		frame_rate = (finish - start) / dash_turn_seconds
	elif state == Step.ALIGN_B:
		frame_rate = (finish - start) / dash_align_seconds
	return mini(finish - 2, start - 1 + floori(age * frame_rate))


func _large_action() -> int:
	match state:
		Step.WARN_A, Step.WARN_B, Step.WARN_PURSUIT: return 4
		Step.DASH_A, Step.DASH_B, Step.DASH_PURSUIT: return 5 if age * dash_speed_multiplier < 0.09 else 6
		Step.PARK: return 7 if age < 0.14 else 8
		Step.AFTER_DASH: return 7 if age < 0.16 else 9
		Step.BITE:
			var animation_time := _bite_animation_time()
			if animation_time < 0.38: return 10
			if not bite_checked: return 11
			if animation_time < TIMING.at(TIMING.BITE.swallow): return 12
			if grabbed: return 13
			return 14 if animation_time < 1.36 else 15
		Step.FIRE:
			if age < TIMING.at(TIMING.FIRE.charge_start): return 16
			if age < FIRE_WINDUP: return 17
			if age < FIRE_WINDUP + 0.06: return FIRE_RELEASE_POSE
			if age < 1.20: return 19
			return 20 if age < 1.49 else 21
	return -1


func _render_head() -> void:
	if boss.visual.large != null:
		head_art.hide()
		var row := _large_action()
		if row >= 0:
			boss.visual.set_action_head(row)
		return
	var sprite: Sprite2D = boss.visual.sprites[0]
	var axis: Vector2 = boss.axes[0]
	var clip: SpriteFrames
	match state:
		Step.BREAK: clip = FX.ARMOR_HEAD
		Step.BITE: clip = FX.BITE_HEAD
		Step.FIRE: clip = FX.FIRE_HEAD
	var dash_frame := _dash_art_frame()
	head_art.hide()
	if dash_frame >= 0:
		var authored_angle: float = FX.DASH_HEAD.get_meta("axes")[dash_frame]
		var correction := angle_difference(authored_angle, axis.angle())
		if absf(correction) <= 0.64:
			head_art.texture = FX.DASH_HEAD.get_frame_texture(&"default", dash_frame)
			head_art.offset = -Vector2(FX.DASH_HEAD.get_meta("pivot"))
			head_art.scale = Vector2.ONE * 0.82
			head_art.global_position = sprite.global_position
			head_art.global_rotation = correction * 0.66
			var entry := smoothstep(0.0, 0.16, age) if state == Step.WARN_A else 1.0
			var exit := smoothstep(0.26, 0.55, age) if state == Step.AFTER_DASH else 0.0
			head_art.modulate.a = (1.0 - smoothstep(0.34, 0.64, absf(correction))) * entry * (1.0 - exit)
			sprite.modulate.a = 1.0 - head_art.modulate.a
			head_art.show()
	elif clip != null and absf(axis.x) >= 0.62:
		head_art.show()
		var animation_time := _bite_animation_time() if state == Step.BITE else age
		var frame := FX.frame_at(clip, animation_time)
		var anchor: Vector2 = clip.get_meta("points")[frame]
		head_art.texture = clip.get_frame_texture(&"default", frame)
		head_art.scale = Vector2(-1.0 if axis.x > 0.0 else 1.0, 1.0)
		head_art.offset = -anchor
		head_art.global_position = visual_mouth(axis)
		head_art.global_rotation = 0.0
		head_art.modulate.a = smoothstep(0.0, 0.17, animation_time) * (1.0 - smoothstep(1.0, 1.34, animation_time))
		sprite.modulate.a = 1.0 - head_art.modulate.a
	if broken:
		# A persistent, dark fracture follows the jaw rather than floating over the hull.
		boss.visual.damage_anchor = visual_mouth(axis) - axis * 14.0


func to_local_poly(world: PackedVector2Array) -> PackedVector2Array:
	return global_transform.affine_inverse() * world


func _draw() -> void:
	if not deck_locked:
		if preview_near_line and is_instance_valid(near_line):
			var x: float = near_line.position.x
			draw_dashed_line(Vector2(x, line_y_span.x), Vector2(x, line_y_span.y), RED, 2.0, 8.0)
		return
	for marker in [near_line, far_line]:
		var x: float = marker.position.x
		draw_dashed_line(Vector2(x, line_y_span.x), Vector2(x, line_y_span.y), RED, 2.0, 8.0)
	if not is_fighting():
		return
	if state in [Step.WARN_A, Step.WARN_B, Step.WARN_PURSUIT]:
		_draw_afterimage()
	if state == Step.TAIL_WARN:
		for polygon in boss.heavy.outline:
			_draw_zone(polygon)
	if sweeping() and not tail_scrape_atlas:
		_draw_tail()
	if state == Step.BITE and age >= BITE_WARNING_TIME and not bite_checked:
		if bite_floor.size() >= 3:
			_draw_zone(bite_floor, 1.0 if bite_locked else 0.46)
	if state == Step.FIRE and fire_guide.size() == 2 and not fire_released:
		if fire_lane.size() >= 3:
			_draw_zone(fire_lane, 0.56)
		draw_dashed_line(fire_guide[0], fire_guide[1], GOLD, 1.5, 7.0)
	fire.draw_effects(self)
	tail_fire.draw_effects(self)


func update_health_bar() -> void:
	if not show_world_health:
		return
	var head: Sprite2D = boss.visual.sprites[0]
	var show_armor := not vulnerable and state in [Step.ARMORED, Step.BREAK]
	health_bar.visible = head.is_visible_in_tree() and (show_armor or (vulnerable and health > 0))
	if not health_bar.visible:
		return
	health_bar.global_position = head.global_position + HEALTH_OFFSET
	if show_armor:
		health_bar.queue_redraw()


func _draw_health_bar() -> void:
	var slots := combat_health
	var filled := health
	var size := Vector2(4, 4)
	var step := 5.0
	var active := Color(0.92, 0.60, 0.24)
	var inactive := Color(0.29, 0.21, 0.17)
	if not vulnerable:
		slots = ARMORED_CHARGE.REQUIRED_ARMOR_HITS
		filled = boss.first_charge.armor_remaining()
		size = Vector2(8, 6)
		step = 10.0
		active = Color("b8d4d3")
		inactive = Color("3d5054")
	var width := (slots - 1) * step + size.x
	var corner := Vector2(-width * 0.5, 0.0)
	health_bar.draw_rect(Rect2(corner - Vector2(2, 1), Vector2(width + 4.0, size.y + 2.0)), Color(0.08, 0.06, 0.05, 0.86))
	for i in slots:
		health_bar.draw_rect(Rect2(corner + Vector2(i * step, 0.0), size), active if i < filled else inactive)


func _build_dash_floor(track: Curve2D, from: float, to: float) -> void:
	_dash_floor.clear()
	if _lane_step == Step.WARN_B:
		_dash_floor.append(_straight_dash_floor(track, from, to))
		return
	# Rear sections can still be rounding the near turn when the head enters lane A.
	for i in boss.parts.size():
		var offset: float = i * boss.section_spacing
		var start := maxf(0.0, from - offset)
		var end := maxf(0.0, to - offset)
		var samples := maxi(1, ceili((end - start) / DASH_PATH_SAMPLE))
		var centerline := PackedVector2Array()
		for j in range(samples + 1):
			centerline.append(track.sample_baked(lerpf(start, end, j / float(samples))))
		var radius: float = boss.parts[i].radius + player_radius
		for swept in Geometry2D.offset_polyline(centerline, radius, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
			var polygon := swept
			for j in range(_dash_floor.size() - 1, -1, -1):
				var union := Geometry2D.merge_polygons(_dash_floor[j], polygon)
				# The near turn and the straight can touch along a sliver. Keep both
				# outlines if their union cannot be filled by the canvas renderer.
				if union.size() == 1 and not Geometry2D.triangulate_polygon(to_local_poly(union[0])).is_empty():
					_dash_floor.remove_at(j)
					polygon = union[0]
			_dash_floor.append(polygon)


func _straight_dash_floor(track: Curve2D, from: float, to: float) -> PackedVector2Array:
	# Alignment puts all seven centers on the return straight. Draw the outer
	# profile of their swept circles once, including the smaller trailing hulls.
	var axis := warn_from.direction_to(warn_to)
	var side := axis.orthogonal()
	var spans := PackedVector3Array()
	var front := -INF
	var rear := INF
	for i in boss.parts.size():
		var offset: float = i * boss.section_spacing
		var a := (track.sample_baked(from - offset) - warn_from).dot(axis)
		var b := (track.sample_baked(to - offset) - warn_from).dot(axis)
		var radius: float = boss.parts[i].radius + player_radius
		spans.append(Vector3(a, b, radius))
		rear = minf(rear, a - radius)
		front = maxf(front, b + radius)

	var samples := maxi(2, ceili((front - rear) / STRAIGHT_WARNING_SAMPLE))
	var profile := PackedVector2Array([Vector2(rear, 0.0)])
	for i in range(1, samples):
		var x := lerpf(rear, front, float(i) / samples)
		var height := 0.0
		for span in spans:
			var gap := maxf(0.0, maxf(span.x - x, x - span.y))
			height = maxf(height, sqrt(maxf(0.0, span.z * span.z - gap * gap)))
		if profile.size() >= 2 and is_equal_approx(height, profile[-1].y) and is_equal_approx(height, profile[-2].y):
			profile[-1] = Vector2(x, height)
		else:
			profile.append(Vector2(x, height))
	profile.append(Vector2(front, 0.0))

	var polygon := PackedVector2Array()
	for point in profile:
		polygon.append(warn_from + axis * point.x + side * point.y)
	for i in range(profile.size() - 2, 0, -1):
		polygon.append(warn_from + axis * profile[i].x - side * profile[i].y)
	return polygon


func _draw_afterimage() -> void:
	for polygon in _dash_floor:
		_draw_zone(polygon)
	if state in [Step.WARN_A, Step.WARN_PURSUIT]:
		draw_dashed_line(to_local(warn_from), to_local(warn_to), GOLD, 1.4, 15.0)


func _draw_zone(world: PackedVector2Array, emphasis := 1.0) -> void:
	var polygon := to_local_poly(world)
	draw_colored_polygon(polygon, Color(0.93, 0.37, 0.15, 0.16 * emphasis))
	polygon.append(polygon[0])
	draw_polyline(polygon, Color(GOLD, emphasis), 1.5, true)


func _draw_tail() -> void:
	var heavy = boss.heavy
	var since_start: float = age if state == Step.TAIL_SWEEP else tail_sweep_seconds + age
	var middle: float = heavy.start_angle + heavy.turn * 0.5
	var initial: Vector2 = (heavy.rests[-1] as Vector2).normalized()
	var angle := initial.rotated(middle).angle()
	var reach: float = (heavy.contact(boss.sweep_pose) as Vector2).distance_to(heavy.pivot)
	var zoom := reach / 152.0
	var facing := 1.0 if heavy.turn > 0.0 else -1.0
	var pose := Transform2D(angle, Vector2(zoom, zoom / 0.52 * facing), 0.0, heavy.pivot)
	var crop: Array = heavy.outline
	var active_scale: float = (TIMING.at(TIMING.TAIL.sweep_end) - TIMING.at(TIMING.TAIL.sweep_start)) / tail_sweep_seconds
	FX.clipped(self, FX.SWEEP, since_start * active_scale, pose, crop, Color(1, 1, 1, 0.63))
	for polygon in heavy.clipped(heavy.blade(boss.sweep_pose)):
		draw_colored_polygon(to_local_poly(polygon), Color(1.0, 0.63, 0.28, 0.34 if state == Step.TAIL_SWEEP else 0.12))
