extends Control
## TODO(成员D) 用正式分镜替换临时井道插画。详见 docs/thorax_map.md 的左胸图文交接。
const FRAMES := preload("res://scenes/npcs/thorax_twin/art/twin_recovery_frames.tres")
var powered := false
var page := 0


func present(has_power: bool, index: int) -> void:
	powered = has_power
	page = index
	show()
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
	var climbing := powered and page > 0
	var pose := &"stand_up" if climbing else &"wake_up"
	var frame := mini(page + 1, 3) if climbing else (3 if powered else 0)
	var top := -85 - 34 * page if climbing else -54
	draw_texture_rect(FRAMES.get_frame_texture(pose, frame), Rect2(-114,top,228,247),
		false, Color.WHITE if powered else Color("8391b0"))
	draw_rect(Rect2(-450,-196,900,392), Color("97774d"), false, 3)
