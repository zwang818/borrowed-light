extends "res://scenes/player/xiaoyi_field_player.gd"
const SCATTER_AUDIO := preload("res://assets/audio/mechanicals/09_scatter_mechanism.wav")
const DIRECTIONAL_GUN := preload("res://scenes/weapons/directional_pulse/gun.gd")
const SPLIT_SCATTER := preload("res://scenes/weapons/scatter_split/shot.gd")
const TRACE := preload("res://scenes/weapons/laser_trace.gd")
const AIM_GUIDE := preload("res://scenes/weapons/aim_guide.gd")
const SCATTER_COOLDOWN := 0.75
var scatter_audio: AudioStreamPlayer
var aim_guide: AIM_GUIDE

## Approved scatter behavior; the level owns ability acquisition.
var scatter_burst_script: Script = preload("res://tests/manual/b_combat/scatter_burst_a.gd")

func equip_revised_weapons(arena: Node2D) -> void:
	if pulse_gun is DIRECTIONAL_GUN:
		return
	var gun: DIRECTIONAL_GUN = DIRECTIONAL_GUN.install(self, arena)
	gun.set_directional_enabled(true)
	SPLIT_SCATTER.prepare_art()
	scatter_burst_script = SPLIT_SCATTER
	aim_guide = AIM_GUIDE.new()
	aim_guide.name = "MuzzleAimGuide"
	add_child(aim_guide)
	gun.shot_fired.connect(func(_at: Vector2): aim_guide.suppress_for_shot())
	died.connect(_clear_revised_weapons)

func _input(event: InputEvent) -> void:
	if (pulse_gun is DIRECTIONAL_GUN and pulse_gun.directional_enabled and event.is_action_released(shoot_action)
			and controls_enabled and can_fire_pulse() and not has_protocol and not get_tree().paused):
		var aim := get_global_mouse_position()
		if event is InputEventMouseButton:
			aim = get_canvas_transform().affine_inverse() * event.position
		pulse_gun.release_charge(aim)

func _notification(what: int) -> void:
	super._notification(what)
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(pulse_gun) and pulse_gun is DIRECTIONAL_GUN:
		pulse_gun.cancel()

func _scatter_input_direction() -> Vector2:
	if scatter_burst_script == SPLIT_SCATTER:
		var muzzle: Vector2 = get_shot_origin(AttackMode.SCATTER).position
		return TRACE.direction_from_muzzle(muzzle, get_global_mouse_position(), mouse_facing)
	return super._scatter_input_direction()

func has_scatter_ammo() -> bool:
	return true

func fire_scatter(direction: Vector2) -> bool:
	if not scatter_unlocked or attack_mode != AttackMode.SCATTER or is_dead or not controls_enabled or has_protocol or scatter_remaining > 0.0 or direction.is_zero_approx():
		return false
	holster_remaining = HOLSTER_DELAY
	scatter_remaining = SCATTER_COOLDOWN
	if is_instance_valid(aim_guide):
		aim_guide.suppress_for_shot(true)
	var origin := get_shot_origin(AttackMode.SCATTER)
	var split := scatter_burst_script == SPLIT_SCATTER
	if origin.blocked and not split:
		return true
	var flash = scatter_burst_script.new()
	var holder := get_parent() as Node2D
	flash.player = self
	flash.position = holder.to_local(origin.position)
	flash.rotation = direction.angle() - holder.global_rotation
	holder.add_child(flash)
	if not origin.blocked:
		if scatter_audio == null:
			scatter_audio = AudioStreamPlayer.new()
			scatter_audio.name = "ScatterMechanismAudio"
			scatter_audio.stream = SCATTER_AUDIO
			scatter_audio.volume_db = -3.0
			add_child(scatter_audio)
		scatter_audio.play()
		if split and pulse_gun is DIRECTIONAL_GUN:
			var rig := get_node("Facing/XiaoyiCombatVisual")
			pulse_gun.effects.kick_arm(rig.arm_nodes[1].get_node("Art"))
	else:
		flash.resolve_shell(origin.position, origin.target, origin.get("normal", -direction))
	return true

func _clear_revised_weapons() -> void:
	if is_instance_valid(aim_guide):
		aim_guide.reset_hint()
	if pulse_gun is DIRECTIONAL_GUN:
		pulse_gun.clear_ordnance()
	for flash in get_tree().get_nodes_in_group("b_scatter_flashes"):
		if flash is SPLIT_SCATTER and flash.player == self:
			flash.discard()

func restore_player(location: Vector2, checkpoint_health: int, retained_weapons: Array) -> void:
	super.restore_player(location,checkpoint_health,retained_weapons)
	_clear_revised_weapons()
	if is_instance_valid(scatter_audio):
		scatter_audio.stop()
	for flash in get_tree().get_nodes_in_group("b_scatter_flashes"):
		flash.queue_free()
