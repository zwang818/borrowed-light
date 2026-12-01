extends Control

const ART := preload("claw_stride_art.gd")
const SKILL_ART := preload("second_skill_assets.gd")
const ATTACK_PREFIX := "attack/"
const PREFERRED_HEADING := "SW"
const SKILL_LABELS := {
	"claw": "左爪横扫", "claw_right": "右爪横扫", "dash": "双爪冲刺",
	"tail": "齿轮扫尾", "breath": "吸收 · 清场喷焰", "fire": "直立吐火",
}

var art := ART.new()
var skill_art := SKILL_ART.new()
var direction := 0
var clip := "idle"
var skill := ""
var frame := 0
var frame_count := 1
var fps := 20.0
var playing := false
var elapsed := 0.0
var root_displacement := PackedVector2Array()

@onready var stage: ColorRect = %Stage
@onready var heading_select: OptionButton = %Heading
@onready var clip_select: OptionButton = %Clip
@onready var counter: Label = %Counter
@onready var play_button: Button = %Play
@onready var timeline: HSlider = %Timeline


func _ready() -> void:
	stage.add_child(art)
	art.show()
	for heading: String in ART.DIRECTIONS:
		heading_select.add_item(heading)
	stage.draw.connect(_draw_stage_origin)
	stage.resized.connect(_present)
	heading_select.item_selected.connect(_choose_heading)
	clip_select.item_selected.connect(_choose_clip)
	%Previous.pressed.connect(_step.bind(-1))
	%Next.pressed.connect(_step.bind(1))
	play_button.pressed.connect(_toggle_play)
	%RootMotion.toggled.connect(func(_enabled: bool) -> void: _present())
	timeline.value_changed.connect(_scrub)
	var start := ART.DIRECTIONS.find(PREFERRED_HEADING)
	heading_select.select(start)
	_choose_heading(start)


func _choose_heading(index: int) -> void:
	var previous_slot := clip_select.selected
	direction = index
	var heading: String = ART.DIRECTIONS[direction]
	clip_select.clear()
	_add_clip("待机", "idle")
	_add_clip("开场撑身", "rise")
	_add_clip("行走", "walk/" + heading)
	for phase: String in ["01", "17"]:
		_add_clip("起步 F%s" % phase, "start/%s_%s" % [heading, phase])
		_add_clip("收步 F%s" % phase, "stop/%s_%s" % [heading, phase])
	_add_clip("左爪先动小碎步", "shuffle/" + heading + "_L")
	_add_clip("右爪先动小碎步", "shuffle/" + heading + "_R")
	for offset: int in [-1, 1]:
		var target: String = ART.DIRECTIONS[posmod(direction + offset, ART.DIRECTIONS.size())]
		_add_clip("45° 转向 %s" % target, "turn/%s_%s" % [heading, target])
	for key: String in ART.COMPACT.data.clips:
		if key.begins_with(heading + "_"):
			_add_clip("紧凑转向 %s" % key.get_slice("_", 1), "compact/" + key)
	for key: String in SKILL_LABELS:
		_add_clip(SKILL_LABELS[key], ATTACK_PREFIX + key)
	var slot := clampi(previous_slot, 0, clip_select.item_count - 1)
	clip_select.select(slot)
	_choose_clip(slot)


func _add_clip(label: String, key: String) -> void:
	clip_select.add_item(label)
	clip_select.set_item_metadata(clip_select.item_count - 1, key)


func _choose_clip(index: int) -> void:
	clip = clip_select.get_item_metadata(index)
	skill = clip.trim_prefix(ATTACK_PREFIX) if clip.begins_with(ATTACK_PREFIX) else ""
	var frame_data: Dictionary
	if ART.STANCE.data.clips.has(clip):
		frame_data = ART.STANCE.data.clips[clip]
		frame_count = int(frame_data.count)
		fps = float(ART.STANCE.data.fps)
	elif not skill.is_empty():
		frame_data = skill_art.pack(skill)
		frame_count = int(frame_data.frames if skill == "fire" else frame_data.frame_count)
		fps = float(frame_data.fps)
	else:
		frame_count = ART.motion_count(clip)
		fps = ART.motion_fps(clip)
	_cache_displacement()
	frame = 0
	timeline.max_value = frame_count
	_set_playing(false)
	_present()


func _cache_displacement() -> void:
	root_displacement.resize(frame_count)
	root_displacement.fill(Vector2.ZERO)
	if skill == "dash":
		for i in frame_count:
			root_displacement[i] = ART.socket(skill_art.sockets(skill, direction, i + 1).root)
	elif skill.is_empty() and clip.contains("/"):
		for i in range(1, frame_count):
			root_displacement[i] = root_displacement[i - 1] + ART.motion_delta(clip, i - 1)


func _process(delta: float) -> void:
	if not playing:
		return
	elapsed += delta * fps
	var advance := floori(elapsed)
	if advance > 0:
		elapsed -= advance
		frame = posmod(frame + advance, frame_count)
		_present()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	if clip_select.get_popup().visible or heading_select.get_popup().visible:
		return
	match event.physical_keycode:
		KEY_LEFT:
			_step(-1)
		KEY_RIGHT:
			_step(1)
		KEY_SPACE:
			if not event.echo:
				_toggle_play()
		_:
			return
	get_viewport().set_input_as_handled()


func _toggle_play() -> void:
	_set_playing(not playing)


func _set_playing(enabled: bool) -> void:
	playing = enabled
	elapsed = 0.0
	play_button.text = "暂停 (Space)" if playing else "播放 (Space)"


func _step(delta: int) -> void:
	_set_playing(false)
	frame = clampi(frame + delta, 0, frame_count - 1)
	_present()


func _scrub(value: float) -> void:
	_set_playing(false)
	frame = int(value) - 1
	_present()


func _stage_origin() -> Vector2:
	return (stage.size * Vector2(0.5, 0.53)).round()


func _draw_stage_origin() -> void:
	var at := _stage_origin()
	var guide := Color(0.29, 0.33, 0.36)
	stage.draw_line(at - Vector2(12, 0), at + Vector2(12, 0), guide)
	stage.draw_line(at - Vector2(0, 12), at + Vector2(0, 12), guide)


func _present() -> void:
	if root_displacement.is_empty():
		return
	var zoom := maxf(1.0, floorf(minf(stage.size.x / 412.0, stage.size.y / 255.0)))
	var origin := _stage_origin()
	if %RootMotion.button_pressed:
		origin += (root_displacement[frame] * zoom).round()
	var world := Transform2D(0.0, Vector2.ONE * zoom, 0.0, stage.global_position + origin)
	if not skill.is_empty():
		var number := frame + 1
		art.present_cell(skill_art.sheet(skill, direction, "body"), skill_art.cell(skill, direction, number),
			skill_art.pivot(skill, direction), skill_art.sockets(skill, direction, number), world)
	else:
		art.present(clip, direction, frame, world)
	counter.text = "%s  ·  %s  ·  F%02d/F%02d  ·  %.0f FPS" % [
		ART.DIRECTIONS[direction], clip, frame + 1, frame_count, fps]
	timeline.set_value_no_signal(frame + 1)
