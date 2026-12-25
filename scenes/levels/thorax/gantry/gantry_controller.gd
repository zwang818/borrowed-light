extends Node2D
## Owns the input modal and the last *landed* layout. The room owns the camera
## and clock. Nothing in this controller advances the journey by itself.
signal exit_requested
signal layout_changed
signal completed

const MOTION := preload("gantry_motion.gd")
const VISUAL := preload("gantry_visual.gd")
const FEEDBACK := preload("gantry_feedback.gd")
const HUD := preload("gantry_hud.gd")

var motion := MOTION.new()
var active := false
var debug_draw := false
var visual := VISUAL.new()
var feedback := FEEDBACK.new()
var hud := HUD.new()
var _stable: Dictionary
var _bodies := {}
var _reset_time := 0.0
var _preview := false
const XIAOYI_LINES := {
	"轨道好像被什么东西锁住了。": preload("res://assets/audio/voices/xiaoyi/x34.wav"),
	"上面还有东西压着。": preload("res://assets/audio/voices/xiaoyi/x35.wav"),
	"五吨……现在的动力还不够。": preload("res://assets/audio/voices/xiaoyi/x36.wav"),
	"刚才的机械锁松开了。": preload("res://assets/audio/voices/xiaoyi/x37.wav"),
	"备用电机启动了。": preload("res://assets/audio/voices/xiaoyi/x38.wav"),
	"原来还有一组机械爪！": preload("res://assets/audio/voices/xiaoyi/x39.wav"),
	"下面有东西……是另一块桥片。": preload("res://assets/audio/voices/xiaoyi/x40.wav"),
}

var _speech := AudioStreamPlayer.new()
var _heard := {}
var _idle := 0.0
var _text := ""
var _remaining := 0.0
var manual := preload("gantry_manual.tscn").instantiate()
var _manual_read := false
var _discoveries := {}
var _last_row := 0
var _boot_manual := false
var _last_reason := ""
var _last_input := -1
var _reset_armed := true
var _pending_exit := false
var _stage := 0
var _first_move := true
var _limit_feedback := 0.0
var move_count := 0
var reset_count := 0


func _ready() -> void:
	_speech.volume_db = -2.0
	add_child(_speech)
	process_mode = Node.PROCESS_MODE_ALWAYS
	motion.actor_blocked = _actor_blocked
	motion.cue.connect(_on_cue)
	for id in ["A","B","D"]:
		var body := StaticBody2D.new()
		body.name = "Cargo" + id
		body.collision_mask = 0
		var shape := CollisionShape2D.new()
		shape.shape = RectangleShape2D.new()
		body.add_child(shape)
		var shade := LightOccluder2D.new()
		shade.occluder = OccluderPolygon2D.new()
		body.add_child(shade)
		add_child(body)
		_bodies[id] = body
	visual.controller = self
	add_child(visual)
	add_child(feedback)
	add_child(hud)
	add_child(manual)
	manual.reading.connect(_mark_read)
	manual.closed.connect(_resume_operation)
	hud.hide()
	restore_snapshot({},false)


func _actor_blocked(footprint: Rect2) -> bool:
	var room := get_parent().get_node("../../..")
	for actor in room.find_children("*","CharacterBody2D",true,false):
		if actor.is_visible_in_tree() and footprint.grow(15).has_point(to_local(actor.global_position)):
			return true
	var twin := room.get_node_or_null("LeftRescue/ThoraxTwin")
	return twin != null and twin.is_visible_in_tree() and footprint.grow(14).has_point(to_local(twin.global_position))


func _sync_solids() -> void:
	var host := get_parent()
	for id in _bodies:
		var body: StaticBody2D = _bodies[id]
		var shape: CollisionShape2D = body.get_child(0)
		var shadow: LightOccluder2D = body.get_child(1)
		var lifted: bool = motion.held == id and motion.airborne
		var size: Vector2 = MOTION.COLLISION.shape(id)
		if motion.turns[id] % 2 == 1:
			size = Vector2(size.y,size.x)
		if not motion.pads[id].is_empty():
			body.position = motion.PADS[motion.pads[id]]
		shape.shape.size = size
		shape.disabled = lifted
		shadow.visible = not lifted
		var h := size * 0.5
		shadow.occluder.polygon = PackedVector2Array([-h,Vector2(h.x,-h.y),h,Vector2(-h.x,h.y)])
	var on_deck := not (motion.held == "C" and motion.airborne)
	host._sync_blocker(host._origin_blocker,on_deck and motion.pads.C == "origin")
	host._sync_blocker(host._drop_blocker,on_deck and motion.pads.C == "drop")
	visual.redraw()


func snapshot() -> Dictionary:
	var saved := _stable.duplicate(true)
	saved.manual_read = _manual_read
	saved.move_count = move_count
	saved.reset_count = reset_count
	return saved


func restore_snapshot(data: Dictionary, moved: bool) -> void:
	_speech.stop()
	motion.reset()
	_manual_read = is_same(data.get("manual_read"), true)
	move_count = int(data.get("move_count", 0))
	reset_count = int(data.get("reset_count", 0))
	_discoveries.clear()
	_heard.clear()
	if moved:
		var final := _solved()
		final.pads.C = "drop"
		final.done = true
		motion.restore(data)
		if not motion.done: motion.restore(final)
	elif not data.get("done",false) and data.get("pads",{}) is Dictionary and data.get("pads",{}).get("C","origin") == "origin":
		motion.restore(data)
	_stable = motion.snapshot().duplicate(true)
	_sync_solids()


func _solved() -> Dictionary:
	return {"pads":{"A":"pressure","B":"socket","C":"origin","D":"temp"},
		"turns":{"A":0,"B":2,"C":0,"D":0},"pressure":true,"power":true,"heavy":true,"done":false}


func begin_operation() -> void:
	if active or motion.done:
		return
	active = true
	_pending_exit = false
	_idle = 0.0
	_reset_time = 0.0
	_preview = false
	_remaining = 0.0
	_boot_manual = not _manual_read and _stage == 0
	_last_row = 0
	_last_reason = ""
	_limit_feedback = 0.0
	_first_move = true
	_last_input = Engine.get_physics_frames()
	hud.show()
	if _stage:
		debug_stage(_stage)
	else:
		motion.boot()


func end_operation() -> void:
	_speech.stop()
	active = false
	manual.dismiss()
	_stage = 0
	hud.hide()
	feedback.clear()
	if not motion.done or _preview:
		motion.restore(snapshot())
	else:
		feedback.sound("gantry_boot",1.45)
		feedback.spark(motion.PADS.origin,true)
		visual.cabinet_glow = 0.45
	_sync_solids()
	get_parent()._console_layer.queue_redraw()


func _reset_layout() -> void:
	_speech.stop()
	var initial = MOTION.new()
	initial.reset()
	for id in initial.pads:
		var side: Vector2 = initial.SIZE[id]
		if _actor_blocked(Rect2(initial.PADS[initial.pads[id]] - side/2.0,side)):
			_note("复位区有人，先离开控制台清空区域")
			return
	_preview = false
	_stage = 0
	reset_count += 1
	move_count = 0
	feedback.clear()
	motion.reset()
	_stable = motion.snapshot().duplicate(true)
	_sync_solids()
	_idle = 0.0
	_discoveries.clear()
	_note("吊装区已复位")
	layout_changed.emit()


func _input(event: InputEvent) -> void:
	if active and manual.visible:
		manual.handle(event)
		get_viewport().set_input_as_handled()
		return
	if not active or event.is_echo() or not event.is_pressed():
		return
	var command := 0
	if event is InputEventKey:
		command = event.physical_keycode if event.physical_keycode else event.keycode
	elif event is InputEventJoypadButton:
		command = {JOY_BUTTON_A:KEY_SPACE,JOY_BUTTON_LEFT_SHOULDER:KEY_Q,
			JOY_BUTTON_RIGHT_SHOULDER:KEY_E,JOY_BUTTON_Y:KEY_TAB,JOY_BUTTON_B:KEY_ESCAPE,
			JOY_BUTTON_BACK:KEY_H}.get(event.button_index,0)
	if event.is_action_pressed("pause"):
		command = KEY_ESCAPE
	if command not in [KEY_ESCAPE,KEY_TAB,KEY_SPACE,KEY_E,KEY_Q,KEY_H,KEY_R]:
		return
	get_viewport().set_input_as_handled()
	if command == KEY_ESCAPE:
		if not _preview and motion.held == "" and motion.action in ["land","pressure_activate","circuit_connect","heavy_land","heavy_mode_transform"]:
			_pending_exit = true
			_note("正在锁紧地台，完成后离开")
			return
		exit_requested.emit()
		return
	if Engine.get_physics_frames() == _last_input:
		return
	if command == KEY_H:
		_open_manual()
		return
	if not motion.action.is_empty() or motion.done:
		return
	match command:
		KEY_TAB: motion.switch_row()
		KEY_SPACE: motion.auto_grab()
		KEY_Q,KEY_E: motion.rotate_step(1 if command == KEY_E else -1)


func _open_manual() -> void:
	_speech.stop()
	_reset_time = 0.0
	_reset_armed = false
	hud.hide()
	feedback.set_suspended(true)
	manual.open(not _manual_read, _hint() if _idle >= 60.0 else "")


func _mark_read() -> void:
	if not _manual_read and not _preview:
		_manual_read = true
		_boot_manual = false
		# Never serialize the in-flight pose, even when reading under load.
		layout_changed.emit()


func _resume_operation() -> void:
	feedback.set_suspended(false)
	_first_move = true
	_last_input = Engine.get_physics_frames()
	hud.show()


func _pad_axis(negative: int, positive: int, axis: int) -> float:
	var value := 0.0
	for pad in Input.get_connected_joypads():
		var stick := Input.get_joy_axis(pad,axis)
		if absf(stick)>0.24:
			value = stick
		if Input.is_joy_button_pressed(pad,negative): value = -1.0
		if Input.is_joy_button_pressed(pad,positive): value = 1.0
	return value


func _physics_process(delta: float) -> void:
	if not active:
		if motion.done and motion.z < motion.TOP:
			motion.z = move_toward(motion.z,motion.TOP,delta*90)
			visual.advance(delta,false)
		return
	if manual.visible:
		manual.advance()
		return
	var reset := Input.is_physical_key_pressed(KEY_R)
	for pad in Input.get_connected_joypads():
		reset = reset or Input.is_joy_button_pressed(pad,JOY_BUTTON_X)
	if not reset or _pending_exit or _boot_manual:
		_reset_armed = true
		_reset_time = 0
	elif _reset_armed:
		_reset_time += delta
		if _reset_time >= 0.8 - 0.00001:
			_reset_layout()
			_reset_armed = false
			_reset_time = 0
	var x := Input.get_axis("move_left","move_right") + _pad_axis(JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_AXIS_LEFT_X)
	var up := Input.get_axis("move_down","move_up") - _pad_axis(JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_AXIS_LEFT_Y)
	if _first_move:
		if is_zero_approx(x) and is_zero_approx(up): _first_move = false
		x = 0
		up = 0
	_remaining -= delta
	_limit_feedback -= delta
	_idle += delta
	if _idle >= 30 and _idle - delta < 30 and _remaining <= 0.0:
		_note("也许可以再看看维修手册。", 3.0)
	var row := int(signf(up)) if absf(up) > 0.5 else 0
	if row and row != _last_row and motion.action.is_empty():
		var target_y: float = motion.PADS.origin.y if row > 0 else motion.PADS.store.y
		if not is_equal_approx(target_y, motion.y):
			motion.switch_row()
	# A held row request during a lift becomes available at the next legal tick.
	if row == 0 or motion.action.is_empty() or motion.action == "switch_row":
		_last_row = row
	motion.step(delta,clampf(x,-1,1),0.0)
	if not active: return
	if _boot_manual and motion.action.is_empty():
		_open_manual()
		return
	feedback.drive(motion)
	visual.advance(delta,false)
	hud.refresh(motion,_text if _remaining > 0 else "",_idle,_reset_time,_preview)
	get_parent()._console_layer.queue_redraw()


func _note(line: String, duration := 2.2) -> void:
	_text = line
	_remaining = duration


func _say_once(line: String, brief: String) -> void:
	if _heard.has(line):
		_note(brief, 1.5)
	else:
		_heard[line] = true
		_note("小一    " + line, 2.6)
		if XIAOYI_LINES.has(line):
			_speech.stream = XIAOYI_LINES[line]
			_speech.play()


func _hint() -> String:
	if not motion.pressure: return "限位机构需要持续的外部压力。"
	if not motion.power: return "辅助电机需要完整的导电回路。"
	return "起吊前确认上方无遮挡。"


func _progress(key: String) -> void:
	if not _discoveries.has(key):
		_discoveries[key] = true
		_idle = 0.0


func _on_cue(event: String) -> void:
	if event in ["blocked", "miss"]:
		var reason := motion.reason if event != "miss" else "align"
		if _last_reason == reason and _limit_feedback > 0.0: return
		_last_reason = reason
		_limit_feedback = 0.5
		match reason:
			"stopper": _say_once("轨道好像被什么东西锁住了。","机械限位尚未解除。")
			"covered": _say_once("上面还有东西压着。","吊装点被遮挡。")
			_:
				_note({"height":"起吊净空不足。","edge":"到达轨道边缘。",
					"occupied":"这里已经放着东西了。","actor":"落点有人。","rotation":"周围的空间不够。",
					"heavy":"重载吊装仅限本轨。" if motion.heavy else "辅助电路没有接通。",
					"direction":"接口没有对上。","size":"落位空间不足。",
					"align":"吊耳未对准。" if motion.held.is_empty() else "未对准地台。"}.get(reason,"吊耳未对准。"),1.5)
	match event:
		"overload_fail": _say_once("五吨……现在的动力还不够。","超出当前负载上限。")
		"wrong_way": _note("接口没有对上。")
		"heavy_on":
			_progress(event)
			_say_once("原来还有一组机械爪！","重载模式在线。")
		"lift":
			_progress("lift_" + motion.held)
			if motion.held == "C": _say_once("下面有东西……是另一块桥片。","封锁板已离地。")
			_sync_solids()
		"pressure_on","power_on":
			_progress(event)
			if event == "pressure_on": _say_once("刚才的机械锁松开了。","机械限位已解除。")
			else: _say_once("备用电机启动了。","辅助供电已接通。")
			_sync_solids()
		"landed":
			if not _preview:
				move_count += 1
			if motion.pads.D != "socket": _progress("uncovered")
			_sync_solids()
		"settled":
			_sync_solids()
			if not _preview and not motion.done:
				_stable = motion.snapshot().duplicate(true)
				layout_changed.emit()
				if _pending_exit:
					exit_requested.emit()
					return
		"completed":
			_sync_solids()
			if _preview:
				_note("重载预览完成，离开后还原")
			else:
				_stable = motion.snapshot().duplicate(true)
				completed.emit()
				return
	feedback.play_event(event,motion)
	visual.on_event(event)


# Called only from the isolated F6 driver. Preview layouts never enter a save.
func debug_stage(index: int) -> void:
	_stage = index
	_boot_manual = false
	if not active: return
	if manual.visible:
		manual.dismiss()
		_resume_operation()
	_preview = index not in [1,8]
	motion.reset()
	if index in [5,6,7]:
		var d := _solved()
		if index == 5:
			d.pads.B = "store"
			d.turns.B = 0
			d.power = false
			d.heavy = false
		motion.restore(d)
		if index == 6:
			motion.x = motion.PADS.socket.x
			motion.y = motion.PADS.socket.y
			motion.z = 36.0
			motion.heavy = false
	if index in [2,4,5]:
		motion.x = motion.PADS.store.x
		motion.y = motion.PADS.store.y
	if index == 3: motion.z = motion.HEIGHT.C
	if index == 4:
		motion.z = motion.HEIGHT.B + motion.HEIGHT.A
		motion.auto_grab()
	if index == 6: motion.transform_preview()
	if index in [1,8]:
		_stable = motion.snapshot().duplicate(true)
		motion.boot()
	_sync_solids()


func debug_toggle_heavy() -> void:
	debug_stage(2 if motion.heavy else 7)


func debug_transform() -> void:
	debug_stage(6)
