extends "res://scenes/enemies/night_cleaner/night_cleaner.gd"
## Arena-only variant. The district light circuit still owns normal patrols.

const MAX_HEALTH := 5
const BURST_LIMIT := 3
const BREAK_SECONDS := 0.48

var health := 0
var reserve_attack: Callable
var exposed := false
var _effects
var _flash := 0.0
var _break_left := 0.0
var _pellets := {}
var _power_cut := false
@onready var _standing_z := z_index


func _ready() -> void:
	super._ready()
	set_physics_process(false)
	add_to_group(&"combat_enemies")


func deactivate() -> void:
	health = 0
	collision_layer = 0
	exposed = false
	_power_cut = false
	if is_node_ready():
		z_index = _standing_z
		_sprite.rotation = 0.0
	_flash = 0.0
	_break_left = 0.0
	_pellets.clear()
	_target = null
	reset_encounter()
	hide()


func power_down() -> void:
	# A killed cleaner keeps its own explosion. A live one folds in place,
	# with neither a hit reward nor a retreat back to the ventilation shaft.
	if health <= 0:
		return
	_power_cut = true
	health = 0
	collision_layer = 0
	exposed = false
	_target = null
	_audio.stop()
	_transition(WAITING)
	_sprite.show()
	_sprite.modulate.a = 1.0
	_sprite.frame = 12
	_sprite.position = Vector2.ZERO
	z_index = 2
	_effects.trigger(&"wrist_vent", $BurnAnchor.global_position, 0.63)


func settle(elapsed: float, delta: float) -> void:
	if not _power_cut:
		if _break_left > 0:
			advance(delta)
		return
	var collapse := smoothstep(0.06, 0.50, elapsed)
	var bounce := sin(smoothstep(0.47, 0.67, elapsed) * PI)
	var side := 1.0 if _sprite.flip_h else -1.0
	_sprite.frame = 12 + mini(3, floori(elapsed * 9.0))
	_sprite.rotation = side * (collapse * 0.56 - 0.09 * bounce)
	_sprite.position = Vector2(side * 4.0 * collapse, 7.0 * collapse - 4.0 * bounce).round()
	_sprite.self_modulate = Color("e3fbff").lerp(Color("636e8a"), smoothstep(0.0, 0.68, elapsed))


func release_from(player: Node2D, grate: Vector2, bounds: Rect2, effects: Node2D) -> void:
	_effects = effects
	activation_distance = bounds.size.length()
	configure(player, grate, bounds)
	health = MAX_HEALTH
	_orient_toward(player.global_position - grate)
	_transition(STALK)
	show()
	_play_sound(EMERGE_SOUND, -10.0)


func reveal() -> void:
	if exposed or health <= 0:
		return
	exposed = true
	collision_layer = 4
	_flash = 0.22
	_update_presentation()
	_effects.trigger(&"optic_charge", $BurnAnchor.global_position, 0.82)


func set_zone_lit(lit: bool) -> void:
	# The flash latches visibility. Later darkness cannot repair camouflage.
	if lit:
		reveal()


func advance(delta: float) -> void:
	if _break_left > 0.0:
		_break_left = maxf(0.0, _break_left - delta)
		if _break_left == 0.0:
			hide()
		queue_redraw()
		return
	if health <= 0 or not exposed:
		return
	_flash = maxf(0.0, _flash - delta)
	super._physics_process(delta)


func _begin_windup(target_position: Vector2) -> void:
	if reserve_attack.call():
		super._begin_windup(target_position)
	else:
		velocity = Vector2.ZERO
		_orient_toward(target_position - global_position)


func _update_presentation() -> void:
	super._update_presentation()
	if exposed and health > 0:
		_sprite.frame %= 16
		if _flash > 0:
			_sprite.self_modulate = Color(1.95, 1.75, 1.4)


func get_combat_state() -> Dictionary:
	return {"alive": exposed and health > 0}


func get_damage_receiver() -> Object:
	return self


func _targetable() -> bool:
	return exposed and health > 0 and is_instance_valid(_target) and not _target.is_dead and _target.controls_enabled


func take_directional_pulse_contact(amount: int, _shooter: Node2D, at: Vector2, _normal: Vector2) -> int:
	return _hit(mini(1, amount), at)


func allows_scatter_presplit() -> bool:
	return _targetable()


func receive_scatter_fragment(amount: int, burst_id: int, pellet_index: int, at: Vector2, _normal: Vector2) -> void:
	if not _targetable() or amount <= 0:
		return
	if not _pellets.has(burst_id):
		if _pellets.size() >= 8:
			_pellets.erase(_pellets.keys().front())
		_pellets[burst_id] = {}
	var batch: Dictionary = _pellets[burst_id]
	if batch.has(pellet_index) or batch.size() >= BURST_LIMIT:
		return
	batch[pellet_index] = true
	_hit(1, at)


func accepts_thermal_burn() -> bool:
	return _targetable()


func get_thermal_burn_anchor() -> Node2D:
	return $BurnAnchor


func apply_thermal_burn_damage(amount: int) -> void:
	_hit(amount, $BurnAnchor.global_position)


func _hit(amount: int, at: Vector2) -> int:
	if amount <= 0 or not _targetable():
		return 0
	var damage := mini(amount, health)
	health -= damage
	_flash = 0.09
	_effects.impact(at, true, health == 0)
	if health == 0:
		collision_layer = 0
		_audio.stop()
		_transition(WAITING)
		_break_left = BREAK_SECONDS
		_effects.trigger(&"wrist_vent", $BurnAnchor.global_position, 0.84)
		_effects.sound(&"burst", 1.4, -15.0)
	queue_redraw()
	return damage


func _draw() -> void:
	super._draw()
	if _break_left > 0.0:
		var t := 1.0 - _break_left / BREAK_SECONDS
		for i in 9:
			var offset := Vector2.from_angle(2.4 * i) * (36 + 7 * (i % 4)) * t
			offset.y += 70 * t * t - 42 * t - 28
			draw_rect(Rect2(offset.round(), Vector2(7, 5)), Color("a8c8db" if i % 3 else "ffbc65", 1.0 - t))
	elif health > 0 and exposed:
		draw_rect(Rect2(-31, -81, 62, 12), Color("0a101c"))
		for i in MAX_HEALTH:
			var ink := Color("ff7151") if health > i else Color("364154")
			draw_rect(Rect2(-29 + i * 12, -79, 10, 8), ink)
