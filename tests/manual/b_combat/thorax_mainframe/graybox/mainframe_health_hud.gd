extends "res://scenes/gameplay/spine_hauler_health_hud.gd"
## The boss supplies the permanent durability, active sockets and counter clock.
## Temporary repairs and the focus never add health to the meter.
const B := preload("../four_phase/balance.gd")
const PLATE := Color("0a171bf7")
const EDGE := Color("617975")
const BRASS := Color("cc9659")
const LIVE := Color("7be5e3")
const LIT := Color("ffe5b2")
const VOID_CELL := Color("182327")
const REVEAL := 0.45
const TRAIL := 0.25
const BREAK_TIME := 0.20
const BOSS_NAME := "胸腔维护总机"
const PIXELS := {
	"pin":["..11111..",".1233321.","123222321","132111231","132141231","132111231","122222221",".1222221.","..11111.."],
	"latch":["..11111..",".1322231.",".12...21.","112111211","133333321","122141221","122111221","112222211","..11111.."],
	"palm":["...111...","..13221..",".1324221.","132111221","124141421","122111221",".1224221.","..12221..","...111..."],
	"relay":["....111..","11.13221.","13112221.","121.111..","121112211","122233321","111122211","..12..21.","..11..11."],
	"focus":["..11.11..",".12...21.","12..4..21","1..232..1","..43434..","1..232..1","12..4..21",".12...21.","..11.11.."],
	"core":["..11111..",".1333331.","112222211","121333121","121444121","121222121","112222211",".1222221.","..11111.."],
	"cracked":["..11111..",".132.221.","1221.1221","121.11121","11..21.11","12111..21","1221.1221",".121.221.","..11111.."]
}

var boss
var targets: Array[Dictionary] = []
var counter_left := 0.0
var counter_duration := 0.0
var _entry := 0.0
var _form := 0
var _latch := 0.0
var _flash := {}
var _breaks := {}
var _trail_start := 0.0
var _trail_now := 0.0


func _ready() -> void:
	super._ready()
	_bold.base_font = SPINE_THEME.default_font


func bind(actor) -> void:
	boss = actor
	boss.weapon_contact.connect(_contact)


func reset() -> void:
	super.reset()
	_entry = 0.0
	_form = 0
	_latch = 0.0
	_flash.clear()
	_breaks.clear()
	targets.clear()
	counter_duration = 0.0
	counter_left = 0.0


func _contact(key: StringName, _weapon: StringName, amount: int, _at: Vector2) -> void:
	if amount <= 0 and not (key == &"gate_focus" and boss.phase == boss.Phase.UNLOCK):
		return
	_flash[key] = 0.11
	if key in boss.PINS and boss.pin_health[boss.PINS.find(key)] <= 0:
		_breaks[key] = BREAK_TIME


func show_battle_hp(hp: Vector2i) -> void:
	if hp.y != _maximum_health:
		configure(hp.y, [B.OVERLOAD_AT, B.CORE_HP, B.CORE_HP + B.PALM_HP + 2])
	if _form != boss.form:
		if _form != 0: _latch = 0.32
		_form = boss.form
	_sample()
	if health == hp.x and (visible or hp.x == 0):
		return
	if not visible:
		_entry = 0.0
		modulate.a = 0.0
		_trail_now = hp.x
		_trail_health = hp.x
	_update_health(hp.x)
	_trail_start = maxf(_trail_now, health)
	if _hit_left > 0.0: _hit_left = TRAIL
	set_process(true)
	queue_redraw()
	if health == 0:
		_victory_fade = create_tween()
		_victory_fade.tween_interval(TRAIL)
		_victory_fade.tween_property(self, "modulate:a", 0.0, 0.36)
		_victory_fade.tween_callback(hide)
		_victory_fade.tween_callback(set_process.bind(false))


func _target(id: StringName, kind: String, broken: bool, repairing := false, revived := false) -> void:
	targets.append({"id":id, "kind":kind, "broken":broken, "live":boss._vulnerable(id),
		"repairing":repairing, "revived":revived})


func _sample() -> void:
	targets.clear()
	counter_duration = 0.0
	counter_left = 0.0
	if boss.phase in [boss.Phase.SHUTDOWN, boss.Phase.STOPPED, boss.Phase.PLAYER_DOWN, boss.Phase.TRANSITION]:
		return
	if boss.phase in [boss.Phase.WRIST_LOCK, boss.Phase.PALM_LOCK, boss.Phase.FOCUS, boss.Phase.EXPOSED]:
		counter_duration = boss.duration
		counter_left = maxf(0.0, boss.duration - boss.elapsed)
	match boss.form:
		boss.Form.PALMS:
			for i in boss.PINS.size():
				_target(boss.PINS[i], "pin", boss.pin_health[i] <= 0)
		boss.Form.PULSE:
			for i in boss.LATCHES.size():
				_target(boss.LATCHES[i], "latch", (boss.latches & (1 << i)) == 0)
			_target(&"palm", "palm", boss.palm_health <= 0)
		boss.Form.MAINTENANCE:
			var service = boss.service
			if not service.active or service.deployment < 1.0: return
			for i in service.sides.size():
				var side: Dictionary = service.sides[i]
				var vulnerable: bool = service.vulnerable(i)
				_target(service.IDS[i],"relay",side.state == "broken",
					side.state == "repair" and vulnerable, side.revived and side.state != "broken")
				if vulnerable and side.state == "open":
					counter_duration = service._window(side)
					counter_left = maxf(0.0, service.SHUTTER + counter_duration - side.age)
		boss.Form.OVERLOAD:
			if boss.phase in [boss.Phase.DOCK, boss.Phase.FOCUS, boss.Phase.UNLOCK, boss.Phase.FOCUS_MISSED]:
				_target(&"gate_focus", "focus", boss.phase == boss.Phase.UNLOCK)
			_target(&"core", "core", boss.health <= 0)


func _process(delta: float) -> void:
	if not visible: return
	_sample()
	_entry = minf(REVEAL, _entry + delta)
	if health > 0:
		modulate.a = smoothstep(0.0, REVEAL, _entry)
	_pulse_time += delta
	_latch = maxf(0.0, _latch - delta)
	_hit_left = maxf(0.0, _hit_left - delta)
	_trail_now = lerpf(health, _trail_start, _hit_left / TRAIL)
	for timers in [_flash, _breaks]:
		for key in timers.keys():
			timers[key] -= delta
			if timers[key] <= 0: timers.erase(key)
	queue_redraw()


func _scale_factor() -> float:
	return minf(minf(size.x / 922.0, size.y / 648.0), 1.7)


func caption_top() -> float:
	return ceilf(62.0 * _scale_factor())


func _draw() -> void:
	if _maximum_health <= 0: return
	var unit := _scale_factor()
	draw_set_transform(Vector2(roundf(size.x * 0.5), 0), 0, Vector2.ONE * unit)
	var radius := roundf(size.x * 0.205 / unit)
	var text_width := _bold.get_string_size(BOSS_NAME,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
	_draw_text(_bold,Vector2(-text_width*0.5,21),BOSS_NAME,17,TITLE,4)
	for dir in [-1,1]:
		var start := Vector2(dir * (text_width * 0.5 + 9),15)
		draw_line(start, Vector2(dir * (radius-14),15), Color("425859"),1.0)
		draw_rect(Rect2(start-Vector2(1,1),Vector2(3,3)),BRASS)
	var shell := PackedVector2Array([Vector2(-radius,27),Vector2(radius,27),
		Vector2(radius,34),Vector2(radius-6,40),Vector2(-radius+6,40),Vector2(-radius,34)])
	draw_colored_polygon(shell,PLATE)
	shell.append(shell[0])
	draw_polyline(shell,EDGE,1.1)
	for dir in [-1,1]:
		draw_rect(Rect2(dir*(radius-7)-2,30,4,4),BRASS)
		draw_rect(Rect2(dir*(radius-7)-2,30,4,1),LIT)
	_draw_strip(radius-13)
	var origin := -12 * (targets.size()-1)
	for i in targets.size():
		_draw_target(targets[i], Vector2(origin+i*24,51))
	if counter_duration > 0.0:
		var w := 90.0
		var x := targets.size()*12.0+10.0
		draw_rect(Rect2(x-2,47,w+4,8),PLATE)
		draw_rect(Rect2(x,49,w,4),EDGE.darkened(0.4))
		draw_rect(Rect2(x,49,w*counter_left/counter_duration,4),LIVE)


func _draw_strip(half: float) -> void:
	var width := (half*2 - (_maximum_health-1)*CELL_SPACING - _phase_breaks.size()*PHASE_SPACING) / _maximum_health
	var x := -half
	var progress := _entry / REVEAL
	for i in _maximum_health:
		if i in _phase_breaks:
			var pulse := sin(PI * _latch / 0.32)
			draw_rect(Rect2(x+1,28,2,11),BRASS.lerp(LIT,pulse))
			x += PHASE_SPACING
		var cell := Rect2(x,30,width,7)
		if i < health and i < progress * health:
			var upper := Color("e9a454").lerp(Color("ba6740"),float(i)/_maximum_health)
			draw_rect(cell,upper)
			draw_rect(Rect2(x,35,width,2),Color("975637"))
			draw_rect(Rect2(x,30,width,1),LIT)
		else:
			draw_rect(cell,VOID_CELL)
			if i < _trail_now and _hit_left > 0.0:
				cell.size.x *= minf(1.0,_trail_now-i)
				var flash := maxf(0.0,(_hit_left-0.17)/0.08)
				draw_rect(cell,SHADOW_HIGH.lerp(HIT,flash))
		x += width + CELL_SPACING


func _draw_target(info: Dictionary, center: Vector2) -> void:
	var lines: Array = PIXELS["cracked" if info.broken else info.kind]
	var color := BRASS
	if info.live: color = LIVE
	if info.broken: color = Color("4a565a")
	elif info.revived and not info.live: color = Color("fc7c58")
	if info.repairing:
		color = color.lerp(Color.WHITE, 0.5+0.5*sin(_pulse_time*16))
	if _flash.has(info.id): color = Color.WHITE
	var palette := [Color.TRANSPARENT,PLATE,color.darkened(0.38),color,color.lightened(0.4)]
	var break_left: float = _breaks.get(info.id,0.0)
	for y in 9:
		for x in 9:
			var n := int(lines[y][x]) if lines[y][x] != "." else 0
			if n == 0: continue
			var pos := center + Vector2(2*x-9,2*y-9)
			if break_left>0.0:
				pos.x += signf(x - 4.0)*sin(PI * break_left / BREAK_TIME)*2.5
			draw_rect(Rect2(pos,Vector2(2,2)),palette[n])
