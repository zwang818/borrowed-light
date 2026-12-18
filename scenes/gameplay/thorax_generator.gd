extends Node2D
## The thermal player checks the nozzle ray again at the ignition animation cue.
const PLAYER := preload("res://scenes/gameplay/thorax_thermal_player.gd")
var state := PLAYER.GeneratorState.EMPTY
var commit_ignition: Callable


func get_generator_state() -> int:
	return state


func get_generator_ignition_point() -> Vector2:
	return to_global(Vector2(0, -18))


func try_start_generator() -> bool:
	return state == PLAYER.GeneratorState.FILLED and commit_ignition.call()


func _draw() -> void:
	var rim := Color("080e18")
	var steel := Color("35445c")
	var edge := Color("65748b")
	var lamp := [Color("415464"), Color("51c6df"), Color("ffb448")][state] as Color
	# Run behind the gantry console's right port at map position (2517, 624).
	var line := PackedVector2Array([Vector2(-18,-30), Vector2(-30,-30),
		Vector2(-35,-25), Vector2(-35,-4), Vector2(-40,1), Vector2(-62,1),
		Vector2(-70,-7), Vector2(-70,-83), Vector2(-78,-91), Vector2(-108,-91)])
	draw_polyline(line, rim, 7)
	var powered := state == PLAYER.GeneratorState.RUNNING
	draw_polyline(line, Color("edaa57") if powered else Color("75412a"), 4)
	draw_polyline(line, Color("ffe4af") if powered else Color("c1864d"), 1)
	for y in [-72, -26]:
		draw_rect(Rect2(-75,y,10,5), rim)
		draw_rect(Rect2(-74,y,8,2), edge)
	for y in [-23, -10]:
		draw_rect(Rect2(-40,y,10,5), rim)
		draw_rect(Rect2(-39,y,8,2), edge)
	draw_rect(Rect2(-29,-11,58,20), Color("070b1299"))
	draw_rect(Rect2(-27,-15,54,20), rim)
	draw_rect(Rect2(-25,-13,50,13), steel)
	draw_rect(Rect2(-21,-58,42,56), rim)
	draw_rect(Rect2(-15,-62,30,6), rim)
	draw_rect(Rect2(-13,-60,26,3), steel)
	draw_rect(Rect2(-19,-56,38,48), Color("202c3e"))
	draw_rect(Rect2(-15,-56,24,48), steel)
	draw_rect(Rect2(-14,-56,3,48), edge)
	for y in [-54,-13]:
		draw_rect(Rect2(-23,y,46,8), rim)
		draw_rect(Rect2(-21,y+1,42,5), Color("725135"))
		draw_rect(Rect2(-18,y+1,33,2), Color("c28d52"))
		for x in [-18,15]:
			draw_rect(Rect2(x,y+3,3,3), rim)
			draw_rect(Rect2(x,y+3,2,1), edge)
	draw_rect(Rect2(-10,-46,20,26), rim)
	for i in 3:
		draw_rect(Rect2(-7,-29-i*7,14,5), lamp.darkened(0.4))
		draw_rect(Rect2(-6,-29-i*7,12,3), lamp)
	for radius in [8,6,4,2]:
		draw_circle(Vector2(0,-18), radius, {8:rim,6:edge,4:rim,2:lamp}[radius])
