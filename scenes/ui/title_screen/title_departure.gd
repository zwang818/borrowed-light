extends CanvasLayer
## Runs over the real destination, leaving loading, saves and slot selection untouched.
signal reveal
const PREFS := preload("res://scenes/ui/user_settings.gd")
const WALK := preload("res://tests/manual/b_combat/art/xiaoyi/xiaoyi_unarmed_8dir.png")
const STEPS := [
	preload("res://assets/audio/footsteps/xiaoyi_steel_01.wav"),
	preload("res://assets/audio/footsteps/xiaoyi_steel_02.wav"),
	preload("res://assets/audio/footsteps/xiaoyi_steel_03.wav"),
	preload("res://assets/audio/footsteps/xiaoyi_steel_04.wav"),
]
const DOOR := preload("res://assets/audio/mechanicals/06_terminal_power.wav")
# Trimmed foot-aligned regions from the unarmed sheet, in turning order.
const TURN := [Rect2(49,1518,141,217),Rect2(53,1307,119,201)]
const APPROACH := [Rect2(43,1086,141,208),Rect2(258,1087,147,207),
	Rect2(486,1087,139,211),Rect2(706,1087,138,211)]
const BACK := [Rect2(38,868,148,205),Rect2(260,868,149,211),
	Rect2(482,868,148,211),Rect2(701,868,149,208)]
const CLOSE_AT := 2.49
const END_AT := 2.78
var stage := Node2D.new()
var landscape: TextureRect
var iris := ColorRect.new()
var screen := ColorRect.new()
var walker := Sprite2D.new()
var shadow := Polygon2D.new()
var dust := Node2D.new()
var footprints: Array[Vector2] = []
var audio := AudioStreamPlayer.new()
var motor := AudioStreamPlayer.new()
var music := AudioStreamPlayer.new()
var origin: Vector2
var door: Vector2
var clock := 0.0
var last_step := -1
var revealed := false
var music_volume := 0.0
var music_offset := 0.0


func setup(title: Control, after_sync: bool) -> void:
	name = "TitleDeparture"
	layer = 210
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Keep a private stage so failure or cancellation can return to a pristine title.
	landscape = title.landscape.duplicate(0) as TextureRect
	landscape.material = title.landscape.material.duplicate()
	landscape.material.set_shader_parameter("archive_focus", 0.0)
	# The slot actually chosen can differ from the title's most recent slot.
	landscape.material.set_shader_parameter("after_sync", after_sync)
	var place: Vector3 = landscape.material.get_shader_parameter("resting_place")
	door = Vector2(place.x, place.y) + Vector2(0.344,0.447) * place.z
	origin = title.get_node("Presentation/WorldLayers/FootShadow").position
	var original_music: AudioStreamPlayer = title._bgm_player
	if original_music.playing:
		music.stream = original_music.stream
		music.bus = original_music.bus
		music_volume = original_music.volume_db
		music_offset = original_music.get_playback_position()

func _ready() -> void:
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.color = Color("040910")
	add_child(stage)
	stage.add_child(landscape)
	stage.add_child(shadow)
	stage.add_child(dust)
	dust.draw.connect(_draw_dust)
	shadow.polygon = PackedVector2Array([Vector2(-36,4),Vector2(-10,-2),Vector2(13,-3),
		Vector2(18,1),Vector2(-5,5),Vector2(-29,7)])
	stage.add_child(walker)
	walker.texture = WALK
	walker.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	walker.region_enabled = true
	walker.region_filter_clip_enabled = true
	iris.material = ShaderMaterial.new()
	iris.material.shader = preload("res://scenes/ui/title_screen/door_iris.gdshader")
	add_child(iris)
	iris.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for sound in [audio,motor,music]:
		add_child(sound)
	audio.bus = PREFS.UI_BUS
	motor.bus = PREFS.UI_BUS
	motor.stream = DOOR
	motor.volume_db = -16.0
	if music.stream:
		music.volume_db = music_volume
		music.play(music_offset)
	_pose()

func _input(event: InputEvent) -> void:
	# Never forward a repeat of the title click to the first line of dialogue.
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("dialogue_next") or click:
		get_viewport().set_input_as_handled()
		if clock > 0.32 and not revealed:
			clock = maxf(clock, CLOSE_AT-0.12)

func _process(delta: float) -> void:
	clock += delta
	if clock < CLOSE_AT:
		_pose()
		return
	if not revealed:
		revealed = true
		stage.hide()
		iris.hide()
		reveal.emit()
	screen.color.a = 1.0-smoothstep(CLOSE_AT,END_AT,clock)
	if clock >= END_AT:
		queue_free()

func _pose() -> void:
	var view := get_viewport().get_visible_rect().size
	var design := Vector2(1280,720)
	var fit := minf(view.x/design.x, view.y/design.y)
	if fit <= 0.0: return
	var push := smoothstep(0.0,CLOSE_AT,clock)
	var zoom := 1.0 + 1.46*push + 0.50*smoothstep(1.88,2.50,clock)
	var focus := (design*0.5).lerp(door-Vector2(0,35),push)
	stage.scale = Vector2.ONE*fit*zoom
	stage.position = view*0.5 - focus*fit*zoom
	landscape.size = view/fit
	landscape.position = (design-landscape.size)*0.5
	landscape.material.set_shader_parameter("coverage",landscape.size/design)
	landscape.material.set_shader_parameter("entry", smoothstep(0.60,1.88,clock))
	iris.material.set_shader_parameter("center", (stage.position+(door-Vector2(0,40))*fit*zoom)/view)
	iris.material.set_shader_parameter("closure", smoothstep(1.93,2.48,clock))
	# The first six steps arc toward the entrance. Two shorter steps cross the sill.
	var stride := clampf((clock-0.22)/0.236,0.0,8.99)
	var t := minf(stride/6.0,1.0)
	var inside := clampf((stride-6.0)/2.7,0.0,1.0)
	var feet := origin.bezier_interpolate(origin+Vector2(35,-15),door+Vector2(-6,36),door,t)
	feet += Vector2(11,-26)*inside
	feet.y -= 3.0*smoothstep(5.6,6.1,stride)
	var frame := int(stride*2.0)%4
	if clock < 0.22:
		walker.region_rect = TURN[0 if clock < 0.11 else 1]
	else:
		walker.region_rect = APPROACH[frame] if stride < 4.5 else BACK[frame]
	var height := 67.5 - 13.0*t - 10.0*inside
	var lift := sin(stride*PI)*sin(stride*PI)
	walker.scale = Vector2.ONE*(height/210.0)
	walker.offset = Vector2(0,-walker.region_rect.size.y*0.5)
	walker.position = feet - Vector2(0,0.85*lift)
	var darkness := smoothstep(0.0,0.98,inside)
	var lit := Color(0.90,0.88,0.84).lerp(Color(0.73,0.96,1.0),smoothstep(4.8,6.2,stride))
	walker.modulate = lit.lerp(Color(0.16,0.32,0.39,0),darkness)
	shadow.position = feet
	shadow.scale = Vector2(1.0-0.6*t,1.0-0.32*t)
	shadow.color = Color(0.015,0.028,0.045,0.60*(1.0-darkness))
	if clock >= 0.22 and int(stride) > last_step:
		last_step = int(stride)
		if last_step < 6:
			footprints.append(feet+Vector2(-5 if last_step%2==0 else 5,0))
		audio.stream = STEPS[last_step%4]
		audio.volume_db = -12.0 if last_step < 6 else -8.0
		audio.pitch_scale = 0.93 + 0.04*(last_step%3)
		audio.play()
		if last_step == 4: motor.play()
	dust.queue_redraw()
	music.volume_db = music_volume - 34.0*smoothstep(0.25,CLOSE_AT,clock)

func _draw_dust() -> void:
	# Brief dry grit kicked up by each boot, ending at the steel threshold.
	for i in footprints.size():
		var age := (clock-0.22-i*0.236)/0.49
		if age < 0.0 or age >= 1.0: continue
		for j in 6:
			var p := footprints[i] + Vector2(-age*(6+j*3),-sin(age*PI)*(2+(i+j*3)%6))
			dust.draw_circle(p,0.9+age*1.6,Color(0.83,0.67,0.44,0.32*(1.0-age)),true,-1.0,true)
