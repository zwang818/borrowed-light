extends RefCounted
## Sheets use a native pixel pivot. All clip starts are zero-based.
const ROOT := "res://tests/manual/b_combat/thorax_mainframe/combat_art/atlas/"
const NAMES := ["hands","seats","overload","shutter","impacts","energy","rupture","last_directive/particles","scan/scan"]
var unlit := CanvasItemMaterial.new()
var textures: Dictionary = {}
var records: Dictionary = {}
var glow: GradientTexture2D

func _init() -> void:
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	for key in NAMES:
		textures[key] = load(ROOT+key+".png")
		records[key] = (load(ROOT+key+".json") as JSON).data
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0,0.21,0.50,0.73,1.0])
	g.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.74),Color(1,1,1,.3),Color(1,1,1,.1),Color.TRANSPARENT])
	glow = GradientTexture2D.new()
	glow.width = 128
	glow.height = 128
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(.5,.5)
	glow.fill_to = Vector2.ONE * .5 + Vector2(.5,0)
	glow.gradient = g

func attach(parent: Node2D,key:String,z:int=0,mag:float=1.0) -> Sprite2D:
	var s := Sprite2D.new()
	s.name = "Film_"+key
	var data: Dictionary = records[key]
	s.centered = false
	s.offset = -Vector2(data.pivot[0],data.pivot[1])
	s.texture = textures[key]
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.material = unlit
	s.region_enabled = true
	s.region_filter_clip_enabled = true
	s.region_rect = Rect2(0,0,data.cell[0],data.cell[1])
	s.z_index = z
	s.scale = Vector2.ONE*mag
	s.hide()
	parent.add_child(s)
	return s

func rect(key:String,index:int) -> Rect2:
	var d:Dictionary = records[key]
	var cols := int(d.columns)
	var size := Vector2(d.cell[0],d.cell[1])
	return Rect2(Vector2(index%cols,floori(float(index)/cols))*size,size)

func show_clip(s:Sprite2D,key:String,clip:String,t:float,normalised:bool=false) -> void:
	var a:Dictionary=records[key].clips[clip]
	var last := int(a.count)-1
	var n := roundi(clampf(t,0,1)*last) if normalised else floori(t*float(a.fps))
	if not normalised and a.loop:
		n = posmod(n,last+1)
	s.region_rect=rect(key,int(a.start)+clampi(n,0,last))
	s.show()

func stamp(c:Node2D,key:String,clip:String,at:Vector2,sec:float,size:float=2,angle:float=0.0,alpha:float=1.0) -> void:
	var d:Dictionary=records[key]
	var a:Dictionary=d.clips[clip]
	var i := floori(sec * float(a.fps))
	if i < 0 or (not a.loop and i >= int(a.count)):
		return
	var reg := rect(key,int(a.start)+i%int(a.count))
	c.draw_set_transform(at,angle,Vector2.ONE*size)
	c.draw_texture_rect_region(textures[key],Rect2(-Vector2(d.pivot[0],d.pivot[1]),reg.size),reg,Color(1,1,1,alpha))
	c.draw_set_transform(Vector2.ZERO)

func halo(c:Node2D,at:Vector2,radius:Vector2,tint:Color) -> void:
	c.draw_texture_rect(glow,Rect2(at-radius,radius*2),false,tint)
