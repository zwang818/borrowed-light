extends Node2D
## Generator art is driven by the saved three-state flow. Only the interaction
## handler spends pressure and only the real thermal contact commits ignition.
signal output_in_transit(active: bool)
const PLAYER := preload("res://scenes/gameplay/thorax_thermal_player.gd")
const PIPE := preload("res://scenes/gameplay/thorax_pressure_pipe.gd")
const MACHINE := preload("res://assets/sprites/environment/thorax/generator/machine.png")
const MASK := preload("res://assets/sprites/environment/thorax/generator/fluid_mask.png")
const LIQUID := preload("res://assets/sprites/interactables/thorax_cooling/spinal_fluid.gdshader")
const SPARK := preload("res://addons/pixelfx_particles/fx/impacts/hit-spark.tscn")
const ORIGIN := Vector2(40, 88)
const IGNITER := Vector2(40, 70)
const VALVE := Vector2(55, 11)
const BODY := Vector2(80, 104)
const RATE := 24.0
const FILLED_LEVEL := 25.0 / 27.0
const GLASS := Vector4(31, 33, 18, 27)
const PORT := IGNITER - ORIGIN
const WHEEL := Vector2(65,47)
const LAMPS := [Vector2(25,42),Vector2(25,48),Vector2(25,54)]
const WINDOWS := [Vector2(66,62),Vector2(66,55),Vector2(66,39)]
enum Layer { SHADOW, FIXED, ROTOR, GLASS_REFLECTION, FRONT, IGNITION, LAMPS, INTAKE, NEEDLE, SPRING, VALVE_CAP }
var state := PLAYER.GeneratorState.EMPTY
var commit_ignition: Callable
var _pipe := PIPE.new(true)
var _fluid := ShaderMaterial.new()
var _front := Node2D.new()
var _sparks: Node2D
var _timer := 0.0
var _ticks := 0
var _fill := -1
var _ignite := -1
var _vent := -1
var _vent_at := 96
var _running := 0
var _primed := false
var _committing := false
var _holding_output := false
var _rotor := 0.0
var _rotation_at_start := 0.0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pipe.show_behind_parent = true
	add_child(_pipe)
	var liquid := Sprite2D.new()
	liquid.name = "Liquid"
	liquid.texture = MASK
	liquid.position = -ORIGIN
	liquid.centered = false
	_fluid.shader = LIQUID
	_fluid.set_shader_parameter("liquid_rect", GLASS)
	liquid.material = _fluid
	add_child(liquid)
	_front.name = "GlassAndControls"
	_front.draw.connect(_draw_face)
	add_child(_front)
	_random.randomize()
	restore_state(state, true)


func get_generator_state() -> int:
	return state


func get_generator_ignition_point() -> Vector2:
	return to_global(PORT)


func try_start_generator() -> bool:
	if state != PLAYER.GeneratorState.FILLED or _committing or not commit_ignition.is_valid():
		return false
	# The save callback may synchronously refresh the room.
	_committing = true
	var committed: bool = commit_ignition.call()
	_committing = false
	if not committed:
		_primed = false
		return false
	state = PLAYER.GeneratorState.RUNNING
	_fill = -1
	_ignite = 0
	_primed = false
	_running = 0
	_rotation_at_start = _rotor
	_hold_output(true)
	_pipe.sound(&"fire", PORT, -6.0)
	_sync_layers()
	return true


func restore_state(value: int, force := false) -> void:
	if not force and state == value:
		return
	state = value as PLAYER.GeneratorState
	if _committing and state == PLAYER.GeneratorState.RUNNING:
		return
	_fill = -1
	_ignite = -1
	_primed = false
	_running = 0
	_vent = -1
	_rotor = 0
	_vent_at = _random.randi_range(72, 144)
	stop_audio()
	_hold_output(false)
	if state == PLAYER.GeneratorState.RUNNING:
		_pipe.sound(&"motor", Vector2.ZERO, -19.0)
	_sync_layers()


func play_fill() -> void:
	if state != PLAYER.GeneratorState.FILLED or _fill >= 0:
		return
	_fill = 0
	_pipe.sound(&"valve", WHEEL - ORIGIN, -9.5)
	_sync_layers()


func on_ignition_burst(target: Node2D) -> void:
	if target == self and state == PLAYER.GeneratorState.FILLED:
		# The nozzle is live. The contact flash waits for the ray to arrive.
		_primed = true
		_fill = -1
		_sync_layers()


func on_ignition_finished(target: Node2D, success: bool) -> void:
	if target == self and not success:
		_primed = false
		_sync_layers()


func stop_audio() -> void:
	_pipe.hush()
	if is_instance_valid(_sparks):
		_sparks.queue_free()
		_sparks = null


func _hold_output(value: bool) -> void:
	if _holding_output != value:
		_holding_output = value
		output_in_transit.emit(value)


func _process(delta: float) -> void:
	_timer += delta * RATE
	if _timer < 1.0:
		return
	while _timer >= 1.0:
		_timer -= 1.0
		_tick()
	_sync_layers()


func _tick() -> void:
	_ticks += 1
	if _vent >= 0:
		_vent += 1
		if _vent >= 18:
			_vent = -1
	if _fill >= 0:
		_fill += 1
		match _fill:
			5: _pipe.sound(&"feed", WHEEL - ORIGIN, -6.5)
			27: _pipe.sound(&"valve", WHEEL - ORIGIN, -14.0, 1.18)
			30: _fill = -1
	if _ignite >= 0:
		_ignite += 1
		match _ignite:
			4: _contact_sparks()
			19: _pipe.sound(&"motor", Vector2.ZERO, -19.0)
			26: _start_vent()
			35:
				_hold_output(false)
				_pipe.sound(&"on", Vector2(-108,-91), -11.0)
			36:
				_ignite = -1
				_vent_at = _random.randi_range(72, 144)
		if _ignite >= 0:
			_rotor = _rotation_at_start + TAU * pow(clampf((_ignite-17.0)/18.0,0.0,1.0),2.0) * 0.75
	elif state == PLAYER.GeneratorState.RUNNING:
		_running += 1
		_rotor = fposmod(_rotor + TAU / 12.0, TAU)
		if _running >= _vent_at:
			_start_vent()
			_vent_at = _running + _random.randi_range(72, 144)


func _start_vent() -> void:
	_vent = 0
	_pipe.sound(&"hiss", VALVE - ORIGIN, -10.0)


func _contact_sparks() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sparks := SPARK.instantiate()
	sparks.position = PORT
	sparks.rotation = -0.5
	sparks.scale = Vector2(0.48, 0.47)
	sparks.light = 0.48
	sparks.show_actor = false
	sparks.finished.connect(sparks.queue_free)
	add_child(sparks)
	_sparks = sparks


func _heat() -> float:
	if state != PLAYER.GeneratorState.RUNNING:
		return 0.0
	return 1.0 if _ignite < 0 else smoothstep(3.0, 18.0, _ignite)


func _level() -> float:
	if state == PLAYER.GeneratorState.EMPTY:
		return 0.0
	if _fill < 0:
		return FILLED_LEVEL
	return FILLED_LEVEL * smoothstep(11.0,22.0,_fill) + sin(clampf((_fill-22.0)/7.0,0.0,1.0)*TAU)*0.036


func _supply() -> float:
	if state != PLAYER.GeneratorState.RUNNING:
		return 0.0
	return 1.0 if _ignite < 0 else clampf((_ignite-30.0)/5.0,0.0,1.0)


func _sync_layers() -> void:
	var inlet := smoothstep(10.0,13.0,_fill) * (1.0 - smoothstep(21.0,27.0,_fill))
	_fluid.set_shader_parameter("level", _level())
	_fluid.set_shader_parameter("heat", _heat())
	_fluid.set_shader_parameter("inlet", inlet)
	_fluid.set_shader_parameter("agitation", inlet)
	_fluid.set_shader_parameter("seconds", _ticks / RATE)
	_fluid.set_shader_parameter("loop_seconds", 1.5 if state == PLAYER.GeneratorState.FILLED else 2.0)
	_pipe.set_flow(_supply(), (_running % 48) / 32.0 - 0.2)
	queue_redraw()
	_front.queue_redraw()


func _part(on: Node2D, layer: Layer, pivot := Vector2.ZERO, angle := 0.0, shift := Vector2.ZERO, stretch := Vector2.ONE) -> void:
	on.draw_set_transform(pivot - ORIGIN + shift, angle, stretch)
	var uv := Rect2(Vector2(layer % 4, floori(layer / 4.0))*BODY, BODY)
	var tint := Color.WHITE
	if layer == Layer.FIXED:
		tint = Color("c6c9cf")
	elif layer == Layer.IGNITION:
		tint = Color("8b898c").lerp(Color("fbe1c1"),_heat())
	elif layer == Layer.GLASS_REFLECTION:
		tint = Color(0.8,0.92,1.0,0.62)
	on.draw_texture_rect_region(MACHINE, Rect2(-pivot, BODY), uv, tint)
	on.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw() -> void:
	_part(self, Layer.SHADOW)
	_part(self, Layer.FIXED)
	_part(self, Layer.ROTOR, Vector2(40,49), _rotor)


func _light(p: Vector2, col: Color, strength: float, r := 1.5) -> void:
	if strength <= 0.0: return
	var spot := p - ORIGIN
	_front.draw_circle(spot, r+1.5, Color(col, 0.16*strength))
	_front.draw_circle(spot, r, Color(col, strength))
	if strength > 0.7:
		_front.draw_rect(Rect2(spot-Vector2.ONE,Vector2(2,1)),Color("fff0c0"))


func _draw_face() -> void:
	_part(_front, Layer.GLASS_REFLECTION)
	_part(_front, Layer.FRONT)
	var running := state == PLAYER.GeneratorState.RUNNING
	var active := running and _ignite < 0
	var period := 36 if state == PLAYER.GeneratorState.FILLED else 48
	var pulse := sin((_ticks % period) * TAU/period)
	var wheel := smoothstep(0.0,4.0,_fill) - smoothstep(26.0,29.0,_fill)
	var charge := _heat()
	var pressure := _level()*0.29 + charge*0.44
	if _fill >= 0: pressure *= smoothstep(22.0,26.0,_fill)
	if running: pressure += 0.021 * sin(_ticks*TAU/12.0)
	elif state == PLAYER.GeneratorState.FILLED: pressure += 0.009 * sin(_ticks*TAU/9.0)
	_part(_front, Layer.NEEDLE, Vector2(27,16), deg_to_rad(240.0*pressure))
	_part(_front, Layer.INTAKE, WHEEL, -wheel*2.57, Vector2(0,-roundf(wheel)))
	var lift := 0.0
	if _vent >= 0:
		lift = 3.0*(smoothstep(0,3,_vent)-smoothstep(10,14,_vent))
		if _vent == 15: lift = 1.0
	_part(_front, Layer.VALVE_CAP, VALVE, 0.0, Vector2(0, -roundf(lift)))
	_part(_front, Layer.SPRING, Vector2(55,18), 0.0, Vector2.ZERO, Vector2(1.0,1.0+lift/7.0))
	_part(_front, Layer.LAMPS)
	_part(_front, Layer.IGNITION, IGNITER, 0.0, Vector2.ZERO,
		Vector2.ONE*(1.0 - 0.11*(smoothstep(3,6,_ignite)-smoothstep(7,11,_ignite))))
	for i in 3:
		var charge_lamp := float(_fill >= 5+2*i and _fill < 27)
		_light(WINDOWS[i], Color("75f9fd"), charge_lamp, 1.3)
		var lit := 0.0
		if i == 0: lit = 0.66 + pulse * 0.29
		elif i == 1: lit = _level()
		else: lit = _supply()
		_light(LAMPS[i], Color("65eff4") if i==1 else Color("ffb448"), lit)
	if running:
		var flash := 1.0-smoothstep(0.0,4.0,_ignite) if not active else 0.0
		_light(IGNITER, Color("ff662c").lerp(Color("fffde3"),flash), 0.85 + 0.12*pulse, 3.4+flash*3.2)
		for side in [-1,1]:
			_front.draw_line(PORT+Vector2(side*9,-2),PORT+Vector2(side*7,4),
				Color(1.0,0.35,0.07,charge*0.82),1.5)
	elif state == PLAYER.GeneratorState.FILLED:
		_light(IGNITER, Color("ffb448"), 1.0 if _primed else _level()*(0.68+0.30*sin(_ticks*TAU/36.0)), 4.0 if _primed else 2.1)
	if _vent >= 0:
		PIPE.steam(_front, VALVE - ORIGIN + Vector2.UP*lift, _vent / 18.0, 55.0, 0.92)
	elif state == PLAYER.GeneratorState.EMPTY:
		PIPE.steam(_front, VALVE - ORIGIN, (_ticks % 48) / 24.0, 26.0, 0.17)
