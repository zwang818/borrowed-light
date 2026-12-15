extends Node2D
## The deck projects the encounter's real time slices. Only the short cooling
## marks outlive an attack. They carry no collision, signals or damage.
const PLAN := preload("../four_phase/attacks.gd")
const B := preload("../four_phase/balance.gd")
const BANK := preload("atlas_player.gd")
const ATLAS := "scan/scan"
const BEAMS := [&"eyes", &"search", &"service_laser"]
const INK := Color("100f1d")
const RED := Color("ff543d")
const HOT := Color("ff8a36")
const WHITE := Color("fff9d5")
const GUIDE := Color("80efeb")
const COOL_TIME := 1.15
const MAX_MARKS := 144

var bank: BANK
var marks: Array[Dictionary] = []
var _boss
var _plan: PLAN
var _last_time := -1.0
var _clock := 0.0


func bind(host: Node2D, sheets: BANK) -> void:
	name = "DeckScan"
	_boss = host
	bank = sheets
	z_index = 9
	material = bank.unlit
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	host.attacks.scan_rendered = true
	host.service.laser.scan_rendered = true


func reset() -> void:
	_plan = null
	_last_time = -1.0
	_clock = 0.0
	marks.clear()
	queue_redraw()


func step(delta: float) -> void:
	var next: PLAN = _boss.service.laser if _boss.phase == _boss.Phase.MAINTAIN else _boss.attacks
	if _boss.phase in [_boss.Phase.TRANSITION, _boss.Phase.SHUTDOWN, _boss.Phase.PLAYER_DOWN, _boss.Phase.STANDBY]:
		if _plan != null or not marks.is_empty():
			reset()
		return
	_clock += delta
	var aged := not marks.is_empty()
	for i in range(marks.size() - 1, -1, -1):
		if _clock >= marks[i].end:
			marks.remove_at(i)
	var drawing := next.name_id in PLAN.SCAN_SWEEPS or next.name_id in BEAMS
	if not drawing:
		if _plan != null or aged:
			queue_redraw()
		_plan = null
		_last_time = -1.0
		return
	if _plan != next or not next.firing or next.time < _last_time:
		_last_time = -1.0
	_plan = next
	if _plan.firing:
		_emit_contacts()
		_last_time = _plan.time
	queue_redraw()


func _emit_contacts() -> void:
	var kind := _plan.name_id
	if kind in BEAMS:
		if _last_time >= 0:
			return
		for i in _plan._ends.size():
			var start := _plan._lines[i]
			var ray := start.direction_to(_plan._ends[i])
			# The emitter is high above the gate. Sample only the section over steel.
			var entry := start
			var end := _plan._ends[i]
			var nearest := INF
			var farthest := -1.0
			for j in 4:
				var edge := _plan._deck_polygon
				var hit: Variant = Geometry2D.segment_intersects_segment(start, _plan._ends[i], edge[j], edge[(j + 1) % 4])
				if hit is Vector2:
					var dist := start.distance_to(hit)
					if dist < nearest and not _plan.deck.has_point(start):
						entry = hit
						nearest = dist
					if dist > farthest:
						end = hit
						farthest = dist
			if farthest < 0.0 or entry.distance_to(end) < 6.0:
				continue
			var inset := minf(26.0, entry.distance_to(end) * 0.20)
			_trail(entry + ray * inset, end - ray * inset, _plan.length, 1.0 if kind != &"eyes" else 0.76, i, false)
		_boss.room.request_shake(3.3 if kind != &"service_laser" else 2.0, 0.105)
		return
	var rows := kind == &"rows"
	var vertical := kind in [&"blackout", &"columns"]
	var fired := false
	for i in _plan.slices.size():
		var slice := _plan.slices[i]
		if _last_time >= slice.start or _plan.time < slice.start:
			continue
		var rect := _bounds(slice.polygon)
		var center := rect.get_center()
		var half := Vector2(0, rect.size.y * 0.455) if vertical else Vector2(rect.size.x * 0.47, 0)
		_trail(center - half, center + half, maxf(0, slice.end - _plan.time), 1.42 if rows else 0.96, i, vertical)
		fired = true
	if fired and (rows or _last_time < 0.0):
		_boss.room.request_shake(4.6 if rows else 3.4, 0.12)
		_boss.effects.sound(&"impact", 0.80 if rows else 1.1, -12.0)
	elif fired and kind == &"blackout" and _plan.time >= _plan.slices[-1].start:
		_boss.room.request_shake(2.4, 0.09)
		_boss.effects.sound(&"vent", 1.12, -17.0)


static func _bounds(polygon: PackedVector2Array) -> Rect2:
	var rect := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		rect = rect.expand(point)
	return rect


func _trail(a: Vector2, b: Vector2, heat: float, size: float, salt: int, compressed: bool) -> void:
	var count := maxi(2, roundi(a.distance_to(b) / (126.0 if compressed else 83.0)))
	var axis := a.direction_to(b)
	for n in count:
		# Fixed seeds keep marks planted when the camera shakes or zooms.
		var seed := (n * 53 + salt * 29) % 89
		var jitter := (seed / 89.0 - 0.5) * 0.66
		var point := a.lerp(b, (n + 0.5 + jitter) / count)
		var scatter := (float((seed * 13) % 31) - 15.0) * size
		point += axis.orthogonal() * scatter
		if not _plan.deck.has_point(point) or _plan.safe_lane.has_point(point):
			continue
		if marks.size() >= MAX_MARKS:
			marks.pop_front()
		var strength := (0.76 + (seed % 7) * 0.064) * size
		var wait := minf(heat * 0.62, 0.02 * (seed % 7))
		marks.append({"at":point.round(), "dir":axis, "seed":seed, "size":strength,
			"born":_clock + wait, "cool":_clock + heat, "end":_clock + heat + COOL_TIME,
			"clip":"impact" if (n + salt) % 3 == 0 else "drag"})


func _draw() -> void:
	if _plan != null:
		match _plan.name_id:
			&"rows": _rows()
			&"bands": _bands()
			&"blackout", &"columns": _close_lanes()
			&"search", &"service_laser", &"eyes": _laser_footprint()
	for mark in marks:
		_draw_mark(mark)


func _draw_mark(mark: Dictionary) -> void:
	var age: float = _clock - mark.born
	if age < 0:
		return
	var cold: float = _clock - mark.cool
	var p: Vector2 = mark.at
	var size: float = mark.size
	var seed: int = mark.seed
	var line: Vector2 = mark.dir * size * (13.0 + seed % 16)
	var alpha := 1.0 - smoothstep(0.06, COOL_TIME, cold)
	if cold >= 0.0:
		# Only ash and cooling metal survive the dangerous frame. No red border.
		var notch: Vector2 = mark.dir.orthogonal() * float(seed % 13 - 6)
		var gouge := PackedVector2Array([p - line, p - line * 0.33 + notch,
			p + line * 0.2 - notch, p + line])
		draw_polyline(gouge, Color(INK, 0.84 * alpha), size * 9.0)
		draw_polyline(gouge, Color("a34d32", 0.80 * alpha), size * 2.8)
		var tail := cold - float(seed % 5) * 0.034
		bank.stamp(self, ATLAS, "embers", p, tail, size, 0.0, alpha)
		if seed % 2 == 0:
			bank.stamp(self, ATLAS, "smoke", p, tail + 0.05, size * 1.36, 0.0, 0.86 * alpha)
	if cold < 0.13:
		bank.stamp(self, ATLAS, mark.clip, p, age, size, 0.0, 1.0 - smoothstep(0.0, 0.13, cold))


# Gapped copper rails warn from the edges. Only the next band winds up.
func _rows() -> void:
	for i in _plan.slices.size():
		var slice := _plan.slices[i]
		var box := _bounds(slice.polygon)
		var active: bool = _plan.firing and _plan.time >= slice.start
		if active and _plan.time >= slice.end:
			continue
		var lead: float = slice.start - _plan.time
		var charge := 1.0 - smoothstep(0.0, 0.72, lead) if _plan.firing else _charge()
		var imminent: bool = lead <= 0.72
		var left := Vector2(box.position.x, box.get_center().y)
		var right := Vector2(box.end.x, left.y)
		if not imminent:
			for end in [left, right]:
				draw_dashed_line(end + Vector2.UP * 64, end + Vector2.DOWN * 64, Color(RED, 0.42), 4, 12)
			continue
		if active:
			var t: float = clampf((_plan.time - slice.start) / (slice.end - slice.start), 0, 1)
			_burn(box, t)
			var sweep := Vector2.DOWN * lerpf(-box.size.y * 0.38, box.size.y * 0.38, t)
			_filament(left + sweep, right + sweep, 21.0, t, i)
			_furnace(left + sweep, 1.0)
			_furnace(right + sweep, 1.0)
			for j in 9:
				var pos := left.lerp(right, (j + 0.5) / 9.0) + sweep
				bank.stamp(self, ATLAS, "drag", pos, 0.034 + t * 0.28, 1.15)
		else:
			_warning(box, charge)
			for side in [-1, 1]:
				var origin := left if side < 0 else right
				_furnace(origin, charge)
				for j in 3:
					var drift := fposmod(_clock * 2.0 + j / 3.0, 1.0)
					_chevron(origin + Vector2(-side * (34 + drift * 116.0), 0), -side, Color(RED, 1.0 - drift))
			# Converging sparks at the top and bottom are a countdown, not extra hitboxes.
			for y in [box.position.y + 3, box.end.y - 3]:
				var span := box.size.x * 0.5 * charge
				for dir in [-1, 1]:
					var start := Vector2(box.get_center().x - dir * box.size.x * 0.5, y)
					draw_line(start, start + Vector2(dir * span, 0), HOT, 4.0)


func _bands() -> void:
	if _plan.slices.size() < 2:
		return
	# Two columns from the palm. Preview each as a single channel, then light
	# up exactly the tile currently touched by the descending beam.
	for side in 2:
		var channel := _bounds(_plan.slices[side].polygon)
		channel.size.y = _plan.deck.size.y
		var head := channel.position.y
		for j in range(side, _plan.slices.size(), 2):
			var slice := _plan.slices[j]
			var box := _bounds(slice.polygon)
			if _plan.time < slice.start:
				break
			head = box.end.y
			if _plan.time < slice.end:
				var t: float = (_plan.time - slice.start) / (slice.end - slice.start)
				_burn(box, t)
				var a := box.position + Vector2(0, box.size.y * t)
				_filament(a, a + Vector2.RIGHT * box.size.x, 16.0, t, j)
		if head < channel.end.y:
			_warning(Rect2(channel.position.x, head, channel.size.x, channel.end.y - head), _charge())
			var p := Vector2(channel.get_center().x, head + 10.0)
			draw_line(_plan.source, p, Color(RED, 0.65), 3)
			_furnace(p, _charge())


func _close_lanes() -> void:
	var gap := _plan.safe_lane
	var deck := _plan.deck
	var src: Vector2 = _boss.rig.anchor(&"lens")
	var top := deck.position.y
	var bottom := deck.end.y
	for direction: int in [1, -1]:
		var lip := gap.position.x if direction > 0 else gap.end.x
		var outer := deck.position.x if direction > 0 else deck.end.x
		var front := outer
		var progress := 0.0
		for i in range(0 if direction > 0 else 1, _plan.slices.size(), 2):
			var slice := _plan.slices[i]
			if not _plan.firing or _plan.time < slice.start:
				break
			var rect := _bounds(slice.polygon)
			var duration: float = slice.end - slice.start
			var t := clampf((_plan.time - slice.start) / duration, 0.0, 1.0)
			if t < 1.0:
				_burn(rect, t)
			# The leading edge never outruns the active tile. The preceding one
			# can remain hot while the contact edge is advancing to its neighbour.
			var next_start: float = _plan.slices[i+2].start if i + 2 < _plan.slices.size() else slice.end
			var advance := clampf((_plan.time - slice.start) / maxf(next_start - slice.start, 0.01), 0, 1)
			progress = t
			front = lerpf(rect.position.x, rect.end.x, advance if direction > 0 else 1.0 - advance)
		front = clampf(front, minf(outer, lip), maxf(outer, lip))
		var area := Rect2(minf(front, lip), top, absf(front - lip), deck.size.y)
		if area.size.x > 1.0:
			draw_rect(area, Color(RED, 0.045 + 0.04 * _charge()))
			for y in [top, bottom]:
				draw_dashed_line(Vector2(front, y), Vector2(lip, y), Color(RED, 0.76), 3, 17)
			if area.size.x > 80:
				for j in 3:
					var u := fposmod(_clock * 1.3 + j / 3.0, 1.0)
					var x := front + direction * (22.0 + u * minf(118, area.size.x - 45))
					for y in [top + 70, bottom - 70]:
						_chevron(Vector2(x,y), direction, Color(RED, (1.0 - u) * 0.92))
		var a := Vector2(front, top)
		var b := Vector2(front, bottom)
		if _plan.name_id == &"blackout":
			draw_line(src, a, Color(RED, 0.16), 15)
			draw_line(src, a, Color(HOT, 0.78 if _plan.firing else 0.46), 3.5)
		if _plan.firing:
			_filament(a, b, 16.0, progress, direction)
			for i in 5:
				var spark_at := a.lerp(b, 0.10 + i * 0.20)
				var u := fposmod(_plan.time * 3.1 + i * 0.37, 1.0)
				bank.stamp(self, ATLAS, "drag", spark_at, 0.024 + u * 0.3, 0.92, -direction * 0.48)
		else:
			draw_line(a, b, Color(RED, 0.38), 13)
			draw_line(a, b, RED, 4)
		_furnace(a, _charge())
		_furnace(b, _charge())
		# Delimit the safe corridor independently of the moving front.
		draw_dashed_line(Vector2(lip, top), Vector2(lip, bottom), GUIDE, 3, 15)
		for y in [top + 44, bottom - 44]:
			_chevron(Vector2(lip + direction * 24, y), direction, GUIDE)


func _charge() -> float:
	return 1.0 if _plan.firing else 0.3 + 0.7 * _plan.warm if _plan.locked else 0.3 * _plan.warm


func _warning(rect: Rect2, power: float) -> void:
	draw_rect(rect, Color(RED, 0.065 + 0.10 * power))
	draw_rect(rect, Color(INK, 0.9), false, 7)
	draw_rect(rect, Color(RED, 0.84), false, 3.0)
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var dir: Vector2 = (rect.get_center() - corner).sign()
		var p: Vector2 = corner + dir * 6
		draw_polyline(PackedVector2Array([p + Vector2(dir.x * 23, 0), p, p + Vector2(0, dir.y * 20)]), HOT, 4)


func _burn(rect: Rect2, t: float) -> void:
	var pulse := 1.0 - smoothstep(0.0, 0.40, t)
	draw_rect(rect, Color(1.0, 0.16, 0.035, 0.24 + 0.17 * pulse))
	draw_rect(rect, Color(HOT, 0.85), false, 3.0)


func _chevron(p: Vector2, dir: int, tint: Color) -> void:
	draw_polyline(PackedVector2Array([p + Vector2(-dir*11,-13), p, p + Vector2(-dir*11,13)]), tint, 5.0)


func _furnace(p: Vector2, strength: float) -> void:
	bank.halo(self,p,Vector2(70, 55) * (0.55 + strength),Color(1,0.28,0.04,0.75))
	var r := 8.0 + 4.0 * strength
	var flare := 1.8 + 0.5 * sin(_clock * 34.0 + p.x * 0.1)
	draw_circle(p, r * 1.5, Color(RED, 0.68))
	draw_circle(p, r, HOT)
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		draw_line(p - axis * r * flare, p + axis * r * flare, Color(WHITE, 0.86), 2.5)
	draw_circle(p, r * 0.55, WHITE)


func _filament(a: Vector2, b: Vector2, width: float, t: float, seed: int) -> void:
	var hot := width * (1.18 - 0.35 * t)
	draw_line(a, b, Color(RED, 0.14), hot * 5.0)
	draw_line(a, b, Color(RED, 0.44), hot * 2.45)
	draw_line(a, b, HOT, hot * 1.04)
	draw_line(a, b, WHITE, hot * 0.46)
	var normal := a.direction_to(b).orthogonal()
	for edge in [-1,1]:
		var points := PackedVector2Array()
		var n := maxi(4, roundi(a.distance_to(b) / 30.0))
		for j in n + 1:
			var phase := floorf(_clock * 24.0) + seed * 2.8
			var spark := sin(j * 7.77 + phase) * 0.34 + sin(j*j * 12.87 + phase * edge) * 0.41
			points.append((a.lerp(b, float(j) / n) + normal * hot * edge * (0.84 + spark)).round())
		draw_polyline(points,Color(WHITE, 0.79),2.5)


func _laser_footprint() -> void:
	if not _plan.firing:
		return
	var search := _plan.name_id == &"search"
	var hot_floor := search and _plan.time >= B.SEARCH_BEAM_TIME
	if hot_floor:
		for region in _plan._plan:
			draw_colored_polygon(region, Color(1, 0.23, 0.03, 0.23))
			var border := region.duplicate()
			border.append(region[0])
			draw_polyline(border, RED, 3.5)
	# The search beam leaves a damaging strip until the end of this strike.
	# When that ends, the independent mark batch fades over a cold floor.
	if hot_floor:
		var axis := _plan.source.direction_to(_plan._ends[0])
		var normal := axis.orthogonal()
		for mark in marks:
			if mark.cool <= _clock:
				continue
			var p: Vector2 = mark.at
			var u := fposmod(_plan.time * 2.75 + mark.seed * 0.37, 1.0)
			var size: float = mark.size
			draw_line(p - axis * 36.0, p + axis * 36.0, Color(RED, 0.61), 11.0)
			bank.halo(self,p,Vector2(56,52),Color(1.0,0.26,0.04,0.56))
			bank.stamp(self, ATLAS, "drag", p + normal * 7.0, u * 0.30, size * 0.94)
