extends Node2D
## One-shots are children of the work site, never children of the moving hook.
const SPARK := preload("res://addons/pixelfx_particles/fx/impacts/hit-spark.tscn")
const MOTOR := preload("res://assets/audio/mechanicals/04_compressor_spinup.wav")
const AUDIO := {
	"gantry_boot":preload("res://assets/audio/mechanicals/06_terminal_power.wav"),
	"claw_grab":preload("res://assets/audio/mechanicals/02_gripper_extend.wav"),
	"lock":preload("res://assets/audio/mechanicals/01_connector_seat.wav"),
	"miss":preload("res://assets/audio/mechanicals/scatter_dry_fire.wav"),
	"overload_fail":preload("res://assets/audio/mechanicals/disconnect_steel_strain.wav"),
	"steam":preload("res://assets/audio/mechanicals/07_duct_slide.wav"),
	"impact":preload("res://assets/audio/mechanicals/02_shell_hit.wav"),
	"lift":preload("res://assets/audio/mechanicals/disconnect_strut.wav"),
	"pressure_on":preload("res://assets/audio/mechanicals/03_bulkhead_unlock.wav"),
	"power_on":preload("res://assets/audio/mechanicals/03_welder_pulse.wav"),
	"wrong_way":preload("res://assets/audio/mechanicals/01_servo_warning.wav"),
	"switch_row":preload("res://assets/audio/mechanicals/07_duct_slide.wav"),
	"swivel_rotate":preload("res://assets/audio/mechanicals/09_scatter_mechanism.wav"),
	"heavy_mode_transform":preload("res://assets/audio/mechanicals/disconnect_chassis.wav"),
	"heavy_on":preload("res://assets/audio/mechanicals/10_arm_assembly_complete.wav"),
	"heavy_off":preload("res://assets/audio/mechanicals/disconnect_steel_release.wav"),
	"blocked":preload("res://assets/audio/mechanicals/08_duct_latch.wav"),
	"landed":preload("res://assets/audio/spine_hauler_second/entry/scrap_heavy.wav")
}
var motor := AudioStreamPlayer.new()
var _plumes: Array[Dictionary] = []
var _kick := 0.0
var _shake := Vector2.ZERO
var _camera: Camera2D
var _choke := 0.0


func _ready() -> void:
	z_index = 20
	add_child(motor)
	motor.stream = MOTOR
	motor.volume_db = -20
	motor.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"


func set_suspended(suspended: bool) -> void:
	# The work site normally inherits ALWAYS because exploration is paused.
	# Freeze the shader clocks and sound cursors together with the hoist.
	process_mode = Node.PROCESS_MODE_DISABLED if suspended else Node.PROCESS_MODE_INHERIT
	for effect in get_children():
		if effect is AudioStreamPlayer:
			effect.stream_paused = suspended
		elif effect is PfxEffect:
			effect.speed = 0.0 if suspended else 1.0


func clear() -> void:
	set_suspended(false)
	_choke = 0
	motor.stop()
	_plumes.clear()
	_kick = 0.0
	_stabilize()
	for v in get_children():
		if v != motor: v.queue_free()
	queue_redraw()


func _stabilize() -> void:
	if is_instance_valid(_camera):
		_camera.offset -= _shake
	_shake = Vector2.ZERO


func _exit_tree() -> void:
	_stabilize()


func drive(m) -> void:
	var speed := clampf(maxf(absf(m.vx)/145.0,absf(m.vz)/110.0),0.0,1.0)
	if m.action in ["auto_lower","auto_raise","heavy_lift","load_lift","overload_fail","heavy_mode_transform","switch_row"]:
		speed = maxf(speed,0.35)
	if speed < 0.02:
		motor.stop()
		return
	var mass: float = m.MASS.get(m.held,0.0)
	motor.pitch_scale = 0.82 + speed * 0.42 - mass * 0.06
	motor.volume_db = -24 + 8 * speed + mass - (10 if _choke > 0 else 0)
	if not motor.playing: motor.play()


func sound(event: String, pitch := 1.0, volume := -9.0) -> void:
	if not AUDIO.has(event): return
	var player := AudioStreamPlayer.new()
	player.bus = motor.bus
	player.stream = AUDIO[event]
	player.pitch_scale = pitch
	player.volume_db = volume
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()


func spark(at: Vector2, blue := false) -> void:
	var fx := SPARK.instantiate()
	fx.show_actor = false
	fx.position = at
	fx.scale = Vector2.ONE * (0.78 if blue else 0.53)
	if blue: fx.modulate = Color(0.3,1.8,2.3)
	fx.finished.connect(fx.queue_free)
	add_child(fx)


func plume(p: Vector2, count: int, steam := false, metal := false) -> void:
	for i in count:
		var velocity := Vector2(randf_range(-54,54),randf_range(-55,-12))
		if steam: velocity = velocity * Vector2(0.42,1.7)
		var tone := Color("b6cdd8") if steam else Color("b69a7c")
		_plumes.append({"p":p,"v":velocity,"t":randf_range(0.32,0.72),
			"color":Color("ffad50") if metal else tone,"metal":metal,"size":randf_range(1,4)})


func play_event(event: String,m) -> void:
	var h: Vector3 = m.hook()
	var mark := Vector2(h.x,h.y-h.z)
	var hit := Vector2(m.contact.x,m.contact.y-m.contact.z)
	if hit.is_zero_approx(): hit = mark
	var heavy: bool = m.held == "C" or m.action == "heavy_land"
	sound(event,0.76 if heavy else 1.0,-5.0 if heavy else -10.0)
	match event:
		"blocked","miss":
			spark(hit)
			_choke = 0.28
		"lock","lift":
			plume(mark,8,false,true)
			if event == "lock":
				for side in [-1,1]: spark(mark+Vector2(10*side,0))
			else: plume(Vector2(h.x,h.y),28 if heavy else 10)
		"impact","landed":
			_kick = 0.19 if heavy or event == "impact" else 0.055
			for sign_x in [-1,1]:
				plume(Vector2(h.x+sign_x*(50 if heavy else 22),h.y+10),24 if heavy else 9)
		"steam": plume(Vector2(m.x+34,288+(m.y-481)*0.30),28,true)
		"wrong_way","power_on":
			for sign_x in [-1,1]:
				spark(m.PADS.socket+Vector2(41*sign_x,-13),event == "power_on")
		"heavy_on":
			for side in [-1,1]: spark(Vector2(m.x+side*48,300),true)
			_kick = 0.12


func _physics_process(dt: float) -> void:
	_choke -= dt
	if _kick>0 or not _shake.is_zero_approx():
		_stabilize()
		_kick -= dt
		_camera = get_viewport().get_camera_2d()
		if _kick > 0 and _camera:
			_shake = Vector2(randf_range(-1,1),randf_range(-1,1))*_kick*16
			_camera.offset += _shake
	if _plumes.is_empty(): return
	for i in range(_plumes.size()-1,-1,-1):
		var part := _plumes[i]
		part.t -= dt
		part.p += part.v * dt
		part.v.y += (230 if part.metal else 25) * dt
		if part.t <= 0: _plumes.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for p in _plumes:
		var c: Color = p.color
		c.a = minf(1.0,p.t * (3.0 if p.metal else 0.82))
		draw_rect(Rect2(p.p.round(),Vector2(2,2) if p.metal else Vector2(2.6,1.7)*p.size),c)
