extends Node2D
## Extra maintenance branch on the local copy of the LeftNearLight circuit.
## Distance along this copper bus drives both the bright front and each fixture.
const SPEED := 1240.0
const RUN := [
	Vector2(458,950), Vector2(458,1022), Vector2(503,1067), Vector2(503,1114),
	Vector2(463,1154), Vector2(515,1206), Vector2(644,1206), Vector2(801,1206),
	Vector2(955,1206), Vector2(993,1168), Vector2(993,1141), Vector2(993,1052),
	Vector2(955,1014), Vector2(921,1014), Vector2(765,1014), Vector2(615,1014)
]
const LAMP_INDEX := [2, 4, 6, 7, 10, 11, 13, 14, 15]
const NATIVE_LAMPS := {2:"B04",7:"B05",11:"B06"}
const STYLE := [2, 1, 0, 1, 1, 2, 0, 0, 2]
const FIXTURE := preload("res://scenes/levels/thorax/thorax_zone_fixture.gd")
const RELAY := preload("res://assets/audio/mechanicals/01_connector_seat.wav")

var _fixtures: Array[Node2D] = []
var _distances: Array[float] = [0.0]
var _front := -1.0
var _next := 0
var _drag: Array[Dictionary] = []
var _clock := 0.0
var _scratch := 0.0
var _actor: CharacterBody2D
var _relay := AudioStreamPlayer.new()


func configure(host: Node2D, cleaner: CharacterBody2D, texture: Texture2D) -> void:
	_actor = cleaner
	_relay.stream = RELAY
	_relay.volume_db = -22.0
	add_child(_relay)
	for i in range(1, RUN.size()):
		_distances.append(_distances.back() + RUN[i].distance_to(RUN[i-1]))
	for i in LAMP_INDEX.size():
		if NATIVE_LAMPS.has(LAMP_INDEX[i]):
			_fixtures.append(host.get_node("Map/Markers/LeftNearLight/" + NATIVE_LAMPS[LAMP_INDEX[i]]))
			continue
		var lamp := FIXTURE.new()
		lamp.style = STYLE[i]
		lamp.light_radius = 155.0 if lamp.style == 2 else 200.0
		lamp.energy_scale = 1.05
		lamp.z_index = 2
		lamp.texture_filter = TEXTURE_FILTER_NEAREST
		host.add_child(lamp)
		lamp.global_position = RUN[LAMP_INDEX[i]]
		lamp.configure_pool(texture)
		_fixtures.append(lamp)


func reset() -> void:
	_drag.clear()
	_clock = 0.0
	_scratch = 0.0
	_front = -1.0
	_next = 0
	_relay.stop()
	for fixture in _fixtures:
		fixture.set_powered(false, true)
	queue_redraw()


func energize() -> void:
	# pull_switch() commits the circuit immediately. Delay only the local lamp
	# fades until the front reaches their physical taps.
	for fixture in _fixtures:
		fixture.set_powered(false, true)
	_front = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_actor):
		return
	_clock += delta
	if _front >= 0.0:
		_front += SPEED * delta
		while _next < _fixtures.size() and _front >= _distances[LAMP_INDEX[_next]]:
			_fixtures[_next].set_powered(true, true)
			_relay.pitch_scale = 1.06 + 0.06 * _next
			if DisplayServer.get_name() != "headless" or OS.get_cmdline_args().has("--write-movie"):
				_relay.play()
			_next += 1
	if _actor.get_encounter_state() == &"stalk" and _actor.velocity.x < -2.0:
		_scratch -= delta
		if _scratch <= 0.0:
			_scratch = 0.16 + sin(_clock * 17.0) * 0.06
			for side in [-1,1]:
				_drag.append({"at": _actor.global_position + Vector2(-45,-1),
					"v": Vector2(24 + 17 * side, -27 + cos(_clock * 26) * side * 19), "age":0.0})
	for i in range(_drag.size()-1, -1, -1):
		_drag[i].age += delta
		if _drag[i].age > 0.23:
			_drag.remove_at(i)
	queue_redraw()


func _draw() -> void:
	if _distances.size() != RUN.size():
		return
	draw_polyline(PackedVector2Array(RUN), Color("080e19"), 6.0)
	draw_polyline(PackedVector2Array(RUN), Color("624331"), 3.0)
	draw_polyline(PackedVector2Array(RUN), Color("b17c48"), 1.0)
	for i in range(1, RUN.size()):
		var a: Vector2 = RUN[i-1]
		var b: Vector2 = RUN[i]
		var d := a.direction_to(b)
		var size := a.distance_to(b)
		var offset := 22.0
		while offset < size - 14.0:
			var p := a + d * offset
			var n := d.orthogonal() * 4.0
			draw_line(p-n,p+n,Color("0d131e"), 7.0)
			draw_line(p-n,p+n,Color("6d7585"), 3.0)
			offset += 49.0
		var local_front := _front - _distances[i-1]
		if local_front <= 0.0:
			continue
		var end := a + d * minf(local_front, size)
		draw_line(a, end, Color("248494"), 3.0)
		draw_line(a, end, Color("75e2db"), 1.0)
		if local_front < size + 85.0:
			draw_line(a + d * maxf(local_front - 85.0, 0.0), end, Color("b5fff1"), 3.0)
		if local_front <= size:
			draw_circle(end, 10.0, Color(0.15,0.85,1.0,0.28))
			draw_circle(end, 4.0, Color("e8ffff"))
	for s in _drag:
		var t: float = s.age
		var pos: Vector2 = s.at + s.v * t + Vector2(0.0, 142.0 * t * t)
		draw_line(pos.round(), (pos + Vector2(-3,1)).round(),Color(Color("ffbe6d"), 1.0-t/0.23), 1.3)
