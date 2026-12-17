extends Node2D
## Physical traces on the deck. The hand pass paints the hot fragments in front.
## Everything uses the combat clock, so pausing never separates a print from its fist.

const INK := Color("070d1c")
const STEEL := Color("79859b")
const EMBER := Color("ff792d")
const LIGHT := Color("ffdfa0")
const GROUND_TIME := 3.55

var _marks: Array[Dictionary] = []
var _bank
var _boss


func setup(boss: Node2D, bank: RefCounted) -> void:
	_boss = boss
	_bank = bank
	z_index = 2 # Above the tiles and seats, behind the wrists, warnings and player.
	material = bank.unlit
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func reset() -> void:
	_marks.clear()
	queue_redraw()


func hit(at: Vector2, strength: float, caught: bool) -> void:
	_marks.append({"at": at, "power": strength, "age": 0.0, "caught": caught,
		"seed": fposmod(at.x * 0.073 + at.y * 0.047, TAU)})


func advance(delta: float) -> void:
	for i in range(_marks.size() - 1, -1, -1):
		var mark := _marks[i]
		mark.age += delta
		if mark.age >= (0.8 if mark.caught else GROUND_TIME):
			_marks.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for mark in _marks:
		if not mark.caught:
			_dent(mark.at, mark.age, mark.power, mark.seed)
		if mark.age < 0.46:
			_dust(mark.at, mark.age, mark.power, mark.seed)
	if _boss.form != _boss.Form.PALMS or _boss.attack_name not in _boss.B.PALM_DROPS:
		return
	if _boss.phase not in [_boss.Phase.WINDUP, _boss.Phase.LOCKED, _boss.Phase.STRIKE]:
		return
	var fixed: bool = _boss.phase != _boss.Phase.WINDUP
	var left: bool = _boss.hand_side < 0
	var at: Vector2 = _boss.target
	var palm: Vector2 = _boss.rig.anchor(&"left_contact" if left else &"right_contact")
	var descent := 1.0 - smoothstep(0.0, 580.0, at.y - palm.y)
	var alpha := 1.0 if fixed else smoothstep(0.0, 0.24, _boss.elapsed)
	_bank.halo(self, at, Vector2(212, 81) * (1.0 - 0.29 * descent), Color(INK, alpha * (0.34 + 0.58 * descent)))
	if _boss.phase == _boss.Phase.LOCKED:
		var speed := smoothstep(0.0, 0.14, 0.17 - (_boss.duration - _boss.elapsed))
		# Brief bright edges on the descending steel, above the warning.
		if speed > 0:
			for i in 6:
				var edge := palm + Vector2((85 + i * 6) * (-1 if i % 2 else 1), -43 - 17 * (i % 3))
				var length := speed * (143.0 - 12.0 * i)
				draw_line(edge, edge - Vector2(0, length), Color("bbcce6", 0.31 * speed), 3.0)


func _dent(at: Vector2, t: float, power: float, seed: float) -> void:
	var fade := 1.0 - smoothstep(0.53, GROUND_TIME, t)
	var spread := power * lerpf(0.52, 1.0, smoothstep(0, 0.085, t))
	_bank.halo(self, at, Vector2(173, 68) * spread, Color(INK, 0.88 * fade))
	# Broken blue edges catch light briefly. Dark creases outlast the sparks.
	for i in 13:
		var angle := i * 2.4 + seed
		var axis := Vector2(cos(angle), 0.48 * sin(angle)) * spread
		var radius := 143.0 + 38.0 * sin(11.0 * i + seed)
		var p := at + axis * 25.0
		var q := at + axis * (radius * 0.68) + Vector2(10, -7) * cos(i * 6.73)
		var r := at + axis * radius
		var tip := r + axis * 26.0 + Vector2(-7, 9) * sin(i * 24.0)
		draw_line(p, q, Color(INK, fade), 6)
		draw_line(q, r, Color(INK, fade), 4)
		draw_line(r, tip, Color(INK, fade), 2)
		draw_line(q + Vector2.DOWN * 3, r + Vector2.DOWN * 3, Color(STEEL, 0.38 * fade), 2)
		if t < 0.38:
			draw_line(q.lerp(r, 0.28), r, Color(EMBER, 1.0 - smoothstep(0.04, 0.38, t)), 3)


func _dust(at: Vector2, t: float, power: float, seed: float) -> void:
	var u := t / 0.46
	var wave := 1.0 - pow(1.0 - u, 3.0)
	var fade := 1.0 - smoothstep(0.02, 0.43, t)
	var radius := lerpf(74.0, 259.0, wave) * power
	for i in 18:
		var angle := i * TAU / 18 + seed
		var axis := Vector2(cos(angle), 0.39 * sin(angle))
		var p := at + axis * (radius + 21.0 * sin(i * 13.2))
		p.y -= u * (25.0 + 21.0 * cos(i * 17.9))
		var size := Vector2(61, 32) * (0.45 + 0.82 * wave)
		_bank.halo(self, p, size, Color("bcc3ce", fade * 0.47))
		if t < 0.17:
			var end := angle + 0.12 + 0.11 * sin(i * 2.15)
			var next := Vector2(cos(end), 0.39 * sin(end))
			draw_line(at + axis * radius, at + next * radius, Color(LIGHT, 0.82 * (1.0 - t / 0.17)), 6.0)


func draw_debris(front: Node2D) -> void:
	for mark in _marks:
		var t: float = mark.age
		if t >= 0.8:
			continue
		var at: Vector2 = mark.at
		var power: float = mark.power
		var flash := 1.0 - smoothstep(0.025, 0.16, t)
		if flash > 0.0:
			_bank.halo(front, at + Vector2.UP * 12, Vector2(258, 109) * power, Color("ff922e", flash * 0.84))
			_bank.halo(front, at, Vector2(145, 36) * power, Color("ffebae", flash))
			front.draw_line(at - Vector2(73,0), at + Vector2(73,0), Color("fff2cf", flash), 7.0)
		# The cradle throws sparks from both jaws instead of cracking under the fist.
		for i in (30 if mark.caught else 22):
			var v: float = mark.seed + 41.73 * i
			var age := t - 0.025 * (1.0 + sin(v))
			var life := 0.42 + 0.23 * cos(v * 5.9)
			if age < 0 or age > life:
				continue
			var side := -1.0 if i % 2 == 0 else 1.0
			var origin := at + Vector2(side * (103 if mark.caught else 68), 13.0 * sin(v * 9.7))
			var velocity := Vector2(side * (467.0 + 251.0 * sin(v * 4.3)), -315.0 - 219.0 * cos(v * 1.77)) * power
			var pos := origin + velocity * age + Vector2.DOWN * 815.0 * age * age
			var alpha := 1.0 - smoothstep(0.22, 1.0, age / life)
			if i % 4 == 2:
				front.draw_set_transform(pos.round(), side * age * 16.0 + v, Vector2.ONE)
				front.draw_rect(Rect2(-9,-6,18,12), Color(INK, alpha))
				front.draw_rect(Rect2(-8,-5,14,5), Color(STEEL, alpha))
				front.draw_set_transform(Vector2.ZERO)
			else:
				var tail := pos - (velocity + Vector2.DOWN * 1630.0 * age) * minf(age, 0.042)
				front.draw_line(tail, pos, Color(EMBER, alpha), 5.0)
				front.draw_line(tail.lerp(pos, 0.53), pos, Color(LIGHT, alpha), 3.0)
				front.draw_rect(Rect2(pos.round() - Vector2(3,3), Vector2(7,7)), Color(LIGHT, alpha))
