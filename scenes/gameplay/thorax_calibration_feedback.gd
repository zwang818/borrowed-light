extends Label

const WARN_DISTANCE := 200.0
const ARC_DISTANCE := 120.0
const RIM := Vector2(231, 99)
const CENTRE := Vector2(150, 95)
# Only trace obscured warning edges across the outer armour. No overlays on reel faces.
const ARMOUR := [
	[Vector2(-79, 7), Vector2(49, 7), Vector2(49, 183), Vector2(-79, 183)],
	[Vector2(251, 7), Vector2(379, 7), Vector2(379, 183), Vector2(251, 183)],
]

var _player: Node2D
var _encounter
var _art: Node2D
var _watching := false
var _clock := 0.0
var _dock := Vector2.ONE
var _rim := Node2D.new()
var _obscured: Array[PackedVector2Array] = []
var danger_directions: Array[Vector2] = []
var _separations: Array[float] = []
var _telegraphs: Array[bool] = []
var _mix_level := 0.0
var _music: AudioStreamPlayer
var _music_db: float
var _music_mode: ProcessMode
var _sources: Array[Node] = []

const SFX := {
	&"unlatch": [preload("res://assets/audio/mechanicals/03_bulkhead_unlock.wav"), 1.36, -14.0],
	&"slide": [preload("res://assets/audio/mechanicals/07_duct_slide.wav"), 1.43, -16.0],
	&"stop": [preload("res://assets/audio/mechanicals/08_duct_latch.wav"), 0.88, -13.0],
	&"slot_live": [preload("res://assets/audio/mechanicals/06_terminal_power.wav"), 1.40, -20.0],
	&"clamp": [preload("res://assets/audio/mechanicals/08_duct_latch.wav"), 1.21, -9.0],
	&"lamp_on": [preload("res://assets/audio/mechanicals/01_connector_seat.wav"), 1.48, -14.0],
	&"miss": [preload("res://assets/audio/mechanicals/scatter_dry_fire.wav"), 0.86, -9.0],
	&"sparks": [preload("res://assets/audio/mechanicals/disconnect_contact.wav"), 1.31, -11.0],
	&"relay": [preload("res://assets/audio/mechanicals/01_connector_seat.wav"), 1.12, -14.0],
	&"fill": [preload("res://assets/audio/mechanicals/06_terminal_power.wav"), 0.88, -11.0],
	&"release": [preload("res://assets/audio/mechanicals/02_gripper_extend.wav"), 1.30, -15.0],
	&"power_on": [preload("res://assets/audio/mechanicals/02_shell_hit.wav"), 0.72, -5.0],
	&"settle": [preload("res://assets/audio/mechanicals/10_arm_assembly_complete.wav"), 1.10, -14.0],
	&"shut": [preload("res://assets/audio/mechanicals/08_duct_latch.wav"), 1.0, -12.0]
}


func _ready() -> void:
	theme = preload("res://scenes/gameplay/spine_flow_theme.tres")
	process_physics_priority = 110
	text = "菱形对槽时按空格或左键扣合    移动、Esc 或右键撤离"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -54
	offset_bottom = -16
	add_theme_constant_override("outline_size", 5)
	get_parent().cue.connect(_play_cue)
	_art = get_parent().get_node("Artwork")
	_rim.name = "CalibratorDanger"
	_art.add_child(_rim)
	_rim.draw.connect(_draw_danger)
	set_physics_process(false)
	get_viewport().size_changed.connect(_layout)


func bind_hunt(player: Node2D, encounter: Node2D) -> void:
	_player = player
	_encounter = encounter


func show_panel() -> void:
	_watching = true
	_clock = 0.0
	_mix_level = 0.0
	# Only duck this room's mix. Do not touch the player's bus settings.
	_music = _player.get_parent().get_node_or_null("ThoraxMusic") as AudioStreamPlayer
	if _music != null:
		_music_db = _music.volume_db
		_music_mode = _music.process_mode
		_music.process_mode = Node.PROCESS_MODE_ALWAYS
		_music.stream_paused = false
	for actor in _encounter._actors_by_circuit.values():
		if actor.hunt != null:
			_sources.append(actor.hunt.fx)
	_apply_mix()
	# Dock on opening and keep the position fixed through all three attempts.
	# This leaves the ground at the player's feet visible during actual attacks.
	var screen := get_viewport_rect().size
	var feet := _player.get_global_transform_with_canvas().origin
	_dock.x = -1.0 if feet.x > screen.x * 0.56 else 1.0
	_dock.y = -1.0 if feet.y > screen.y * 0.57 else 1.0
	_art.modulate.a = 1.0
	get_parent().get_node("Shade").modulate.a = 1.0
	_layout()
	show()
	set_physics_process(true)
	_update_directions()


func _layout() -> void:
	if not get_parent().is_open():
		return
	var size := get_viewport_rect().size
	var scale_px := minf(size.x / 1070.0, size.y / 600.0)
	var margin := Vector2(260, 158) * scale_px
	var centre := size * 0.5 + (size * 0.5 - margin) * _dock
	_art.scale = Vector2.ONE * scale_px
	_art.position = (centre - CENTRE * scale_px).round()
	add_theme_font_size_override("font_size", maxi(11, roundi(14 * scale_px)))
	var width := maxf(438.0, 470.0 * scale_px)
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 0.0
	anchor_bottom = 0.0
	offset_left = clampf(centre.x - width * 0.5, 0.0, maxf(0.0, size.x - width))
	offset_right = offset_left + width
	offset_top = centre.y + 114.0 * scale_px
	offset_bottom = offset_top + 26.0 * scale_px


func _physics_process(_delta: float) -> void:
	var delta: float = get_parent().CLOCK.real_delta()
	_clock += delta
	_mix_level = get_parent().focus
	if _watching:
		_update_directions()
	_apply_mix()
	if not _watching and _mix_level <= 0.0:
		_stop_mix()


func _apply_mix() -> void:
	var blend := smoothstep(0.0, 1.0, _mix_level)
	if is_instance_valid(_music):
		_music.volume_db = _music_db - 7.5 * blend
	for source in _sources:
		if is_instance_valid(source):
			source.set_calibration_mix(blend)


func _stop_mix() -> void:
	set_physics_process(false)
	_mix_level = 0.0
	_apply_mix()
	if is_instance_valid(_music):
		_music.process_mode = _music_mode
	_music = null
	_sources.clear()


func _exit_tree() -> void:
	_stop_mix()


func _update_directions() -> void:
	danger_directions.clear()
	_separations.clear()
	_telegraphs.clear()
	_obscured.clear()
	var feet := _player.get_global_transform_with_canvas().origin
	var to_art := _art.get_global_transform_with_canvas().affine_inverse()
	for actor: Node2D in _encounter._actors_by_circuit.values():
		if not actor.is_visible_in_tree() or actor.get_encounter_state() in [&"waiting", &"entering_pipe", &"retreat"]:
			continue
		var distance := actor.global_position.distance_to(_player.global_position)
		if distance > 320.0:
			continue
		var areas: Array = actor.hunt_warning_areas()
		for polygon: PackedVector2Array in areas:
			if polygon.size() < 3:
				continue
			var path: PackedVector2Array = to_art * actor.get_canvas_transform() * polygon
			path.append(path[0])
			for plate in ARMOUR:
				_obscured.append_array(Geometry2D.intersect_polyline_with_polygon(path, PackedVector2Array(plate)))
		if distance >= WARN_DISTANCE:
			continue
		var direction := feet.direction_to(actor.get_global_transform_with_canvas().origin)
		danger_directions.append(Vector2.UP if direction.is_zero_approx() else direction)
		_separations.append(distance)
		_telegraphs.append(not areas.is_empty())
	_rim.queue_redraw()


func _draw_danger() -> void:
	for line in _obscured:
		if line.size() >= 2:
			_rim.draw_polyline(line, Color("290c16"), 5)
			_rim.draw_polyline(line, Color("ff7143"), 2)
	for i in danger_directions.size():
		var d := danger_directions[i]
		var close := _separations[i] < ARC_DISTANCE
		var contact := d / maxf(absf(d.x) / RIM.x, absf(d.y) / RIM.y)
		var normal := Vector2(signf(d.x), 0.0) if absf(contact.x) >= RIM.x - 0.1 else Vector2(0.0, signf(d.y))
		var tangent := normal.orthogonal()
		var pulse := 0.5 + 0.5 * sin(_clock * (16.0 if close else 8.0) + i)
		var edge := CENTRE + contact
		if normal.x != 0.0:
			edge.y = clampf(edge.y, 26.0, 146.0)
		else:
			edge.x = clampf(edge.x, -36.0, 336.0)
		var extent := tangent * (40.0 + 8.0 * pulse)
		_rim.draw_line(edge - extent, edge + extent, Color(0.26,0.027,0.055,0.56 + 0.24 * pulse), 11)
		_rim.draw_line(edge - extent, edge + extent, Color(1,0.19,0.12,0.55 + 0.4 * pulse), 3)
		var centre := edge + normal * 9.0
		var marker := PackedVector2Array([centre - tangent * 9.0, centre + d * 11.0, centre + tangent * 9.0])
		_rim.draw_polyline(marker, Color("290c16"), 7)
		_rim.draw_polyline(marker, Color("ffe092") if _telegraphs[i] else Color("ff6142"), 3)
		if close and fmod(_clock + i * 0.1, 0.27) < 0.16:
			var arc := PackedVector2Array()
			for j in 13:
				var branch := (int(_clock * 24.0) * 11 + j * 7 + i) % 13 - 6
				arc.append(edge + tangent * (j - 6) * 6.0 + normal * branch)
			_rim.draw_polyline(arc, Color("316d86"), 5)
			_rim.draw_polyline(arc, Color("d2fcff"), 2)


func release_panel() -> void:
	_watching = false
	danger_directions.clear()
	_obscured.clear()
	_rim.queue_redraw()
	_art.modulate.a = 0.7
	hide()


func reset_feedback() -> void:
	if not is_node_ready():
		return
	release_panel()
	_stop_mix()
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.queue_free()


func _play_cue(event: StringName, reel: int) -> void:
	if not SFX.has(event) or DisplayServer.get_name() == "headless":
		return
	var sound := AudioStreamPlayer.new()
	var data: Array = SFX[event]
	sound.stream = data[0]
	sound.pitch_scale = data[1] + maxf(0, reel) * 0.08
	sound.volume_db = data[2]
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()
