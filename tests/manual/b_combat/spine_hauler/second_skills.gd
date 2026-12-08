extends Node2D

const ASSETS := preload("second_skill_assets.gd")
const SPACE := preload("second_skill_space.gd")
const GROUND_TELEGRAPH := preload("ground_telegraph.gd")
const ART := preload("claw_stride_art.gd")
const FX := preload("first_fight_fx.gd")
const BREATH_FX := preload("second_breath.gd")
const CLAW_SWEEP := preload("second_claw_sweep.gd")
const CLAW_LIFT := preload("art/second_encounter/claw/windup.wav")
const CLAW_DRAG := preload("art/second_encounter/claw/drag.wav")
const VALVE_SWEEP := preload("second_valve_sweep.gd")
const CLOSE_COVER_DISTANCE := 220.0
const REMNANT := preload("second_sentry_remnant.gd")

enum Skill { NONE, CLAW, BREATH, DASH, TAIL, FIRE }
const CLIPS := ["", "claw", "breath", "dash", "tail", "fire"]
const LABELS := ["双爪爬行", "前爪扇扫", "吸收 · 清场喷焰", "双爪冲刺", "齿轮扫尾", "直立吐火"]
const DASH_FIRST_HIT := 10
const DASH_LOOP_EXIT := 18
const DASH_LAST_HIT := 25
const LENGTHS := [0, CLAW_SWEEP.LAST, 60, 40, 38, 48]
const WINDUP_END := [0, CLAW_SWEEP.FIRST_HIT, 11, DASH_FIRST_HIT, 12, 25]
const WINDUP_RATE := [1.0, 1.0, 1.40, 1.25, 1.35, 1.35]
const DASH_TRAVEL_RATE := 1.15
const DASH_BRAKE_FRAME := 26
const DASH_LIFT_EPS := 1.2
const COOLDOWNS := [0.0, 1.90, 12.8, 3.45, 2.40, 3.25]
const BETWEEN_ATTACKS := 0.32
const DECISION_INTERVAL := 0.10
const SWEEP_COUNTER_SECONDS := 1.75
const DASH_COUNTER_SECONDS := 1.85
const VALVE_COUNTER_SECONDS := 2.2
const KNEEL_SECONDS := 1.1
const COUNTER_LEAD_SECONDS := 0.25
const BATTLE_PULL_SCALE := 0.80
const COPPER_PULSE_LAYER := 1 << 10

class VisibleShell extends AnimatableBody2D:
	var fight
	var solid := false
	var target_layer := 4

	func set_hittable(value: bool, immediate := false) -> void:
		if solid == value:
			return
		solid = value
		var layer := target_layer if value else 0
		if immediate:
			collision_layer = layer
		else:
			set_deferred("collision_layer", layer)

	func apply_damage(amount: int) -> void:
		fight.hit_shell(self, amount, 0)

	func take_directional_pulse_contact(_amount: int, _shooter: Node2D, at: Vector2, normal: Vector2) -> int:
		return fight.hit_pulse_contact(self, 1, at, normal, false)

	func receive_scatter_hit(amount: int, burst: int) -> void:
		fight.hit_shell(self, amount, burst)

	func receive_scatter_contact(amount: int, burst: int, at: Vector2, normal: Vector2) -> void:
		fight.hit_scatter_contact(self, amount, burst, at, normal)

class CopperCore extends VisibleShell:
	const LATCH := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
	const VENT := preload("art/second_encounter/suction/intake_wind.wav")
	const MOTOR := preload("res://assets/audio/mechanicals/04_compressor_spinup.wav")
	const RECOIL_TIME := 0.12
	const OPEN_SPEED := 15.0
	const GUIDE_TIME := 0.25

	var cover: Node2D
	var latch_audio: AudioStreamPlayer2D
	var vent_audio: AudioStreamPlayer2D
	var motor_audio: AudioStreamPlayer2D
	var guide_left := 0.0
	var motor_cut_left := 0.0
	var lid_open := 0.0
	var was_exposed := false
	var glare := 0.0
	var recoil_left := 0.0
	var recoil_axis := Vector2.ZERO
	var recoil_pixels := 0.0
	var recoiling_shell: Sprite2D
	var shell_base := Vector2.ZERO
	var shell_written := Vector2.ZERO

	func take_directional_pulse_contact(amount: int, _shooter: Node2D, at: Vector2, normal: Vector2) -> int:
		if amount <= 0:
			return 0
		var skills := get_parent()
		var heavy: bool = amount > 1 and skills.counter_kind != &"kneel"
		var dealt: int = fight.hit_pulse_contact(self, 2 if heavy else 1, at, normal, true)
		if heavy and dealt > 0 and fight.health > 0:
			skills.begin_kneel()
		return dealt

	func impact_visual(normal: Vector2, heavy: bool) -> void:
		glare = 1.0 if heavy else 0.65
		if heavy and is_instance_valid(motor_audio):
			motor_audio.stop()
			motor_cut_left = 0.35
		recoil_left = RECOIL_TIME
		recoil_axis = -normal.normalized() if not normal.is_zero_approx() else Vector2.DOWN
		recoil_pixels = 3.0 if heavy else 2.0
		if is_instance_valid(cover):
			cover.queue_redraw()

	func begin_open_cue() -> void:
		if not is_instance_valid(cover):
			return
		guide_left = GUIDE_TIME
		latch_audio.play()
		vent_audio.play(1.4)
		cover.queue_redraw()

	func update_visual(dt: float, exposed: bool, live := true, shell_source: Sprite2D = null) -> void:
		_restore_shell_art()
		if not live:
			if is_instance_valid(cover):
				cover.hide()
				latch_audio.stop()
				vent_audio.stop()
				motor_audio.stop()
			guide_left = 0.0
			motor_cut_left = 0.0
			lid_open = 0.0
			was_exposed = false
			glare = 0.0
			recoil_left = 0.0
			return
		if not is_instance_valid(cover):
			var room: Node = get_parent().room
			var anchor := room.get_node_or_null("WorldActors/Hauler/Segment_1") as Node2D
			if anchor == null:
				return
			cover = Node2D.new()
			cover.name = "CopperCoreCover"
			# Draw with the cargo section so foreground valves also occlude the lid.
			anchor.add_child(cover)
			cover.draw.connect(_draw_cover)
			latch_audio = AudioStreamPlayer2D.new()
			latch_audio.stream = LATCH
			latch_audio.volume_db = -3.0
			latch_audio.pitch_scale = 1.18
			cover.add_child(latch_audio)
			vent_audio = AudioStreamPlayer2D.new()
			vent_audio.stream = VENT
			vent_audio.pitch_scale = 1.45
			vent_audio.volume_db = -11.0
			cover.add_child(vent_audio)
			motor_audio = AudioStreamPlayer2D.new()
			var loop := MOTOR.duplicate() as AudioStreamWAV
			loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
			loop.loop_begin = roundi(loop.mix_rate * 0.46)
			loop.loop_end = roundi(loop.mix_rate * 0.68)
			motor_audio.stream = loop
			motor_audio.volume_db = -18.0
			cover.add_child(motor_audio)
		guide_left = maxf(0.0, guide_left - dt)
		motor_cut_left = maxf(0.0, motor_cut_left - dt)
		if guide_left <= 0.0:
			vent_audio.stop()
		var target_open := 1.0 if exposed else (0.12 if guide_left > 0.0 else 0.0)
		lid_open = move_toward(lid_open, target_open, OPEN_SPEED * dt)
		if exposed and not was_exposed:
			lid_open = maxf(0.5, lid_open)
		if exposed and motor_cut_left <= 0.0 and not motor_audio.playing:
			motor_audio.play()
		elif not exposed:
			motor_audio.stop()
		was_exposed = exposed
		glare = move_toward(glare, 0.0, 11.0 * dt)
		recoil_left = maxf(recoil_left - dt, 0.0)
		var recoil := recoil_axis * roundf(recoil_pixels * recoil_left / RECOIL_TIME) * global_transform.x.length()
		cover.global_transform = global_transform.translated(recoil)
		cover.show()
		cover.queue_redraw()
		if shell_source != null and not recoil.is_zero_approx():
			var shell := cover.get_parent().get_node_or_null("CargoSprite") as Sprite2D
			if is_instance_valid(shell) and shell.visible:
				shell_base = shell_source.position + shell_source.offset
				shell_written = shell_base + shell.global_transform.affine_inverse().basis_xform(recoil)
				shell.offset = shell_written
				recoiling_shell = shell

	func _restore_shell_art() -> void:
		# The split renderer may already have applied a new atlas cell's offset.
		if is_instance_valid(recoiling_shell) and recoiling_shell.offset == shell_written:
			recoiling_shell.offset = shell_base
		recoiling_shell = null

	func _draw_cover() -> void:
		if guide_left > 0.0:
			var start := cover.to_local(get_parent().hurtboxes[0].global_position)
			var progress := 1.0 - guide_left / GUIDE_TIME
			for i in 3:
				var along := clampf(progress * 1.3 - i * 0.09, 0.0, 1.0)
				var tip := start.lerp(Vector2.ZERO, along)
				cover.draw_line(tip, tip + start.normalized() * 5.0,
					Color(1.0, 0.77, 0.42, 1.0 - i * 0.25), 2.0)
		cover.draw_rect(Rect2(-9, -5, 18, 10), Color("#272122"))
		cover.draw_rect(Rect2(-7, -6, 14, 12), Color("#272122"))
		cover.draw_rect(Rect2(-6, -4, 12, 8), Color("#87492a"))
		var coil := Color("#f4a249").lerp(Color("#ffedc4"), glare) if was_exposed else Color("#6b493d")
		var left: float = get_parent().counter_remaining
		if was_exposed and get_parent().counter_kind in [&"dash", &"sweep", &"valve2"] and left < 0.35:
			coil = coil.lerp(Color.WHITE, 0.75 * absf(sin(left * 33.0)))
		var highlight := Color("#ffe1a3") if was_exposed else Color("#a16744")
		for x in [-4, 0, 4]:
			cover.draw_rect(Rect2(x - 1, -3, 2, 6), coil)
			cover.draw_rect(Rect2(x - 1, -3, 2, 2), highlight)
		var top := -6.0 - roundf(7.0 * lid_open)
		var depth := 12.0 - roundf(7.0 * lid_open)
		cover.draw_rect(Rect2(-8, top, 16, depth), Color("#554d4c"))
		cover.draw_rect(Rect2(-7, top + 1, 14, 1), Color("#9a8a7c"))
		cover.draw_rect(Rect2(-8, top + depth - 2, 16, 2), Color("#383135"))
		cover.draw_rect(Rect2(-6, top + 2, 2, 2), Color("#aa886c"))
		cover.draw_rect(Rect2(4, top + 2, 2, 2), Color("#aa886c"))

class ClawHurtbox extends VisibleShell:
	# Radii in source pixels for the upper arm, forearm, palm and three hooks.
	const RADII := [5.0, 6.5, 5.0, 4.0, 2.8, 2.8, 2.8]
	var links: Array[CollisionShape2D] = []

	func _ready() -> void:
		for radius: float in RADII:
			var link := CollisionShape2D.new()
			var capsule := CapsuleShape2D.new()
			capsule.radius = radius
			link.shape = capsule
			add_child(link)
			links.append(link)

	func follow(hand: Dictionary, world: Transform2D) -> void:
		var shoulder := world * ART.socket(hand.shoulder)
		var elbow := world * ART.socket(hand.elbow)
		var wrist := world * ART.socket(hand.wrist)
		var knuckles := PackedVector2Array()
		for point: Array in hand.knuckles:
			knuckles.append(world * ART.socket(point))
		global_position = wrist
		var scale_factor := world.x.length()
		_place_link(0, shoulder, elbow, scale_factor)
		_place_link(1, elbow, wrist, scale_factor)
		_place_link(2, wrist, knuckles[1], scale_factor)
		_place_link(3, knuckles[0], knuckles[2], scale_factor)
		for finger in 3:
			_place_link(4 + finger, knuckles[finger], world * ART.socket(hand.tips[finger]), scale_factor)

	func _place_link(index: int, from: Vector2, to: Vector2, scale_factor: float) -> void:
		var link := links[index]
		var capsule := link.shape as CapsuleShape2D
		capsule.radius = RADII[index] * scale_factor
		capsule.height = from.distance_to(to) + 2.0 * capsule.radius
		link.position = from.lerp(to, 0.5) - global_position
		link.rotation = from.angle_to_point(to) - PI * 0.5

var room
var combat_released := false
var assets := ASSETS.new()
var space := SPACE.new()
var claw_sweep := CLAW_SWEEP.new()
var art := ART.new()
var remnant := REMNANT.new()
var hurtboxes: Array[VisibleShell] = []
var claw_hurtboxes: Array[ClawHurtbox] = []
var copper_core := CopperCore.new()
var active := Skill.NONE
var counter_kind: StringName = &""
var counter_remaining := 0.0
var counter_lead_remaining := 0.0
var counter_resolved := false
var counter_mount := Vector2.ZERO
var kneel_side := 0
var followup_spent := false
var last_skill := Skill.NONE
var next_time := PackedFloat64Array([0, 0, 0, 0, 0, 0])
var clock := 0.0
var available_at := 0.0
var frame := 0
var accumulator := 0.0
var origin := Vector2.ZERO
var heading := 0
var yaw := 0.0
var axis := Vector2.RIGHT
var pose := {}
var supported_pose := {}
var valve_sweep := VALVE_SWEEP.new()
var over_valve := false
var attack_claw := 0
var claw_heading := 0
var claw_world := Transform2D.IDENTITY
var claw_support := PackedVector2Array()
var live_claw_band: Array[PackedVector2Array] = []
var claw_drag_from := PackedVector2Array()
var claw_drag_to := PackedVector2Array()
var last_melee_hit := {}
var melee_query_tick := -1
var melee_query_key := []
var melee_query_plan := {}
var sweep_valve: CollisionPolygon2D
var last_cover_rejection := {}
var blocked_claw_cover: CollisionPolygon2D
var blocked_claw_target := Vector2.INF
var intake_cover: CollisionPolygon2D
var sweep_feet := Vector2.ZERO
var last_valve_hit := {}
var hull := PackedVector2Array()
var locked_zone: Array[PackedVector2Array] = []
var ground_telegraph: GROUND_TELEGRAPH
var mouth_world := Vector2.ZERO
var dash_start := Vector2.ZERO
var dash_end := Vector2.ZERO
var dash_travel := Vector2.ZERO
var dash_repeats := 0
var dash_safe_root := Vector2.INF
var dash_stop := {}
var dash_rows: Array[Dictionary] = []
var dash_row_index := 0
var dash_warning: Array[PackedVector2Array] = []
var dash_launch_pins: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var dash_recover_now := false
var inhale_age := 0.0
var shelter := PackedVector2Array()
var capture_due := false
var capturing := false
var spent := false
var rebound_from := 0
var rebound_age := 0.0
var last_contact := Vector2.INF
var last_claw_contact := {}
var tail_impact := false
var last_fire_origin := Vector2.INF
var last_fire_frame := 0
var last_fire_count := 0
var recoveries := 0
var decision_age := 0.0
var breath := BREATH_FX.new()
var patches: Array[Dictionary]:
	get: return breath.patches
var mouth_fx := Node2D.new()
var scuffs: Array[Dictionary] = []
var charge := Sprite2D.new()


func _ready() -> void:
	add_child(remnant)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 3
	add_child(art)
	art.z_as_relative = false
	art.add_to_group("combat_enemies")
	charge.z_as_relative = false
	charge.z_index = 9
	charge.centered = false
	charge.region_enabled = true
	charge.region_filter_clip_enabled = true
	charge.hide()
	add_child(charge)
	mouth_fx.z_as_relative = false
	mouth_fx.z_index = 9
	mouth_fx.draw.connect(_draw_mouth_jet)
	add_child(mouth_fx)
	var copper_hit := CollisionShape2D.new()
	var copper_shape := RectangleShape2D.new()
	copper_shape.size = Vector2(12, 8)
	copper_hit.shape = copper_shape
	copper_core.name = "ExposedCopperCore"
	copper_core.target_layer = COPPER_PULSE_LAYER
	copper_core.z_as_relative = false
	copper_core.z_index = 4
	copper_core.sync_to_physics = false
	copper_core.collision_layer = 0
	copper_core.collision_mask = 0
	copper_core.hide()
	copper_core.add_child(copper_hit)
	add_child(copper_core)


func begin(owner_room) -> void:
	room = owner_room
	ground_telegraph = room.get_node_or_null("GroundTelegraph") as GROUND_TELEGRAPH
	space.room = room
	remnant.room = room
	copper_core.fight = room.combat
	if not room.combat.durability_changed.is_connected(remnant.durability_changed):
		room.combat.durability_changed.connect(remnant.durability_changed)
	if not room.combat.durability_changed.is_connected(_on_followup_damage):
		room.combat.durability_changed.connect(_on_followup_damage)
	if not room.stride.opening_finished.is_connected(_release_combat):
		room.stride.opening_finished.connect(_release_combat)
	if hurtboxes.is_empty():
		for part in room.boss.parts:
			var target := VisibleShell.new()
			var shape := CollisionShape2D.new()
			shape.shape = CircleShape2D.new()
			target.add_child(shape)
			_add_weapon_target(target)
			hurtboxes.append(target)
		for side: String in ART.SIDES:
			var claw := ClawHurtbox.new()
			claw.name = side.capitalize() + "ClawHurtbox"
			_add_weapon_target(claw)
			claw_hurtboxes.append(claw)
	for i in hurtboxes.size():
		var shape := hurtboxes[i].get_child(0) as CollisionShape2D
		(shape.shape as CircleShape2D).radius = room.boss.parts[i].radius
	room.combat.health = room.combat.combat_health
	room.combat.delivered_bursts.clear()
	room.combat.retreat_requested = false
	combat_released = false
	room.combat.vulnerable = false
	room.combat.health_bar.hide()
	room.combat.health_bar.queue_redraw()
	room.stride.attack_window = try_start
	available_at = 0.0
	if not room.stride.opening_active:
		_release_combat()


func _release_combat() -> void:
	if combat_released or room.stride.opening_active:
		return
	combat_released = true
	room.combat.vulnerable = true
	room.combat.health_bar.queue_redraw()
	if not room.stride.art.is_in_group("combat_enemies"):
		room.stride.art.add_to_group("combat_enemies")
	_sync_hurtboxes(true)


func _add_weapon_target(target: VisibleShell) -> void:
	target.fight = room.combat
	target.sync_to_physics = false
	target.collision_layer = 0
	target.collision_mask = 0
	add_child(target)


func reset() -> void:
	combat_released = false
	cancel_counter()
	counter_mount = Vector2.ZERO
	_clear_melee_plan()
	supported_pose.clear()
	dash_safe_root = Vector2.INF
	dash_stop.clear()
	over_valve = false
	claw_support.clear()
	live_claw_band.clear()
	claw_drag_from.clear()
	claw_drag_to.clear()
	last_melee_hit.clear()
	melee_query_tick = -1
	melee_query_key.clear()
	melee_query_plan.clear()
	sweep_valve = null
	last_cover_rejection.clear()
	blocked_claw_cover = null
	blocked_claw_target = Vector2.INF
	intake_cover = null
	last_valve_hit.clear()
	remnant.reset()
	if room != null:
		room.combat.vulnerable = false
		room.combat.health_bar.hide()
		room.stride.attack_window = Callable()
		if room.stride.art.is_in_group("combat_enemies"):
			room.stride.art.remove_from_group("combat_enemies")
		room.combat.fire.reset()
		room.combat.fx.clear()
		room._clear_pull()
	for body in hurtboxes:
		body.set_hittable(false)
	for claw in claw_hurtboxes:
		claw.set_hittable(false)
	active = Skill.NONE
	last_skill = Skill.NONE
	next_time.fill(0.0)
	clock = 0.0
	frame = 0
	capturing = false
	capture_due = false
	decision_age = 0.0
	patches.clear()
	mouth_fx.queue_redraw()
	scuffs.clear()
	locked_zone.clear()
	shelter.clear()
	last_contact = Vector2.INF
	last_claw_contact.clear()
	last_fire_origin = Vector2.INF
	last_fire_frame = 0
	last_fire_count = 0
	recoveries = 0
	art.hide()
	charge.hide()
	queue_redraw()


func advance(dt: float) -> void:
	clock += dt
	decision_age -= dt
	room.stride.cover_pivot.elapse(dt)
	if room.combat.health <= 0:
		_finish_fight()
		return
	if capturing:
		if room.capture_art.advance(dt):
			room.suction_sound.stop()
			room.runner.finish_intake_capture()
		return
	room.combat.fire.advance(dt)
	_advance_ground(dt)
	if room.hero.is_dead:
		_clear_ground_warning()
		return
	var target_inside: bool = room.combat._inside(room.runner.feet.global_position)
	if active == Skill.NONE:
		room.stride.advance(dt, target_inside)
	elif counter_lead_remaining > 0.0:
		counter_lead_remaining = maxf(0.0, counter_lead_remaining - dt)
		if counter_lead_remaining <= 0.000001:
			counter_lead_remaining = 0.0
			_open_counter()
	elif counter_remaining > 0.0:
		counter_remaining -= dt
		if counter_kind == &"kneel":
			_present_kneel()
		if counter_remaining <= 0.000001:
			counter_remaining = 0.0
			counter_kind = &""
	else:
		_advance_action(dt)
	if not combat_released:
		_sync_hurtboxes()
		return
	var visible_art := room.stride.art as ART if active == Skill.NONE else art
	if visible_art.is_visible_in_tree() and not visible_art.presented_pose.is_empty():
		var ordinary: bool = active == Skill.NONE and room.stride.state not in [
			room.stride.State.OFF, room.stride.State.LANDING, room.stride.State.RISE]
		remnant.advance(dt, visible_art, ordinary,
			counter_kind == &"kneel" or active in [Skill.BREATH, Skill.DASH] or room.hero.is_dead or not target_inside)
	_sync_hurtboxes(false, dt)
	mouth_fx.queue_redraw()
	queue_redraw()


func try_start(only := Skill.NONE, preview := false, melee_only := false) -> bool:
	if (not combat_released or active != Skill.NONE or clock < available_at
			or (decision_age > 0.0 and not melee_only) or room.hero.is_dead):
		return false
	if not preview and not melee_only:
		decision_age = DECISION_INTERVAL
	origin = room.stride.art.global_position if room.stride.art.visible else room.stride.origin
	heading = room.stride.direction
	yaw = room.stride.angle
	axis = Vector2.from_angle(heading * PI / 4.0 + yaw)
	var target: Vector2 = room.runner.feet.global_position
	if not room.combat._inside(target):
		return false
	var world := _world()
	var body: PackedVector2Array = room.stride._section_positions()
	var melee := _query_melee(world, body, target, only, preview)
	if not preview:
		if cover_blocked_by_solid():
			blocked_claw_cover = space.first_cover(body[0], target)
			blocked_claw_target = target
		elif not melee.is_empty() or target.distance_squared_to(blocked_claw_target) >= 22.0 * 22.0:
			blocked_claw_cover = null
	if not melee.is_empty():
		if not preview:
			if melee.has("valve"):
				origin = melee.origin
				var zone := valve_sweep.warning_zone(space, heading, _world(), melee.valve)
				_start(Skill.CLAW, target, zone, melee.valve)
			elif melee.skill == Skill.CLAW:
				var trace := claw_sweep.flank_trace(space, assets, melee.heading, melee.world, target, melee.side, true)
				_start(Skill.CLAW, target, trace.zone, null, melee)
			else:
				_start(melee.skill, target, melee.zone)
		return true
	if melee_only or only in [Skill.CLAW, Skill.TAIL]:
		return false
	var sight: Dictionary = room.combat.cast_wall(body[0], target)
	var sees_player := sight.is_empty()
	if only == Skill.NONE:
		if _in_close_gap(body, target):
			return false
		if ((room.stride.has_cover_flank(target) and not sees_player) or
				(body[0].distance_to(target) <= CLOSE_COVER_DISTANCE and needs_cover_detour(body[0], target))):
			if not room.is_breakable_valve2_wall(sight):
				return false
			only = Skill.DASH
	if preview:
		body = room.stride._hull("idle", heading, 0, world)
	var distance := body[0].distance_to(target)
	var ahead := axis.dot(body[0].direction_to(target))
	var candidate: Skill = Skill.DASH if only == Skill.NONE else only
	match candidate:
		Skill.DASH:
			if ahead <= 0.52 or distance < 142.0 or distance > 285.0:
				return false
		Skill.FIRE:
			if not sees_player or ahead <= 0.52 or distance < 142.0 or distance > 620.0:
				return false
		Skill.BREATH:
			if ahead < 0.0 or distance < 106.0 or distance > 560.0:
				return false
	var dash_path: Array[Dictionary] = []
	if clock < next_time[candidate] or not _legal_start(candidate, body, target, dash_path):
		return false
	if not preview:
		_start(candidate, target, [], null, {}, dash_path)
	return true


func _query_melee(world: Transform2D, body: PackedVector2Array, target: Vector2, only: Skill, preview: bool) -> Dictionary:
	var tick := Engine.get_physics_frames()
	var key := [world, heading, body, target, room.stride.pins[0], room.stride.pins[1], only]
	if not preview and melee_query_tick == tick and key == melee_query_key:
		return melee_query_plan
	var melee := _melee_plan(world, heading, body, target, clock, only,
		room.stride.pins[0], room.stride.pins[1], last_cover_rejection if not preview else {})
	if not preview:
		melee_query_tick = tick
		melee_query_key = key
		melee_query_plan = melee
	return melee


func melee_after_step(world: Transform2D, sector: int, pose_at: Dictionary, seconds: float) -> bool:
	if not combat_released:
		return false
	var target: Vector2 = room.runner.feet.global_position
	var body := world * ART.sections_from_pose(pose_at)
	return (clock + seconds >= available_at and room.combat._inside(target)
		and not _melee_plan(world, sector, body, target, clock + seconds, Skill.NONE,
			world * ART.tips(pose_at, 0), world * ART.tips(pose_at, 1)).is_empty())


func cover_after_step(world: Transform2D, sector: int, pose_at: Dictionary, target: Vector2,
		cover: CollisionPolygon2D) -> bool:
	if not combat_released:
		return false
	var body := world * ART.sections_from_pose(pose_at)
	if valve_sweep.only_valve(space, body[0], target) != cover:
		return false
	return not valve_sweep.plan(space, sector, world, body, target,
		world * ART.tips(pose_at, 0), {}, world * ART.tips(pose_at, 1)).is_empty()


func flank_claw(world: Transform2D, sector: int, body: PackedVector2Array, target: Vector2) -> Dictionary:
	return _claw_plan(world, sector, body, target, PackedVector2Array(), PackedVector2Array()) if combat_released else {}


func _claw_plan(world: Transform2D, sector: int, body: PackedVector2Array, target: Vector2,
		left_pins: PackedVector2Array, right_pins: PackedVector2Array) -> Dictionary:
	var forward := Vector2.from_angle(sector * PI / 4.0 + world.get_rotation())
	var lateral := forward.cross(target - body[0])
	var first := 0 if lateral <= 0.0 else 1
	# Both authored sweeps cross the centerline. Prefer the nearer arm, then
	# consider the other only if its own blade path can still reach the target.
	for side: int in [first, 1 - first]:
		var setup := claw_setup(world, sector, side, right_pins if side == 0 else left_pins)
		if setup.is_empty():
			continue
		if not claw_sweep.reaches(space, assets, sector, setup.world, target, side):
			continue
		if not _start_fits(Skill.CLAW, body, sector, setup.world, side):
			continue
		if claw_sweep.flank_trace(space, assets, sector, setup.world, target, side).get("contact", false):
			return setup
	return {}


func claw_setup(world: Transform2D, sector: int, side: int, pins: PackedVector2Array) -> Dictionary:
	var strike := world
	var offsets := ART.tips(assets.sockets(assets.claw_clip(side), sector, 1), 1 - side)
	var brace := strike * offsets
	if pins.is_empty():
		pins = brace
	# Register the baked support hand to the current three world contacts.
	var correction := ((pins[0] + pins[1] + pins[2]) - (brace[0] + brace[1] + brace[2])) / 3.0
	if correction.length() > 12.0 * world.x.length():
		return {}
	strike.origin += correction
	brace = strike * offsets
	if not _brace_matches(brace, pins, world.x.length()):
		return {}
	return {"skill": Skill.CLAW, "side": side, "heading": sector, "world": strike, "support": pins}


func _brace_matches(brace: PackedVector2Array, pins: PackedVector2Array, scale: float) -> bool:
	var tolerance := scale * scale
	for toe in 3:
		if brace[toe].distance_squared_to(pins[toe]) > tolerance:
			return false
	return true


func cover_reposition_ready() -> bool:
	return combat_released and maxf(available_at, next_time[Skill.CLAW]) <= clock + 1.0


func cover_blocked_by_solid() -> bool:
	var reason: String = last_cover_rejection.get("reason", "")
	return reason == "second_obstacle" or (reason == "arm_contact"
		and String(last_cover_rejection.get("wall", "")) != String(last_cover_rejection.get("cover", "")))


func needs_cover_detour(head: Vector2, target: Vector2) -> bool:
	return (is_instance_valid(blocked_claw_cover) and target.distance_squared_to(blocked_claw_target) < 22.0 * 22.0
		and space.first_cover(head, target) == blocked_claw_cover)


func _in_close_gap(body: PackedVector2Array, target: Vector2) -> bool:
	var along := body[-1].direction_to(body[0])
	if along.dot(target - body[0]) > 0.0:
		return body[0].distance_to(target) < 106.0
	return Geometry2D.get_closest_point_to_segment(target, body[0], body[-1]).distance_to(target) <= 95.0


func _melee_plan(world: Transform2D, sector: int, body: PackedVector2Array, target: Vector2,
		when: float, only := Skill.NONE, pins := PackedVector2Array(), right_pins := PackedVector2Array(),
		cover_rejection: Dictionary = {}) -> Dictionary:
	if not combat_released or only not in [Skill.NONE, Skill.CLAW, Skill.TAIL]:
		return {}
	cover_rejection.clear()
	if when >= next_time[Skill.CLAW] and only in [Skill.NONE, Skill.CLAW]:
		var cover := space.first_cover(body[0], target)
		if cover != null:
			var crossing := valve_sweep.plan(space, sector, world, body, target, pins, cover_rejection, right_pins)
			cover_rejection.merge({"cover": cover.get_parent().get_parent().name, "direction": ART.DIRECTIONS[sector]})
			if not crossing.is_empty():
				crossing.skill = Skill.CLAW
				return crossing
		return _claw_plan(world, sector, body, target, pins, right_pins)
	if only == Skill.TAIL and when >= next_time[Skill.TAIL]:
		var zone := space.tail_zone(assets, sector, world, body[4])
		if (zone.any(func(polygon): return Geometry2D.is_point_in_polygon(target, polygon))
				and _start_fits(Skill.TAIL, body, sector, world)):
			return {"skill": Skill.TAIL, "zone": zone}
	return {}


func _start_fits(candidate: Skill, body: PackedVector2Array, sector: int, world: Transform2D, side := 0) -> bool:
	var clip: String = assets.claw_clip(side) if candidate == Skill.CLAW else CLIPS[candidate]
	var pose_one := assets.sockets(clip, sector, 1)
	var first := world * ART.sections_from_pose(pose_one)
	if not (room.stride.stance_fits(pose_one, world) if candidate == Skill.CLAW
			else room.stride._hull_fits(first, true)):
		return false
	return space.first_body_wall(body, first).is_empty()


func _legal_start(candidate: Skill, body: PackedVector2Array, target: Vector2, dash_path: Array[Dictionary]) -> bool:
	if not combat_released or not _start_fits(candidate, body, heading, _world()):
		return false
	match candidate:
		Skill.BREATH:
			var start_mouth := _world() * ART.socket(assets.sockets("breath", heading, 20).mouth)
			var combat_pull: float = room.maximum_pull * BATTLE_PULL_SCALE
			var budget: float = (room.runner.move_speed - combat_pull * 0.63) * (room.battle_suction_seconds - 0.50)
			shelter = space.shelter_route(start_mouth, budget)
			return not shelter.is_empty()
		Skill.DASH:
			var first := _world() * ART.sections_from_pose(assets.sockets("dash", heading, 1))
			var dash_pose := assets.sockets("dash", heading, 25)
			var finish: Vector2 = _world() * ART.socket(dash_pose.head_ground)
			finish += _world().basis_xform(ART.socket(dash_pose.root) + ART.socket(assets.sockets("dash", heading, 17).root))
			if (axis.dot(target - finish) > room.boss.parts[0].radius + room.combat.player_radius
					or absf(axis.cross(target - first[0])) > room.boss.parts[0].radius + 20.0
					or not _dash_brake_fits(origin)):
				return false
			dash_path.assign(_dash_trajectory(_dash_repeat_count(target, body[0])))
			for row in dash_path:
				var touches_wall := _dash_contact_reached(row.wall, row.fraction, row.motion)
				if (touches_wall and room.is_breakable_valve2_wall(row.wall)
						and room.is_breakable_valve2_wall(room.combat.cast_wall(body[0], target))):
					return true
				if not _dash_first_contact(row.before, row.hit_end, target, target, row.fraction, touches_wall).is_empty():
					return true
			return false
		Skill.FIRE:
			var mouth := _fire_mouth()
			return room.combat.cast_wall(mouth, mouth.lerp(target, 0.38)).is_empty()
	return true


func _start(skill: Skill, target: Vector2, melee_zone: Array[PackedVector2Array] = [],
		crossing: CollisionPolygon2D = null, claw_plan := {}, dash_path: Array[Dictionary] = []) -> void:
	if not combat_released:
		return
	_clear_melee_plan()
	supported_pose.clear()
	if skill in [Skill.BREATH, Skill.DASH]:
		remnant.cancel_shot()
	active = skill
	counter_resolved = false
	sweep_valve = crossing
	over_valve = crossing != null
	sweep_feet = target
	last_skill = skill
	# Count the animated windup and recovery toward the move's own cooldown.
	next_time[skill] = clock + COOLDOWNS[skill]
	frame = 1
	accumulator = 0.0
	hull = room.stride._section_positions()
	attack_claw = 1 if over_valve else int(claw_plan.get("side", 0))
	claw_heading = int(claw_plan.get("heading", heading))
	claw_world = claw_plan.get("world", _world())
	var planted: PackedVector2Array = claw_plan.get("support", PackedVector2Array())
	claw_support = planted.duplicate()
	if not claw_plan.is_empty():
		origin = claw_world.origin
	pose = _claw_pose(frame) if skill == Skill.CLAW else assets.sockets(CLIPS[skill], heading, frame)
	spent = false
	rebound_from = 0
	if skill in [Skill.CLAW, Skill.DASH]:
		last_melee_hit.clear()
	if skill == Skill.CLAW:
		last_claw_contact.clear()
		last_valve_hit.clear()
		live_claw_band.clear()
		claw_drag_from.clear()
		claw_drag_to.clear()
	inhale_age = 0.0
	capture_due = false
	intake_cover = null
	dash_travel = Vector2.ZERO
	dash_repeats = 0
	dash_safe_root = Vector2.INF
	dash_stop.clear()
	tail_impact = false
	locked_zone.clear()
	if skill == Skill.DASH:
		_lock_dash_support()
		_plan_dash(target, dash_path)
	elif skill in [Skill.CLAW, Skill.TAIL]:
		locked_zone = melee_zone
	elif skill == Skill.FIRE:
		axis = _fire_mouth().direction_to(target)
	room.stride.take_for_skill()
	art.show()
	_present()


func _plan_dash(target: Vector2, path: Array[Dictionary]) -> void:
	dash_repeats = _dash_repeat_count(target, hull[0])
	dash_rows = path
	dash_start = _dash_motion_cell(origin, assets.sockets("dash", heading, DASH_FIRST_HIT - 1))[0]
	dash_end = dash_start
	dash_safe_root = origin
	for row in dash_rows:
		var before: PackedVector2Array = row.before
		var hit_end: PackedVector2Array = row.hit_end
		for i in before.size():
			var radius: float = room.boss.parts[i].radius
			CLAW_SWEEP.append_blade_band(dash_warning, before[i], hit_end[i], radius)
		dash_end = hit_end[0]


func _dash_repeat_count(target: Vector2, head: Vector2) -> int:
	var full := _world().basis_xform(ART.socket(assets.sockets("dash", heading, DASH_LAST_HIT).root))
	return 1 if target.distance_to(head) > full.length() - 3.0 else 0


func _dash_trajectory(repeats: int) -> Array[Dictionary]:
	var order: Array[int] = []
	if repeats > 0:
		for number in range(DASH_FIRST_HIT, DASH_LOOP_EXIT):
			order.append(number)
	for number in range(DASH_FIRST_HIT, DASH_LAST_HIT + 1):
		order.append(number)
	var root_at := origin
	var previous_frame := DASH_FIRST_HIT - 1
	var previous := _dash_motion_cell(root_at, assets.sockets("dash", heading, previous_frame))
	var rows: Array[Dictionary] = []
	for number in order:
		var next := assets.sockets("dash", heading, number)
		var previous_root := Vector2.ZERO if number == DASH_FIRST_HIT and previous_frame == DASH_LOOP_EXIT - 1 else (
			ART.socket(assets.sockets("dash", heading, previous_frame).root))
		var motion := _world().basis_xform(ART.socket(next.root) - previous_root)
		var candidate := _dash_motion_cell(root_at + motion, next)
		var row := _dash_clip_step(previous, candidate, root_at, motion)
		if not row.safe:
			break
		row["frame"] = number
		row["from"] = root_at
		row["before"] = previous
		row["candidate"] = candidate
		row["motion"] = motion
		rows.append(row)
		if row.fraction < 1.0:
			break
		root_at = row.landing
		previous = row.hull
		previous_frame = number
	return rows


func _dash_motion_cell(root_at: Vector2, cell: Dictionary) -> PackedVector2Array:
	return _world(root_at) * ART.sections_from_pose(cell)


func _dash_clip_step(before: PackedVector2Array, after: PackedVector2Array,
		root_at: Vector2, motion: Vector2, allowed := 1.0) -> Dictionary:
	# The imminent brake pose must fit the terrain. Any later walk is selected after braking.
	var wall := space.first_body_wall(before, after)
	var body_limit := minf(allowed, float(wall.get("fraction", 1.0)))
	if not room.stride._hull_fits(after, false):
		body_limit = minf(body_limit, space.fit_fraction(before, after))
	var fraction := body_limit
	var rejection := {}
	var landing := root_at + motion * fraction
	if not _dash_brake_fits(landing, before, rejection, false):
		if not _dash_brake_fits(root_at, before, {}, false):
			return {"safe": false, "rejection": rejection}
		var blocked := fraction
		fraction = 0.0
		for i in 6:
			var trial := (fraction + blocked) * 0.5
			if _dash_brake_fits(root_at + motion * trial, before, {}, false):
				fraction = trial
			else:
				blocked = trial
		landing = root_at + motion * fraction
	var hit_end := before.duplicate()
	for i in hit_end.size():
		hit_end[i] = before[i].lerp(after[i], fraction)
	var current := after
	if fraction < 1.0:
		current = _dash_motion_cell(landing, assets.sockets("dash", heading, DASH_BRAKE_FRAME))
	return {
		"safe": true, "fraction": fraction, "body_limit": body_limit, "landing": landing,
		"hit_end": hit_end, "hull": current, "wall": wall, "rejection": rejection,
	}


func _dash_first_contact(before: PackedVector2Array, hit_end: PackedVector2Array,
		past_feet: Vector2, feet: Vector2, fraction: float, wall_at_end: bool) -> Dictionary:
	if fraction <= 0.0 or not room.combat._inside(feet):
		return {}
	var until_feet := past_feet.lerp(feet, fraction)
	var best := {}
	for i in before.size():
		var radius: float = room.boss.parts[i].radius
		var t := space.contact_fraction(before[i] + until_feet - past_feet, hit_end[i], radius, until_feet)
		if t < 0.0 or (wall_at_end and t >= 1.0 - 0.0001):
			continue
		if not best.is_empty() and t >= float(best.t):
			continue
		var center := before[i].lerp(hit_end[i], t)
		var target := past_feet.lerp(until_feet, t)
		if not room.combat.cast_wall(center, target).is_empty():
			continue
		var normal := center.direction_to(target)
		if normal.is_zero_approx():
			normal = axis
		best = {"t": t, "point": center + normal * radius, "normal": normal}
	return best


func _dash_hulls_match(first: PackedVector2Array, other: PackedVector2Array) -> bool:
	if first.size() != other.size():
		return false
	for i in first.size():
		if first[i].distance_squared_to(other[i]) > 0.001:
			return false
	return true


func _lock_dash_support() -> void:
	for side in 2:
		var pins: PackedVector2Array = room.stride.pins[side]
		if pins.size() == 3:
			dash_launch_pins[side] = pins.duplicate()


func _release_airborne_dash_support(current: Dictionary) -> void:
	for side in 2:
		if dash_launch_pins[side].is_empty():
			continue
		var hand: Dictionary = current[ART.SIDES[side]]
		var raised := true
		for toe in 3:
			var tip := ART.socket(hand.tips[toe])
			var ground := ART.socket(hand.ground_tips[toe])
			raised = raised and ground.y - tip.y > DASH_LIFT_EPS
		if raised or frame >= DASH_BRAKE_FRAME:
			dash_launch_pins[side].clear()
			room.stride.pins[side].clear()


func _clear_melee_plan() -> void:
	dash_rows.clear()
	dash_row_index = 0
	dash_warning.clear()
	for side in 2:
		dash_launch_pins[side].clear()
	dash_recover_now = false
	_clear_ground_warning()


func _update_ground_warning() -> void:
	if ground_telegraph == null or active not in [Skill.CLAW, Skill.DASH]:
		return
	var first_hit := DASH_FIRST_HIT
	var bands := dash_warning
	if active == Skill.CLAW:
		first_hit = VALVE_SWEEP.FIRST_HIT if over_valve else CLAW_SWEEP.FIRST_HIT
		bands = locked_zone
	if frame == 1 and rebound_from == 0:
		ground_telegraph.show_warning(bands, over_valve)
	elif frame >= first_hit:
		ground_telegraph.clear_warning()


func _clear_ground_warning() -> void:
	if is_instance_valid(ground_telegraph):
		ground_telegraph.clear_warning()


func _world(at := Vector2.INF) -> Transform2D:
	return Transform2D(yaw, Vector2.ONE * room.stride.pixel_scale, 0.0, origin if at == Vector2.INF else at)


func _frame_seconds(base: float) -> float:
	# Play the displacement from F10 to F25 faster, including the optional repeat.
	if active == Skill.DASH and frame >= DASH_FIRST_HIT and frame < DASH_LAST_HIT:
		return base / DASH_TRAVEL_RATE
	var preparing_jet := active == Skill.BREATH and frame >= 31 and frame < 37
	if frame < WINDUP_END[active] or preparing_jet:
		return base / WINDUP_RATE[active]
	return base


func _advance_action(dt: float) -> void:
	if rebound_from > 0:
		_advance_rebound(dt)
		return
	if active == Skill.CLAW:
		if over_valve:
			_advance_valve_sweep(dt)
		else:
			_advance_claw(dt)
		return
	if active == Skill.BREATH and frame >= 11 and frame <= 30:
		_pull_player(dt)
		if capture_due:
			return
	accumulator += dt
	var base := 1.0 / float(assets.pack(CLIPS[active]).fps)
	var seconds := _frame_seconds(base)
	while active != Skill.NONE and accumulator + 0.000001 >= seconds and not room.hero.is_dead:
		accumulator -= seconds
		var next := frame + 1
		if next > LENGTHS[active]:
			_resume()
			return
		if active == Skill.BREATH and next == 31:
			next = 11
		if active == Skill.DASH and next == DASH_LOOP_EXIT and dash_repeats > 0:
			dash_repeats -= 1
			next = DASH_FIRST_HIT
		_step(next)
		if active == Skill.NONE or rebound_from > 0:
			return
		if active == Skill.DASH and frame >= DASH_BRAKE_FRAME and _try_open_counter():
			return
		seconds = _frame_seconds(base)


func _step(next: int) -> void:
	var candidate := assets.sockets(CLIPS[active], heading, next)
	var old_hull := hull
	var step := Vector2.ZERO
	if active == Skill.DASH and next >= DASH_FIRST_HIT and next <= DASH_LAST_HIT:
		var before := ART.socket(pose.root) if next != DASH_FIRST_HIT or frame == DASH_FIRST_HIT - 1 else Vector2.ZERO
		step = _world().basis_xform(ART.socket(candidate.root) - before)
	var planned := _world(origin + step) * ART.sections_from_pose(candidate)
	if active == Skill.DASH and next >= DASH_FIRST_HIT and next <= DASH_LAST_HIT:
		if not _dash_step(old_hull, planned, step, next):
			if dash_recover_now:
				_resume()
				return
			next = DASH_BRAKE_FRAME
			candidate = assets.sockets("dash", heading, next)
	elif (room.stride._hull_fits(planned, active != Skill.TAIL or next < 12 or next > 20)
			and space.first_body_wall(hull, planned).is_empty()):
		hull = planned
	if active == Skill.TAIL and next >= 12 and next <= 24:
		_sweep_tail(candidate, next, old_hull[6], hull[6])
	pose = candidate
	frame = next
	if active == Skill.DASH and frame == DASH_BRAKE_FRAME and dash_stop.is_empty():
		dash_stop = {"root": origin, "frame": frame, "wall": false, "footing": false, "point": Vector2.INF}
	_present()
	if active == Skill.DASH and frame == DASH_BRAKE_FRAME and dash_stop.has("wall_hit"):
		if room.is_breakable_valve2_wall(dash_stop.wall_hit):
			dash_stop["valve2_broken"] = room.break_valve2_from_dash(dash_stop.wall_hit)
	if active == Skill.DASH and frame < DASH_FIRST_HIT:
		sweep_feet = room.runner.feet.global_position
	if active == Skill.BREATH and frame == 11 and inhale_age == 0.0:
		room.suction_sound.global_position = mouth_world
		room.suction_sound.play()
	elif active == Skill.BREATH and frame == 37:
		_begin_jet()
		var target: Vector2 = room.runner.feet.global_position
		if is_instance_valid(intake_cover) and room._blocking_valve(mouth_world, target) == intake_cover:
			room.stride.prepare_cover_flank(intake_cover, target)
	elif active == Skill.FIRE and frame == 25:
		_release_fireball()


func _present() -> void:
	_update_ground_warning()
	if active == Skill.DASH:
		_release_airborne_dash_support(pose)
	var world := claw_world if active == Skill.CLAW and not over_valve else _world()
	var clip: String = CLIPS[active]
	if over_valve:
		art.present_cell(valve_sweep.sheet(heading), valve_sweep.cell(frame), valve_sweep.pivot(), pose, world)
	else:
		var source := claw_heading if active == Skill.CLAW else heading
		if active == Skill.CLAW:
			clip = assets.claw_clip(attack_claw)
		art.present_cell(assets.sheet(clip, source, "body"), assets.cell(clip, source, frame),
			assets.pivot(clip, source), pose, world)
	hull = world * ART.sections_from_pose(pose)
	room.stride.sync_ground_shells(hull, false, art)
	var visible_clip := "valve_sweep" if over_valve else clip
	if room.stride.has_method("observe_skill_pose"):
		room.stride.observe_skill_pose(art, visible_clip)
	if active == Skill.DASH and frame >= WINDUP_END[Skill.DASH]:
		room.stride.footing_recovery.remember(art.footing_snapshot(), heading, frame >= LENGTHS[Skill.DASH] - 1)
	if frame >= (VALVE_SWEEP.LAST if over_valve else LENGTHS[active]) - 12 and room.stride.stance_fits(pose, world):
		supported_pose = art.footing_snapshot()
	if not over_valve:
		mouth_world = world * ART.socket(pose.mouth)
	if active == Skill.FIRE:
		charge.visible = frame <= 24
		if charge.visible:
			charge.texture = assets.sheet(clip, heading, "charge")
			charge.region_rect = assets.cell(clip, heading, frame)
			charge.offset = -assets.pivot(clip, heading)
			charge.global_transform = world


func _claw_pose(index: int) -> Dictionary:
	if over_valve:
		return valve_sweep.pose(heading, index)
	return assets.sockets(assets.claw_clip(attack_claw), claw_heading, index)


func _advance_valve_sweep(dt: float) -> void:
	accumulator += dt
	while accumulator + 0.000001 >= VALVE_SWEEP.FRAME_TIME and not room.hero.is_dead:
		accumulator -= VALVE_SWEEP.FRAME_TIME
		var next := frame + 1
		if next > VALVE_SWEEP.LAST:
			_resume()
			return
		var feet: Vector2 = room.runner.feet.global_position
		var target := feet if not spent and room.combat._inside(feet) else Vector2.INF
		var trace := valve_sweep.sweep(space, heading, next, _world(), target, sweep_feet, sweep_valve)
		sweep_feet = feet
		var wall: Dictionary = trace.wall
		var catches: bool = not spent and trace.player < float(wall.get("fraction", 1.0001))
		if wall.is_empty():
			frame = next
			pose = valve_sweep.pose(heading, next)
			_present()
		var landed: bool = catches and _claw_hit(next, trace.point, feet)
		if landed:
			last_valve_hit = last_melee_hit.duplicate()
		if not wall.is_empty():
			_claw_blocked(wall, next, wall.fraction)
			return
		if landed:
			accumulator = 0.0
			return
		if frame > VALVE_SWEEP.LAST_HIT and _try_open_counter():
			return


func _advance_claw(dt: float) -> void:
	var base := 1.0 / float(assets.pack(assets.claw_clip(attack_claw)).fps)
	accumulator += dt
	while accumulator + 0.000001 >= base and not room.hero.is_dead:
		accumulator -= base
		var next := frame + 1
		if next > LENGTHS[Skill.CLAW]:
			_resume()
			return
		if not _sweep_claw(next):
			return
		if last_melee_hit.get("frame", -1) == next:
			accumulator = 0.0
			return
		if frame > CLAW_SWEEP.LAST_HIT and _try_open_counter():
			return


func _sweep_claw(next: int) -> bool:
	var feet: Vector2 = room.runner.feet.global_position
	var active_frame := next >= CLAW_SWEEP.FIRST_HIT and next <= CLAW_SWEEP.LAST_HIT
	var before := claw_sweep.authored(assets, claw_heading, frame, attack_claw)
	var after := claw_sweep.authored(assets, claw_heading, next, attack_claw)
	var trace := claw_sweep.sweep(space, before, after, claw_world, 0.0, 1.0,
		not spent and active_frame and room.combat._inside(feet), feet, sweep_feet)
	sweep_feet = feet
	var wall: Dictionary = trace.wall
	var clear_until: float = wall.get("fraction", 1.0)
	live_claw_band.clear()
	if active_frame and _show_claw_debug():
		claw_sweep.blade_band(space, before, after, claw_world, clear_until, live_claw_band)
	claw_drag_from.clear()
	claw_drag_to.clear()
	if active_frame:
		var previous_tips := claw_world * ART.tips(pose, attack_claw)
		var current_tips := claw_world * ART.tips(_claw_pose(next), attack_claw)
		for toe in 3:
			claw_drag_from.append(previous_tips[toe])
			claw_drag_to.append(previous_tips[toe].lerp(current_tips[toe], clear_until))
	if wall.is_empty():
		frame = next
		pose = _claw_pose(frame)
		_present()
		if frame == 2:
			room._play_at(CLAW_LIFT, art.visible_tips[attack_claw][1], -9.0, 0.93)
		elif frame == CLAW_SWEEP.FIRST_HIT:
			room._play_at(CLAW_DRAG, claw_drag_to[1], -9.0, 1.04)
	if not spent and trace.player < float(wall.get("fraction", 1.0001)):
		_claw_hit(next, trace.point, feet)
	if not wall.is_empty():
		_claw_blocked(wall, next, wall.fraction)
	return wall.is_empty()


func _claw_blocked(wall: Dictionary, next: int, fraction: float) -> void:
	_clear_ground_warning()
	last_claw_contact = wall.duplicate()
	last_claw_contact["from_frame"] = frame
	last_claw_contact["frame"] = next
	last_claw_contact["fraction"] = fraction
	last_claw_contact["direction"] = ART.DIRECTIONS[heading]
	_copper(wall.point, wall.normal.angle())
	rebound_from = frame
	rebound_age = -0.10
	if next >= (VALVE_SWEEP.FIRST_HIT if over_valve else CLAW_SWEEP.FIRST_HIT):
		_try_open_counter()


func _advance_rebound(dt: float) -> void:
	rebound_age += dt
	var rewind := maxi(1, rebound_from - floori(maxf(0.0, rebound_age) * 31.0))
	if rewind != frame:
		claw_drag_from.clear()
		claw_drag_to.clear()
		frame = rewind
		pose = _claw_pose(frame)
		_present()
		var first_hit := VALVE_SWEEP.FIRST_HIT if over_valve else CLAW_SWEEP.FIRST_HIT
		if int(last_claw_contact.get("frame", 0)) >= first_hit and _try_open_counter():
			return
	if rebound_age >= (rebound_from - 1) / 31.0 + 0.13:
		_resume()


func _dash_step(before: PackedVector2Array, after: PackedVector2Array, step: Vector2, next: int) -> bool:
	var approved := 0.0
	if dash_row_index < dash_rows.size():
		var plan := dash_rows[dash_row_index]
		if (plan.frame == next and Vector2(plan.from).distance_squared_to(origin) <= 0.001
				and _dash_hulls_match(before, plan.before) and _dash_hulls_match(after, plan.candidate)):
			approved = plan.fraction
	dash_row_index += 1
	var row := _dash_clip_step(before, after, origin, step, approved)
	if not row.safe:
		# A new obstacle can invalidate the brake at the current root.
		# Keep the last committed pose in that case.
		dash_recover_now = true
		return false
	var feet: Vector2 = room.runner.feet.global_position
	var wall: Dictionary = row.wall
	var fraction: float = row.fraction
	var touched := _dash_contact_reached(wall, fraction, step)
	var hit := {}
	if not spent and next >= DASH_FIRST_HIT and next <= DASH_LAST_HIT:
		hit = _dash_first_contact(before, row.hit_end, sweep_feet, feet, fraction, touched)
	sweep_feet = feet
	var landing: Vector2 = row.landing
	var previous_safe := dash_safe_root
	dash_travel += landing - origin
	origin = landing
	dash_safe_root = landing
	hull = row.hull
	if not hit.is_empty():
		_melee_hit(Skill.DASH, next, hit.point, feet, Vector2(hit.normal).angle())
	if fraction >= 1.0:
		return true
	dash_stop = {
		"root": landing, "last_safe": previous_safe, "frame": next, "wall": touched,
		"footing": fraction < float(row.body_limit), "point": wall.get("point", Vector2.INF) if touched else Vector2.INF,
	}
	if touched:
		dash_stop["wall_hit"] = wall.duplicate()
		dash_stop["obstacle"] = room.stride._obstacle(wall, "body", hull[0]).obstacle
		dash_stop["blocked_part"] = wall.get("coupling", wall.get("section", "body"))
		_copper(wall.point, Vector2(wall.get("normal", -axis)).angle())
	elif not row.rejection.is_empty():
		dash_stop["blocked_part"] = row.rejection
	return false


func _dash_contact_reached(wall: Dictionary, fraction: float, motion: Vector2) -> bool:
	# The cast and discrete endpoint fit use different tolerances.
	return (not wall.is_empty() and motion.length_squared() > 0.00001
		and absf(float(wall.fraction) - fraction) * motion.length() <= 0.18)


func _dash_brake_fits(at: Vector2, entering := PackedVector2Array(), rejection := {},
		require_departure := true) -> bool:
	var world := _world(at)
	var last := assets.sockets("dash", heading, LENGTHS[Skill.DASH])
	for side in 2:
		if not room.stride._feet_fit(world * ART.tips(last, side), at):
			rejection["part"] = ART.SIDES[side] + "_plant"
			rejection["frame"] = LENGTHS[Skill.DASH]
			return false
	var prior_hull := entering
	var prior_feet: Array[PackedVector2Array] = []
	for number in range(DASH_BRAKE_FRAME, LENGTHS[Skill.DASH] + 1):
		var cell := assets.sockets("dash", heading, number)
		var body := world * ART.sections_from_pose(cell)
		if not room.stride._hull_fits(body, false):
			rejection["part"] = "body"
			rejection["frame"] = number
			return false
		if not prior_hull.is_empty():
			var wall := space.first_body_wall(prior_hull, body)
			if not wall.is_empty():
				rejection["part"] = wall.get("coupling", wall.get("section", "body"))
				rejection["frame"] = number
				return false
		var feet: Array[PackedVector2Array] = []
		for side in 2:
			var points := PackedVector2Array()
			for toe: Array in cell[ART.SIDES[side]].ground_tips:
				points.append(world * ART.socket(toe))
			if not room.stride._feet_fit(points, at):
				rejection["part"] = ART.SIDES[side] + "_plant"
				rejection["frame"] = number
				return false
			if not prior_feet.is_empty():
				for toe in points.size():
					if not space.wall_sweep(prior_feet[side][toe], points[toe], room.stride.tip_radius).is_empty():
						rejection["part"] = ART.SIDES[side] + "_tooth"
						rejection["frame"] = number
						return false
			feet.append(points)
		prior_hull = body
		prior_feet = feet
	if require_departure and room.stride.dash_departure(at, heading).is_empty():
		rejection["part"] = "departure"
		return false
	return true


func _sweep_tail(candidate: Dictionary, next: int, before: Vector2, after: Vector2) -> void:
	var wanted := _world() * ART.socket(candidate.tail_ground)
	var previous := _world() * ART.socket(pose.tail_ground) + before - (_world() * ART.socket(pose.tail))
	var actual := wanted + after - (_world() * ART.socket(candidate.tail))
	var wall := space.wall_sweep(previous, actual, room.boss.parts[-1].radius)
	var fraction := float(wall.get("fraction", 1.0))
	var struck := previous.lerp(actual, fraction)
	if next <= 20 and not spent:
		var contact := space.contact_fraction(previous, actual, room.boss.parts[-1].radius)
		if contact >= 0.0 and contact <= fraction and _in_zone(locked_zone):
			_damage(room.combat.tail_damage)
	if previous.distance_to(struck) >= 1.0:
		scuffs.append({"from": previous, "at": struck, "age": 0.0})
		if next % 2 == 0:
			room.combat.fx.spawn(assets.emitter("gear"), struck, previous.angle_to_point(struck), 0.62)
	if not wall.is_empty() and not tail_impact:
		tail_impact = true
		_copper(wall.point, wall.normal.angle())


func _pull_player(dt: float) -> void:
	inhale_age = minf(room.battle_suction_seconds, inhale_age + dt)
	var foot: Vector2 = room.runner.feet.global_position
	room.sheltered = room._cover_blocks(mouth_world, foot)
	if room.sheltered:
		room._clear_pull()
	else:
		var amount: float = room.maximum_pull * BATTLE_PULL_SCALE * smoothstep(0.1, room.battle_suction_seconds * 0.8, inhale_age)
		room.pull = room.pull.move_toward(foot.direction_to(mouth_world) * amount, dt * 600.0)
		room.runner.encounter_velocity = room.pull
	capture_due = inhale_age >= room.battle_suction_seconds - 0.00001


func after_player_move() -> void:
	if active != Skill.BREATH or capturing or frame < 11 or frame > 30:
		return
	var foot: Vector2 = room.runner.feet.global_position
	room.sheltered = room._cover_blocks(mouth_world, foot)
	if room.sheltered or capture_due:
		room._clear_pull()
	if not capture_due:
		return
	capture_due = false
	accumulator = 0.0
	if room.sheltered:
		intake_cover = room._blocking_valve(mouth_world, foot)
		room.suction_sound.stop()
		_step(31)
	else:
		capturing = true
		room.capture_art.begin(foot, mouth_world, room.lip.global_position, room.second.global_transform.y.normalized())
		room.runner.begin_intake_capture()


func _begin_jet() -> void:
	var floor := _world() * ART.socket(pose.head_ground)
	breath.begin(floor, axis, space.breath_floor(floor, axis, BREATH_FX.HALF_ANGLE, BREATH_FX.REACH))


func _jetting() -> bool:
	return active == Skill.BREATH and frame >= 37 and frame <= 51 and not capturing


func _draw_mouth_jet() -> void:
	if _jetting():
		breath.draw_mouth(mouth_fx, assets, space, mouth_world)


func _release_fireball() -> void:
	var lips: Array = pose.jaw_edges
	mouth_world = _world() * ART.socket(lips[0]).lerp(ART.socket(lips[1]), 0.5)
	var inner := _world() * ART.socket(pose.head)
	last_fire_origin = mouth_world
	last_fire_frame = frame
	last_fire_count += 1
	if room.combat.cast_wall(inner, mouth_world).is_empty():
		room.combat.fire.launch(mouth_world, axis)
	else:
		room.combat.fire.launch(mouth_world, axis, false, inner)


func _fire_mouth() -> Vector2:
	var lips: Array = assets.sockets("fire", heading, 25).jaw_edges
	return _world() * ART.socket(lips[0]).lerp(ART.socket(lips[1]), 0.5)


func _advance_ground(dt: float) -> void:
	breath.advance(dt, room)
	for i in range(scuffs.size() - 1, -1, -1):
		scuffs[i].age += dt
		if scuffs[i].age >= 1.35:
			scuffs.remove_at(i)


func _in_zone(zone: Array[PackedVector2Array]) -> bool:
	var foot: Vector2 = room.runner.feet.global_position
	if not room.combat._inside(foot):
		return false
	for polygon in zone:
		if Geometry2D.is_point_in_polygon(foot, polygon):
			return true
	return false


func _damage(amount: int) -> void:
	spent = true
	room.hero.apply_damage(amount)


func _claw_hit(index: int, point: Vector2, feet: Vector2) -> bool:
	return _melee_hit(Skill.CLAW, index, point, feet, axis.angle())


func _melee_hit(skill: Skill, index: int, point: Vector2, feet: Vector2, angle: float) -> bool:
	if not combat_released or spent or room.hero.is_dead:
		return false
	var first := DASH_FIRST_HIT
	var last := DASH_LAST_HIT
	if skill == Skill.CLAW:
		first = VALVE_SWEEP.FIRST_HIT if over_valve else CLAW_SWEEP.FIRST_HIT
		last = VALVE_SWEEP.LAST_HIT if over_valve else CLAW_SWEEP.LAST_HIT
	if index < first or index > last:
		return false
	spent = true
	var amount: int = room.combat.claw_damage if skill == Skill.CLAW else 0
	if not room.apply_melee_hit(amount, skill == Skill.DASH, _copper.bind(point, angle)):
		return false
	last_melee_hit = {
		"skill": skill, "frame": index, "point": point, "feet": feet, "direction": heading,
		"atlas_direction": claw_heading if skill == Skill.CLAW else heading,
		"claw": attack_claw if skill == Skill.CLAW else -1,
	}
	return true


func _copper(at: Vector2, angle: float) -> void:
	last_contact = at
	room.combat.fx.spawn(assets.emitter("spark"), at, angle, 0.8)
	room._play_at(room.IMPACT, at, -4.0, 0.81)


func _try_open_counter() -> bool:
	if counter_resolved or room.hero.is_dead:
		return false
	var broke_valve: bool = active == Skill.DASH and dash_stop.get("valve2_broken", false)
	# The sweep/hull test records a contact even if immunity blocked its damage.
	if spent and not broke_valve:
		counter_resolved = true
		return false
	var world := art.global_transform
	if not room.stride._hull_fits(hull, false):
		return false
	for side: String in ART.SIDES:
		var hand: Dictionary = pose[side]
		var contacts := PackedVector2Array()
		for tip: Array in hand.get("ground_tips", hand.tips):
			contacts.append(world * ART.socket(tip))
		if not room.stride._feet_fit(contacts, world.origin):
			return false
	var mount := _counter_mount_for_dodge()
	if not mount.is_finite():
		return false
	counter_mount = mount
	counter_resolved = true
	counter_kind = &"opening"
	counter_lead_remaining = COUNTER_LEAD_SECONDS
	accumulator = 0.0
	_clear_ground_warning()
	_sync_hurtboxes(true)
	copper_core.begin_open_cue()
	return true


func _open_counter() -> void:
	if active == Skill.DASH and dash_stop.get("valve2_broken", false):
		counter_kind = &"valve2"
		counter_remaining = VALVE_COUNTER_SECONDS
	elif active == Skill.DASH:
		counter_kind = &"dash"
		counter_remaining = DASH_COUNTER_SECONDS
	else:
		counter_kind = &"sweep"
		counter_remaining = SWEEP_COUNTER_SECONDS


func _counter_mount_for_dodge() -> Vector2:
	var rail := _cargo_rail(art)
	var across := rail.orthogonal()
	var center: Vector2 = hull[3]
	var shooter: Vector2 = room.runner.feet.global_position
	var bearing := center.direction_to(shooter)
	var side := 1.0 if across.dot(bearing) >= 0.0 else -1.0
	var radius: float = room.boss.parts[3].radius
	var along := clampf(rail.dot(bearing), -0.72, 0.72) * radius
	var fallback := Vector2.INF
	for distance: float in [1.0, 0.83]:
		for station: float in [along, 0.0, -along]:
			var mount := Vector2(station, side * distance * radius)
			var socket := center + rail * mount.x + across * mount.y
			if not room.combat.body_fits(socket, 4.0 * art.global_scale.x):
				continue
			if not fallback.is_finite():
				fallback = mount
			# A real wall or another part may screen a particular side hatch.
			# Check the outside lip the incoming shot meets first.
			var lip := socket.move_toward(shooter, 4.0 * art.global_scale.x)
			var query := PhysicsRayQueryParameters2D.create(shooter, lip, 1 | 4)
			query.hit_from_inside = true
			if get_world_2d().direct_space_state.intersect_ray(query).is_empty():
				return mount
	# A player behind hard cover must still move to get a clear shot.
	return fallback


func _cargo_rail(source: ART) -> Vector2:
	var rear: Array = source.presented_pose.rear_segments
	return source.global_transform.basis_xform(ART.socket(rear[1]) - ART.socket(rear[0])).normalized()


func begin_kneel() -> void:
	if counter_kind not in [&"sweep", &"dash", &"valve2"] or counter_remaining <= 0.0:
		return
	counter_kind = &"kneel"
	counter_remaining = KNEEL_SECONDS
	followup_spent = false
	kneel_side = attack_claw
	if active == Skill.DASH:
		var shot_from: Vector2 = room.hero.global_position
		kneel_side = 0 if shot_from.distance_squared_to(claw_hurtboxes[0].global_position) < shot_from.distance_squared_to(claw_hurtboxes[1].global_position) else 1
	remnant.cancel_shot()
	_present_kneel()
	_sync_hurtboxes(true)


func _present_kneel() -> void:
	var elapsed := KNEEL_SECONDS - counter_remaining
	# Drop immediately on impact, settle onto one claw, lift before recovery resumes.
	var drop := lerpf(0.75, 1.0, smoothstep(0.0, 0.10, elapsed)) * smoothstep(0.0, 0.18, counter_remaining)
	room.body_layers.set_kneel(kneel_side, 9.0 * art.global_transform.x.length() * drop)


func _on_followup_damage(_before: int, _after: int, _maximum: int) -> void:
	if counter_kind == &"kneel" and not followup_spent:
		followup_spent = true
		copper_core.set_hittable(false, true)
		copper_core.hide()


func cancel_counter() -> void:
	if room != null:
		room.body_layers.set_kneel(kneel_side, 0.0)
	followup_spent = false
	counter_lead_remaining = 0.0
	counter_resolved = true
	counter_remaining = 0.0
	counter_kind = &""
	copper_core.hide()
	copper_core.set_hittable(false, true)
	copper_core.update_visual(0.0, false, false)


func _resume() -> void:
	var after_dash := active == Skill.DASH
	var ordinary_claw := active == Skill.CLAW and not over_valve
	available_at = clock + BETWEEN_ATTACKS
	var target: Vector2 = room.runner.feet.global_position
	var still_sheltered: bool = (active == Skill.BREATH and is_instance_valid(intake_cover)
		and room._blocking_valve(mouth_world, target) == intake_cover)
	var footing := supported_pose
	if ordinary_claw and frame == CLAW_SWEEP.LAST:
		footing = art.footing_snapshot()
		origin = claw_world.origin
	# When a follow-up is about to become legal, stay braced for that
	# opening. Otherwise give locomotion the whole recovery interval.
	var resting: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	for side in 2:
		var contact := art.visible_tips[side]
		if room.stride._feet_fit(contact, origin):
			resting[side] = contact
	var follow_up := _melee_plan(_world(), heading, hull, target, available_at + DECISION_INTERVAL,
		Skill.NONE, resting[0] if ordinary_claw else PackedVector2Array(),
		resting[1] if ordinary_claw else PackedVector2Array())
	var settle := 0.0 if follow_up.is_empty() else maxf(available_at, next_time[follow_up.skill]) - clock
	if not footing.is_empty() and Vector2(footing.world.origin).distance_squared_to(origin) >= 0.01:
		footing = {}
	if footing.is_empty() and (room.stride.skill_entry_footing.is_empty()
			or Vector2(room.stride.skill_entry_footing.world.origin).distance_squared_to(origin) >= 0.01):
		footing = art.footing_snapshot()
	active = Skill.NONE
	over_valve = false
	claw_support.clear()
	live_claw_band.clear()
	claw_drag_from.clear()
	claw_drag_to.clear()
	sweep_valve = null
	frame = 0
	recoveries += 1
	rebound_from = 0
	art.hide()
	charge.hide()
	room.stride.resume_skill(origin, heading, yaw, resting, settle, footing, after_dash)
	if still_sheltered:
		room.stride.request_cover_flank(intake_cover, target)
	intake_cover = null
	_clear_melee_plan()


func _sync_hurtboxes(immediate := false, dt := 0.0) -> void:
	var body: PackedVector2Array = room.stride._section_positions()
	var head := body[0]
	var visible_art := art if active != Skill.NONE else room.stride.art as ART
	var current := visible_art.presented_pose
	if not current.is_empty():
		head += visible_art.global_transform.basis_xform(
			ART.socket(current.head) - ART.socket(current.head_ground))
	var live: bool = combat_released and room.stride.state not in [room.stride.State.OFF, room.stride.State.LANDING]
	for i in hurtboxes.size():
		var part = room.boss.parts[i]
		var target := hurtboxes[i]
		target.global_position = body[i] + (head - body[0]) * clampf(1.0 - 0.4 * i, 0.0, 1.0)
		if counter_kind == &"kneel" and i <= 3:
			target.global_position += room.body_layers.kneel_offset(0).lerp(
				room.body_layers.kneel_offset(3), i / 3.0)
		target.set_hittable(live and part.solid, immediate)
		if part.solid and not part.player_passable and part.collision_layer != 32:
			if immediate:
				part.collision_layer = 32
			else:
				part.set_deferred("collision_layer", 32)
	var claws_live := live and visible_art.is_visible_in_tree() and not visible_art.presented_pose.is_empty()
	for side in claw_hurtboxes.size():
		var claw := claw_hurtboxes[side]
		if claws_live:
			claw.follow(visible_art.presented_pose[ART.SIDES[side]], visible_art.global_transform)
			if counter_kind == &"kneel":
				claw.global_position += room.body_layers.kneel_offset(side + 1)
		claw.set_hittable(claws_live, immediate)
	var core_live: bool = claws_live and not room.hero.is_dead and (counter_remaining > 0.0 or room.preview_exposed_copper_core)
	if counter_kind == &"kneel" and followup_spent:
		core_live = false
	if claws_live:
		var deck_axis := _cargo_rail(visible_art)
		var rail_angle := wrapf(deck_axis.angle(), -PI * 0.5, PI * 0.5)
		# Shell 3 is the live floor anchor of Segment_1, including trailer motion.
		var socket := body[3] + visible_art.global_transform.basis_xform(Vector2(0, -23))
		if counter_mount != Vector2.ZERO:
			socket = body[3] + deck_axis * counter_mount.x + deck_axis.orthogonal() * counter_mount.y
		if counter_kind == &"kneel":
			socket += room.body_layers.kneel_offset(3)
		copper_core.global_transform = Transform2D(rail_angle,
			Vector2.ONE * visible_art.global_transform.x.length(), 0.0, socket)
	copper_core.set_hittable(core_live, true)
	copper_core.visible = core_live
	copper_core.update_visual(dt, core_live, claws_live and not room.hero.is_dead, visible_art.sprite)
	room.combat.health_bar.visible = live and not room.preview_hide_boss_health
	room.combat.health_bar.global_position = head + Vector2(0.0, -57.0 * room.boss_size_ratio)


func _finish_fight() -> void:
	reset()
	room.stride.reset()
	for part in room.boss.parts:
		part.set_solid(false)
	room.combat.set_seals(false)
	room.exit_door.set_open(true)
	room.suction_sound.stop()
	room._restore_deck_pulse()
	room.stage = room.Stage.COMPLETE


func debug_line() -> String:
	if active == Skill.CLAW:
		var impact: Vector2 = last_melee_hit.get("point", last_claw_contact.get("point", Vector2.INF))
		var point := "(%.1f, %.1f)" % [impact.x, impact.y] if impact.is_finite() else "—"
		return "%s · 机身 %s / 图集 %s · %s爪 F%02d · 接触 %s" % [
			"越阀横扫" if over_valve else LABELS[active], ART.DIRECTIONS[heading],
			ART.DIRECTIONS[claw_heading], "左" if attack_claw == 0 else "右", frame, point]
	var remaining := PackedStringArray()
	for i in range(1, CLIPS.size()):
		remaining.append("%s %.1f" % [CLIPS[i], maxf(0.0, next_time[i] - clock)])
	var label: String = "越阀横扫" if over_valve else LABELS[active]
	return "%s %s F%02d   %s" % [label, ART.DIRECTIONS[heading], frame, " / ".join(remaining)]


func to_local_poly(world: PackedVector2Array) -> PackedVector2Array:
	return global_transform.affine_inverse() * world


func _draw() -> void:
	if room == null:
		return
	room.combat.fire.draw_effects(self)
	_draw_ground()
	if active == Skill.NONE or capturing:
		return
	var tint := Color(0.91, 0.59, 0.26, 0.15)
	if over_valve:
		_draw_valve_debug()
		return
	if active == Skill.CLAW:
		if frame >= 2 and frame <= 6:
			for point in claw_support:
				draw_circle(to_local(point), 2.0, Color(0.94, 0.68, 0.40, (7 - frame) * 0.09))
		if _show_claw_debug() and rebound_from == 0:
			_draw_zone(live_claw_band, Color(0.3, 0.95, 0.9, 0.20))
			if not live_claw_band.is_empty():
				for tip in art.visible_tips[attack_claw]:
					draw_circle(to_local(tip), 2.5, Color("91f3ed"))
			for point in claw_support:
				draw_circle(to_local(point), 2.8, Color("90e297"))
	if active == Skill.TAIL and frame <= 11:
		_draw_zone(locked_zone, tint)
	if active == Skill.BREATH and frame >= 11 and frame <= 30:
		_draw_wind()
	if _jetting():
		breath.draw_stream(self, assets)
	_draw_action_fx()
	if active == Skill.FIRE and frame < 25:
		var end := space.visible_point(mouth_world, mouth_world + axis * 460.0)
		draw_dashed_line(to_local(mouth_world), to_local(end), Color(0.83, 0.53, 0.22, 0.54), 2.0, 14.0)


func _draw_action_fx() -> void:
	var polygons: Array[PackedVector2Array] = []
	match active:
		Skill.CLAW:
			if attack_claw == 1:
				_draw_claw_drag()
				return
			if rebound_from == 0 and frame >= CLAW_SWEEP.FIRST_HIT and frame <= CLAW_SWEEP.LAST_HIT:
				polygons = locked_zone
		Skill.TAIL:
			if not tail_impact and frame >= 12 and frame <= 24:
				polygons = locked_zone
		Skill.DASH:
			if frame >= 10:
				polygons = [room.combat.area_polygon(hull[0], 360.0)]
	if polygons.is_empty():
		return
	var clip: String = CLIPS[active]
	var age := (frame - 0.5) / float(assets.pack(clip).fps)
	var source := claw_heading if active == Skill.CLAW else heading
	var world := claw_world if active == Skill.CLAW else _world()
	FX.clipped(self, assets.action_fx(clip, source), age, world, polygons)


func _show_claw_debug() -> bool:
	return room.stride.debug or get_tree().debug_collisions_hint


func _draw_claw_drag() -> void:
	var width := 2.0 * claw_world.x.length()
	for toe in claw_drag_from.size():
		var from := to_local(claw_drag_from[toe])
		var at := to_local(claw_drag_to[toe])
		if from.distance_squared_to(at) < 0.1:
			continue
		draw_line(from, at, Color(1.0, 0.33, 0.11, 0.36), width * 2.0, true)
		draw_line(from, at, Color(1.0, 0.76, 0.37, 0.72), width, true)


func _draw_zone(zone: Array[PackedVector2Array], tint: Color) -> void:
	for polygon in zone:
		draw_colored_polygon(to_local_poly(polygon), tint)
		draw_polyline(to_local_poly(polygon), Color(tint, minf(1.0, tint.a * 3.8)), 1.4)


func _draw_valve_debug() -> void:
	if not room.stride.debug:
		return
	for toe in 3:
		var ground := valve_sweep.world_probe(valve_sweep.right_arm(heading, frame)[toe], _world())
		var at := to_local(Vector2(ground.x, ground.y))
		var tip := at - Vector2(0.0, ground.z)
		draw_line(at, tip, Color("#80c3b4"), 1.0)
		draw_circle(at, 2.0, Color("#80c3b4"))
		draw_circle(tip, 2.0, Color("#f3c279"))


func _draw_wind() -> void:
	var floor := _world() * ART.socket(pose.head_ground)
	var area := space.sectors(floor, axis, BREATH_FX.HALF_ANGLE, 310.0)
	FX.clipped(self, assets.emitter("vortex"), inhale_age, Transform2D(axis.angle(), Vector2.ONE * 1.6, 0.0, floor), area)
	for i in 44:
		var offset := (fposmod(i * 0.618034, 1.0) - 0.5) * TAU
		var slide := fposmod(i * 0.754878 + inhale_age * (0.54 + 0.38 * inhale_age), 1.0)
		var upstream := Vector2.from_angle(offset) * lerpf(580.0, 18.0, slide)
		var at := floor + upstream
		if not room.combat._inside(at) or room._cover_blocks(mouth_world, at):
			continue
		var line := upstream.normalized() * lerpf(6.0, 26.0, slide)
		draw_line(to_local(at), to_local(at - line), Color(0.76, 0.64, 0.50, slide * 0.44), 1.3)


func _draw_ground() -> void:
	for trace in scuffs:
		draw_line(to_local(trace.from), to_local(trace.at), Color(0.12, 0.08, 0.06, (1.35 - trace.age) * 0.54), 5.0)
	breath.draw_floor(self, assets, room.stride.debug)
