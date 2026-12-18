extends Sprite2D
## Shared by the two existing right-chest conduits only.
const SHADER := preload("res://scenes/gameplay/thorax_pressure_pipe.gdshader")
const MIST := preload("res://tests/manual/b_combat/thorax_mainframe/four_phase/maintenance/atlas/steam.png")
const PUFF := preload("res://pipe_calibrator/vfx/leak_steam.png")
const SOUND := {
	&"valve": preload("res://assets/sprites/environment/thorax/generator/inlet_lock.wav"),
	&"feed": preload("res://assets/sprites/environment/thorax/generator/pressure_feed.wav"),
	&"fire": preload("res://assets/sprites/environment/thorax/generator/flashover.wav"),
	&"hiss": preload("res://assets/sprites/environment/thorax/generator/bleed.wav"),
	&"motor": preload("res://assets/sprites/environment/thorax/generator/turbine.wav"),
	&"on": preload("res://assets/sprites/environment/thorax/generator/supply.wav")
}
var _effect := ShaderMaterial.new()
var _motor: AudioStreamPlayer2D


func _init(output: bool) -> void:
	name = "SupplyConduit" if output else "CoolingConduit"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	centered = false
	_effect.shader = SHADER
	material = _effect
	if output:
		position = Vector2(-120, -103)
		texture = preload("res://assets/sprites/environment/thorax/generator/feed.png")
		_effect.set_shader_parameter("route", preload("res://assets/sprites/environment/thorax/generator/feed_flow.png"))
		_effect.set_shader_parameter("fuel", Color("ffad42"))
	else:
		position = Vector2(2212, 925)
		texture = preload("res://assets/sprites/environment/thorax/generator/coolant.png")
		_effect.set_shader_parameter("route", preload("res://assets/sprites/environment/thorax/generator/coolant_flow.png"))
		_effect.set_shader_parameter("fuel", Color("54dde7"))


func set_flow(reach: float, phase: float) -> void:
	_effect.set_shader_parameter("reach", clampf(reach, 0.0, 1.0))
	_effect.set_shader_parameter("phase", phase)


func sound(event: StringName, point: Vector2, db: float, pitch := 1.0) -> void:
	if event == &"motor" and is_instance_valid(_motor):
		return
	var voice := AudioStreamPlayer2D.new()
	voice.stream = SOUND[event]
	voice.position = point - position
	voice.max_distance = 960.0
	voice.attenuation = 1.35
	voice.volume_db = db
	voice.pitch_scale = pitch
	add_child(voice)
	if event == &"motor":
		_motor = voice
	else:
		voice.finished.connect(voice.queue_free)
	voice.play()


func hush() -> void:
	for child in get_children():
		if child is AudioStreamPlayer2D:
			child.stop()
			child.queue_free()
	_motor = null


static func steam(canvas: CanvasItem, vent: Vector2, t: float, width: float, alpha: float) -> void:
	if t < 0.0 or t >= 1.0:
		return
	var frame := mini(int(30.0 * t), 29)
	var source := Rect2((frame % 6) * 200, (frame / 6) * 200, 200, 200)
	var size := width * (0.75 + 0.25 * t)
	var origin := vent + Vector2(-0.5 * size + sin(t*5.0)*2.0, -size*(0.88+t*0.19))
	canvas.draw_texture_rect_region(MIST, Rect2(origin.round(), Vector2.ONE * roundf(size)),
		source, Color(0.88, 0.96, 1.0, alpha * (1.0-smoothstep(0.62, 1.0, t))))
	if frame < 10:
		canvas.draw_texture_rect_region(PUFF, Rect2(vent - Vector2(13,15), Vector2(26,26)),
			Rect2(frame*36,0,36,36), Color(0.86,0.91,1.0,alpha*0.6))
