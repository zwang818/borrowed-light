extends Node2D
## Pipe and service lights on RightInnerIsland and RightNorthRack.
const TANKS := Vector2(2080, 1030)
const RACK := Vector2(2475, 824)
const BLUE := Color("77e7ff")
const VENT := Vector2(2538, 806)
const MODULE := preload("res://assets/sprites/ui/thermal_module.png")
const COVER := preload("res://assets/sprites/environment/thorax/parts/maintenance_rack.png")
var path := PackedVector2Array([Vector2(2224,937), Vector2(2252,937), Vector2(2274,959),
	Vector2(2360,959), Vector2(2384,935), Vector2(2418,935)])
var progress := 0.0
var steam := 0.0
var taken := false
var active := false


func refresh(enabled: bool, cooled: bool, empty: bool) -> void:
	active = enabled
	taken = empty
	progress = 1.0 if cooled else 0.0
	queue_redraw()


func play_flow() -> void:
	progress = 0.0
	steam = 0.0
	var tween := create_tween()
	tween.tween_method(func(value: float):
		progress = value
		queue_redraw(), 0.0, 1.0, 1.35)
	await tween.finished
	var vapor := create_tween()
	vapor.tween_method(func(value: float):
		steam = value
		queue_redraw(), 0.0, 1.0, 0.85)


func _draw() -> void:
	draw_polyline(path, Color("080f1e"), 10)
	draw_polyline(path, Color("435269"), 7)
	draw_polyline(path, Color("172636"), 4)
	if progress > 0:
		var remaining := progress * _pipe_length()
		for i in range(1, path.size()):
			var a := path[i-1]
			var b := path[i]
			draw_line(a, a.move_toward(b, remaining), BLUE, 3)
			remaining -= a.distance_to(b)
			if remaining <= 0:
				break
	for x in [2284,2340]:
		draw_rect(Rect2(x,952,7,14), Color("141826"))
		draw_rect(Rect2(x+1,954,5,10), Color("966c43"))
	for port in [path[0], path[-1]]:
		draw_rect(Rect2(port - Vector2(4,7), Vector2(8,14)), Color("0b101c"))
		draw_rect(Rect2(port - Vector2(3,5), Vector2(6,10)), Color("98754b"))
		draw_rect(Rect2(port - Vector2(3,4), Vector2(6,2)), Color("f2c276"))
	if not active:
		return
	var heat := Color("ff8037").lerp(BLUE, smoothstep(0.8,1.0,progress))
	for x in [2009,2112]:
		draw_rect(Rect2(x-10,922,20,4), BLUE if progress > 0 else Color("d8a25b"))
	for i in 5:
		var p := VENT + Vector2(i*6,-i*5)
		draw_line(p, p+Vector2(16,3), Color("091222"), 6)
		if not taken:
			draw_line(p, p+Vector2(16,3), heat, 3)
		if steam > 0 and steam < 1:
			var mist := Color("c3edf8")
			mist.a = sin(steam * PI) * 0.38
			draw_circle(p + Vector2(sin(i*4+steam*5)*10,-steam*(35+i*6)), 4+steam*10, mist)
	if progress > 0.8:
		# The hatch is the inset plate on the sloping rack. Slide it toward the grille.
		var hatch := PackedVector2Array([Vector2(2477,843),Vector2(2516,815),
			Vector2(2552,822),Vector2(2514,851)])
		draw_colored_polygon(hatch, Color("07101c"))
		if not taken:
			draw_texture_rect(MODULE, Rect2(2494,820,43,27), false)
		var offset := Vector2(39,-29) * smoothstep(0.8,1.0,progress)
		var uv := PackedVector2Array()
		for i in hatch.size():
			uv.append((hatch[i]-Vector2(2395.12,746.36)) / Vector2(0.7056,0.5792) / COVER.get_size())
			hatch[i] += offset
		draw_polygon(hatch, PackedColorArray([Color.WHITE]), uv, COVER)


func _pipe_length() -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i-1].distance_to(path[i])
	return total
