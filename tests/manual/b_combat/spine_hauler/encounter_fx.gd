extends Node2D

const CHIPS := preload("res://bracket_pulse_fx/particles.gd")
const LANDING_CRATER := preload("vfx/landing_crater.gd")
const ROAR := preload("res://assets/audio/mechanicals/04_compressor_spinup.wav")
const CLANK := preload("res://tests/manual/b_combat/audio/enemy_hit.wav")
const THUD := preload("res://tests/manual/b_combat/audio/cleaner_attack.wav")
const RUMBLE := preload("res://tests/manual/b_combat/audio/boss_floor_warning.wav")
const SCRAPE := preload("res://assets/audio/mechanicals/07_duct_slide.wav")
const FONT := preload("res://assets/fonts/lxgw_wenkai.ttf")

var audio_enabled := true
var voices: Array[AudioStreamPlayer2D] = []
var steel: GPUParticles2D
var scrape: GPUParticles2D
var crater: LANDING_CRATER
var subtitle: Label
var dent := Vector2.INF
var wave := -1.0
var opacity := 0.0
var floor_y := Vector2(-95, 223)


func _ready() -> void:
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in range(3):
		var voice := AudioStreamPlayer2D.new()
		voice.max_distance = 1600.0
		voice.attenuation = 0.55
		add_child(voice)
		voices.append(voice)
	crater = LANDING_CRATER.new()
	crater.name = "LandingCrater"
	add_child(crater)
	steel = CHIPS.make(39, 0.32, Vector2.UP, 67.0, 250.0, CHIPS.COPPER, 834, true, 139.0)
	var spark_material := steel.process_material as ParticleProcessMaterial
	spark_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spark_material.emission_box_extents = Vector3(18.0, 10.0, 0.0)
	spark_material.gravity = Vector3(0.0, 130.0, 0.0)
	spark_material.scale_min = 0.32
	spark_material.scale_max = 1.04
	steel.z_as_relative = false
	steel.z_index = 9
	scrape = CHIPS.make(12, 0.21, Vector2.RIGHT, 50.0, 157.0, CHIPS.COPPER, 842, true, 60.0)
	for emitter in [steel, scrape]:
		add_child(emitter)
		emitter.hide()
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	subtitle = Label.new()
	layer.add_child(subtitle)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle.offset_left = -310
	subtitle.offset_right = 310
	subtitle.offset_top = -88
	subtitle.offset_bottom = -48
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle.add_theme_font_override("font", FONT)
	subtitle.add_theme_font_size_override("font_size", 23)
	subtitle.add_theme_color_override("font_color", Color("f5d093"))
	subtitle.add_theme_color_override("font_outline_color", Color("21191c"))
	subtitle.add_theme_constant_override("outline_size", 8)
	subtitle.text = "清场协议 · 执行"
	subtitle.hide()


func reset() -> void:
	dent = Vector2.INF
	wave = -1.0
	crater.reset()
	for voice in voices:
		voice.stop()
	for emitter in [steel, scrape]:
		emitter.restart(true)
		emitter.emitting = false
		emitter.hide()
	subtitle.hide()
	queue_redraw()


func play_cue(slot: int, stream: AudioStream, at: Vector2, db: float, pitch: float) -> void:
	if not audio_enabled:
		return
	var voice := voices[slot]
	voice.global_position = at
	voice.stream = stream
	voice.volume_db = db
	voice.pitch_scale = pitch
	voice.play()


func roar(at: Vector2) -> void:
	play_cue(0, ROAR, at, -2.0, 0.48)
	play_cue(1, RUMBLE, at, -19.0, 0.65)


func grip(at: Vector2) -> void:
	play_cue(1, CLANK, at, -6.0, 0.75)


func impact(at: Vector2) -> void:
	dent = to_local(at)
	crater.stamp(dent, floor_y)
	play_cue(0, THUD, at, -4.0, 0.61)
	play_cue(2, RUMBLE, at, -7.0, 0.66)
	steel.global_position = at
	steel.show()
	steel.restart()
	steel.emitting = true
	subtitle.show()
	set_wave(6.0, 1.0)


func rim_sparks(at: Vector2) -> void:
	play_cue(1, SCRAPE, at, -6.0, 1.08)
	scrape.global_position = at
	scrape.show()
	scrape.restart()


func set_wave(radius: float, alpha: float) -> void:
	wave = radius
	opacity = alpha
	queue_redraw()


func _draw() -> void:
	if not dent.is_finite() or wave < 0.0:
		return
	for i in range(96):
		var a := dent + Vector2.from_angle(TAU * i / 96.0) * wave
		var b := dent + Vector2.from_angle(TAU * (i + 1) / 96.0) * wave
		if minf(a.y, b.y) <= floor_y.x or maxf(a.y, b.y) >= floor_y.y:
			continue
		draw_line(a, b, Color(1.0, 0.63, 0.29, opacity * 0.23), 10.0)
		draw_line(a, b, Color(1.0, 0.88, 0.65, opacity * 0.88), 2.5)
