extends Area2D
## A weapon sees the actual contacted component, including its thermal interface.

var encounter: Node2D
var part_id: StringName
var burn_anchor: Marker2D
var _radius: float
var _lit := false
var _flash := 0.0
var _accepted := false
var _active := false
var _shape: CircleShape2D


func configure(owner_boss: Node2D, key: StringName, size: float) -> void:
	encounter = owner_boss
	part_id = key
	name = String(key).capitalize()
	_radius = size
	collision_mask = 0
	collision_layer = 0
	monitoring = false
	monitorable = true
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = size
	_shape = circle
	shape.shape = circle
	add_child(shape)
	if key == &"core" or key in owner_boss.SERVICE.IDS:
		burn_anchor = Marker2D.new()
		burn_anchor.name = "BurnAnchor"
		add_child(burn_anchor)
	# The shutdown shutter covers the burn, not the wrist markers.
	z_index = 5 if key == &"core" else 12
	var ink := CanvasItemMaterial.new()
	ink.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = ink


func aim_at(point: Vector2, enabled: bool, vulnerable: bool) -> void:
	global_position = point
	if enabled != _active:
		_active = enabled
		collision_layer = 4 if enabled else 0
	if vulnerable != _lit:
		_lit = vulnerable
		if part_id == &"palm":
			_shape.radius = _radius if vulnerable else 23.0
		queue_redraw()
	visible = enabled


func flash(accepted: bool) -> void:
	_flash = 0.13
	_accepted = accepted
	queue_redraw()


func reset() -> void:
	_flash = 0.0
	if part_id == &"palm":
		_shape.radius = 23.0
	aim_at(Vector2.ZERO, false, false)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		queue_redraw()


func _draw() -> void:
	if _lit and part_id != &"gate_focus" and part_id not in encounter.SERVICE.IDS:
		var radius := _radius + 2.0
		for i in 4:
			var a := TAU * i / 4.0
			draw_arc(Vector2.ZERO, radius, a + 0.18, a + 1.36, 10, Color("442414"), 7.0)
			draw_arc(Vector2.ZERO, radius, a + 0.18, a + 1.36, 10, Color("ffd774"), 3.0)
		if part_id != &"core" and part_id != &"palm":
			draw_circle(Vector2.ZERO, _radius * 0.62, Color("664321"))
			draw_circle(Vector2.ZERO, _radius * 0.44, Color("ffd68a"))
			var pin_index: int = encounter.PINS.find(part_id)
			if pin_index >= 0 and encounter.pin_health[pin_index] < encounter.B.PIN_HP:
				var crack := PackedVector2Array([Vector2(5, -13), Vector2(-2, -2), Vector2(3, 0), Vector2(-5, 13)])
				draw_polyline(crack, Color("2d1c18"), 6.0)
				draw_polyline(crack, Color("ff8438"), 2.0)
			else:
				draw_rect(Rect2(-4, -4, 8, 8), Color("fffce9"))
	if _flash > 0.0:
		var color := Color("fff6cb") if _accepted else Color("ade6ff")
		draw_circle(Vector2.ZERO, _radius * 0.88, Color(color, 0.75 * _flash / 0.13))


func get_damage_receiver() -> Object:
	return self


func apply_damage(amount: int) -> void:
	take_directional_pulse_contact(amount, null, global_position, Vector2.ZERO)


func take_directional_pulse_contact(amount: int, _shooter: Node2D, at: Vector2, _normal: Vector2) -> int:
	return encounter.contact(part_id, amount, at, &"pulse")


func allows_scatter_presplit() -> bool:
	return _active


func receive_scatter_fragment(amount: int, burst_id: int, pellet_index: int, at: Vector2, _normal: Vector2) -> void:
	encounter.contact(part_id, amount, at, &"scatter", burst_id, pellet_index)


func accepts_thermal_burn() -> bool:
	return _active and ((part_id == &"core" and encounter.accepts_thermal_burn())
		or (part_id in encounter.SERVICE.IDS and encounter._vulnerable(part_id)))


func get_thermal_burn_anchor() -> Node2D:
	return burn_anchor


func apply_thermal_burn_damage(amount: int) -> void:
	if part_id == &"core" or part_id in encounter.SERVICE.IDS:
		encounter.contact(part_id, amount, global_position, &"burn")
