extends Node2D

const PANEL := preload("circuit_panel.gd")
const BENCH := preload("res://assets/sprites/interactables/circuit/bench.png")
const ROUTE := [0, 1, 2, 5, 4, 7, 6, 3, 0]
# Deck-local offsets keep the cabinet, its footprint and the left-hand control together.
const BENCH_CENTER := Vector2(-32, -149)
const USE := BENCH_CENTER + Vector2(-65, 33)
const APPROACH := USE + Vector2(-28, 0)
const GOLD := Color("ffbb56")
const JADE := Color("72ffdc")

var guide
var completed := false
var points := PackedVector2Array()
var panel := PANEL.new()
var lamp := Node2D.new()

func configure(unit: CharacterBody2D, origin: Vector2, forward: Vector2) -> void:
	guide = unit
	global_position = origin
	global_rotation = forward.angle()
	for y in [0, 50.4, 110.4]:
		for x in [0, 72, 148.8]:
			points.append(Vector2(x,y))
	var path := PackedVector2Array()
	for i in ROUTE.size() - 1:
		path.append(to_global(points[ROUTE[i]]))
	guide.configure_loop(path, ROUTE.find(4))
	var bench := Sprite2D.new()
	bench.name = "MaintenanceBench"
	bench.texture = BENCH
	bench.position = BENCH_CENTER
	bench.rotation = -rotation
	bench.scale = Vector2.ONE * 0.075
	bench.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bench.modulate = Color("e0ceca")
	bench.z_index = 3
	add_child(bench)
	var base := StaticBody2D.new()
	base.name = "BenchBase"
	base.position = BENCH_CENTER + Vector2(-11, 24)
	base.collision_mask = 0
	var shape := CollisionShape2D.new()
	var footprint := RectangleShape2D.new()
	footprint.size = Vector2(77, 29)
	shape.shape = footprint
	base.add_child(shape)
	add_child(base)
	lamp.position = bench.position
	lamp.rotation = -rotation
	lamp.z_index = 4
	add_child(lamp)
	lamp.draw.connect(_draw_lamp)
	var overlay := CanvasLayer.new()
	overlay.layer = 80
	add_child(overlay)
	overlay.add_child(panel)
	panel.setup(ROUTE)

func reset(done: bool) -> void:
	completed = done
	guide.restore_loop(0.0)
	guide.visible = not done
	guide.set_physics_process(not done)
	panel.reset()
	set_process(not done)
	queue_redraw()
	lamp.queue_redraw()

func flash_protocol(player: Node2D) -> void:
	var ring := Node2D.new()
	player.add_child(ring)
	ring.position = Vector2(0, 9)
	ring.z_index = 5
	ring.scale = Vector2(0.5, 0.32)
	ring.draw.connect(func():
		ring.draw_arc(Vector2.ZERO, 24, 0, TAU, 64, Color(JADE, 0.22), 7, true)
		ring.draw_arc(Vector2.ZERO, 24, 0, TAU, 64, JADE, 1.6, true)
		for i in 12:
			var axis := Vector2.RIGHT.rotated(i * TAU / 12)
			ring.draw_line(axis * 27, axis * 30, JADE, 1.5))
	var pulse := ring.create_tween().set_parallel()
	pulse.tween_property(ring, "scale", Vector2(2, 1.25), 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	pulse.tween_property(ring, "modulate:a", 0.0, 0.65).set_delay(0.2)
	pulse.chain().tween_callback(ring.queue_free)

func _process(_delta: float) -> void:
	queue_redraw()
	lamp.queue_redraw()

func _draw_lamp() -> void:
	var tint := JADE if completed else GOLD
	var pulse := 1.0 if completed else 0.7 + 0.3 * sin(guide.loop_time * 4)
	for r in [19,13,8,4]:
		lamp.draw_circle(Vector2(0,-41), r, Color(tint, pulse * 3.0 / r))

func _draw() -> void:
	for i in 9:
		for step in [1,3]:
			if (step == 1 and i%3 == 2) or i+step >= 9:
				continue
			var a := points[i]
			var b := points[i+step]
			draw_line(a+Vector2.DOWN*2,b+Vector2.DOWN*2,Color("321d23"),11)
			draw_line(a,b,Color("985442"),10)
			draw_line(a,b,Color("f2b579"),8)
			draw_line(a,b,Color("21202a"),7)
			draw_line(a,b,Color("385154"),4)
			draw_line(a,b,Color("76918a"),1)
	if completed:
		for i in ROUTE.size()-1:
			draw_line(points[ROUTE[i]],points[ROUTE[i+1]],JADE,3)
	else:
		var pos := to_local(guide.global_position)
		var sample: float = guide.route_progress(guide.loop_time)
		var start := points[ROUTE[int(sample)]]
		draw_line(start,pos,Color(GOLD,0.32),7)
		draw_line(start,pos,GOLD,2)
	for i in 9:
		var p := points[i]
		var r := 14 if i == 4 else 10
		draw_circle(p+Vector2.DOWN*2,r+2,Color("231921"))
		draw_circle(p,r+1,Color("6b3830"))
		draw_circle(p,r,Color("ffcc84"))
		draw_circle(p+Vector2.DOWN,r-1,Color("a26142"))
		draw_circle(p,r-3,Color("361e23"))
		var lit := (completed and i in ROUTE) or i == 0 or (not completed and p.distance_to(to_local(guide.global_position)) < 10)
		var tint := JADE if completed or i == 4 else GOLD
		draw_circle(p,r-5,tint if lit else Color("466061"))
		draw_circle(p-Vector2.ONE*1.5,2,Color("fff5c3") if lit else Color("92a598"))
		for j in 4:
			draw_circle(p+Vector2.RIGHT.rotated(j*PI/2)*(r-1.6),0.9,Color("43272a"))
	draw_colored_polygon(PackedVector2Array([Vector2(-25,-5),Vector2(-17,0),Vector2(-25,5)]),JADE if completed else GOLD)
