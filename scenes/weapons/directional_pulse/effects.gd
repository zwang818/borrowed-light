extends Node2D

const FLIGHT := preload("res://bracket_pulse_fx/wave.gd")
const BURST := preload("res://bracket_pulse_fx/burst.gd")
const SHELL := preload("res://assets/audio/mechanicals/02_shell_hit.wav")
const CHARGE_LATCH := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const CHARGE_FLASH_SECONDS := 0.10
const RECOIL_SECONDS := 0.105

var rocks: Array[Dictionary] = []
var remnants: Node2D
var impact_voice: AudioStreamPlayer2D
var charge_voice: AudioStreamPlayer2D
var charge_ratio := -1.0
var charge_at := Vector2.ZERO
var charge_axis := Vector2.RIGHT
var charge_flash_left := 0.0
var barrel: Sprite2D
var resting_offset := Vector2.ZERO
var recoil_time := 0.0


func _ready() -> void:
	z_index = 8
	remnants = Node2D.new()
	remnants.name = "PulseRemnants"
	add_child(remnants)
	impact_voice = AudioStreamPlayer2D.new()
	impact_voice.stream = SHELL
	add_child(impact_voice)
	charge_voice = AudioStreamPlayer2D.new()
	charge_voice.stream = CHARGE_LATCH
	charge_voice.volume_db = -22.0
	charge_voice.pitch_scale = 1.65
	add_child(charge_voice)


func set_charge(at: Vector2, ratio: float, axis: Vector2) -> void:
	charge_at = at
	charge_ratio = ratio
	charge_axis = axis
	queue_redraw()


func flash_charge_ready() -> void:
	charge_flash_left = CHARGE_FLASH_SECONDS
	charge_voice.global_position = charge_at
	charge_voice.play()
	queue_redraw()


func end_charge() -> void:
	charge_ratio = -1.0
	charge_flash_left = 0.0
	queue_redraw()


func launch_visual(at: Vector2, axis: Vector2) -> FLIGHT:
	var flight := FLIGHT.new()
	flight.transform = Transform2D(axis.angle(), remnants.to_local(at))
	remnants.add_child(flight)
	return flight


func muzzle_flash(at: Vector2, axis: Vector2) -> BURST:
	return spawn_burst(BURST.Kind.MUZZLE, at, axis)


func spawn_burst(kind: BURST.Kind, at: Vector2, axis: Vector2, heavy := false) -> BURST:
	var burst := BURST.new()
	burst.kind = kind
	burst.heavy = heavy
	burst.transform = Transform2D(axis.angle(), remnants.to_local(at))
	remnants.add_child(burst)
	return burst


func kick_arm(sprite: Sprite2D) -> void:
	if is_instance_valid(barrel):
		barrel.offset = resting_offset
	barrel = sprite
	resting_offset = barrel.offset
	recoil_time = RECOIL_SECONDS
	update_recoil()


func update_recoil() -> void:
	if not is_instance_valid(barrel):
		return
	var travel := 5.0 * pow(recoil_time / RECOIL_SECONDS, 2.4)
	barrel.offset = resting_offset - Vector2(travel / maxf(absf(barrel.scale.x), 0.01), 0.0)
	if recoil_time <= 0.0:
		barrel = null


func contact(kind: StringName, at: Vector2, normal: Vector2, axis: Vector2, actor: Node2D,
		dealt: int, heavy: bool) -> void:
	if kind == &"wall":
		spawn_burst(BURST.Kind.WALL, at, normal if not normal.is_zero_approx() else -axis)
		return
	if kind != &"hit":
		return
	spawn_burst(BURST.Kind.ACTOR, at, axis, heavy and dealt > 0)
	if dealt <= 0:
		return
	impact_voice.global_position = at
	impact_voice.pitch_scale = 0.73 if heavy else 1.40
	impact_voice.volume_db = -11.0 if heavy else -17.0
	impact_voice.play()
	if not heavy:
		return
	var shell := actor.get_node_or_null("CleanerVisual") as Node2D
	if not is_instance_valid(shell):
		return
	for index in range(rocks.size() - 1, -1, -1):
		if rocks[index].shell == shell:
			pose_shell(rocks[index], 0.0)
			rocks.remove_at(index)
	var rock := {"shell": shell, "skew": shell.skew, "position": shell.position,
		"lean": axis.x * 0.17, "push": axis * 2.0, "age": 0.0, "hold": BURST.HIT_STOP}
	rocks.append(rock)
	pose_shell(rock, 1.0)


func _physics_process(delta: float) -> void:
	if charge_flash_left > 0.0:
		charge_flash_left = maxf(0.0, charge_flash_left - delta)
		queue_redraw()
	if recoil_time > 0.0:
		recoil_time = maxf(0.0, recoil_time - delta)
		update_recoil()
	for index in range(rocks.size() - 1, -1, -1):
		var rock := rocks[index]
		if not is_instance_valid(rock.shell):
			rocks.remove_at(index)
			continue
		rock.age += maxf(0.0, delta - rock.hold)
		rock.hold = maxf(rock.hold - delta, 0.0)
		pose_shell(rock, 1.0 - smoothstep(0.0, 0.13, rock.age))
		if rock.age >= 0.13:
			rocks.remove_at(index)


func pose_shell(rock: Dictionary, strength: float) -> void:
	var shell: Node2D = rock.shell
	shell.skew = rock.skew + rock.lean * strength
	shell.position = rock.position + rock.push * strength


func clear() -> void:
	end_charge()
	for effect in remnants.get_children():
		remnants.remove_child(effect)
		effect.queue_free()
	for rock in rocks:
		if is_instance_valid(rock.shell):
			pose_shell(rock, 0.0)
	rocks.clear()
	recoil_time = 0.0
	update_recoil()
	impact_voice.stop()
	charge_voice.stop()


func _draw() -> void:
	if charge_ratio < 0.0:
		return
	var at := to_local(charge_at).round()
	var ring := 10.0 - 7.5 * smoothstep(0.13, 1.0, charge_ratio)
	for i in range(4):
		var angle := i * TAU / 4.0 + charge_ratio * 6.4
		var point := (at + Vector2.from_angle(angle) * ring).round()
		draw_rect(Rect2(point, Vector2(2, 2)), Color("#d98742"))
	draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), Color("#b75f35"))
	draw_rect(Rect2(at - Vector2.ONE, Vector2(2, 2)), Color("#fff0ab"))
	if charge_flash_left <= 0.0:
		return
	var alpha := charge_flash_left / CHARGE_FLASH_SECONDS
	var turn := charge_axis.angle() - global_rotation
	for side: float in [-1.0, 1.0]:
		var bracket := PackedVector2Array()
		for point: Vector2 in [Vector2(-8, 6 * side), Vector2(1, 6 * side), Vector2(7, 3 * side)]:
			bracket.append((at + point.rotated(turn)).round())
		draw_polyline(bracket, Color(0.20, 0.68, 0.89, alpha), 3.0)
		draw_polyline(bracket, Color(0.89, 1.0, 1.0, alpha), 1.0)
