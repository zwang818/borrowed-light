extends Node2D
## Render a single shot at 1672 × 941. The encounter owns progression.
const FRAMES := {
	"03.01": 72,
	"03.02": 144,
	"03.03": 78,
	"03.04": 168,
	"03.05": 110,
	"04.01": 126,
	"04.02": 123,
	"04.03": 92,
	"04.04": 88,
	"04.05": 112,
	"04.06": 130,
	"04.07": 84,
	"04.08": 136,
	"05.01": 62,
	"05.02": 96,
	"05.03": 76,
	"01.01": 78,
	"01.02": 84,
	"01.03": 148,
	"01.04": 136,
	"01.05": 109,
}
# Keep each shot/reverse-shot pair on the same side of the action.
# Only the artwork changes basis. The escort inset's layout belongs to the level.
const REVERSE_VIEW := Transform2D(Vector2.LEFT, Vector2.DOWN, Vector2(1672, 0))
const TANK_VIEW := "03.04"

signal finished
var id := ""
var tex: Texture2D
var t := 0.0

func play(key: String) -> void:
	id = key
	tex = load("res://scenes/npcs/thorax_twin/art/story/%s.png" % key)
	t = 0.0
	show()
	set_process(true)
	queue_redraw()

func stop() -> void:
	set_process(false)
	hide()
	tex = null
	id = ""
	queue_redraw()

func _process(delta: float) -> void:
	if tex == null:
		set_process(false)
		return
	var duration := float(FRAMES[id]) / 24.0
	t = minf(t + delta, duration)
	queue_redraw()
	if t >= duration:
		set_process(false)
		finished.emit()



func rot(x,y,a):
	var p=Vector2(x,y)
	return Transform2D(a,p-p.rotated(a))


func part(coords,tr):
	var pts=PackedVector2Array()
	var uv=PackedVector2Array()
	for j in range(0,coords.size(),2):
		var p=Vector2(coords[j],coords[j+1])
		pts.append(tr*p)
		uv.append(p/Vector2(1672,941))
	draw_colored_polygon(pts,Color.WHITE,uv,tex)


func matte(coords):
	var pts=PackedVector2Array()
	for j in range(0,coords.size(),2):
		pts.append(Vector2(coords[j],coords[j+1]))
	draw_colored_polygon(pts,Color("050913"))


func light(p,r,c,v):
	for i in range(12,0,-1):
		draw_circle(p,r*i/12.,Color(c,v*.035))


static func camera_for(key: String) -> Transform2D:
	# The rear view must keep the tanks at the top right as stated in the dialogue.
	if key == TANK_VIEW:
		return Transform2D.IDENTITY
	if key == "04.07":
		return REVERSE_VIEW * Transform2D(0.0, Vector2(1.12, 1.12), 0.0, Vector2(-72, 0))
	return REVERSE_VIEW


func _draw():
	if tex == null: return
	var camera := camera_for(id)
	draw_set_transform_matrix(camera)
	draw_texture_rect(tex,Rect2(0,0,1672,941),false)
	if id == "03.02":
		var a=-.83+.91*smoothstep(.55,1.43,t)-.08*smoothstep(1.43,1.75,t)-.26*smoothstep(3.52,4.42,t)
		var b=.17*(1-smoothstep(.8,1.58,t))-.09*sin(PI*smoothstep(2.0,2.55,t))
		var arm=rot(902,575,a)
		var fist=[765,376,884,376,884,446,855,465,838,490,799,506,763,462]
		var sleeve=[788,501,847,455,868,466,921,526,918,556,894,584,861,604,842,598,794,530]
		matte(fist)
		matte(sleeve)
		part(sleeve,arm)
		part(fist,arm*rot(825,484,b))
		light(Vector2(1166,636),82,Color("73ffcf"),.5+.4*sin(t*3))
	elif id == "04.07":
		var head=[309,262,349,188,388,157,351,7,449,7,478,114,592,93,693,113,770,175,814,286,813,395,768,452,694,486,576,491,491,479,417,460,343,448,302,396]
		var a=.106-.124*smoothstep(.22,1.1,t)+.018*smoothstep(1.1,1.48,t)+.026*smoothstep(2.3,3.25,t)
		matte(head)
		part(head,rot(590,485,a))
	elif id == "05.02":
		patrol()
		var a=.34*(1-smoothstep(.45,1.09,t))-.035*sin(PI*smoothstep(1.08,1.38,t))
		var p=[455,680,465,667,528,647,568,617,582,616,582,622,614,622,625,629,625,638,619,642,629,650,629,661,614,665,620,674,615,684,582,684,542,702,496,723,471,720,455,706]
		var under=PackedVector2Array()
		for j in range(0,p.size(),2): under.append(Vector2(p[j],p[j+1]))
		draw_colored_polygon(under,Color("24212b"))
		draw_circle(Vector2(616,631),31,Color("101623"))
		draw_circle(Vector2(616,631),24,Color("93d3be"))
		light(Vector2(616,631),65,Color("87ffd4"),1.3)
		part(p,rot(484,692,a))
	else: extra()


func patrol():
	const ROOT = "res://assets/sprites/enemies/night_cleaner/hunt/"
	const atlas = preload(ROOT + "patrol/patrol_drag.png")
	const data = preload(ROOT + "frames.json")
	const anchors = preload(ROOT + "anchors.json")
	var clip = data.data.clips.patrol_drag
	var poses = anchors.data.poses.patrol_drag
	# West-facing patrol uses the fifth direction of the gameplay atlas.
	var z=4.75
	var n=96+int(t*clip.fps)%24
	var r=clip.rects[n]
	var root=Vector2(1840-t*clip.stride*z*clip.fps/24.,501)
	var tip=root+Vector2(0,5*z)+Vector2(poses[n].baton_tip[0],poses[n].baton_tip[1])*z
	draw_set_transform_matrix(camera_for(id) * Transform2D(0.0, Vector2(1, .33), 0.0, root + Vector2(0, 19)))
	draw_circle(Vector2.ZERO,137,Color("03081892"))
	draw_set_transform_matrix(camera_for(id))
	draw_texture_rect_region(atlas,Rect2(root-Vector2(r[5],r[6])*z,Vector2(r[3],r[4])*z),Rect2(r[1],r[2],r[3],r[4]))
	for j in 6:
		var u=fmod(t+j*.126,.47)
		if u<.19 and sin(13*t-13*u)>-.3:
			var pos=tip+Vector2(u*(320+j*47),u*(1090*u-125-29*j))
			draw_line(pos,pos+Vector2(8,-4+u*47),Color(1,.68,.28,1-u/.19),2)
	light(tip,47,Color("ffac3b"),.84+.42*sin(31*t))
	part([0,0,964,0,964,632,975,642,975,692,989,710,989,870,0,870],Transform2D.IDENTITY)


func pulse(x,y,r,start,dur=1.0,tint="ffab35"):
	light(Vector2(x,y),r,Color(tint),1.55*sin(PI*smoothstep(start,start+dur,t)))


func swing(coords,x,y,angle,start,duration):
	var a=angle*(1.0-smoothstep(start,start+duration,t))-.064*angle*sin(PI*smoothstep(start+duration,start+duration+.32,t))
	if id == "04.08":
		draw_texture_rect_region(tex,Rect2(898,533,159,91),Rect2(390,267,79,45))
	else: matte(coords)
	part(coords,rot(x,y,a))


func extra():
	match id:
		"03.01":
			pulse(949,539,98,.1,2.4,"83ffdf")
			pulse(589,52,66,1.1)
		"03.03":
			swing([749,491,780,468,826,468,905,555,886,653,847,700,737,676,721,590],815,673,.42,.07,.68)
		TANK_VIEW:
			tank_gesture()
			pulse(1090,128,80,.65,1.1)
			pulse(1292,112,80,.94,1.1)
			pulse(1365,232,130,1.36,2.7,"93ffed")
			pulse(610,666,61,4.12,1.9,"82efef")
		"03.05":
			pulse(321,610,108,.23,1.5)
			pulse(1351,610,108,1.51,1.5)
			for x in [321,1351]: pulse(x,610,110,3.1,1.4)
		"04.01":
			for i in 3:
				var p=Vector2(932+i*55,538)
				draw_circle(p,20,Color("071522",1-smoothstep(.22+i*.24,.36+i*.24,t)))
				pulse(p.x,p.y,59,.22+i*.24,.92,"8dffdf")
			pulse(948,377,191,.9,2.7,"78cfcd")
		"04.02":
			for i in 8:
				var x=1304-i*49
				draw_rect(Rect2(x-22,646,44,52),Color("071220",.94*smoothstep(1.26+i*.306,1.41+i*.306,t)))
				pulse(x,673,52,1.07+i*.306,.37,"68eada")
		"04.03":
			swing([437,0,672,0,730,86,895,27,1189,18,1355,132,1400,444,1358,590,1110,700,800,683,524,550,521,341,633,211,439,105],938,690,-.057,.46,1.35)
			pulse(937,869,111,.05,2.8,"96ffda")
		"04.04":
			pulse(494,85,94,.14,1.8)
			pulse(1010,439,61,.64,.9)
			pulse(1285,477,71,1.55,1.06)
		"04.05":
			swing([426,528,475,494,540,529,557,468,608,479,702,567,835,640,856,706,811,770,727,769,624,712,527,671,456,623],824,715,-.39,.56,1.34)
			pulse(1159,698,105,2.0,2.2,"78efde")
		"04.06":
			swing([938,476,1002,474,1003,430,1050,437,1110,470,1160,472,1201,553,1142,579,1020,569,936,537],1147,529,-.89,1.7,1.43)
			pulse(1331,533,105,2.6,2.1,"8dffdf")
		"04.08":
			swing([901,575,924,536,985,557,1036,535,1057,596,1023,624,915,618],1033,580,-.54,2.36,1.12)
			pulse(678,174,122,3.02,2.4)
		"05.01":
			var x=2160-420*t
			draw_colored_polygon(PackedVector2Array([Vector2(x,432),Vector2(x+194,432),Vector2(x-141,941),Vector2(x-585,941)]),Color("01072087"))
			pulse(614,631,86,.1,1.66,"81ffe5")
		"05.03":
			pulse(1019,544,80,.17,1.83,"9efedf")
			pulse(1455,117,130,1.1,1.9)
		"01.01":
			pulse(983,772,116,.24,1.45,"93ffed")
			pulse(983,772,86,1.82,.76,"93ffed")
		"01.02":
			var nod = sin(PI*smoothstep(.25,2.45,t))
			swing([590,236,633,161,728,130,798,128,818,46,897,47,906,126,849,184,932,282,928,416,860,490,763,485,672,422,617,325],694,416,-.055*nod,2.5,.2)
			pulse(850,90,88,.35,1.4)
		"01.03":
			var reach = .65*(1.0-smoothstep(.12,1.36,t))+.43*smoothstep(2.2,3.12,t)
			swing([810,334,877,303,930,330,937,380,1000,442,966,503,910,493,860,431,812,408],965,463,-reach,5.7,.2)
			pulse(1142,575,87,3.1,1.8,"93ffed")
		"01.04":
			pulse(522,210,212,.21,1.81,"efa950")
			for i in 4:
				var point = [Vector2(1462,578),Vector2(1210,578),Vector2(1048,494),Vector2(978,326)][i]
				pulse(point.x,point.y,78,1.96+.37*i,.87,"91c4c9")
		"01.05":
			var nod = sin(PI*smoothstep(.2,1.63,t))
			swing([416,222,455,147,502,121,501,42,580,42,581,121,653,145,698,235,684,311,615,386,538,376,458,303],499,327,.066*nod,2.0,.2)
			pulse(541,78,77,2.05,1.38)


func tank_gesture() -> void:
	# Rear view. The original sheet has an extra angled limb behind the
	# empty socket. Sample the adjacent wall bay and the same rail runs.
	part_offset([695,461,842,461,842,612,695,612,689,603,703,564,705,512],Vector2(160,0))
	part_offset([677,622,691,601,718,597,718,612,760,612,760,659,702,659], Vector2(160,0))
	part_offset([534,668,570,668,577,691,560,728,567,750,561,767,557,789,508,789,510,716],Vector2(366,11))
	# Put the existing arm on the viewer's left. Join the two rigid links
	# at the elbow; the forearm settles a little later than the shoulder.
	var lift := smoothstep(.21, 1.12, t)
	var follow := smoothstep(.38, 1.29, t)
	var shoulder := Vector2(561,657)
	var upper := Transform2D(-2.16 - .10 * (1.0 - lift), shoulder) * Transform2D(0.0, Vector2(-685,-638))
	var elbow := upper * Vector2(729,604)
	var fore := Transform2D(-1.24 - .065 * (1.0 - follow), elbow) * Transform2D(0.0, Vector2(-729,-604))
	part([684,623,706,604,709,595,731,580,746,594,743,612,731,621,696,644,682,643],upper)
	part([707,602,734,574,746,573,756,555,800,533,809,533,813,544,791,559,798,566,798,585,782,596,762,596,755,605,728,622,714,620],fore)
	# Near shoulder and socket occlude the ends of the arm.
	part([543,665,550,643,576,630,582,637,578,681,559,675],Transform2D.IDENTITY)
	part([648,635,662,622,681,617,695,622,705,634,704,653,693,668,674,675,658,666],Transform2D.IDENTITY)


func part_offset(coords: Array, offset: Vector2) -> void:
	var source := []
	for j in range(0, coords.size(), 2):
		source.append(coords[j] + offset.x)
		source.append(coords[j + 1] + offset.y)
	part(source, Transform2D(0.0, -offset))
