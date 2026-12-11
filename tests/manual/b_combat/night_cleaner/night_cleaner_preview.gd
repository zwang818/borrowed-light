extends "res://tests/manual/a_map/thorax_preview.gd"
## F6 entry using the production map and temporary, independent lighting timers.

const NIGHT_CLEANER := preload("res://scenes/enemies/night_cleaner/night_cleaner.tscn")
const LIGHT_CLOCK := preload("res://tests/manual/b_combat/night_cleaner/timed_lighting.gd")
const INPUT_BINDINGS := preload("res://scenes/gameplay/input_bindings.gd")
const LIGHT_WARNING := preload("res://tests/manual/b_combat/audio/sentry_warning.wav")
const CONTACT_SPARK := preload("res://tests/manual/b_combat/night_cleaner/night_cleaner_contact.tscn")
const CONTACT_SHAKE_SECONDS := 0.13
const CONTACT_SHAKE_PIXELS := 3.0
const PATROL_BOUNDS := Rect2(429, 903, 215, 402)
const PLAYER_START := Vector2(536, 1270)
const CIRCUIT_LABELS := {
	"LeftNearSwitch": "左近",
	"LeftFarSwitch": "左远",
	"RightNearSwitch": "右近",
	"RightFarSwitch": "右远",
}

@onready var pipe: Node2D = $LeftNearPipe
@onready var _contact_effects: Node2D = $ContactEffects
@onready var _contact_audio: AudioStreamPlayer2D = $ContactAudio

var clock := LIGHT_CLOCK.new()
var cleaner: Node2D
var left_circuit: StringName
var _names: Dictionary[StringName, String] = {}
var _warning_sounds: Dictionary[StringName, AudioStreamPlayer2D] = {}
var _indicators: Dictionary[StringName, Polygon2D] = {}
var _preview_ready := false
var _warning_clock := 0.0
var _camera_rest_offset := Vector2.ZERO
var _shake_left := 0.0
var _shake_direction := Vector2.RIGHT


func _ready() -> void:
	super._ready()
	process_physics_priority = -10
	_camera_rest_offset = camera.offset
	DisplayServer.window_set_title("借光 · 暗夜清扫者灰盒")
	$Overlay/Panel.offset_top = -86.0
	$Overlay/Panel/Margin/Rows/Controls.text = "WASD 移动　 %s 拉电闸　 Tab 地图　 P 重置" \
		% INPUT_BINDINGS.action_label(&"interact")
	for node_name in CIRCUIT_LABELS:
		var marker: Marker2D = map.get_node("Markers/" + node_name)
		var circuit_id := StringName(marker.object_id)
		_names[circuit_id] = CIRCUIT_LABELS[node_name]
		clock.register(circuit_id)
		var sound := AudioStreamPlayer2D.new()
		sound.stream = LIGHT_WARNING
		sound.volume_db = -15.0
		sound.max_distance = 400.0
		marker.add_child(sound)
		_warning_sounds[circuit_id] = sound
		_indicators[circuit_id] = marker.get_node("Breaker/PowerWindow")
	var near_switch: Marker2D = map.get_node("Markers/LeftNearSwitch")
	left_circuit = StringName(near_switch.object_id)
	cleaner = NIGHT_CLEANER.instantiate() as Node2D
	add_child(cleaner)
	cleaner.configure(player, pipe.global_position, PATROL_BOUNDS, map.get_node("Floors/Deck"))
	cleaner.encounter_state_changed.connect(_on_cleaner_phase_changed)
	cleaner.attack_contact.connect(_on_cleaner_attack_contact)
	clock.phase_changed.connect(_on_circuit_phase_changed)
	_preview_ready = true
	reset_playtest()


func _physics_process(delta: float) -> void:
	if not _preview_ready:
		return
	clock.advance(delta)
	_warning_clock += delta
	var flash := 0.35 if floori(_warning_clock * 8.0) % 2 == 0 else 1.0
	for circuit_id in _indicators:
		var window := _indicators[circuit_id]
		window.self_modulate.a = flash if clock.phase(circuit_id) == LIGHT_CLOCK.Phase.WARNING else 1.0
	_update_contact_shake(delta)
	super._physics_process(delta)
	_update_status()


func _follow_focus() -> Vector2:
	var focus := super._follow_focus()
	if not _preview_ready or not PATROL_BOUNDS.has_point(map.to_local(player.global_position)):
		return focus
	# Keep the first breaker in view on the southern approach.
	var switch_y: float = map.get_node("Markers/LeftNearSwitch").global_position.y
	var view_half := get_viewport_rect().size.y * 0.5 / FOLLOW_ZOOM
	return focus + Vector2.UP * clampf(focus.y - switch_y - view_half + 52.0, 0.0, view_half * 0.55)


func _unhandled_input(event: InputEvent) -> void:
	if not _preview_ready or not event.is_action_pressed(&"interact"):
		return
	var marker: Marker2D = lighting.switch_near(player.global_position)
	if marker != null:
		clock.pull(StringName(marker.object_id))
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if not _preview_ready or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_TAB:
			super._unhandled_key_input(event)
		KEY_P:
			reset_playtest()
			get_viewport().set_input_as_handled()


func reset_playtest() -> void:
	clock.reset()
	lighting.reset_lighting()
	for sound in _warning_sounds.values():
		sound.stop()
	for indicator in _indicators.values():
		indicator.self_modulate.a = 1.0
	_warning_clock = 0.0
	_shake_left = 0.0
	camera.offset = _camera_rest_offset
	_contact_audio.stop()
	for effect in _contact_effects.get_children():
		effect.hide()
		effect.queue_free()
	var retained_weapons := [&"pulse_gun"] if player.pulse_gun_equipped else []
	player.restore_player(PLAYER_START, player.max_health, retained_weapons)
	player.reset_physics_interpolation()
	cleaner.set_zone_lit(false)
	cleaner.reset_encounter()
	pipe.set_warning(false)
	_overview = false
	_nearby_switch = null
	_update_camera()
	_update_status()


func _on_circuit_phase_changed(circuit_id: StringName, phase: LIGHT_CLOCK.Phase) -> void:
	var powered: Array[String] = []
	for lit_circuit in clock.lit_circuits():
		powered.append(String(lit_circuit))
	lighting.restore_lit_switches(powered)
	if circuit_id == left_circuit:
		cleaner.set_zone_lit(phase == LIGHT_CLOCK.Phase.LIT or phase == LIGHT_CLOCK.Phase.WARNING)
	if phase == LIGHT_CLOCK.Phase.WARNING and DisplayServer.get_name() != "headless":
		_warning_sounds[circuit_id].play()
	_update_status()


func _on_cleaner_phase_changed(state: StringName) -> void:
	pipe.set_warning(state == &"emerging")


func _on_cleaner_attack_contact(at: Vector2) -> void:
	if not player.apply_night_cleaner_hit():
		return
	var direction := cleaner.global_position.direction_to(at)
	if direction.is_zero_approx():
		direction = Vector2.RIGHT
	var spark := CONTACT_SPARK.instantiate() as PfxEffect
	# The actor reports the ground position. Draw the flash on Xiao Yi's chassis.
	spark.position = _contact_effects.to_local(at + cleaner.CONTACT_VISUAL_OFFSET)
	spark.rotation = direction.angle() - _contact_effects.global_rotation
	spark.finished.connect(spark.queue_free, CONNECT_ONE_SHOT)
	_contact_effects.add_child(spark)
	if DisplayServer.get_name() != "headless":
		_contact_audio.global_position = at
		_contact_audio.play()
	_shake_direction = direction
	_shake_left = CONTACT_SHAKE_SECONDS
	_update_contact_shake(0.0)


func _update_contact_shake(delta: float) -> void:
	if _shake_left <= 0.0:
		return
	_shake_left = maxf(0.0, _shake_left - delta)
	var remaining := _shake_left / CONTACT_SHAKE_SECONDS
	var amplitude := CONTACT_SHAKE_PIXELS / camera.zoom.x * remaining * remaining
	var oscillation := cos((1.0 - remaining) * TAU * 1.4)
	camera.offset = _camera_rest_offset + _shake_direction * amplitude * oscillation


func _update_status() -> void:
	if not _preview_ready:
		super._update_status()
		return
	var circuits := PackedStringArray()
	for circuit_id in _names:
		circuits.append(_names[circuit_id] + " " + _phase_description(circuit_id))
	var hint := "沿西侧通道前往左近电闸"
	if _nearby_switch != null:
		var circuit_id := StringName(_nearby_switch.object_id)
		hint = "%s电闸 · %s" % [_names.get(circuit_id, "区域"), _phase_description(circuit_id)]
		if clock.phase(circuit_id) == LIGHT_CLOCK.Phase.READY:
			hint += " · 按 %s 点灯" % INPUT_BINDINGS.action_label(&"interact")
	var description := "　".join(circuits) + "\n" + hint
	if status.text != description:
		status.text = description


func _phase_description(circuit_id: StringName) -> String:
	var seconds := ceili(clock.seconds_remaining(circuit_id))
	match clock.phase(circuit_id):
		LIGHT_CLOCK.Phase.LIT:
			return "亮灯 %d 秒" % seconds
		LIGHT_CLOCK.Phase.WARNING:
			return "即将熄灯 %d 秒" % seconds
		LIGHT_CLOCK.Phase.COOLDOWN:
			return "冷却 %d 秒" % seconds
	return "可拉闸"
