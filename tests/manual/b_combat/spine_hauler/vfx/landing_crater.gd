extends Node2D
## PixelFX heavy-landing dust rings, retimed for the spine deck. The plate and
## debris stay on the landing mark while the seven body sections move away.

const DUST_RING := preload("res://addons/pixelfx_particles/fx/impacts/_dustring.gdshader")
const RING_SIZE := Vector2(260, 158)
const OUTLINE_SIZE := Vector2(57, 36)
const SETTLE_TIME := 1.15
const DUST := Color("#d0b7a5")
const METAL := [Color("#82716c"), Color("#9b8881"), Color("#5e5055"), Color("#ae9185")]

class Chip:
	var start: Vector2
	var landing: Vector2
	var delay: float
	var flight: float
	var lift: float
	var size: float
	var angle: float
	var roll: float
	var tone: Color

var age := -1.0
var _rim := PackedVector2Array()
var _cracks: Array[PackedVector2Array] = []
var _scuffs := PackedVector2Array()
var _chips: Array[Chip] = []
var _rings: Array[ColorRect] = []
var _dust: ImageTexture
var _up := Vector2.UP


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in 2:
		var ring := ColorRect.new()
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ring.position = -RING_SIZE * 0.5
		ring.size = RING_SIZE
		ring.z_index = 1
		var material := ShaderMaterial.new()
		material.shader = DUST_RING
		material.set_shader_parameter("size", RING_SIZE)
		material.set_shader_parameter("color", Color("#aa8f86"))
		material.set_shader_parameter("lite", DUST)
		material.set_shader_parameter("translucent", true)
		material.set_shader_parameter("squash", 0.54 if i == 0 else 0.60)
		material.set_shader_parameter("ph", 1.9 + i * 2.2)
		ring.material = material
		add_child(ring)
		_rings.append(ring)
	_dust = _dust_texture()
	reset()


func stamp(at: Vector2, deck_y: Vector2) -> void:
	reset()
	position = at
	_up = global_transform.basis_xform_inv(Vector2.UP).normalized()
	age = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 22971
	for i in 24:
		var angle := TAU * i / 24.0
		var radius := Vector2.from_angle(angle) * OUTLINE_SIZE
		_rim.append((radius * rng.randf_range(0.81, 1.14)).round())
	for i in [0, 3, 6, 10, 14, 18, 21]:
		var edge := _rim[i]
		var outward := edge.normalized()
		var side := outward.orthogonal()
		var limit := rng.randf_range(10.0, 29.0)
		var root := edge * 0.84
		var elbow := (edge + outward * limit * 0.44 + side * rng.randf_range(-7.0, 7.0)).round()
		var tip := (edge + outward * limit).round()
		_cracks.append(PackedVector2Array([root.round(), edge, elbow, tip]))
		if i % 3 == 0:
			_cracks.append(PackedVector2Array([elbow, (elbow + outward * 6.0 - side * 9.0).round()]))
	for i in 42:
		var at_rim := Vector2.from_angle(rng.randf_range(0.0, TAU)) * OUTLINE_SIZE
		_scuffs.append((at_rim * rng.randf_range(0.68, 1.7)).round())
	for i in 26:
		var direction := Vector2.from_angle(TAU * i / 26.0 + rng.randf_range(-0.15, 0.15))
		var chip := Chip.new()
		chip.start = direction * Vector2(28.0, 18.0) * rng.randf_range(0.58, 1.35)
		chip.landing = direction * Vector2(102.0, 69.0) * rng.randf_range(0.70, 1.35)
		chip.landing.y = clampf(chip.landing.y, deck_y.x - at.y + 7.0, deck_y.y - at.y - 7.0)
		chip.delay = rng.randf_range(0.0, 0.10)
		chip.flight = rng.randf_range(0.23, 0.52)
		chip.lift = rng.randf_range(15.0, 43.0)
		chip.size = rng.randf_range(3.2, 5.0) if i % 3 == 0 else rng.randf_range(1.1, 2.7)
		chip.angle = rng.randf_range(-PI, PI)
		chip.roll = rng.randf_range(-7.0, 7.0)
		chip.tone = METAL[i % METAL.size()]
		_chips.append(chip)
	_update_dust()
	set_physics_process(true)
	queue_redraw()


func reset() -> void:
	age = -1.0
	_rim.clear()
	_cracks.clear()
	_scuffs.clear()
	_chips.clear()
	for ring in _rings:
		ring.hide()
	set_physics_process(false)
	queue_redraw()


func _physics_process(delta: float) -> void:
	age = minf(age + delta, SETTLE_TIME)
	_update_dust()
	queue_redraw()
	if age >= SETTLE_TIME:
		set_physics_process(false)


func _update_dust() -> void:
	for i in _rings.size():
		var ring := _rings[i]
		var delay := 0.0 if i == 0 else 0.105
		var time := (age - delay) / (0.48 if i == 0 else 0.70)
		ring.visible = time >= 0.0 and time < 1.0
		if not ring.visible:
			continue
		var material := ring.material as ShaderMaterial
		var reach := 108.0 if i == 0 else 77.0
		material.set_shader_parameter("radius", lerpf(23.0, reach, 1.0 - pow(1.0 - time, 2.4)))
		material.set_shader_parameter("w", lerpf(13.0, 23.0, time))
		material.set_shader_parameter("brk", smoothstep(0.22, 0.92, time) * 0.74)
		var alpha := (0.72 if i == 0 else 0.52) * smoothstep(0.0, 0.12, time) * pow(1.0 - time, 1.2)
		material.set_shader_parameter("alpha", alpha)


func _draw() -> void:
	if age < 0.0:
		return
	_draw_plate()
	_draw_kicked_dust()
	for i in _chips.size():
		_draw_chip(_chips[i], i)


func _draw_plate() -> void:
	var flash := 1.0 - smoothstep(0.025, 0.24, age)
	for i in _scuffs.size():
		var tint := Color("#524149a6") if i % 3 == 0 else Color("#b69887a0")
		var size := Vector2(2 + i % 3, 1 + i % 2)
		draw_rect(Rect2(_scuffs[i], size), tint)
	for crack in _cracks:
		draw_polyline(crack, Color("#3d2c32d9"), 2.2)
		draw_line(crack[0] + Vector2.DOWN, crack[1] + Vector2.DOWN, Color("#a38b79"), 1.0)

	draw_colored_polygon(_rim, Color("#34282bdc"))
	var inner := PackedVector2Array()
	for at in _rim:
		inner.append((at * 0.67 + Vector2(1.0, 4.0)).round())
	draw_colored_polygon(inner, Color("#211b24a8"))
	for i in _rim.size():
		var next := (i + 1) % _rim.size()
		var a := _rim[i]
		var b := _rim[next]
		var lip := Color("#826c65dd") if a.y < 4.0 else Color("#55444ae0")
		if i % 5 == 0:
			lip = lip.darkened(0.22)
		draw_colored_polygon(PackedVector2Array([a, b, inner[next], inner[i]]), lip)
		if i % 4 != 2:
			var light := Color("#b09987") if a.y < 6.0 else Color("#84716a")
			draw_line(a.lerp(b, 0.16), a.lerp(b, 0.88), light, 1.6)
			if flash > 0.0 and i % 3 == 0:
				draw_line(a, a.lerp(b, 0.60), Color("#ffc78c", flash * 0.81), 2.0)
	for i in range(2, _rim.size(), 3):
		draw_line(inner[i] * 0.57, inner[i], Color("#3c3039"), 1.4)
	for i in [1, 4, 9, 13, 20]:
		var edge := _rim[i]
		var tangent := edge.normalized().orthogonal()
		var folded := (edge * 1.12 + tangent * 5.0).round()
		var hinge := _rim[i + 1].lerp(edge, 0.76)
		draw_colored_polygon(PackedVector2Array([edge, folded, hinge]), Color("#8e766a"))
		draw_line(folded, hinge, Color("#bda18b"), 1.2)


func _draw_kicked_dust() -> void:
	if age > 0.68:
		return
	for i in 11:
		var time := (age - float(i % 4) * 0.022) / (0.48 + float(i % 3) * 0.05)
		if time <= 0.0 or time >= 1.0:
			continue
		var edge := _rim[(i * 7 + 1) % _rim.size()]
		var drift := 1.0 - pow(1.0 - time, 2.2)
		var center := edge * lerpf(0.64, 1.61, drift) + _up * (5.0 + time * 11.0)
		var size := Vector2(17, 10).lerp(Vector2(36, 20), drift)
		var alpha := smoothstep(0.0, 0.18, time) * pow(1.0 - time, 1.08) * (0.96 if i % 3 == 0 else 0.76)
		draw_texture_rect(_dust, Rect2((center - size * 0.5).round(), size), false, Color(DUST, alpha))


func _draw_chip(chip: Chip, index: int) -> void:
	var time := age - chip.delay
	if time < 0.0:
		return
	var first_hop := clampf(time / chip.flight, 0.0, 1.0)
	var second_hop := clampf((time - chip.flight) / (chip.flight * 0.47), 0.0, 1.0)
	var height := 4.0 * chip.lift * (first_hop * (1.0 - first_hop) + second_hop * (1.0 - second_hop) * 0.20)
	var slide := lerpf(0.0, 0.89, first_hop) + 0.11 * second_hop
	var floor_at := chip.start.lerp(chip.landing, slide)
	var visual := (floor_at + _up * height).round()
	draw_rect(Rect2(floor_at.round() - Vector2(chip.size, 0.0), Vector2(chip.size * 2.0, 1.5)), Color("#2017217d"))
	var angle := chip.angle + chip.roll * minf(time, chip.flight * 1.47)
	var along := Vector2.from_angle(angle) * chip.size
	var grain := along.orthogonal() * 0.60
	var face := PackedVector2Array([visual - along, visual + grain, visual + along, visual - grain * 0.96])
	draw_colored_polygon(face, chip.tone.darkened(0.24))
	var gleam := lerpf(0.48, 0.22, smoothstep(0.05, 0.50, time))
	draw_line(face[0], face[3], chip.tone.lightened(gleam), 1.2)
	var dust_age := time - chip.flight
	if index % 3 == 0 and dust_age >= 0.0 and dust_age < 0.41:
		var amount := dust_age / 0.41
		var size := Vector2(17.0, 10.0).lerp(Vector2(29.0, 17.0), amount)
		var drifting := floor_at.lerp(chip.landing, amount) + _up * (1.0 + amount * 8.0)
		var alpha := smoothstep(0.0, 0.16, amount) * (1.0 - amount) * 0.81
		draw_texture_rect(_dust, Rect2((drifting - size * 0.5).round(), size), false, Color(DUST, alpha))


func _dust_texture() -> ImageTexture:
	var image := Image.create_empty(21, 13, false, Image.FORMAT_RGBA8)
	for y in 13:
		for x in 21:
			var point := Vector2(x - 10.0, y - 6.0)
			var lower := 1.0 - (point / Vector2(9.5, 4.8)).length()
			var upper := 1.0 - ((point + Vector2(2.4, 2.2)) / Vector2(6.5, 3.8)).length()
			var grain := sin(x * 8.63 + y * 3.14) * 0.10
			var alpha := smoothstep(0.0, 0.56, maxf(lower, upper * 0.84) + grain)
			var light := 0.96 - 0.13 * smoothstep(0.0, 5.0, float(y))
			image.set_pixel(x, y, Color(light, light, light, alpha))
	return ImageTexture.create_from_image(image)
