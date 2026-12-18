extends CanvasLayer
## The session already owns the world pause. The controller advances only this
## sheet while visible, never the hoist, its cues, or its inactivity timers.
signal reading
signal closed

const CLOCK := preload("res://scenes/gameplay/interaction_time_controller.gd")
const FONT := preload("res://assets/fonts/lxgw_wenkai.ttf")
const ART := "res://assets/sprites/environment/thorax/gantry/manual/"
const INK := Color("392717")
const RUST := Color("873a20")
const RULE := Color("79482ab0")
const PLATE := Vector2(480,288)
const SHEETS := ["normal_gantry","heavy_gantry","limit_diagram","circuit_diagram"]
const TITLES := ["常规吊装    2T","重载吊装    5T","机械限位","辅助供电"]
const NOTES := ["起吊前确认上方无遮挡。","悬吊物旋转时应预留足够空间。",
	"承压机构持续受力时，限位销解除。","辅助回路闭合后，备用卷扬机可用。"]
const BOXES := [Rect2(27,45,207,82), Rect2(246,45,207,82),
	Rect2(27,131,207,91), Rect2(246,131,207,91)]
const LATCH := preload("res://assets/audio/mechanicals/08_duct_latch.wav")
const SLIDE := preload("res://assets/audio/mechanicals/07_duct_slide.wav")

var selected := -1
var zoomed := false
var stage := ""
var _clock := 0.0
var _demo := 0.0
var _tip := ""
var _textures := {}
var _actions := {}
var _sound := AudioStreamPlayer.new()
@onready var page: Control = $Page


func _ready() -> void:
	page.draw.connect(_paint)
	add_child(_sound)
	_sound.volume_db = -15
	if AudioServer.get_bus_index("SFX") >= 0: _sound.bus = "SFX"


func _play(clip: AudioStream) -> void:
	_sound.stream = clip
	_sound.play()


func open(first: bool, tip: String) -> void:
	if _textures.is_empty():
		_actions = load(ART+"frames.json").data.actions
		for key in SHEETS + ["manual_backplate","manual_paper","manual_clips",
				"manual_release","manual_unfold","manual_close","manual_idle",
				"normal_demo","heavy_demo","limit_demo","circuit_demo"]:
			_textures[key] = load(ART+key+".png")
	selected = -1
	zoomed = false
	_tip = tip
	_clock = 0.0 if first else 12.0
	_demo = 0.0
	stage = "manual_release" if first else "manual_unfold"
	_play(LATCH if first else SLIDE)
	show()
	page.queue_redraw()


func dismiss() -> void:
	_sound.stop()
	stage = ""
	hide()


func advance() -> void:
	_clock += CLOCK.real_delta() * 24.0
	_demo += CLOCK.real_delta() * 24.0
	match stage:
		"manual_release":
			if _clock >= 12:
				_clock -= 12
				stage = "manual_unfold"
				_play(SLIDE)
		"manual_unfold":
			if _clock >= 18:
				_clock -= 18
				stage = "manual_idle"
				_play(LATCH)
				reading.emit()
		"manual_close":
			if _clock >= 12:
				dismiss()
				closed.emit()
				return
	page.queue_redraw()


func _select(index: int) -> void:
	if selected != index:
		selected = index
		_demo = 0.0


func handle(event: InputEvent) -> void:
	if stage != "manual_idle": return
	if event is InputEventMouseMotion and not zoomed:
		var pos: Vector2 = (event.position-_offset())/_ratio()
		for i in BOXES.size():
			if BOXES[i].has_point(pos):
				_select(i)
				return
		_select(-1)
		return
	if not event.is_pressed() or event.is_echo(): return
	var key := 0
	if event is InputEventKey:
		key = event.physical_keycode if event.physical_keycode else event.keycode
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		key = KEY_E
	elif event is InputEventJoypadButton:
		key = {JOY_BUTTON_B:KEY_ESCAPE, JOY_BUTTON_A:KEY_SPACE, JOY_BUTTON_BACK:KEY_H,
			JOY_BUTTON_DPAD_LEFT:KEY_LEFT, JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT,
			JOY_BUTTON_DPAD_UP:KEY_UP, JOY_BUTTON_DPAD_DOWN:KEY_DOWN}.get(event.button_index,0)
	if key in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_A,KEY_D,KEY_W,KEY_S]:
		var index := maxi(selected,0)
		if key in [KEY_LEFT,KEY_A]: index &= 2
		if key in [KEY_RIGHT,KEY_D]: index |= 1
		if key in [KEY_UP,KEY_W]: index &= 1
		if key in [KEY_DOWN,KEY_S]: index |= 2
		_select(index)
	elif key == KEY_SPACE and selected >= 0:
		zoomed = not zoomed
	elif key in [KEY_H,KEY_ESCAPE,KEY_E,KEY_SPACE] or event.is_action_pressed("pause"):
		stage = "manual_close"
		_clock = 0.0
		_play(SLIDE)


func _ratio() -> float:
	return minf(page.size.x/640.0, page.size.y/360.0)


func _offset() -> Vector2:
	return ((page.size-PLATE*_ratio())*0.5).round()


func _image(key: String, rect: Rect2, frame := -1) -> void:
	var dst := Rect2((_offset()+rect.position*_ratio()).round(),(rect.size*_ratio()).round())
	if frame < 0:
		page.draw_texture_rect(_textures[key],dst,false)
	else:
		var frames: Array = _actions[key].rects
		var uv: Array = frames[frame % frames.size()]
		page.draw_texture_rect_region(_textures[key],dst,Rect2(uv[0],uv[1],uv[2],uv[3]))


func _text(at: Vector2, line: String, size: float, color := INK) -> void:
	var px := roundi(size*_ratio())
	var pos := _offset()+at*_ratio()
	pos.x -= FONT.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x * 0.5
	page.draw_string(FONT,pos.round(),line,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)


func _rule(a: Vector2, b: Vector2, color := RULE) -> void:
	page.draw_line((_offset()+a*_ratio()).round(),(_offset()+b*_ratio()).round(),color,maxf(1.0,_ratio()*0.55))


func _diagram(index: int, center: Vector2, factor: float) -> void:
	var rect := Rect2(center-Vector2(77.5,32)*factor,Vector2(155,64)*factor)
	if selected != index:
		_image(SHEETS[index],rect)
		return
	var n := 48 if index == 1 else 36
	var t := int(_demo) % (2*n)
	_image(["normal_demo","heavy_demo","limit_demo","circuit_demo"][index],rect,mini(t,2*n-1-t))


func _paint() -> void:
	if not visible: return
	var alpha := 0.63
	if stage == "manual_release": alpha *= minf(_clock/6.0,1.0)
	if stage == "manual_close": alpha *= minf((12.0-_clock)/6.0,1.0)
	page.draw_rect(Rect2(Vector2.ZERO,page.size), Color(0.01,0.025,0.055,alpha))
	var full := Rect2(Vector2.ZERO,PLATE)
	if stage != "manual_idle":
		_image(stage,full,int(_clock))
		return
	for key in ["manual_backplate","manual_paper","manual_clips"]:
		_image(key,full)
	_image("manual_idle",full,int(_clock))
	_text(Vector2(240,38),"重型检修吊臂  ·  维护手册",15.5)
	_rule(Vector2(28,42),Vector2(452,42))
	if zoomed:
		_text(Vector2(240,62),TITLES[selected],13,RUST)
		_diagram(selected,Vector2(240,144),2.35)
		_text(Vector2(240,238),NOTES[selected],13)
		if selected == 3: _text(Vector2(240,257),"装配接头需保持方向一致。",11,RUST)
	else:
		_rule(Vector2(240,49),Vector2(240,216))
		_rule(Vector2(31,129),Vector2(449,129))
		for i in 4:
			var box: Rect2 = BOXES[i]
			var x := box.get_center().x
			if selected == i:
				var dst := Rect2(_offset()+box.position*_ratio(),box.size*_ratio())
				page.draw_rect(dst,Color("ffe29c36"))
				page.draw_rect(dst,Color("aa6b1b"),false,maxf(1,_ratio()))
			_text(Vector2(x,box.position.y+13),TITLES[i],11.5,RUST if selected == i else INK)
			_diagram(i,Vector2(x,box.position.y+45),1.0)
			if i>=2: _text(Vector2(x,box.end.y-2),NOTES[i],10.2)
		_rule(Vector2(28,225),Vector2(452,225))
		_text(Vector2(240,242),"重载联锁    机械限位解除且辅助供电接通时，设备允许进入重载模式。",11,RUST)
		var detail := "装配接头需保持方向一致。"
		if selected >= 0: detail = NOTES[selected] if selected < 2 else ["受压板卸力后，锁销复位。",detail][selected-2]
		elif not _tip.is_empty(): detail = _tip
		_text(Vector2(240,260),detail,11)
	var pad := not Input.get_connected_joypads().is_empty()
	var hint := "方向键  查看剖面      E / H / Esc  收起"
	if pad: hint = "十字键  查看剖面      B  收起"
	if selected >= 0:
		hint = ("十字键  选图      A  " if pad else "方向键  选图      空格  ") + ("整页" if zoomed else "放大") + ("      B  收起" if pad else "      E / H / Esc  收起")
	_text(Vector2(240,305),hint,11.5,Color("ffe5af"))
