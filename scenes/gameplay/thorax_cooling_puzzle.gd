extends "res://scenes/gameplay/thorax_puzzle_panel.gd"
## Keep the integer vessels authoritative. Each accepted command commits once.
## The display interpolates its own snapshots, including the last buffered move.

const CAPACITY := [5, 3]
const HINT_DELAY := 30.0
const FONT := preload("res://scenes/gameplay/thorax_story_font.tres")
const ART := "res://assets/sprites/interactables/thorax_cooling/"
const SHEET := preload(ART + "frames.json")
const ANCHORS := preload(ART + "anchors.json")
const FLUID := preload(ART + "spinal_fluid.gdshader")
const TANKS := preload(ART + "reservoirs.png")
const PANEL := preload(ART + "console.png")
const CAPTIONS := preload(ART + "captions.png")
const TICKS := preload(ART + "graduations.png")
const ROTORS := preload(ART + "rotors.png")
const LOCK := preload(ART + "lock.png")
const JAWS := preload(ART + "jaws.png")
const FLOW := preload(ART + "flow.png")
const HANDLES := preload(ART + "handles.png")
const COVERS := [preload("res://core_synchronizer/panel/cover_left.png"),
	preload("res://core_synchronizer/panel/cover_right.png")]
const ORIGIN := Vector2(136, 51)
const GOLD := Color("ffcf7e")
const BLUE := Color("82eef2")
const IDLE := Color("dceaf5")
const LABELS := ["注满左罐", "注满右罐", "转至右罐", "转至左罐", "排空左罐", "排空右罐", "启动循环", "返回"]
const MOVES := [&"fill", &"transfer", &"drain"]
const SOUND := {
	"unbolt": ["03_bulkhead_unlock", 1.52, -17],
	"slide": ["07_duct_slide", 1.8, -17],
	"valve": ["09_scatter_mechanism", 1.68, -17],
	"release": ["disconnect_steel_release", 1.09, -15],
	"seat": ["01_connector_seat", 1.43, -17],
	"inlet": ["coolant_rush", 1.12, -11],
	"motor": ["04_compressor_spinup", 1.74, -21],
	"flow": ["coolant_rush", 0.98, -12],
	"return": ["coolant_rush", 1.24, -10],
	"jam": ["scatter_dry_fire", 0.74, -12],
	"slip": ["disconnect_contact", 0.84, -16],
	"latch": ["08_duct_latch", 1.26, -15],
	"charge": ["06_terminal_power", 1.27, -19],
	"lock": ["01_connector_seat", 0.83, -12],
	"pump": ["04_compressor_spinup", 1.23, -16],
	"outlet": ["coolant_rush", 1.29, -11],
	"confirm": ["06_terminal_power", 0.93, -14],
}

var liters := [0, 0]
var move_count := 0
var controls: Array[Button] = []
var start := Button.new()
var tanks := Control.new()
var phase := &"hidden"
var displayed := Vector2.ZERO
var _buttons: Array[Button] = []
var _voices: Array[AudioStreamPlayer] = []
var _fluids: Array[ShaderMaterial] = []
var _data: Dictionary = SHEET.data
var _points: Dictionary = ANCHORS.data
var _clip: Dictionary
var _action := -1
var _pending := -1
var _before := Vector2.ZERO
var _after := Vector2.ZERO
var _age := 0.0
var _seconds := 0.0
var _frame := 1


func _ready() -> void:
	super._ready()
	set_physics_process(false)
	shade.color = Color("040a18ce")
	closed.connect(_silence)
	board.draw.connect(_draw_rear)
	for i in 2:
		_add_glass(i)
	tanks.position = ORIGIN
	tanks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tanks.draw.connect(_draw_tanks)
	board.add_child(tanks)
	for i in LABELS.size():
		_add_handle(i)
	_link_handles()
	for i in 5:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func _add_glass(side: int) -> void:
	var mask := Sprite2D.new()
	mask.centered = false
	mask.texture = TANKS
	mask.region_enabled = true
	mask.region_rect = Rect2(80, 132 * side, 80, 132)
	mask.position = ORIGIN + _point("tank_origins", side)
	var material := ShaderMaterial.new()
	material.shader = FLUID
	# Godot passes the full atlas UVs, even with region_enabled.
	var window: Array = _points.glass[side]
	var offset := Vector2(window[0], window[1]) - _point("tank_origins", side) + mask.region_rect.position
	material.set_shader_parameter("liquid_rect", Vector4(offset.x, offset.y, window[2], window[3]))
	mask.material = material
	_fluids.append(material)
	board.add_child(mask)


func _add_handle(index: int) -> void:
	var button := start if index == 6 else Button.new()
	var r: Array = _points.buttons[index]
	button.position = Vector2(r[0], r[1])
	button.text = LABELS[index]
	# Retain native keyboard focus, mouse capture, ui_accept and navigation.
	# The independent front layer paints each handle over this exact hit area.
	button.add_theme_font_size_override("font_size", 9)
	button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	button.size = Vector2(r[2], r[3])
	button.self_modulate.a = 0.0
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if index < 6:
		controls.append(button)
		button.pressed.connect(_operate.bind(index))
	elif index == 6:
		start.pressed.connect(_activate)
	else:
		button.pressed.connect(dismiss)
	_buttons.append(button)
	tanks.add_child(button)


func _link_handles() -> void:
	# Keep the original two-column navigation. Automatic spatial focus
	# would now select the central switch between every pair of valves.
	for i in [0, 2, 4]:
		controls[i].focus_neighbor_right = controls[i].get_path_to(controls[i + 1])
		controls[i + 1].focus_neighbor_left = controls[i + 1].get_path_to(controls[i])
	var back := _buttons[7]
	start.focus_neighbor_top = start.get_path_to(controls[4])
	start.focus_neighbor_bottom = start.get_path_to(back)
	back.focus_neighbor_left = back.get_path_to(controls[4])
	back.focus_neighbor_right = back.get_path_to(controls[5])


func present() -> void:
	if not _open():
		return
	if liters == [0, 0]:
		move_count = 0
	_seconds = 0.0
	_before = _amounts()
	_after = _before
	controls[0].grab_focus()
	_refresh()
	_begin(&"open")
	set_physics_process(true)


func _input(event: InputEvent) -> void:
	if not visible or complete or event.is_echo():
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		var focus := get_viewport().gui_get_focus_owner()
		if focus in _buttons:
			focus.pressed.emit()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		# A disabled switch never emits pressed, but it must still rattle.
		if start.disabled and start.get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()
			_activate()


func _amounts() -> Vector2:
	return Vector2(liters[0], liters[1])


func _operate(index: int) -> void:
	if complete or not visible:
		return
	var side := index % 2
	var other := 1 - side
	var next := liters.duplicate()
	if index < 2:
		next[side] = CAPACITY[side]
	elif index < 4:
		var amount := mini(liters[side], CAPACITY[other] - liters[other])
		next[side] -= amount
		next[other] += amount
	else:
		next[side] = 0
	if next == liters:
		_stall(index)
		return

	# A rapid third distinct command seats the earlier valve first. Never
	# re-run a transfer when its animation starts or ends.
	if _pending >= 0:
		_move(_pending, _after)
	var old := _amounts()
	liters = next
	move_count += 1
	_refresh()
	if phase in MOVES:
		_pending = index
	else:
		_move(index, old)


func _move(index: int, old: Vector2) -> void:
	_pending = -1
	_before = old
	_after = _amounts()
	_begin(MOVES[index / 2], index)


func _stall(index: int) -> void:
	if phase not in MOVES and phase != &"fail":
		_begin(&"fail", index)


func _refresh() -> void:
	start.disabled = liters[0] != 4
	var back := _buttons[7]
	for i in [4, 5]:
		controls[i].focus_neighbor_bottom = controls[i].get_path_to(back if start.disabled else start)
	back.focus_neighbor_top = back.get_path_to(controls[4] if start.disabled else start)
	if not start.disabled:
		start.grab_focus()


func _activate() -> void:
	if complete or not visible:
		return
	if liters[0] != 4:
		_stall(6)
		return
	_pending = -1
	_after = _amounts()
	_begin(&"complete", 6)
	_commit()


func _begin(next: StringName, action := -1) -> void:
	phase = next
	_action = action
	_age = 0.0
	_frame = 1
	_clip = _data.clips.get("cooling_" + String(phase), {})
	_sound_event()
	_sample()


func _physics_process(_delta: float) -> void:
	var step := _time_control.real_delta()
	_seconds += step
	_age += step
	if not _clip.is_empty() and _age + 0.000001 >= _clip.duration:
		if phase == &"complete":
			_finish()
		elif _pending >= 0:
			_move(_pending, _after)
		elif phase in MOVES and _before.x != 4 and _after.x == 4:
			_begin(&"ready")
		else:
			_begin(&"idle")
		return
	var tick := floori(_age * 24 + 0.00001) + 1
	while _frame < tick:
		_frame += 1
		_sound_event()
	_sample()


func _sound_event() -> void:
	if _clip.is_empty() or DisplayServer.get_name() == "headless":
		return
	var key: String = _clip.events.get(str(_frame), "")
	if key.is_empty():
		return
	var cue: Array = SOUND[key]
	var voice: AudioStreamPlayer = _voices.pop_front()
	_voices.append(voice)
	voice.stream = load("res://assets/audio/mechanicals/" + cue[0] + ".wav")
	voice.pitch_scale = cue[1]
	voice.volume_db = cue[2]
	voice.play()


func _silence(_success: bool) -> void:
	set_physics_process(false)
	phase = &"hidden"
	_pending = -1
	_action = -1
	for voice in _voices:
		voice.stop()
		voice.stream = null


func _sample() -> void:
	var movement := 0.0
	displayed = _after
	if phase in MOVES:
		# Both levels use the same eased fraction. Equal cell heights give
		# equal displaced volume in both directions, including partial pours.
		var t := smoothstep(0.055, float(_clip.duration) - 0.09, _age)
		displayed = _before.lerp(_after, t)
		movement = smoothstep(0.0, 0.12, _age) * (1.0 - smoothstep(0.66, 1.0, _age / _clip.duration))
	elif phase == &"complete":
		displayed.x = 4.0 * (1.0 - smoothstep(14.0, 22.0, _age * 24.0))
		movement = sin(PI * displayed.x / 4.0)
	for i in 2:
		var liquid := _fluids[i]
		var active := _action % 2 == i
		liquid.set_shader_parameter("seconds", _seconds + float(i) * 0.73)
		liquid.set_shader_parameter("level", displayed[i] / CAPACITY[i])
		liquid.set_shader_parameter("agitation", movement if active or phase == &"transfer" else 0.0)
		liquid.set_shader_parameter("inlet", movement if active and phase == &"fill" else 0.0)
		liquid.set_shader_parameter("drain", movement if active and phase in [&"drain", &"complete"] else 0.0)
	tanks.queue_redraw()


func _point(key: String, side: int) -> Vector2:
	var p: Array = _points[key][side]
	return Vector2(p[0], p[1])


func _draw_rear() -> void:
	# Solid engraved plaques obscure the level's own paused prompts.
	board.draw_texture_rect_region(CAPTIONS, Rect2(136, 5, 368, 40), Rect2(0, 0, 368, 40))
	board.draw_texture_rect_region(CAPTIONS, Rect2(136, 313, 368, 44), Rect2(0, 40, 368, 44))
	board.draw_texture(PANEL, ORIGIN)
	for i in 2:
		var at := ORIGIN + _point("tank_origins", i)
		board.draw_texture_rect_region(TANKS, Rect2(at, Vector2(80, 132)), Rect2(0, 132 * i, 80, 132))


func _stamp(texture: Texture2D, at: Vector2, r: Array, tint := Color.WHITE) -> void:
	tanks.draw_texture_rect_region(texture, Rect2(at, Vector2(r[2], r[3])), Rect2(r[0], r[1], r[2], r[3]), tint)


func _tank_layer(i: int, layer: int, axis := Vector2.ZERO, angle := 0.0) -> void:
	var at := _point("tank_origins", i)
	tanks.draw_set_transform(axis, angle)
	tanks.draw_texture_rect_region(TANKS, Rect2(at - axis, Vector2(80, 132)), Rect2(80 * layer, 132 * i, 80, 132))
	tanks.draw_set_transform(Vector2.ZERO)


func _draw_tanks() -> void:
	if not visible:
		return
	var open_frame := _frame if phase == &"open" else 18
	var engage := smoothstep(0.0, 0.23, _age) if phase == &"ready" else float(_after.x == 4 and (phase not in MOVES or _before.x == 4))
	var confirmed := phase == &"complete" and _frame >= 23
	_draw_flows()
	for i in 2:
		_draw_reservoir(i, open_frame)
	tanks.draw_texture(TICKS, Vector2(0, 55))
	if engage > 0.0:
		var gold := Color.WHITE.lerp(Color(1.9, 1.65, 1.38), engage)
		_stamp(TICKS, Vector2(28, 74), [28, 19, 52, 15], gold)
	_draw_pump(engage, confirmed)
	_draw_labels(open_frame, engage)
	if open_frame < 13:
		var slide := roundi(176 * smoothstep(1.0, 13.0, open_frame))
		for side in 2:
			_stamp(COVERS[side], Vector2(8 + side * (176 + slide), 1), [slide * (1 - side), 0, 176 - slide, 180])


func _draw_flows() -> void:
	if phase not in MOVES and phase != &"complete":
		return
	var name_ := String(phase)
	if phase != &"complete":
		name_ += "_l" if _action % 2 == 0 else "_r"
	var strip: Dictionary = _data.flows[name_]
	_stamp(FLOW, Vector2(strip.xy[0], strip.xy[1]), strip.rects[_frame - 1])
	if phase == &"complete":
		# The outlet runs behind both brass plates.
		_stamp(PANEL, Vector2(157, 3), [157, 3, 54, 27])
		_stamp(PANEL, Vector2(166, 59), [166, 59, 37, 44])


func _draw_reservoir(side: int, opening: int) -> void:
	_tank_layer(side, 2)
	_tank_layer(side, 3)
	var lit := smoothstep(8.0 + side, 15.0 + side, opening)
	var pressure: float = 0.08 + 0.84 * displayed[side] / CAPACITY[side]
	if phase == &"complete" and side == 0:
		pressure = lerpf(0.77, 0.26, smoothstep(22.0, 30.0, _frame))
	var dial := pressure * lit + 0.003 * sin(_seconds * 12.1)
	_tank_layer(side, 4, _point("gauge", side), deg_to_rad(240.0 * dial))
	var wheel := sin(PI * lit) * 0.95
	if _action == side:
		if phase == &"fill":
			wheel = 2.65 * smoothstep(0.0, 0.14, _age) * (1.0 - smoothstep(0.46, 0.62, _age))
		elif phase == &"fail":
			wheel = 0.35 * sin(_frame * 3.8)
	_tank_layer(side, 5, _point("inlet_wheels", side), wheel)


func _draw_pump(engage: float, confirmed: bool) -> void:
	var lock_frame := 2 if confirmed else int(engage > 0.25)
	_stamp(LOCK, Vector2(120, 57), _data.lock[lock_frame])
	var seat := roundi(5.0 * engage)
	if phase == &"complete":
		seat += roundi(3.0 * smoothstep(1, 6, _frame))
	elif phase == &"fail" and _action == 6:
		seat = _frame % 2
	for i in 2:
		var sign_ := 1 - i * 2
		_stamp(JAWS, Vector2(142 + i * 60 + sign_ * seat, 66), _data.jaws[i])
		for k in 2:
			var valve := 0
			var kind := "transfer" if k == 0 else "drain"
			if _action == 2 + 2 * k + i:
				valve = (_frame % 2) if phase == &"fail" else roundi(sin(_age * PI / _clip.duration) * 6.0)
			elif k == 0 and i == 0 and phase == &"complete":
				valve = clampi(_frame - 5, 0, 4)
			_stamp(ROTORS, _point(kind + "_valves", i) - Vector2(20, 20), _data.rotors[kind][valve])
	var spin := 0
	if phase == &"transfer":
		spin = posmod(_frame * (1 if _action == 2 else -1), 16)
	elif phase == &"complete":
		spin = roundi(pow(maxf(0.0, _frame - 6.0), 1.45) * 0.65) % 16
	_stamp(ROTORS, Vector2(164, 145), _data.rotors.pump[spin])


func _label(x: float, baseline: float, label: String, size: int, color: Color) -> void:
	tanks.draw_string(FONT, Vector2(x - 160, baseline), label, HORIZONTAL_ALIGNMENT_CENTER, 320, size, color)


func _cooling_hint() -> String:
	if _seconds + 0.000001 < HINT_DELAY or complete or liters[0] == 4:
		return ""
	# Preserve either shortcut the player may have found: 1 + 3 or 5 - 1.
	if liters[0] == 1:
		if liters[1] == 3:
			return "转至左罐，把右罐的 3 格加到左罐的 1 格里。"
		return "保留左罐的 1 格，注满右罐就能凑齐 4 格。"
	if liters[1] == 2:
		if liters[0] == 5:
			return "转至右罐。右罐只能再装 1 格，左罐正好剩 4 格。"
		return "右罐只差 1 格就满了。保留这 2 格，注满左罐。"
	if liters[1] > 0:
		if liters[0] == 2:
			return "保留左罐的 2 格，排空右罐，给这 2 格腾地方。"
		return "先排空右罐，留出 3 格空间，再用它给左罐分流。"
	if liters[0] == 2:
		return "转至右罐，把这 2 格存进去，让右罐只空 1 格。"
	if liters[0] == 5:
		return "转至右罐，倒满右罐后，左罐就剩 2 格。"
	return "先注满左罐，再转至右罐，试着量出 2 格。"


func _draw_labels(opening: int, engage: float) -> void:
	_label(184, -20, "双罐冷却液调配装置", 15, GOLD)
	_label(184, 20, "目标", 11, GOLD)
	for i in 2:
		var text := "%s罐   %d / %d" % ["左" if i == 0 else "右", roundi(displayed[i]), CAPACITY[i]]
		var failed := phase == &"fail" and _action % 2 == i and _frame < 5
		_label(96 + 176 * i, 20, text, 12, Color("ff7252") if failed else BLUE)
	for i in _buttons.size():
		var button := _buttons[i]
		var state := int(button.has_focus() or button.is_hovered())
		if i == 6:
			state = int(engage > 0.5)
		if button.button_pressed or i == _pending or (i == _action and (_frame <= 4 or phase == &"complete")):
			state = 2
		if phase == &"fail" and _action == i and _frame < 6:
			state = 3
		var lit := 1.0 if opening >= 12 + i / 2 else 0.4
		_stamp(HANDLES, button.position, _data.handles[i][state], Color(lit, lit, lit))
		if i == 6 and state < 2 and (button.is_hovered() or button.has_focus()):
			tanks.draw_line(button.position + Vector2(12, 4), button.position + Vector2(86, 4), GOLD)
		var center := button.get_rect().get_center().floor()
		if i < 6:
			center.x += 7 - (i % 2) * 14
		var color := [IDLE, GOLD, BLUE, Color("ff9e73")][state] as Color
		var text: String = LABELS[i]
		if i == 6:
			if phase == &"complete":
				text = "输送中" if _frame < 23 else "已接通"
			elif engage < 0.5:
				color = Color("94a5b7") if state != 3 else color
			else:
				color = BLUE
		_label(center.x, center.y + 4 + int(state == 2), text, 11, color * Color(lit, lit, lit))
	var tip := "左罐留 4 格后启动循环。转移到一罐空或另一罐满为止。"
	if phase == &"fail":
		tip = "阀门受阻" if _action < 6 else "左罐需要恰好 4 格冷却液"
	elif phase == &"complete":
		tip = "冷却液输送中…"
	elif engage > 0.5:
		tip = "左罐已就位，可以启动循环。"
	var color_tip := GOLD if phase == &"fail" or engage > 0.5 else IDLE
	if phase == &"idle" or phase in MOVES:
		var hint := _cooling_hint()
		if not hint.is_empty():
			tip = hint
			color_tip = BLUE
	_label(184, 279, tip, 11, color_tip)
	_label(184, 296, "方向键选择    %s / 左键操作    Esc 返回" % BINDINGS.action_label(&"interact", true), 10, Color("aabed3"))
