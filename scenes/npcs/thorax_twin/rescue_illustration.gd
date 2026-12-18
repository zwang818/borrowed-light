extends Control
## TODO(成员D) 用正式分镜替换临时井道插画。详见 docs/thorax_map.md 的左胸图文交接。
const FRAMES := preload("res://scenes/npcs/thorax_twin/art/twin_recovery_frames.tres")
var powered := false
var page := 0
var _lift_height := 0.0
var _motion: Tween


func present(has_power: bool, index: int) -> void:
	if is_instance_valid(_motion):
		_motion.kill()
	if not has_power or index == 0:
		_lift_height = 0.0
	elif index == 1:
		_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_motion.tween_method(_raise_lift, 0.0, 110.0, 1.1).set_trans(Tween.TRANS_SINE)
	else:
		_lift_height = 110.0
	powered = has_power
	page = index
	show()
	queue_redraw()


func _raise_lift(height: float) -> void:
	_lift_height = height
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("040911"))
	var scale_factor := minf(size.x / 940.0, maxf(180, size.y - 220) / 420.0)
	draw_set_transform(Vector2(size.x / 2, maxf(180, size.y - 220) / 2), 0, Vector2.ONE * scale_factor)
	var light := Color("89fae4") if powered else Color("735332")
	draw_rect(Rect2(-450,-196,900,392), Color("101d30"))
	for side in [-1, 1]:
		for i in 5:
			var wall := Rect2(360 * side - 90, -194 + i * 78, 180, 74)
			draw_rect(wall, Color("203049"))
			draw_rect(wall.grow(-6), Color("182239"))
			draw_circle(wall.position + Vector2(12, 12), 3, Color("677289"))
		var x: int = 290 * side
		draw_line(Vector2(x,-196),Vector2(x,196),Color("080d17"),30)
		draw_line(Vector2(x,-196),Vector2(x,196),light,5)
	for y in range(-180, 196, 44):
		draw_line(Vector2(-75,y), Vector2(75,y), Color("394e62"), 10)
	for x in [-78,78]:
		draw_line(Vector2(x,-196),Vector2(x,196),Color("607181"),12)
	draw_colored_polygon(PackedVector2Array([Vector2(-90,-196),Vector2(90,-196),
		Vector2(254,196),Vector2(-254,196)]), Color("86d5ff20"))
	var deck := 156.0 - _lift_height
	for side in [-1, 1]:
		var rail: int = side * 214
		draw_rect(Rect2(rail - 10, -194, 20, 388), Color("070e19"))
		draw_rect(Rect2(rail - 4, -194, 8, 388), Color("52667b"))
		draw_rect(Rect2(rail - 20, deck - 18, 40, 52), Color("35465b"))
		draw_circle(Vector2(rail, deck + 6), 8, light)
	draw_rect(Rect2(-206, deck, 412, 36), Color("060c17"))
	draw_rect(Rect2(-204, deck, 408, 6), Color("94a4af"))
	for x in range(-180, 190, 36):
		draw_line(Vector2(x, deck + 28), Vector2(x + 13, deck + 12), Color("ca924a"), 9)
	var reaching := powered and page >= 2
	var frame := 3 if reaching else 2
	draw_texture_rect(FRAMES.get_frame_texture(&"wake_up", frame),
		Rect2(-144, deck - 215, 228, 247), false, Color.WHITE if powered else Color("9eacc5"))
	if reaching:
		var palm := Vector2(48, deck - 126) if page == 3 else Vector2(112, deck - 150)
		var elbow := Vector2(254, -168)
		draw_line(elbow, palm, Color("070e19"), 36)
		draw_line(elbow, palm, Color("cc822e"), 27)
		draw_line(elbow, palm, Color("ffdc96"), 8)
		draw_circle(palm, 22, Color("14111b"))
		draw_circle(palm, 17, Color("ffe1b2"))
		for i in 3:
			draw_circle(palm + Vector2(-16 + 7 * i, 6 + 5 * i), 6, Color("eaa34f"))
	draw_rect(Rect2(-450,-196,900,392), Color("97774d"), false, 3)
