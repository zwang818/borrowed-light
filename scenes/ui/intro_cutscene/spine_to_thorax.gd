extends Control
## Three illustrated camera shots, with independently animated lighting and audio.

signal finished

const ATLAS := preload("res://assets/video/spine_to_thorax.png")
const STEP := preload("res://assets/audio/footsteps/xiaoyi_steel_02.wav")
const PASSAGE := preload("res://assets/audio/mechanicals/07_duct_slide.wav")
const POWER := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
const SHOTS := [
	{"crop": Rect2(0, 2, 965, 537), "length": 3.2,
		"start": Vector3(0.035, 0.005, 1.08), "end": Vector3(-0.035, -0.01, 1.16),
		"lamp": Vector2(0.15, 0.29), "color": Vector3(1.0, 0.52, 0.22), "line": ""},
	{"crop": Rect2(0, 546, 965, 537), "length": 3.6,
		"start": Vector3(0.0, 0.025, 1.05), "end": Vector3(0.0, 0.015, 1.17),
		"lamp": Vector2(0.505, 0.57), "color": Vector3(0.37, 0.71, 1.0),
		"voice": preload("res://assets/audio/voices/deity/a23.wav"),
		"line": "神明  ·  穿过接收通道。再往前，就是胸腔。"},
	{"crop": Rect2(0, 1090, 965, 537), "length": 4.2,
		"start": Vector3(0.0, -0.04, 1.15), "end": Vector3(0.0, -0.01, 1.025),
		"lamp": Vector2(0.50, 0.36), "color": Vector3(1.0, 0.67, 0.33),
		"voice": preload("res://assets/audio/voices/deity/a24.wav"),
		"line": "神明  ·  看见门上的光了吗？跟着它走。"},
]

@onready var _frame: Control = $Aspect/Frame
@onready var _art: TextureRect = $Aspect/Frame/Art
@onready var _light: ColorRect = $Aspect/Frame/Light
@onready var _subtitle: Label = $Aspect/Frame/Subtitle
@onready var _blackout: ColorRect = $Aspect/Frame/Blackout

var _camera := Vector3(0.0, 0.0, 1.0)


func _ready() -> void:
	_frame.resized.connect(_resize)
	_resize()
	for index in SHOTS.size():
		await _play_shot(index)
	finished.emit()


func _play_shot(index: int) -> void:
	var shot: Dictionary = SHOTS[index]
	var plate := AtlasTexture.new()
	plate.atlas = ATLAS
	plate.region = shot.crop
	plate.filter_clip = true
	_art.texture = plate
	_light.material.set_shader_parameter("lamp_position", shot.lamp)
	_light.material.set_shader_parameter("lamp_color", shot.color)
	_subtitle.modulate.a = 0.0
	_subtitle.text = shot.line
	_move_camera(shot.start)
	var duration: float = shot.length
	var tween := create_tween().set_parallel(true)
	tween.tween_method(_move_camera, shot.start, shot.end, duration).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_blackout, "color:a", 0.0, 0.65)
	tween.tween_property(_blackout, "color:a", 1.0, 0.57).from(0.0).set_delay(duration - 0.57)
	if shot.has("voice"):
		_play_sound(shot.voice, -2.0)
	if not _subtitle.text.is_empty():
		tween.tween_property(_subtitle, "modulate:a", 1.0, 0.18)
		tween.tween_property(_subtitle, "modulate:a", 0.0, 0.22).from(1.0).set_delay(duration - 0.24)
	match index:
		0:
			tween.tween_callback(_play_sound.bind(STEP, -19.0)).set_delay(0.71)
			tween.tween_callback(_play_sound.bind(STEP, -22.0)).set_delay(1.28)
			tween.tween_callback(_play_sound.bind(PASSAGE, -15.0)).set_delay(2.31)
		1:
			tween.tween_callback(_play_sound.bind(STEP, -24.0)).set_delay(1.41)
		2:
			tween.tween_callback(_play_sound.bind(POWER, -17.0)).set_delay(0.91)
	await tween.finished


func _move_camera(pose: Vector3) -> void:
	_camera = pose
	_art.size = _frame.size * pose.z
	_art.position = (_frame.size - _art.size) * 0.5 + _frame.size * Vector2(pose.x, pose.y)


func _resize() -> void:
	_subtitle.add_theme_font_size_override("font_size", clampi(roundi(_frame.size.y * 0.043), 14, 34))
	_move_camera(_camera)


func _play_sound(stream: AudioStream, volume: float) -> void:
	var audio := AudioStreamPlayer.new()
	audio.stream = stream
	audio.volume_db = volume
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()
