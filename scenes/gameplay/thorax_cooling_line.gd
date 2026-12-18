extends Node2D
## Live island, rack and vent. The conduit uses the map's original bends.
const TANKS := Vector2(2080, 1030)
const RACK := Vector2(2475, 824)
const BLUE := Color("77e7ff")
const VENT := Vector2(2538, 806)
const MODULE := preload("res://assets/sprites/ui/thermal_module.png")
const COVER := preload("res://assets/sprites/environment/thorax/parts/maintenance_rack.png")
const PIPE := preload("res://scenes/gameplay/thorax_pressure_pipe.gd")
const TRAVEL := 1.35
const RELEASE := 0.85
const PATH := [Vector2(2224,937),Vector2(2252,937),Vector2(2274,959),
	Vector2(2360,959),Vector2(2384,935),Vector2(2418,935)]
var path := PackedVector2Array(PATH)
var progress := 0.0
var steam := 0.0
var taken := false
var active := false
var camera_weight := 0.0
var _pipe := PIPE.new(false)
var _time := 0.0
var _flowing := false
var _quiet := false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_pipe)
	_pipe.show_behind_parent = true
	_pipe.set_flow(progress, -1.0)


func refresh(enabled: bool, cooled: bool, empty: bool) -> void:
	active = enabled
	taken = empty
	_quiet = false
	progress = 1.0 if cooled else 0.0
	if not _flowing:
		steam = 1.0 if cooled else 0.0
	_pipe.set_flow(progress, -1.0)
	queue_redraw()


func stop_feedback() -> void:
	_quiet = true
	_pipe.hush()
	camera_weight = 0.0


func _process(delta: float) -> void:
	if not active or taken or _quiet:
		return
	var previous_frame := int(_time*24)
	_time += delta
	if int(_time*24) != previous_frame:
		_pipe.set_flow(progress, fmod(_time, 2.6) - 0.3 if progress >= 1.0 else -1.0)
		queue_redraw()


func play_flow() -> void:
	if _flowing:
		return
	_flowing = true
	steam = 0.0
	_travel(0.0)
	_pipe.sound(&"valve", path[0], -10)
	_pipe.sound(&"feed", path[0], -5.5, 0.77)
	var stream := create_tween()
	stream.tween_method(_travel, 0.0, 1.0, TRAVEL)
	await stream.finished
	if not _quiet:
		_pipe.sound(&"hiss", VENT, -5.5, 0.87)
		_pipe.sound(&"valve", RACK, -6.0, 1.06)
	# Keep the original handoff. Pressure will finish venting while the
	# objective becomes available, even when the player takes it promptly.
	var vapor := create_tween()
	vapor.tween_method(_release, 0.0, 1.0, RELEASE)
	vapor.tween_callback(func(): _flowing = false)


func _travel(t: float) -> void:
	progress = t
	camera_weight = 0.0 if _quiet else smoothstep(0.0, 0.55, t)
	_pipe.set_flow(progress, -1.0)
	queue_redraw()


func _release(t: float) -> void:
	steam = t
	camera_weight = 0.0 if _quiet else 1.0 - smoothstep(0.23, 1.0, t)
	queue_redraw()


func _draw() -> void:
	if not active:
		return
	var cold := smoothstep(0.82,1.0,progress)
	for x in [2009,2112]:
		var lamp := BLUE if progress > 0 else Color("d8a25b")
		draw_rect(Rect2(x-12,920,24,7),Color("091222"))
		for i in 4:
			draw_rect(Rect2(x-10+i*5,922,4,3),lamp)
			draw_rect(Rect2(x-10+i*5,922,4,1),lamp.lightened(0.4))
	var heat := Color("ff672d").lerp(Color("112636"),cold)
	for i in 5:
		var p := VENT + Vector2(i*6,-i*5)
		var end := p+Vector2(16,3)
		draw_line(p,end,Color("090e1b"),6)
		draw_line(p+Vector2.UP*2,end+Vector2.UP*2,Color("485372"),1)
		if not taken:
			draw_line(p,end,heat,3)
			var hot := 0.65+0.23*sin(_time*4.0-i)
			draw_line(p,end,Color(1.0,0.78,0.36,hot*(1.0-cold)),1)
		draw_rect(Rect2(p-Vector2(2,1),Vector2(2,2)),BLUE if cold>0.8 else Color("bf7443"))
	if not _quiet and not taken and cold < 1.0:
		for i in 2:
			var drift := fmod(_time*0.58+i*0.5,1.0)
			var point := VENT + Vector2(i*16+6,-i*12)
			PIPE.steam(self, point, drift, 45.0, 0.20*(1.0-cold))
			var x := point.x + 2.0*sin(7.0*_time+i)
			draw_line(Vector2(x,point.y-5-drift*12),Vector2(x+1,point.y-8-drift*13),
				Color(1.0,0.61,0.34,0.38*(1.0-drift)*(1.0-cold)),1.0)
	if _flowing and not _quiet and steam > 0.0:
		PIPE.steam(self,VENT,steam,106.0,0.96)
	if progress > 0.8:
		_draw_hatch(smoothstep(0.8,1.0,progress))


func _draw_hatch(open: float) -> void:
	# Preserve the original sloping plate and the real pickup position.
	var hatch := PackedVector2Array([Vector2(2477,843),Vector2(2516,815),
		Vector2(2552,822),Vector2(2514,851)])
	draw_colored_polygon(hatch,Color("070f1b"))
	for k in 3:
		var p := Vector2(2494+9*k,843-7*k)
		draw_line(p,p+Vector2(23,4),Color("293848"),3)
		for i in 3:
			draw_rect(Rect2(p+Vector2(3+i*5,0),Vector2(3,2)), Color("be985d"))
	if not taken:
		draw_texture_rect(MODULE, Rect2(2494,820,43,27),false)
	var offset := Vector2(39,-29) * open
	var uv := PackedVector2Array()
	for i in hatch.size():
		uv.append((hatch[i]-Vector2(2395.12,746.36))/Vector2(0.7056,0.5792)/COVER.get_size())
		hatch[i] += offset
	draw_polygon(hatch,PackedColorArray([Color.WHITE]),uv,COVER)
	var latch := Vector2(2484,845) + Vector2(-7,4)*open
	draw_line(latch,latch+Vector2(14,3),Color("0b1321"),6)
	draw_line(latch,latch+Vector2(14,3),Color("aa8148"),3)
	draw_line(latch+Vector2(2,0),latch+Vector2(7,1),BLUE,2)


func _pipe_length() -> float:
	var total := 0.0
	for i in range(1,path.size()):
		total += path[i-1].distance_to(path[i])
	return total
