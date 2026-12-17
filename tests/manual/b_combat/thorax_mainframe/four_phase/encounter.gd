extends Node2D
## Gameplay owns the clip cursor. No actor in the room follows a film timeline.

signal health_changed(remaining: int, maximum: int)
signal phase_changed(current: int)
signal form_changed(current: int)
signal part_progress_changed
signal stopped
signal weapon_contact(part: StringName, weapon: StringName, applied: int, at: Vector2)

enum Form { PALMS = 1, PULSE, MAINTENANCE, OVERLOAD }
enum Phase { STANDBY, INTRO, READY, WINDUP, LOCKED, STRIKE, RECOVERY, WRIST_LOCK,
	RETURNING, PALM_LOCK, TRANSITION, OPENING, EXPOSED, CLOSING, SHUTDOWN, STOPPED, PLAYER_DOWN, CAPTURE,
	FOCUS, UNLOCK, MAINTAIN, DOCK, FOCUS_MISSED }

const B := preload("balance.gd")
const DIRECTIVE := preload("directive.gd")
const GRIP := preload("grip/grip.gd")
const BELLOWS := preload("bellows/bellows.gd")
const SERVICE := preload("maintenance/service.gd")
const ATTACKS := preload("attacks.gd")
const PART := preload("hit_part.gd")
const CORE := preload("core_carriage.gd")
const FEEDBACK := preload("feedback.gd")
const MOTION := preload("motion.gd")
const RIG := preload("rig.gd")
const PINS := [&"pin0", &"pin1", &"pin2"]
const LATCHES := [&"latch0", &"latch1"]
const PALM_SEQUENCE := [&"slam", &"sweep", &"cage", &"clamp", &"hammer", &"hammer", &"hammer", &"bait"]
const PULSE_SEQUENCE := [&"search", &"blackout", &"snatch", &"fan", &"bands", &"heavy"]
const LAST_SEQUENCE := [&"rows", &"head_fan", &"eyes", &"cannon"]
const THREATS := {
	&"search":"死亡探照 · 地面灼烧", &"blackout":"光路封锁", &"snatch":"黑暗抓取",
	&"inhale":"巨肺吸气", &"exhale":"高压呼气", &"shock":"心脏震荡", &"steam":"管道爆裂",
	&"head_fan":"追踪扇形脉冲", &"slam": "重拍", &"sweep": "横扫", &"cage": "五指囚笼", &"clamp": "双掌夹击",
	&"hammer": "连续捶击", &"bait": "诱导左掌", &"fan": "五发扇形脉冲", &"bands": "双带清除",
	&"heavy": "重脉冲", &"columns": "两侧加压", &"rows": "逐排清除", &"eyes": "双眼射线", &"cannon": "头炮轰击",
}

var art := DIRECTIVE.new()
var grip := GRIP.new()
var bellows := BELLOWS.new()
var hand_side := -1
var release_age := -1.0
var grab_start := Vector2.ZERO
var grab_center := Vector2.ZERO
var service := SERVICE.new()
var fight_clock := 0.0
var max_health := B.CORE_HP
var health := B.CORE_HP
var pin_health: Array[int] = [B.PIN_HP, B.PIN_HP, B.PIN_HP]
# The arm artist still reads a bit mask. Keep only one source of truth for HP.
var pins: int:
	get:
		var mask := 0
		for i in pin_health.size():
			if pin_health[i] > 0:
				mask |= 1 << i
		return mask
var latches := 3
var palm_health := B.PALM_HP
var form := Form.PALMS
var phase := Phase.STANDBY
var encounter_id := 0
var form_id := 0
var attack_name: StringName
var target := Vector2.ZERO
var elapsed := 0.0
var duration := 0.0
var variant := 0
var cycle := 0
var room
var rig: RIG
var attacks: ATTACKS
var effects: FEEDBACK
var core: CORE
var parts: Dictionary[StringName, PART] = {}
var player
var motion := MOTION.new()
var _step := 0
var _hit := false
var _seat_armed := false
var _nearest_pad_distance := 0.0
var _heavy_deadline := 0.0
var _landing_checked := false
var _last_foot := Vector2.ZERO
var _bursts := {}
var _transition_pending := false
var _finished := false


func configure_room(host: Node2D) -> void:
	room = host
	add_to_group(&"combat_enemies")
	rig = RIG.new()
	rig.name = "Rig"
	add_child(rig)
	rig.setup(room.map.get_node("Art/CoreGate"))
	attacks = ATTACKS.new()
	attacks.name = "Attacks"
	add_child(attacks)
	attacks.setup(room.arena_bounds)
	core = CORE.new()
	core.name = "CoreCarriage"
	add_child(core)
	effects = FEEDBACK.new()
	effects.name = "Effects"
	add_child(effects)
	var holder := Node2D.new()
	holder.name = "HitParts"
	add_child(holder)
	for key in B.WEAK_RADII:
		_create_part(holder, key, B.WEAK_RADII[key])
	for key: StringName in [&"left_armor", &"right_armor", &"gate_armor"]:
		_create_part(holder, key, 65.0)
	_create_part(holder, &"gate_focus", B.FOCUS_RADIUS)
	motion.setup(self)
	add_child(grip)
	grip.setup(self)
	add_child(bellows)
	bellows.setup(self)
	add_child(art)
	art.setup(self)
	add_child(service)
	service.setup(self)
	for key in SERVICE.IDS:
		_create_part(holder, key, 53.0)


func _create_part(holder: Node2D, key: StringName, radius: float) -> void:
	var part := PART.new()
	part.configure(self, key, radius)
	holder.add_child(part)
	parts[key] = part


func start_encounter(actor: Node2D) -> bool:
	if phase != Phase.STANDBY or not is_instance_valid(actor) or actor.is_dead or not room.has_required_bridges():
		return false
	encounter_id += 1
	player = actor
	_last_foot = player.global_position
	target = _last_foot
	_clear_ordnance()
	room.show_original_gate(false)
	rig.show()
	effects.sound(&"power")
	if room.intro_seen:
		room.left_seat.finish_deployed()
		room.right_seat.finish_deployed()
		_ready_to_attack(1.30)
	else:
		player.controls_enabled = false
		_enter(Phase.INTRO, B.INTRO_LENGTH)
	return true


func reset_encounter() -> void:
	encounter_id += 1
	form_id += 1
	_clear_ordnance()
	if is_instance_valid(player):
		player.show()
	grip.reset()
	release_age = -1.0
	bellows.reset()
	art.reset()
	fight_clock = 0.0
	hand_side = -1
	service.reset()
	player = null
	health = max_health
	pin_health.fill(B.PIN_HP)
	latches = 3
	palm_health = B.PALM_HP
	form = Form.PALMS
	_step = 0
	cycle = 0
	variant = 0
	_finished = false
	_clear_attack()
	effects.reset()
	rig.hide()
	core.hide()
	core.set_operating(false)
	core.present(&"closed", 0.0)
	for part in parts.values():
		part.reset()
	motion.reset()
	_enter(Phase.STANDBY, 0.0)
	health_changed.emit(health, max_health)
	form_changed.emit(form)


func stop_for_player_death() -> void:
	if not _in_combat():
		return
	_clear_ordnance()
	_clear_attack()
	art.reset()
	if phase == Phase.CAPTURE:
		# Damage is settled at contact. The inert fingers can still open after death.
		release_age = GRIP.CRUSH_AT * GRIP.SECONDS
	else:
		grip.reset()
		effects.reset()
	bellows.reset()
	service.reset()
	_enter(Phase.PLAYER_DOWN, 0.0)


func _clear_ordnance() -> void:
	if is_instance_valid(player):
		player.reset_thermal_combat()
		player._clear_revised_weapons()


func _clear_attack() -> void:
	attacks.clear()
	attack_name = &""
	_seat_armed = false
	_landing_checked = false
	_transition_pending = false
	_hit = false
	_bursts.clear()
	room.left_seat.set_highlight(false)
	room.right_seat.set_highlight(false)


func _in_combat() -> bool:
	return phase not in [Phase.STANDBY, Phase.STOPPED, Phase.PLAYER_DOWN, Phase.SHUTDOWN]


func get_combat_state() -> Dictionary:
	return {"alive": _in_combat()}


func wrist_health() -> int:
	var remaining := 0
	for hp in pin_health:
		remaining += hp
	return remaining


func battle_health() -> Vector2i:
	# Sum only permanent damage. Repair locks can return, and the door
	# focus never costs HP. Deriving this also covers F1 practice starts.
	var left := health + palm_health + wrist_health()
	for i in LATCHES.size():
		left += (latches >> i) & 1
	return Vector2i(left, max_health + B.PALM_HP + PINS.size() * B.PIN_HP + LATCHES.size())


func accepts_thermal_burn() -> bool:
	return phase == Phase.EXPOSED and form == Form.OVERLOAD and health > 0


func weak_points() -> Array[Area2D]:
	var result: Array[Area2D] = []
	for key in parts:
		if _vulnerable(key):
			result.append(parts[key])
	return result


func _vulnerable(key: StringName) -> bool:
	if key == &"gate_focus":
		return form == Form.OVERLOAD and phase == Phase.FOCUS
	if key in SERVICE.IDS:
		return service.vulnerable(SERVICE.IDS.find(key))
	if phase == Phase.WRIST_LOCK:
		var pin := PINS.find(key)
		return pin >= 0 and pin_health[pin] > 0
	if phase == Phase.PALM_LOCK:
		var latch := LATCHES.find(key)
		if latch >= 0:
			return (latches & (1 << latch)) != 0
		return key == &"palm" and latches == 0 and palm_health > 0
	return key == &"core" and accepts_thermal_burn()


func _sync_parts() -> void:
	if phase in [Phase.STANDBY, Phase.INTRO, Phase.TRANSITION, Phase.CAPTURE, Phase.PLAYER_DOWN, Phase.SHUTDOWN, Phase.STOPPED]:
		for part in parts.values():
			part.aim_at(part.global_position, false, false)
		return
	for i in SERVICE.IDS.size():
		var relay: StringName = SERVICE.IDS[i]
		parts[relay].aim_at(service.sides[i].controller, form == Form.MAINTENANCE and phase == Phase.MAINTAIN
			and service.panel_present(i), _vulnerable(relay))
	var lit := _vulnerable(&"gate_focus")
	parts[&"gate_focus"].aim_at(core.global_position, lit, lit)
	for i in PINS.size():
		var key: StringName = PINS[i]
		parts[key].aim_at(rig.anchor(&"left_pin", i), _vulnerable(key), _vulnerable(key))
	for i in LATCHES.size():
		var key: StringName = LATCHES[i]
		parts[key].aim_at(rig.anchor(&"right_latch", i), _vulnerable(key), _vulnerable(key))
	parts[&"palm"].aim_at(rig.anchor(&"right_muzzle"), phase == Phase.PALM_LOCK, _vulnerable(&"palm"))
	parts[&"core"].aim_at(core.global_position, core.visible and not lit, accepts_thermal_burn())
	parts[&"gate_armor"].aim_at(room.core_marker.global_position, not core.visible and not lit, false)
	parts[&"left_armor"].aim_at(rig.anchor(&"left_palm"), phase != Phase.WRIST_LOCK and form < Form.MAINTENANCE, false)
	var right_center := rig.anchor(&"right_muzzle" if form >= Form.PULSE else &"right_palm")
	parts[&"right_armor"].aim_at(right_center, phase != Phase.PALM_LOCK and form < Form.MAINTENANCE, false)


func contact(key: StringName, amount: int, at: Vector2, weapon: StringName, burst_id := -1, pellet_index := -1) -> int:
	if amount <= 0 or not _in_combat() or not parts.has(key) or _transition_pending:
		return 0
	if key == &"gate_focus":
		# The first direct contact releases a lock. Disable it before notifying
		# any listeners, so other pellets in the same spread cannot retrigger it.
		if _vulnerable(key) and weapon in [&"pulse", &"scatter", &"thermal"]:
			_enter(Phase.UNLOCK, B.RELEASE_TIME)
			effects.impact(at, true)
			effects.sound(&"unlock", 1.35)
			room.request_shake(2.3, 0.10)
			weapon_contact.emit(key, weapon, 0, at)
		return 0
	var budget := amount
	var capped_spread := weapon == &"scatter" and (key in PINS or key in [&"core", &"palm"] or key in SERVICE.IDS)
	if weapon == &"scatter":
		# Freeze the face of the palm that was visible to this burst at first contact.
		if not _bursts.has(burst_id):
			if _bursts.size() >= B.SCATTER_MEMORY:
				_bursts.erase(_bursts.keys().front())
			_bursts[burst_id] = {"pellets": {}, "damage": 0, "sealed": latches != 0,
				"relay_open": [service.sides[0].state == "open", service.sides[1].state == "open"]}
		var burst: Dictionary = _bursts[burst_id]
		if burst.pellets.has(pellet_index):
			return 0
		burst.pellets[pellet_index] = true
		if capped_spread:
			budget = mini(amount, B.MAX_BURST - burst.damage)
		if key == &"palm" and burst.sealed:
			budget = 0
		if key in SERVICE.IDS:
			var index := SERVICE.IDS.find(key)
			if not burst.relay_open[index] and service.sides[index].state == "open":
				budget = 0
	var dealt := 0
	var relay := SERVICE.IDS.find(key)
	var temporary_lock: bool = relay >= 0 and service.sides[relay].state == "repair"
	var residual := weapon == &"burn" and key == &"core" and phase == Phase.CLOSING and form == Form.OVERLOAD
	if budget > 0 and (_vulnerable(key) or residual):
		dealt = _damage_part(key, budget)
		if capped_spread:
			_bursts[burst_id].damage += dealt
	# Extra pellets beyond the damage cap are silent. They must not turn
	# the hit flash blue again when a full burst lands on one weak point.
	if budget > 0 and (weapon != &"burn" or dealt > 0):
		_confirm_contact(key, weapon, at, dealt, relay, temporary_lock)
	weapon_contact.emit(key, weapon, dealt, at)
	if dealt > 0:
		_sync_parts()
		part_progress_changed.emit()
		if key == &"core" and health == 0:
			_shutdown()
	return dealt


func _confirm_contact(key: StringName, weapon: StringName, at: Vector2, dealt: int,
		relay: int, temporary_lock: bool) -> void:
	var accepted := dealt > 0
	var burn := weapon == &"burn"
	var heavy := weapon == &"scatter" or dealt > 1
	var lost_pin := key in PINS and pin_health[PINS.find(key)] == 0
	var broken := accepted and (lost_pin or key in LATCHES or _transition_pending or health == 0)
	if accepted and relay >= 0:
		var side := service.sides[relay]
		broken = side.state == "broken" or (temporary_lock and side.seal == 0)
		side.hit = 0.14
	parts[key].flash(accepted)
	if key == &"core":
		core.flash_hit(accepted)
	var direction: Vector2 = player.global_position.direction_to(at)
	effects.boss_strike(at, direction, dealt, broken, heavy, burn)
	if not accepted:
		return
	if broken:
		room.request_shake(3.6, 0.13)
	elif not burn:
		room.request_shake(2.1 if heavy else 1.0, 0.09)


func _damage_part(key: StringName, amount: int) -> int:
	if key in PINS:
		var index := PINS.find(key)
		var spent := mini(pin_health[index], amount)
		pin_health[index] -= spent
		_transition_pending = pins == 0
		return spent
	if key in LATCHES:
		latches &= ~(1 << LATCHES.find(key))
		if latches == 0:
			effects.sound(&"unlock")
		return 1
	if key == &"palm":
		var spent := mini(palm_health, amount)
		palm_health -= spent
		_transition_pending = palm_health == 0
		return spent
	if key in SERVICE.IDS:
		return service.contact(SERVICE.IDS.find(key), amount)
	var before := health
	health = maxi(0, health - amount)
	health_changed.emit(health, max_health)
	return before - health


func _enter(next: Phase, seconds: float) -> void:
	phase = next
	elapsed = 0.0
	duration = seconds
	if next != Phase.PLAYER_DOWN:
		motion.present()
	_sync_parts()
	phase_changed.emit(phase)


func _ready_to_attack(delay: float) -> void:
	player.controls_enabled = true
	attack_name = &""
	_enter(Phase.READY, delay)


func _physics_process(delta: float) -> void:
	if phase == Phase.PLAYER_DOWN and release_age >= 0:
		release_age += delta
		grip.present(minf(release_age/GRIP.SECONDS,1.0),hand_side,grab_center)
		if release_age>=GRIP.SECONDS:
			release_age=-1.0
			grip.reset()
	if room == null or phase in [Phase.STANDBY, Phase.STOPPED, Phase.PLAYER_DOWN]:
		return
	fight_clock += delta
	if phase != Phase.SHUTDOWN:
		if not is_instance_valid(player) or player.is_dead:
			stop_for_player_death()
			return
		if _transition_pending:
			_change_form(form + 1)
			return
	var before := elapsed
	elapsed = minf(duration, elapsed + delta)
	var done := elapsed + 0.00001 >= duration
	match phase:
		Phase.MAINTAIN:
			service.tick(delta)
			if phase == Phase.PLAYER_DOWN:
				return
		Phase.INTRO:
			_intro_events(before)
			if done:
				room.mark_intro_seen()
				_ready_to_attack(B.INTRO_COUNT_IN)
				return
		Phase.READY:
			if done:
				_next_attack()
				return
		Phase.WINDUP:
			target = _bounded(target.move_toward(player.global_position, delta * B.TRACK_SPEED))
			var armed := _seat_ready()
			if attack_name == &"heavy" and not armed:
				_extend_heavy_approach()
				done = elapsed + 0.00001 >= duration
			if done or (armed and elapsed >= float(B.TELL[attack_name])):
				_lock_attack()
				return
			_show_aim(false)
			_sync_parts()
			return
		Phase.LOCKED:
			attacks.warn(true, elapsed / duration)
			if done:
				_start_strike()
				return
		Phase.STRIKE:
			attacks.strike(before, elapsed, player.global_position)
			_strike_events(before)
			if attack_name in [&"inhale",&"exhale"]:
				var force := 93.0 if attack_name==&"inhale" else -119.0
				player.move_and_collide(player.global_position.direction_to(room.core_marker.global_position) * force * delta)
			if attack_name in [&"cage",&"snatch"] and before < B.CAPTURE_CUE and elapsed >= B.CAPTURE_CUE:
				if player.global_position.distance_to(target) <= B.CRUSH_RADIUS:
					_capture()
					return
			if not _hit and attacks.crosses(_last_foot, player.global_position):
				_hit = true
				player.apply_damage(B.skill_damage(attack_name))
				if phase == Phase.PLAYER_DOWN:
					return
			_last_foot = player.global_position
			if done:
				_finish_strike()
				return
		Phase.CAPTURE:
			var p := elapsed/duration
			grab_center = grab_start + Vector2.UP * (247.0*smoothstep(.16,.49,p)-15.0*smoothstep(.59,.65,p))
			if before/duration < GRIP.CRUSH_AT and p >= GRIP.CRUSH_AT:
				effects.impact(grab_center+Vector2.UP*34,true,true)
				effects.sound(&"burst",1.12)
				room.request_shake(9)
				motion.present()
				grip.present(GRIP.CRUSH_AT,hand_side,grab_center)
				player.invulnerability_remaining = 0.0
				player.apply_damage(player.health)
				return
		Phase.DOCK:
			if done:
				effects.sound(&"power", 1.22)
				_enter(Phase.FOCUS, B.FOCUS_TIME)
				return
		Phase.FOCUS:
			if done:
				effects.sound(&"lock", 0.86)
				_enter(Phase.FOCUS_MISSED, B.RELEASE_TIME)
				return
		Phase.FOCUS_MISSED:
			if done:
				_restart_volley()
				return
		Phase.UNLOCK:
			if done:
				_open_window()
				return
		Phase.RECOVERY:
			if done:
				_recovered()
				return
		Phase.WRIST_LOCK, Phase.PALM_LOCK:
			if done:
				_release_and_retry()
				return
		Phase.RETURNING:
			_return_events(before)
			if done:
				room.right_seat.capture_wrist()
				effects.sound(&"lock")
				_enter(Phase.PALM_LOCK, B.CLASP_WINDOW)
				return
		Phase.TRANSITION:
			_change_events(before)
			if done:
				if form == Form.MAINTENANCE:
					service.engage()
					_enter(Phase.MAINTAIN, INF)
				else:
					_ready_to_attack(0.76)
				return
		Phase.OPENING:
			if done:
				effects.trigger(&"wrist_vent", core.global_position + Vector2(65, -16))
				effects.sound(&"vent")
				_enter(Phase.EXPOSED, B.EXPOSURE)
				return
		Phase.EXPOSED:
			if done:
				_enter(Phase.CLOSING, core.clip_seconds(&"closing") + 0.26)
				return
		Phase.CLOSING:
			var latch := core.cue_seconds(&"closing", &"latch_catch")
			if before < latch and elapsed >= latch:
				effects.sound(&"lock")
			if done:
				_restart_volley()
				return
		Phase.SHUTDOWN:
			_shutdown_events(before)
			if done:
				_enter(Phase.STOPPED, 0.0)
				if not _finished:
					_finished = true
					stopped.emit()
				return
	motion.present()
	if phase == Phase.MAINTAIN:
		service.after_pose(delta)
	_sync_parts()


func _intro_events(before: float) -> void:
	for cue: float in [B.SMASH_LEFT, B.SMASH_RIGHT]:
		# Repeated 1/60 steps can put a frame just below 7.5 s.
		if before + 0.00001 < cue and elapsed + 0.00001 >= cue:
			var seat = room.left_seat if cue == B.SMASH_LEFT else room.right_seat
			seat.break_equipment()
			# The cabinet supplies its own fragments. Keep the timed hit and
			# camera impulse without the combat blast or its glowing ring.
			effects.sound(&"breach", 0.76 if cue == B.SMASH_LEFT else 1.24)
			room.request_shake(5.5)
	if before < 2.25 and elapsed >= 2.25:
		effects.sound(&"arm", 0.84)
	if before < B.LIGHT_SPLIT and elapsed >= B.LIGHT_SPLIT:
		room.show_intro_line("小一，最后这点光，借给你。", 3.10)
		effects.sound(&"power", 1.25)
	if elapsed >= B.LIGHT_SPLIT and before <= B.DEPLOY:
		effects.split_power(player.global_position, room.left_seat.global_position, room.right_seat.global_position,
			clampf((elapsed - B.LIGHT_SPLIT) / (B.DEPLOY - B.LIGHT_SPLIT), 0.0, 1.0))
	if before < B.DEPLOY and elapsed >= B.DEPLOY:
		room.left_seat.deploy()
		room.right_seat.deploy()
		effects.sound(&"unlock")
	if before < B.DEPLOY + 1.3 and elapsed >= B.DEPLOY + 1.3:
		effects.sound(&"lock")


func _next_attack() -> void:
	match form:
		Form.PALMS:
			attack_name = PALM_SEQUENCE[_step]
			variant = maxi(0, _step - 4) if attack_name == &"hammer" else 0
		Form.PULSE:
			attack_name = PULSE_SEQUENCE[_step]
			variant = _step
		Form.OVERLOAD:
			attack_name = LAST_SEQUENCE[_step]
			variant = 1
	_hit = false
	_landing_checked = false
	_seat_armed = false
	hand_side = -1 if player.global_position.x <= room.arena_bounds.get_center().x else 1
	if attack_name == &"bait":hand_side=-1
	if attack_name == &"snatch":hand_side=1
	target = _bounded(player.global_position)
	room.left_seat.set_highlight(attack_name == &"bait")
	room.right_seat.set_highlight(attack_name == &"heavy")
	var windup: float = B.TELL[attack_name]
	if attack_name == &"bait":
		windup = B.SEAT_SEEK
	elif attack_name == &"heavy":
		windup = B.HEAVY_SEEK
		_nearest_pad_distance = player.global_position.distance_to(room.right_seat.global_position)
		_heavy_deadline = windup + _nearest_pad_distance / maxf(1.0, player.move_speed)
	_enter(Phase.WINDUP, windup)
	_show_aim(false)
	if attack_name==&"snatch":
		effects.sound(&"vent",.64,-6)
		effects.sound(&"arm",.66,-10)
	effects.sound(&"warning", 0.78 if form == Form.PALMS else 1.15)


func _extend_heavy_approach() -> void:
	# Only a new closest approach counts. Strafing back and forth cannot keep
	# the cannon aiming forever. A player crossing the deck at walk speed can
	# still arrive and trigger the return on this shot.
	var distance: float = player.global_position.distance_to(room.right_seat.global_position)
	if distance <= _nearest_pad_distance - B.HEAVY_APPROACH_STEP:
		_nearest_pad_distance = distance
		duration = minf(_heavy_deadline, maxf(duration, elapsed + B.HEAVY_APPROACH_GRACE))


func _seat_ready() -> bool:
	if attack_name == &"bait":
		return room.left_seat.accepts(player.global_position, B.SEAT_PLAYER_RADIUS)
	if attack_name == &"heavy":
		return room.right_seat.accepts(player.global_position, B.SEAT_PLAYER_RADIUS)
	return false


func _show_aim(fixed: bool) -> void:
	motion.present()
	var start: Vector2 = rig.anchor(&"right_muzzle")
	var other := Vector2.ZERO
	if attack_name == &"eyes":
		start = rig.anchor(&"eye", 0)
		other = rig.anchor(&"eye", 1)
	elif attack_name in [&"cannon",&"head_fan",&"search"]:
		start = rig.anchor(&"head_muzzle") if attack_name!=&"search" else rig.anchor(&"lens")
	elif attack_name in [&"inhale",&"exhale",&"shock"]:
		start = room.core_marker.global_position
	attacks.prepare(attack_name, target, start, other, variant, hand_side)
	attacks.warn(fixed, 0.0 if fixed else minf(1.0, elapsed / duration))


func _lock_attack() -> void:
	if attack_name in [&"bait", &"heavy"]:
		_seat_armed = _seat_ready()
		target = _bounded(player.global_position)
	# The pulse also travels for at least 0.32 s after the lock. Its shortest
	# combined dodge window is 0.86 s, even immediately under the muzzle.
	var hold: float = B.HEAVY_SEAT_LOCK if attack_name == &"heavy" else B.LOCK[attack_name]
	_enter(Phase.LOCKED, hold)
	_show_aim(true)
	if attack_name == &"heavy":
		motion.return_origin = attacks.source
	if attack_name in [&"fan", &"heavy", &"eyes", &"cannon", &"head_fan", &"search"]:
		effects.trigger(&"optic_charge", attacks.source)
		if attack_name == &"eyes":
			effects.trigger(&"optic_charge", attacks.second_source)
	effects.sound(&"lock", 1.12)
	effects.windup(attack_name, hold)


func _start_strike() -> void:
	_last_foot = player.global_position
	_enter(Phase.STRIKE, attacks.length)
	attacks.strike(0.0, 0.0)
	match attack_name:
		&"slam", &"hammer", &"bait": _heavy_impact(target)
		&"cannon":
			_heavy_impact(target)
			effects.sound(&"cannon")
		&"inhale",&"exhale",&"steam": effects.sound(&"vent",.85,-6)
		&"sweep": effects.sound(&"sweep")
		&"clamp": effects.sound(&"clamp")
		&"snatch", &"cage": effects.sound(&"arm")
		&"eyes", &"search": effects.sound(&"beam")
		&"blackout", &"columns", &"rows", &"bands": effects.sound(&"discharge", 1.0, -16)
		&"fan", &"heavy", &"head_fan":
			effects.sound(&"pulse" if attack_name == &"heavy" else &"fan")
			if attack_name in [&"fan", &"heavy"]:
				effects.trigger(&"short_pulse", attacks.source, 1.05, attacks.source.direction_to(target).angle())
		_: effects.sound(&"arm", 0.84)


func _strike_events(before: float) -> void:
	if attack_name == &"head_fan" and not _landing_checked and not attacks.active_regions().is_empty():
		# One pass for the whole volley as it reaches the deck.
		_landing_checked = true
		effects.sound(&"flyby")
	elif attack_name == &"heavy" and attacks.landed and not _landing_checked:
		_landing_checked = true
		_heavy_impact(target)
	elif attack_name in [&"cage",&"snatch"]:
		for i in attacks.finger_points.size():
			var cue := i * B.FINGER_INTERVAL
			if (before < cue or (before == 0.0 and i == 0)) and elapsed >= cue:
				effects.trigger(&"palm_contact", attacks.finger_points[i], 0.75)
				effects.sound(&"servo", 0.90 + 0.05 * i, -17)
	elif attack_name in [&"columns", &"rows", &"bands"]:
		for slice in attacks.slices:
			if before < slice.start and elapsed >= slice.start:
				effects.sound(&"vent", 1.4, -19.0)
				break


func palm_weight() -> float:
	if attack_name == &"hammer":
		return B.HAMMER_WEIGHT[clampi(variant, 0, 2)]
	return 1.14 if attack_name == &"bait" else 1.0


func _heavy_impact(at: Vector2) -> void:
	if form == Form.PALMS and attack_name in B.PALM_DROPS:
		# The palm pass draws the contact on the deck. Keep the score's impact cue.
		var weight := palm_weight()
		effects.sound(&"impact", 0.84 / weight, -9.0)
		effects.sound(&"steel", 0.74 / weight, -21.0)
		room.request_shake(9.4 * weight, 0.26, Vector2(0.38, 1.0))
		return
	effects.trigger(&"palm_contact", at, 2.35)
	effects.impact(at, true, true)
	room.request_shake(5.5)


func _finish_strike() -> void:
	# Store the actual landing before clearing the live collision plan.
	var caught := catches_left_palm()
	var reflected: bool = _seat_armed and attack_name == &"heavy" and attacks.landed and room.right_seat.accepts(target, B.SEAT_IMPACT_RADIUS)
	if attack_name == &"fan":
		effects.trigger(&"wrist_vent", rig.anchor(&"right_wrist"), 1.7)
		effects.sound(&"vent", 1.17, -17.0)
	attacks.clear()
	if caught:
		room.left_seat.capture_wrist()
		room.left_seat.set_highlight(false)
		effects.sound(&"lock")
		_enter(Phase.WRIST_LOCK, B.PIN_WINDOW)
	elif reflected:
		room.right_seat.set_highlight(false)
		room.right_seat.show_return(motion.return_origin, motion.return_travel(), target)
		effects.sound(&"power", 1.35)
		_enter(Phase.RETURNING, motion.return_duration())
	else:
		_enter(Phase.RECOVERY, B.RECOVERY)


func catches_left_palm() -> bool:
	return _seat_armed and attack_name == &"bait" and room.left_seat.accepts(target, B.SEAT_IMPACT_RADIUS)


func _recovered() -> void:
	if form == Form.PALMS:
		if attack_name == &"bait":
			_retry_lure()
		else:
			_step += 1
			_next_attack()
	elif form == Form.PULSE:
		if attack_name == &"heavy":
			_retry_lure()
		else:
			_step += 1
			_next_attack()
	else:
		_step += 1
		if _step >= LAST_SEQUENCE.size():
			attack_name = &""
			effects.sound(&"arm", 1.12)
			_enter(Phase.DOCK, B.DOCK_TIME)
		else:
			_next_attack()


func _release_and_retry() -> void:
	if phase == Phase.WRIST_LOCK:
		room.left_seat.release_wrist()
	else:
		room.right_seat.release_wrist()
	effects.sound(&"vent")
	_enter(Phase.RECOVERY, 0.74)


func _retry_lure() -> void:
	cycle += 1
	_step = 5 if form == Form.PALMS else 2
	_ready_to_attack(0.4)


func _return_events(before: float) -> void:
	var contact_time := motion.return_travel()
	if before < contact_time and elapsed >= contact_time:
		effects.trigger(&"optic_charge", motion.return_origin, 2.4)
		effects.impact(motion.return_origin, true, true)
	if before < duration - 0.19 and elapsed >= duration - 0.19:
		_heavy_impact(room.right_seat.global_position)


func _change_form(next: int) -> void:
	_clear_attack()
	form_id += 1
	form = next as Form
	_step = 0
	cycle = 0
	variant = 0
	_clear_ordnance()
	effects.reset(true)
	# The first arm and destruction cues precede the transition signal.
	# Leave space for the spoken line from the very first audio buffer.
	effects.under_voice = form in [Form.MAINTENANCE, Form.OVERLOAD]
	effects.sound(&"arm", 0.72)
	if form == Form.MAINTENANCE:
		service.begin()
	elif form == Form.OVERLOAD:
		target = player.global_position
		player.controls_enabled = false
		player.velocity = Vector2.ZERO
		service.shutdown()
		core.set_operating(false)
		core.present(&"closed", 0.0)
		core.hide()
		room.show_intro_line("左臂离线。右臂离线。", 1.62)
	_enter(Phase.TRANSITION, B.TRANSITIONS[form])
	form_changed.emit(form)


func _change_events(before: float) -> void:
	if form == Form.MAINTENANCE:
		service.transition(before, elapsed)
	elif form == Form.OVERLOAD:
		service.collapse(elapsed - before)
		for i in 2:
			var landing := 1.04 if i == 0 else 1.20
			if before < landing and elapsed >= landing:
				if i == 0:
					room.left_seat.capture_wrist()
				if service.sides[i].lift > 0.05:
					effects.sound(&"impact", 0.70 + 0.11 * i, -8.5)
					room.request_shake(5.2, 0.18)
		if before < 1.72 and elapsed >= 1.72:
			room.show_intro_line("紧急维护失败。", 1.20)
		if before < 2.68 and elapsed >= 2.68:
			effects.sound(&"arm", 1.24)
		if before < 3.06 and elapsed >= 3.06:
			room.show_intro_line("核心隔离协议仍在执行。启动最终清除。", 1.78)
			effects.sound(&"power", 0.78, -17.0)
		if before < 3.8 and elapsed >= 3.8:
			effects.sound(&"vent", 0.92)
		if before < B.CARRIAGE_LOCK and elapsed >= B.CARRIAGE_LOCK:
			core.set_operating(true)
			effects.sound(&"lock", 0.80, -9.0)
			room.request_shake(3.8, 0.14)
			part_progress_changed.emit()
	elif form == Form.PULSE and before < 1.13 and elapsed >= 1.13:
		effects.sound(&"unlock")


func _shutdown() -> void:
	_clear_attack()
	_clear_ordnance()
	effects.reset(true)
	effects.impact(core.global_position, true, true)
	effects.sound(&"burst")
	room.request_shake(9.0, 0.45)
	_enter(Phase.SHUTDOWN, B.SHUTDOWN_LENGTH)


func _shutdown_events(before: float) -> void:
	for t in [0.62, 1.25]:
		if before < t and elapsed >= t:
			var right: bool = t > 1.0
			var point := rig.anchor(&"right_shoulder" if right else &"left_shoulder")
			effects.impact(point, true, true)
			effects.trigger(&"wrist_vent", point, 2.8)
			effects.sound(&"burst", 1.02 if right else 0.85)
			room.request_shake(6.0, 0.30)
	if before < 3.65 and elapsed >= 3.65:
		effects.sound(&"power")
	if before < 4.48 and elapsed >= 4.48:
		effects.sound(&"unlock", 0.72)


func _bounded(raw: Vector2) -> Vector2:
	var mid: float = room.arena_bounds.get_center().x
	if attack_name == &"clamp":
		return Vector2(mid,raw.y)
	if attack_name in [&"slam",&"hammer",&"sweep",&"bait",&"snatch",&"cage"]:
		raw.x = minf(mid, raw.x) if hand_side < 0 else maxf(mid, raw.x)
	return raw


func _capture() -> void:
	grab_start = player.global_position
	grab_center = grab_start
	_clear_ordnance()
	attacks.clear()
	player.controls_enabled = false
	player.velocity = Vector2.ZERO
	player.hide()
	effects.sound(&"clamp",0.90,-8.0)
	room.request_shake(4.0)
	_enter(Phase.CAPTURE,GRIP.SECONDS)


func gate_focus_position() -> Vector2:
	# Front lip of the sealed door, on the playable side of its blocker.
	return room.map.get_node("Markers/CoreDoor").global_position + Vector2.DOWN * 18.0


func _restart_volley() -> void:
	cycle += 1
	_step = 0
	_ready_to_attack(0.40)


func _open_window() -> void:
	effects.sound(&"unlock")
	_enter(Phase.OPENING,core.cue_seconds(&"opening",&"core_exposed"))


func hud_status() -> Dictionary:
	if form == Form.MAINTENANCE:
		return service.hud()
	var title: String = ["", "Ⅰ  双掌镇压", "Ⅱ  黑暗逮捕", "Ⅲ  紧急维护协议", "Ⅳ  最后的维护指令"][form]
	var status := "核心耐久  %d / %d" % [health, max_health]
	var fraction := float(health) / max_health
	if form == Form.PALMS:
		var capacity := PINS.size() * B.PIN_HP
		var hp := wrist_health()
		status = "腕销已拆  %d / %d    耐久  %d / %d" % [pin_health.count(0), PINS.size(), hp, capacity]
		fraction = 1.0 - float(hp) / capacity
	elif form == Form.PULSE:
		var removed := 2 - (latches & 1) - ((latches >> 1) & 1)
		status = "卡扣  %d / 2    掌心耐久  %d / %d" % [removed, palm_health, B.PALM_HP]
		fraction = float(removed + B.PALM_HP - palm_health) / (B.PALM_HP + 2)
	elif form == Form.OVERLOAD:
		if phase == Phase.TRANSITION and elapsed < B.CARRIAGE_LOCK:
			return {"form": title, "objective": "主控舱接管中", "parts": "", "progress": 0.0, "threat": ""}
		status = "主控铜芯  %d / %d" % [health,B.OVERLOAD_AT]
		if phase not in [Phase.EXPOSED, Phase.OPENING, Phase.SHUTDOWN, Phase.STOPPED]:
			status += "  ·  封闭"
		fraction = float(health)/B.OVERLOAD_AT
	var threat := ""
	if phase in [Phase.WINDUP, Phase.LOCKED, Phase.STRIKE]:
		threat = THREATS.get(attack_name, "")
		if attack_name in [&"hammer",&"slam",&"sweep",&"cage"]:
			threat = ("左掌 · " if hand_side < 0 else "右掌 · ") + threat
		if phase == Phase.LOCKED and attack_name != &"head_fan":
			threat += " · 已锁定"
	return {"form": title, "parts": status, "objective": _objective(), "progress": fraction, "threat": threat}


func _objective() -> String:
	match phase:
		Phase.INTRO: return "门环供能 · 总机正在组装" if elapsed < B.INTRO_ASSEMBLY else "等待检修座升起"
		Phase.WRIST_LOCK: return "击碎三枚腕销，裂开的再补一击"
		Phase.RETURNING: return "能量回流 · 准备反击"
		Phase.PALM_LOCK: return "击穿掌心发射器" if latches == 0 else "拆掉右掌两侧的卡扣"
		Phase.CAPTURE:return "五指合拢 · 机体被捕获"
		Phase.DOCK: return "留意核心门中央的焦点"
		Phase.FOCUS: return "击中门上金色焦点，解锁芯盖"
		Phase.FOCUS_MISSED: return "焦点熄灭 · 准备躲避下一轮"
		Phase.UNLOCK, Phase.OPENING: return "焦点已解锁 · 等待开盖"
		Phase.EXPOSED: return "攻击露出的铜芯"
		Phase.CLOSING: return "芯盖闭合 · 撤离危险区"
		Phase.SHUTDOWN: return "总机停机 · 等待闸门开启"
		Phase.STOPPED: return "走进中央核心通道"
		Phase.TRANSITION: return "断电 · 留意探照光束" if form == Form.PULSE else "装甲脱落 · 最终清除"
	if phase == Phase.WINDUP:
		if attack_name == &"bait": return "把左掌引到金环"
		if attack_name == &"heavy": return "站入右座，诱导重脉冲"
	if phase == Phase.LOCKED and attack_name in [&"bait", &"heavy"]:
		return "落点已锁定 · 离开金环"
	if attack_name == &"search": return "横移躲光束 · 避开余火"
	if attack_name == &"blackout":return "穿过亮带间隙 · 向右移"
	if attack_name == &"snatch":return "指影合拢前逃离掌心"
	if attack_name == &"inhale":return "逆吸力移动 · 远离进气口"
	if attack_name == &"exhale":return "逆风回身 · 远离边沿"
	if attack_name == &"shock":return "沿冲击波缺口移动"
	if attack_name == &"steam":return "躲到升起的甲板后方"
	if attack_name == &"head_fan":return "红线追踪，转金后横移"
	if attack_name == &"rows": return "待近门红格熄灭，再靠近铜芯"
	if attack_name == &"columns": return "进入两侧红格之间的空道"
	if attack_name == &"eyes": return "等双线锁定后横移"
	if attack_name == &"cannon": return "避开重新锁定的爆区"
	if attack_name == &"fan": return "从五道弹道之间穿过"
	if attack_name in [&"sweep", &"clamp"]: return "沿甲板上下躲开掌扫"
	if attack_name == &"cage": return "从指尖之间的缺口撤出"
	if form == Form.PULSE: return "等右座亮起，准备引导回流"
	if form == Form.PALMS: return "躲开掌影，等待左座发光"
	return "避开清除区，等芯盖打开"
