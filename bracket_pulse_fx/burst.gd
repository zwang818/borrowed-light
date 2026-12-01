extends Node2D
## Muzzle and contact bursts. Keep the origin at the true event position.

enum Kind { MUZZLE, ACTOR, WALL }
const PISTOL := preload("res://addons/pixelfx_particles/fx/projectiles/muzzle-pistol.tscn")
const HIT := preload("res://addons/pixelfx_particles/fx/impacts/hit-spark.tscn")
const CHIPS := preload("res://bracket_pulse_fx/particles.gd")
const WALL_CLIP := CHIPS.WALL_CLIP
const HIT_STOP := 2.0 / 60.0

var kind := Kind.MUZZLE
var heavy := false
var _age := 0.0
var _impact: PfxEffect
var _loose: Array[GPUParticles2D] = []
var _pistol: Array[GPUParticles2D] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 6
	match kind:
		Kind.MUZZLE:
			_pistol_sparks()
			for side in [-1.0, 1.0]:
				_chips(5, 0.115, Vector2(0.45, side), 70.0, 220.0, CHIPS.COPPER, int(89 + side), 20.0)
		Kind.ACTOR:
			_impact = HIT.instantiate()
			_impact.show_actor = false
			_impact.scale = Vector2.ONE * (0.55 if heavy else 0.41)
			_impact.position.y = 20.0 * _impact.scale.y
			_impact.light = 0.40
			add_child(_impact)
			_impact.set_ramp("palette", PackedColorArray([
				Color("#10263b"), Color("#245d82"), Color("#3d91ba"),
				Color("#6de2fc"), Color("#d9faff"), Color("#ffffff"), Color("#ffffff")
			]))
			_chips(7 if heavy else 4, 0.14, Vector2.LEFT, 115.0, 220.0, CHIPS.COPPER, 4481, 49.0)
			if heavy:
				_impact.speed = 0.0
				for chips in _loose:
					chips.speed_scale = 0.0
		Kind.WALL:
			material = CHIPS.wall_clip(global_position, global_transform.x.normalized())
			for side in [-1.0, 1.0]:
				_chips(6, 0.145, Vector2(0.26, side), 85.0, 195.0, CHIPS.COPPER, int(780 + side), 13.0)
				_chips(4, 0.100, Vector2(0.22, side), 70.0, 145.0, CHIPS.CYAN, int(360 + side), 10.0)


func _pistol_sparks() -> void:
	var source := PISTOL.instantiate()
	for node_name in ["Sparks", "SparksLight"]:
		var p := source.get_node(node_name) as GPUParticles2D
		p.owner = null
		source.remove_child(p)
		p.scale = Vector2.ONE * 0.57
		p.position = Vector2(-1, 0)
		p.speed_scale = 1.26
		if node_name == "SparksLight":
			p.modulate.a = 0.42
		add_child(p)
		_pistol.append(p)
		p.restart(true)
	source.free()


func clip_to_wall(at: Vector2, normal: Vector2) -> void:
	var clip := CHIPS.wall_clip(at, normal)
	material = clip
	for chips in _loose:
		chips.material = clip
	for sparks in _pistol:
		var sparks_mat := sparks.material.duplicate() as ShaderMaterial
		sparks_mat.set_shader_parameter("pfx_clip_plane", clip.get_shader_parameter("pfx_clip_plane"))
		sparks.material = sparks_mat


func _chips(count: int, lifetime: float, direction: Vector2, v_min: float, v_max: float,
		ramp: Array, seed: int, spread: float) -> void:
	var p := CHIPS.make(count, lifetime, direction, v_min, v_max, ramp, seed, true, spread)
	if kind == Kind.WALL:
		p.position.x = 2.0
		p.local_coords = true
		p.use_parent_material = true
	add_child(p)
	p.restart(true)
	_loose.append(p)


func _process(delta: float) -> void:
	_age += delta
	if kind == Kind.ACTOR and heavy and _age >= HIT_STOP and _impact.speed == 0.0:
		_impact.speed = 1.0
		for chips in _loose:
			chips.speed_scale = 1.0
	queue_redraw()
	if _age >= (0.52 if kind != Kind.WALL else 0.16):
		queue_free()


func _draw() -> void:
	match kind:
		Kind.MUZZLE:
			if _age < 1.0 / 60.0 + 0.0001:
				_plate(Vector2.ZERO, Vector2(18, 8), Color("#0d3658"), Color("#66dfff"), Color("#f3ffff"))
			elif _age < 0.06:
				var a := 1.0 - _age / 0.06
				draw_rect(Rect2(-4, -2, 7, 4), Color(1.0, 0.59, 0.26, a))
		Kind.ACTOR:
			var t := maxf(0.0, _age - (HIT_STOP if heavy else 0.0))
			if t < 0.07:
				var alpha := 1.0 - t / 0.07
				_crack(Vector2(-17, -11), Vector2(-4, -1), Vector2(-9, 12), alpha)
				_crack(Vector2(-14, 5), Vector2(0, 0), Vector2(5, -8), alpha)
		Kind.WALL:
			if _age < 0.10:
				var alpha := 1.0 - _age / 0.10
				for side in [-1.0, 1.0]:
					var slide: float = side * (4.0 + _age * 190.0)
					var bend := Vector2(1.5, slide)
					var tip := Vector2(2.5, slide + side * (12.0 + _age * 30.0))
					_crack(tip, bend, Vector2(5.0, slide - side * 6.0), alpha)
					var ember := (Vector2(5.0, slide + side * 14.0)).round()
					draw_rect(Rect2(ember, Vector2(2, 4)), Color(1.0, 0.68, 0.38, alpha))
				if _age < 0.038:
					draw_rect(Rect2(0.0, -6.0, 2.0, 12.0), Color("#cff8ff"))


func _plate(at: Vector2, size: Vector2, ink: Color, edge: Color, core: Color) -> void:
	var x := size.x * 0.5
	var y := size.y * 0.5
	draw_colored_polygon(PackedVector2Array([at + Vector2(-x, 0), at + Vector2(-3, -y),
		at + Vector2(x * 0.82, -y * 0.52), at + Vector2(x, 0),
		at + Vector2(x * 0.82, y * 0.52), at + Vector2(-3, y)]), ink)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-x + 3, 0), at + Vector2(-2, -y + 1),
		at + Vector2(x - 2, 0), at + Vector2(-2, y - 1)]), edge)
	draw_rect(Rect2(at - Vector2(4, 1), Vector2(9, 2)), core)


func _crack(from: Vector2, hinge: Vector2, to: Vector2, alpha: float) -> void:
	var line := PackedVector2Array([from, hinge, to])
	draw_polyline(line, Color(0.025, 0.14, 0.25, alpha), 4.0)
	draw_polyline(line, Color(0.24, 0.73, 0.96, alpha), 2.5)
	draw_polyline(line, Color(0.86, 1.0, 1.0, alpha), 1.0)
