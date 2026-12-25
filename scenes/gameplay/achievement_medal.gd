extends Control
## Each row is one pixel high on a 25 x 25 grid. Keep the same silhouette at HUD size.
const MARKS := {
	"first_weapon": [".....###.","....###..","...###...","..######.","....###..","...###...","..###....","..##.....",".#......."],
	"first_terminal": ["#########","#.......#","#.#.....#","#..#....#","#.#.###.#","#.......#","#########","...###...","..#####.."],
	"first_clear": ["#.......#","##.....##",".##...##.","..##.##..","...###...",".#.###.#.","..##.##..",".###.###.","#.......#"],
	"first_exit": ["######...","##..##...","##....#..","##.....#.","##.######","##.....#.","##....#..","##..##...","######..."],
	"first_web": ["#...#...#",".#..#..#.","..#####..","..#.#.#..","#########","..#.#.#..","..#####..",".#..#..#.","#...#...#"],
	"web_sweeper": [".......##","......##.",".....##..","..####...","..#####..",".###.###.",".##.#.#..","##.#.#...","#.#......"],
	"first_retry": ["...####..",".##...##.","##.....##","##......#","##.##...#",".###....#","####...##","....####.","........."],
	"workshop_reader": [".........","###...###","#..#.#..#","#...#...#","#...#...#","#...#...#","#...#...#","####.####","....#...."],
	"duct_traveler": ["..#####..",".#######.",".#..#..#.",".#..#..#.",".#######.",".#.###.#.",".#######.","..#...#..",".#######."],
	"duct_network": ["###...###","#.#...#.#","###...###",".#.....#.",".#######.","....#....","...###...","...#.#...","...###..."],
	"clean_clear": ["....#....","#########","#.......#","#.....#.#","#.#..#..#",".#..#..#.",".#.....#.","..##.##..","....#...."],
	"spine_hatch": [".........","#########","#.#.#.#.#","#.#.#.#.#","#.#.#.#.#","#########",".#.....#.","..#####..","........."],
	"spine_record": [".#####...",".#...##..",".#.#####.",".#.....#.",".#.###.#.",".#.....#.",".#.###.#.",".#.....#.",".#######."],
	"spine_receipt": ["..#.#.#..",".#######.","##.....##",".#....##.","##.#.#.##",".#..#..#.","##.....##",".#######.","..#.#.#.."],
	"spine_quiet_transfer": ["........#","...###.#.",".##...##.","#..#.##.#","#...#...#","#..#.#..#",".##...##.",".#.###...","#........"],
	"spine_scatter_assembled": ["#..#..#..","##.##.##.",".#.##..##",".........","..#####..",".#######.",".#.#.#.#.",".#######.","..#####.."],
	"spine_refill": ["....#....","...###...","...###...","..#####..",".#######.",".#.#####.",".#.#####.","..#####..","...###..."],
	"spine_patrol_clear": ["..#####..",".##...##.","##.....##","#..#.#..#","#..#.#..#","##.....##",".#######.","..#.#.#..","..#.#.#.."],
	"spine_complete": ["...###...",".#######.","...###...","..#####..","...###...",".#######.","...###...","..#####..","...###..."],
	"abdomen_boss_no_hit": ["..#...#..","..#...#..",".#######.",".#######.","..#####..","...###...","....#....","....#....","...###..."],
	"spine_hauler_no_retry": [".#######.","##.....##","#.#####.#","#.#...#.#","#.#...#.#","#.#####.#","##.....##",".#######.","...###..."],
	"spine_hauler_no_hit": ["....#....","...###...","..#####..",".#######.","####.####",".#######.","..#####..","...###...","....#...."],
	"thorax_light_repel": ["....#....",".#..#..#.","..#####..",".#######.","##.###.##",".#######.","..#####..","...###...","...###..."],
	"thorax_twin_escort": [".##...##.","####.####","####.####",".#######.","..#####..","...###...","....#....","..##.##..","..##.##.."],
	"thorax_all_lights": ["..#...#..",".###.###.","..#...#..",".........","....#....","..#...#..",".###.###.","..#...#..","........."],
	"thorax_emergency_drip": ["....#....","...###...","..#####..",".#######.",".##..###.",".#######.","..#####..","...###...","........."],
	"thorax_perfect_calibrator": ["#########","#.......#","#.#.#.#.#","#.#.#.#.#","#.#####.#","#.#.#.#.#","#.#.#.#.#","#.......#","#########"],
	"thorax_cooling_optimal": [".###.###.",".#.#.#.#.",".#.#.#.#.",".###.###.",".#.#.###.",".###.###.",".###.###.",".###.###.","........."],
	"thorax_gantry_optimal": ["#########","....#....","....#....","...###...","..#...#..","..#####..","..#####..","..#####..","........."],
	"thorax_escort_no_hit": [".#######.","##.....##","#..###..#","#.#.#.#.#","#.#...#.#","#..###..#",".##...##.","..##.##..","....#...."],
	"thorax_boss_clear": ["...###...",".#######.","##..#..##","##..#..##","##..#..##","##.....##",".#######.","...###...","........."],
	"thorax_boss_no_repair": ["#.......#","##..#..##",".##.#.##.","..#####..","...###...","..#####..",".##.#.##.","##..#..##","#.......#"],
	"thorax_boss_no_hit": ["....#....","...###...","..##.##..",".##...##.","##..#..##",".##...##.","..##.##..","...###...","....#...."],
	"core_ending_sync": ["....#....",".#..#..#.","..#.#.#..","...###...","####.####","...###...","..#.#.#..",".#..#..#.","....#...."],
}
const STAR := ["....#....","....#....","...###...","..#####..","#########","..#####..","...###...","....#....","....#...."]
const TIER_COLORS := {
	1: Color("84f0d9"),
	2: Color("d8d089"),
	3: Color("f2b35e"),
	4: Color("ff8668"),
}
const TIER_NAMES := {
	1: "流程",
	2: "进阶",
	3: "挑战",
	4: "硬核",
}


class StarStrip extends Control:
	var count := 1
	var active := true
	var star_size := 11.0
	var gap := 3.0

	func _init(stars := 1, unlocked := true, size_px := 11.0) -> void:
		count = clampi(stars, 1, 4)
		active = unlocked
		star_size = size_px
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		custom_minimum_size = Vector2(count * star_size + maxf(0, count - 1) * gap, star_size + 2.0)

	func configure(stars: int, unlocked := true) -> void:
		count = clampi(stars, 1, 4)
		active = unlocked
		custom_minimum_size = Vector2(count * star_size + maxf(0, count - 1) * gap, star_size + 2.0)
		queue_redraw()

	func _draw() -> void:
		var color: Color = TIER_COLORS.get(count, TIER_COLORS[1]) if active else Color("637f8a")
		var outer := star_size * 0.5
		var inner := outer * 0.44
		var cy := size.y * 0.5
		for i in count:
			var cx := outer + i * (star_size + gap)
			var pts := PackedVector2Array()
			for k in 10:
				var angle := -PI * 0.5 + k * PI / 5.0
				var r := outer if k % 2 == 0 else inner
				pts.append(Vector2(cx + cos(angle) * r, cy + sin(angle) * r))
			draw_colored_polygon(pts, color)


static func make_stars(stars: int, unlocked := true, size_px := 11.0) -> StarStrip:
	return StarStrip.new(stars, unlocked, size_px)


static func tier_label(stars: int) -> String:
	return TIER_NAMES.get(clampi(stars, 1, 4), "流程")


static func tier_color(stars: int, unlocked := true) -> Color:
	return TIER_COLORS.get(clampi(stars, 1, 4), TIER_COLORS[1]) if unlocked else Color("8ba6b0")
var achievement := ""
var unlocked := true
var optical := false


func _init(pixels := 25) -> void:
	custom_minimum_size = Vector2.ONE * pixels
	size_flags_horizontal = SIZE_SHRINK_CENTER
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE


func show_badge(id: String, earned: bool) -> void:
	achievement = id
	unlocked = earned
	queue_redraw()


func _draw() -> void:
	var zoom := floorf(minf(size.x, size.y) / 25)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * zoom)
	if optical:
		_draw_optical()
	else:
		paint(self, achievement, unlocked)


func _draw_optical() -> void:
	var tint := Color("6bffed") if unlocked else Color("86a4b3")
	var rim := PackedVector2Array([Vector2(4,5), Vector2(12.5,1), Vector2(21,5),
		Vector2(21,15), Vector2(17,20), Vector2(12.5,24), Vector2(8,20),
		Vector2(4,15), Vector2(4,5)])
	draw_colored_polygon(rim.slice(0, 8), Color(tint, 0.10))
	draw_polyline(rim, tint, 0.8, true)
	for x in [1, 23]:
		draw_rect(Rect2(x, 8, 1, 6), Color(tint, 0.65))
	var mark: Array = MARKS.get(achievement, STAR)
	for y in mark.size():
		for x in mark[y].length():
			if mark[y][x] == "#":
				draw_rect(Rect2(8 + x, 7 + y, 1, 1), tint)


static func paint(canvas: Control, id: String, earned: bool) -> void:
	var rim := Color("e5a653") if earned else Color("607a88")
	var shine := Color("ffe5a4") if earned else Color("a0b6bf")
	var shade := Color("81502b") if earned else Color("364d59")
	var light := Color("84f0d9") if earned else Color("536d79")
	for x in [5, 14]:
		canvas.draw_rect(Rect2(x, 0, 6, 6), shade)
		canvas.draw_rect(Rect2(x + 1, 0, 4, 5), light)
		canvas.draw_rect(Rect2(x + 2, 0, 2, 5), Color("20505a"))
	for y in range(21):
		var inset := maxi(0, absi(y - 10) - 5)
		var width := 21 - 2 * inset
		canvas.draw_rect(Rect2(2 + inset, 4 + y, width, 1), shade)
		canvas.draw_rect(Rect2(2 + inset, 3 + y, width, 1), shine if y < 5 else rim)
		if y >= 2 and y <= 18:
			canvas.draw_rect(Rect2(4 + inset, 3 + y, width - 4, 1), Color("091523"))
		if y >= 3 and y <= 17:
			canvas.draw_rect(Rect2(5 + inset, 3 + y, width - 6, 1), Color("213643") if y < 10 else Color("162834"))
	# Bevels, corner fasteners and the lower indicator stay legible at 1x.
	canvas.draw_rect(Rect2(7, 4, 11, 1), rim)
	canvas.draw_rect(Rect2(8, 4, 5, 1), shine)
	for x in [3, 21]:
		canvas.draw_rect(Rect2(x, 8, 1, 3), shine)
		canvas.draw_rect(Rect2(x, 16, 1, 3), shade)
	for x in [5, 19]:
		for y in [6, 20]:
			canvas.draw_rect(Rect2(x, y, 1, 1), Color("13202c"))
	canvas.draw_rect(Rect2(9, 22, 7, 1), shade)
	canvas.draw_rect(Rect2(11, 22, 3, 1), light)
	for x in [1, 21]:
		canvas.draw_rect(Rect2(x, 11, 3, 5), shade)
		canvas.draw_rect(Rect2(x, 12, 3, 2), light)
	var mark: Array = MARKS.get(id, STAR)
	for y in mark.size():
		for x in mark[y].length():
			if mark[y][x] == "#":
				canvas.draw_rect(Rect2(8 + x, 9 + y, 1, 1), shine if y < 6 else rim)
