extends RefCounted
## A fixed index of gameplay stills. The save holds the story state, not paths.
const THUMB := "res://scenes/ui/title_screen/archive_art/"
const BACKGROUNDS := "res://assets/backgrounds/"
const CG := {
	"arrival":"intro_story/entry-abdomen.webp", "blueprint":"abdomen_dialogue/blueprint-02.webp",
	"pulse":"abdomen_dialogue/weapon-02.webp", "terminal":"abdomen_records/terminal-01.webp",
	"workshop":"abdomen_records/workshop-01.webp", "exit":"abdomen_records/terminal-03.webp",
	"spine":"spine_dialogue/route.webp", "protocol":"spine_dialogue/protocol.webp",
	"service":"spine_dialogue/side-01.webp", "hatch":"spine_dialogue/service-hatch.webp",
	"record":"spine_dialogue/record.webp", "scatter":"spine_dialogue/scatter.webp",
	"assembly":"abdomen_dialogue/scatter-assembly-02.webp", "spine_return":"spine_dialogue/refill-arm.webp",
	"barrage":"spine_dialogue/exit-lock.webp", "spine_exit":"spine_dialogue/exit-passage.webp",
}
const STILL := ["gate","well","twin","escort","bridge","gantry","mainframe"]
const DEFAULTS := ["arrival","arrival","spine","gate","core"]


static func picture(info: Dictionary) -> Texture2D:
	if info.is_empty(): return null
	var id: String = info.preview_id
	for key in [id,DEFAULTS[info.chapter_id]]:
		if key == "core":
			# Frame the armillary and platform, excluding the loading card's text.
			var detail := AtlasTexture.new()
			detail.atlas = preload("res://assets/loading/core.png")
			detail.region = Rect2(552, 0, 1120, 630)
			return detail
		var path := ""
		if key in CG: path = BACKGROUNDS + CG[key]
		elif key in STILL: path = THUMB + String(key) + ".png"
		if path.is_empty() or not ResourceLoader.exists(path): continue
		var image := load(path) as Texture2D
		if image != null:
			return image
	return null


static func rim(node: Control, r: Rect2, c: Color, width := 1.0) -> void:
	var a := r.position
	var b := r.end
	var points := PackedVector2Array([
		a+Vector2(7,0),Vector2(b.x-7,a.y),Vector2(b.x,a.y+7),b-Vector2(0,7),
		b-Vector2(7,0),Vector2(a.x+7,b.y),Vector2(a.x,b.y-7),a+Vector2(0,7),a+Vector2(7,0)])
	node.draw_polyline(points,c,width)


static func chip(node: Control, pos: Vector2, color: Color) -> void:
	var dark := Color("0e2027")
	for i in 4:
		for x in [0,31]:
			node.draw_rect(Rect2(pos+Vector2(x,i*7+6),Vector2(7,3)),color.darkened(0.15))
	node.draw_rect(Rect2(pos+Vector2(6,2),Vector2(26,32)),color)
	node.draw_rect(Rect2(pos+Vector2(8,4),Vector2(22,28)),dark)
	node.draw_rect(Rect2(pos+Vector2(12,8),Vector2(14,14)),color)
	node.draw_rect(Rect2(pos+Vector2(14,10),Vector2(10,10)),color.darkened(0.22))
	for i in 3:
		node.draw_rect(Rect2(pos+Vector2(12+5*i,26),Vector2(3,2)),color)


static func preview(node: Control, area: Rect2, image: Texture2D, tint: Color) -> void:
	node.draw_rect(area.grow(4),Color("375157"),false,1)
	node.draw_rect(area.grow(3),Color("050f15"))
	if image:
		var src := image.get_size()
		var crop := Vector2(minf(src.x,src.y * 16/9),minf(src.y,src.x * 9/16))
		node.draw_texture_rect_region(image,area,Rect2((src-crop)/2,crop))
	else:
		node.draw_rect(area,Color("10232a"))
		for i in 10:
			node.draw_rect(Rect2(area.position+Vector2(0,5+i*10),Vector2(area.size.x,1)),Color("172d32"))
		for v in [-1,1]:
			for i in 8:
				node.draw_rect(Rect2(area.get_center()+Vector2(v*78-4,-37+i*10),Vector2(8,4)),Color("404a41"))
		node.draw_rect(Rect2(area.get_center()-Vector2(14,2),Vector2(28,4)),tint)
		node.draw_rect(Rect2(area.get_center()-Vector2(2,14),Vector2(4,28)),tint)
	for x in [area.position.x-2,area.end.x-6]:
		for y in [area.position.y-2,area.end.y]:
			node.draw_rect(Rect2(x,y,8,2),tint)
