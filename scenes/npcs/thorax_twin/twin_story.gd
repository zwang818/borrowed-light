extends ColorRect
## Full-screen presentation only. Dialogue owns the voice, input and progression.

signal advance_requested

const FRAME := Vector2(1672, 941)
const PAGES := ["02.01", "02.02", "02.03", "02.04", "06.01", "06.02", "06.03"]
const DURATIONS := [3.5, 3.0, 4.0, 4.5, 3.5, 6.0, 4.5]
const ART := "res://scenes/npcs/thorax_twin/art/story/%s.png"

var sequence := preload("res://scenes/npcs/thorax_twin/twin_sequence.gd").new()
var stage := Control.new()
var shot := Shot.new()
var panel := PanelContainer.new()
var speaker := Label.new()
var label := Label.new()
var next_button := Button.new()
var motion_sound := AudioStreamPlayer.new()
# Page-local time in seconds, matching the lever, lift, reaching arms and grip.
const MOTION := [
	[0.66, preload("res://assets/audio/journey_mechanics/twin_switch.wav"), -17.0],
	[0.20, preload("res://assets/audio/journey_mechanics/twin_lift.wav"), -13.0],
	[0.28, preload("res://assets/audio/journey_mechanics/twin_joint.wav"), -12.0],
	[0.04, preload("res://assets/audio/journey_mechanics/twin_grip.wav"), -9.0],
]


func _ready() -> void:
	color = Color("040710")
	add_child(motion_sound)
	add_child(stage)
	stage.size = FRAME
	stage.clip_contents = true
	# Reverse the rescue and farewell camera, including both hands and
	# their animated masks. The dialogue and input stay in screen space.
	shot.transform = Transform2D(Vector2.LEFT, Vector2.DOWN, Vector2(FRAME.x, 0))
	stage.add_child(shot)
	stage.add_child(sequence)
	sequence.finished.connect(_finish_handshake)
	stage.add_child(panel)
	var style=StyleBoxFlat.new()
	style.bg_color=Color("081320ea")
	style.set_border_width_all(1)
	style.border_color=Color("586171b0")
	style.set_corner_radius_all(5)
	style.content_margin_left=20
	style.content_margin_right=20
	style.content_margin_top=8
	style.content_margin_bottom=8
	panel.add_theme_stylebox_override("panel",style)
	var box=HBoxContainer.new()
	panel.add_child(box)
	for piece in [speaker, label]:
		piece.add_theme_font_size_override("font_size", 29)
		piece.add_theme_color_override("font_color", Color("f1ede2"))
		box.add_child(piece)
	stage.add_child(next_button)
	next_button.flat = true
	next_button.focus_mode = Control.FOCUS_NONE
	next_button.add_theme_font_size_override("font_size", 24)
	next_button.position = Vector2(1470, 861)
	next_button.size = Vector2(185, 56)
	next_button.pressed.connect(advance_requested.emit)
	resized.connect(_fit)
	_fit()
	stop()


func _fit() -> void:
	var ratio := minf(size.x / FRAME.x, size.y / FRAME.y)
	stage.scale = Vector2.ONE * ratio
	stage.position = (size - FRAME * ratio) * 0.5


func present(chapter: int, index: int, name_text: String, text: String, action: String) -> void:
	if chapter in [2, 6]:
		shot.page = index + (4 if chapter == 6 else 0)
		shot.texture = load(ART % PAGES[shot.page])
		shot.joined = load(ART % "06.01") if shot.page == 5 else null
		shot.t = 0.0
		shot.queue_redraw()
		if chapter == 6 and index == 0:
			# Start the farewell with the handclasp, sharing its first line and voice.
			set_process(false)
			sequence.play("05.03")
		else:
			set_process(true)
	else:
		sequence.play("%02d.%02d" % [chapter, index + 1])
	speaker.text = name_text + "："
	speaker.add_theme_color_override("font_color", Color("efbe82" if name_text == "小一" else "9ddacb"))
	label.text = text
	next_button.text = action
	show()
	_center.call_deferred()


func _finish_handshake() -> void:
	if sequence.id == "05.03":
		sequence.stop()
		set_process(true)


func _center() -> void:
	panel.reset_size()
	panel.position = Vector2(836, 889) - panel.size * 0.5


func stop() -> void:
	motion_sound.stop()
	sequence.stop()
	hide()
	set_process(false)
	shot.texture = null
	shot.joined = null
	shot.queue_redraw()


func _process(delta: float) -> void:
	var previous := shot.t
	shot.t = minf(shot.t + delta, DURATIONS[shot.page])
	if shot.page < MOTION.size():
		var cue: Array = MOTION[shot.page]
		if previous < cue[0] and shot.t >= cue[0]:
			motion_sound.stream = cue[1]
			motion_sound.volume_db = cue[2]
			motion_sound.play()
	shot.queue_redraw()
	if shot.t >= DURATIONS[shot.page]:
		set_process(false)


class Shot extends Node2D:
	var texture: Texture2D
	var joined: Texture2D
	var page: int
	var t := 0.0


	func rot(x,y,a):
		var p=Vector2(x,y)
		return Transform2D(a,p-p.rotated(a))


	func part(coords,tr):
		var pts=PackedVector2Array()
		var uv=PackedVector2Array()
		for j in range(0,coords.size(),2):
			var p=Vector2(coords[j],coords[j+1])
			pts.append(tr*p)
			uv.append(p/texture.get_size())
		draw_colored_polygon(pts,Color.WHITE,uv,texture)


	func matte(coords):
		var pts=PackedVector2Array()
		for j in range(0,coords.size(),2):
			pts.append(Vector2(coords[j],coords[j+1]))
		draw_colored_polygon(pts,Color("050913"))


	func reach():
		draw_texture(texture,Vector2.ZERO)
		matte([632,390,658,351,702,371,776,389,835,377,856,429,856,478,756,464,687,437])
		matte([861,409,912,404,962,442,1068,483,1065,538,1020,533,896,500,858,462])
		var a=1-smoothstep(.24,1.46,t)
		var b=1-smoothstep(.42,1.73,t)
		var hesitate=.51*smoothstep(1.1,1.87,t)-.12*smoothstep(1.92,2.21,t)+.61*smoothstep(2.68,3.95,t)
		var d=1-hesitate
		var e=1-.45*smoothstep(1.28,2.03,t)+.13*smoothstep(2.04,2.28,t)-.68*smoothstep(2.78,3.94,t)
		var l=rot(646,373,.38*a)
		var le=l*rot(689,397,.34*b)
		var lw=shift(6*smoothstep(3.31,3.98,t),0)*le*rot(759,424,-.39*(1-smoothstep(.63,1.95,t)))
		var gift=smoothstep(3.31,3.98,t)
		var r=shift(-12*gift,0)*rot(1063,510,-.39*d)
		var re=r*rot(1024,502,-.23*e)
		var rw=re*rot(954,474,.39*(1-smoothstep(2.72,3.92,t)))
		part([628,388,640,359,656,350,692,371,693,377,707,385,699,410,688,418,672,411,659,404],l)
		part([675,392,683,380,696,378,704,385,710,378,762,397,770,411,761,441,740,448,691,428,692,418,677,413],le)
		part([747,426,755,406,768,401,790,393,822,385,828,408,803,416,819,426,850,431,852,457,815,470,783,464,751,443],lw)
		part([1075,494,1066,533,1030,523,1013,518,1009,483,1023,481,1035,484],r)
		part([1036,504,1028,520,1013,519,1008,523,949,497,940,471,961,454,1016,476,1020,484,1031,485],re)
		part([966,473,959,491,944,496,883,479,865,439,871,427,905,439,909,414,921,411,943,437,955,458],rw)


	func shift(x,y):
		return Transform2D(0,Vector2(x,y))


	func lamp(x,y,r,amount):
		for j in 12:
			draw_circle(Vector2(x,y),r*(1+j*.18),Color(.63,1,.87,.035*amount))


	func _draw():
		if texture == null:
			return
		if page == 2:
			reach()
			return
		if page == 3:
			catch_hand()
			return
		if page == 5:
			release_hand()
			return
		draw_texture(texture,Vector2.ZERO)
		if page == 0:
			var p=smoothstep(.48,.76,t)-.28*smoothstep(.8,1.23,t)
			var dy=p*12
			part([651,576,934,576,919,667,662,667],shift(0,dy))
			part([620,469,670,445,766,535,855,584,843,644,713,644,697,581,647,535],rot(645,460,.045*p)*shift(-.6*p,dy*.52))
			for i in 3:
				var v=smoothstep(.77+.39*i,.95+.39*i,t)
				var x=1075+i*190
				for j in 12:
					draw_circle(Vector2(x,648),36+j*3,Color(1,.53,.16,.023*v))
				draw_rect(Rect2(x-46,637,93,19),Color(1,.65,.21,v))
				draw_rect(Rect2(x-43,640,87,9),Color(1,.92,.57,v))
		if page == 1:
			var a=smoothstep(.22,1.32,t)
			var y=round(137*(1-a)+3*sin(17*(t-1.32))*exp(-6*maxf(t-1.32,0))*a)
			draw_rect(Rect2(315,0,1035,850),Color("02040d"))
			for x in [212,1350]:
				draw_texture_rect_region(texture,Rect2(x,571,109,255),Rect2(x,225,109,255))
			part([211,633,276,633,278,574,581,574,581,521,693,512,680,382,815,392,831,373,957,398,983,493,1000,574,1391,574,1391,630,1462,630,1462,821,211,821],shift(0,y))
			var h=rot(863,393,-.14*(1-smoothstep(.48,1.65,t)))
			part([708,30,1044,30,1044,417,954,404,830,391,703,351],shift(0,y)*h)
			draw_rect(Rect2(315,0,1035,827),Color(.01,.02,.08,.39*(1-a)))
			lamp(861,469+y,26,1)
		if page == 4:
			var a=smoothstep(.2,1.59,t)
			var shape=[467,271,514,202,572,194,579,118,658,118,674,240,723,292,817,337,819,487,741,529,692,518,601,496,560,460,527,407,507,356,475,357]
			matte(shape)
			part(shape,rot(642,499,-.084*(1-a)))
			lamp(1003,561,21,.45+.38*sin(t*2))
		if page == 6:
			var a=smoothstep(.31,1.7,t)-.25*smoothstep(2.4,3.45,t)
			var shape=[1010,166,1280,166,1280,440,1194,453,1116,437,1012,386]
			matte(shape)
			part(shape,rot(1144,438,-.119*(1-a)))
			lamp(1150,491,17,.68+.3*sin(2.3*t))


	func catch_hand():
		draw_texture(texture,Vector2.ZERO)
		var lift=smoothstep(.04,.64,t)-.26*smoothstep(.68,1.22,t)
		var bow=smoothstep(.8,1.87,t)-.83*smoothstep(2.01,3.66,t)
		var face=[974,232,1082,221,1084,154,1160,151,1165,243,1319,272,1322,483,1284,545,1216,555,1175,539,1112,535,1023,506,978,456]
		matte([991,409,1010,335,1094,277,1093,162,1145,162,1154,262,1271,308,1313,413,1294,512,1244,549,1151,532,1079,520,1019,485])
		part(face,rot(1142,530,.048*lift-.084*bow))
		var arm=[678,472,729,448,789,457,833,430,897,446,943,497,1040,539,1022,618,962,622,872,584,820,562,713,551]
		matte([739,501,851,495,933,552,976,579,956,617,886,580,774,551,736,542])
		part(arm,rot(708,489,-.058*lift))
		lamp(1126,617,29,.46+.47*lift)


	func release_hand():
		if t<1.31:
			draw_texture(joined,Vector2.ZERO)
			lamp(1003,561,21,.55)
			return
		draw_texture(texture,Vector2.ZERO)
		draw_set_transform(Vector2(-215,-102),0,Vector2(1.25,1.25))
		draw_texture(texture,Vector2.ZERO)
		var pause=smoothstep(1.31,2.28,t)
		var lower=smoothstep(2.43,4.65,t)
		var arm=[906,596,923,568,965,573,1014,561,1029,560,1041,598,1015,637,959,669,899,665,894,615]
		matte([901,610,930,569,961,588,1011,575,1039,598,1016,629,946,661,904,654])
		part(arm,rot(1024,590,-.37*lower))
		var face=[962,296,994,290,995,251,1041,250,1058,305,1151,303,1211,367,1222,481,1175,526,1084,520,1016,500,964,452]
		part(face,rot(1091,512,.045*pause))
		lamp(1118,575,17,.67)
