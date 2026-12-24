extends Node2D
var actor:Texture2D
var sheet:Texture2D
var page=0
var time=0.
func piece(points,xf,tex=null,col=Color.WHITE):
	var uv=PackedVector2Array()
	var pts=PackedVector2Array()
	if tex==null:tex=actor
	for i in range(0,points.size(),2):
		var p=Vector2(points[i],points[i+1])
		uv.append(p/tex.get_size())
		pts.append(xf*p)
	draw_colored_polygon(pts,col,uv,tex)
func hinge(p,a):
	return Transform2D(a,p)*Transform2D(0.,-p)
var socket
var modules
# Single source of truth: the first arm in xiaoyi_arm_rig, with a
# mechanical split through its recessed wrist coupling.
const PIVOT=Vector2(129,342)
const COUPLER=Vector2(346,348)
const LENS=Vector2(530,348)
func module_rig(m,slide,charge,lit):
	var delta=Transform2D(0.,Vector2(-slide,0))
	var arm=delta*m
	var shadow=Transform2D(0.,Vector2(-3,5))
	var a=[43,232,346,232,346,460,43,460]
	var b=[345,232,578,232,578,460,345,460]
	var tint=Color(1.,.985,.97)
	# Socket shell sampled from the actual manufacturing illustration.
	var collar=arm*mount(Vector2(470,531),Vector2(129,342),.875)
	var collar_pts=[351,527,356,499,371,474,393,453,419,439,450,431,481,430,508,439,531,454,540,472,505,481,470,509,465,561,485,591,508,608,498,620,468,630,426,627,396,615,364,588,354,564]
	piece(collar_pts,shadow*collar,socket,Color(.06,.07,.07,.58))
	piece(collar_pts,collar,socket)

	if slide>.5:
		var a1=arm*COUPLER
		var a2=m*COUPLER
		draw_line(a1,a1+Vector2(9,0),ink,15.)
		draw_line(a1,a1+Vector2(8,0),Color("937450"),11.)
		draw_line(a1+Vector2(0,-3),a1+Vector2(8,-3),Color("e6c796"),1.5)
		draw_line(a2+Vector2(1,-8),a2+Vector2(1,8),ink,3.)
	piece(a,shadow*arm,modules,Color(.05,.03,.02,.42))
	piece(b,shadow*m,modules,Color(.05,.03,.02,.42))
	piece(a,arm,modules,tint)
	piece(b,m,modules,tint)
	var lamp=m*Vector2(406,355)
	flare(lamp,17.,charge*.8)
	flare(m*LENS,22.,lit)
var face
var front
var cyan=Color("72e6ea")
var ink=Color("181513")
func texpart(poly,xf=Transform2D.IDENTITY):
	var up=[]
	for x in poly:up.append(x*1672./624.)
	piece(up,xf*Transform2D(0.,Vector2.ONE*624./1672.,0.,Vector2.ZERO),sheet)
func mount(src,dst,k,angle=0.):
	return Transform2D(angle,Vector2.ONE*k,0.,dst)*Transform2D(0.,-src)
func flare(p,r,f):
	for i in 10:
		draw_circle(p,r*(1.-i*.092),Color(cyan,f*.039))
func _draw():
	var t=time
	var canvas=Transform2D(0.,Vector2(1672./624.,941./351.),0.,Vector2.ZERO)
	if page>0:canvas=canvas*Transform2D(Vector2.LEFT,Vector2.DOWN,Vector2(624,0))
	draw_set_transform_matrix(canvas)
	if page==0:return
	if page==1:
		var seat=smoothstep(.4,1.27,t)
		var gap=27.*(1.-seat)
		var x=225.-gap
		var root=Vector2(x,182)
		var body=mount(Vector2(338,398),root,.518)

		var nod=.055+.07*sin(PI*smoothstep(.27,1.46,t))-.031*smoothstep(1.65,2.4,t)
		var silhouette=mount(Vector2(210,366),root+Vector2(1,-12),.452,nod)
		for j in 3:
			piece([0,0,425,0,425,373,0,373],Transform2D(0.,Vector2(-11-j*2,10+j*2))*silhouette,face,Color(.045,.065,.078,.135))
		piece([218,362,225,362,264,360,421,365,473,421,420,485,411,530,464,610,450,697,207,697,231,558,246,500,204,484,190,458,180,416],body,front)
		var pack=mount(Vector2(266,455),Vector2(x-64,207),.445)
		piece([204,407,223,398,225,385,303,385,307,403,319,412,319,506,205,506],pack)
		texpart([35,294,328,294,328,350,35,350])
		draw_circle(Vector2(x,159),24,ink)
		draw_circle(Vector2(x,159),19,Color("483c33"))
		var hx=mount(Vector2(210,366),root+Vector2(1,-12),.452,nod)
		var pp=PackedVector2Array()
		var uv=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN])
		for v in uv:pp.append(hx*(v*face.get_size()))
		draw_colored_polygon(pp,Color.WHITE,uv,face)
		var charge=smoothstep(1.41,3.5,t)
		material.set_shader_parameter("capacity",charge)
		var m=mount(PIVOT,Vector2(225,201),.383)
		module_rig(m,gap,charge,.21+charge)
		texpart([348,237,363,222,388,222,397,231,398,287,390,296,345,295,345,285,350,281])
		texpart([348,237,363,222,388,222,397,231,398,278,350,278],Transform2D(Vector2.RIGHT,Vector2.UP,Vector2(0,404)))
		if t>1.15:
			var heat=exp(-pow(abs(t-1.25)*10.,2.))
			for j in 8:
				var dir=Vector2.from_angle(PI*.42+j*.336)
				var p=m*COUPLER+dir*(17.+(t-1.15)*94.)
				draw_line(p,p+dir*5.,Color(1.,.77,.33,heat),1.4)
	else:
		var q=smoothstep(.34,2.05,t)*(1.-smoothstep(2.05,2.12,t))*.59+smoothstep(2.93,5.08,t)*(1.-smoothstep(5.1,5.18,t))
		material.set_shader_parameter("capacity",q)
		var kick=0.
		for t0 in [2.05,5.11]:
			var d=t-t0
			kick+=smoothstep(0.,.075,d)-smoothstep(.085,.45,d)
		var shift=Vector2(-7,2)*kick
		var body=Transform2D(0.,Vector2(-.477,.477),0.,Vector2(111,236)+shift)*Transform2D(0.,Vector2(-266,-377))
		piece([168,364,374,364,388,528,362,547,373,635,152,635,184,532],body)
		piece([337,390,514,388,513,703,393,702,393,571,369,488,339,478],body)
		var aim=-.052*smoothstep(.04,.58,t)+.052*smoothstep(6.12,7.7,t)
		var m=mount(PIVOT,Vector2(164,271)+shift,.352,aim-.28-.043*kick)
		module_rig(m,0.,q,q)
		piece([67,12,487,12,487,381,67,381],body*hinge(Vector2(267,365),-.06+.055*smoothstep(5.8,7.23,t)))
		var muzzle=m*LENS
		var target=Vector2(382,201)
		flare(muzzle,31,q)
		for t0 in [2.05,5.11]:
			var d=t-t0
			if d<0. or d>.7:continue
			var power=1. if t0>3. else .68
			var tip=muzzle.lerp(target,clampf(d/.26,0.,1.))
			var tail=muzzle.lerp(target,clampf((d-.128)/.26,0.,1.))
			if d<.39:
				if d<.15:draw_line(muzzle,tip,cyan,5.)
				draw_line(tail,tip,Color(.25,.94,.99,.34),14.*power)
				draw_line(tail,tip,cyan,6.*power)
				draw_line(tail,tip,Color.WHITE,2.*power)
			if d<.22:flare(muzzle,44,2.*(1.-d/.22))
			if d>.26:
				var f=(d-.26)/.44
				draw_arc(target,2+sqrt(f)*29*power,0,TAU,40,Color(cyan,1.-f),1.5)
				for j in 11:
					var v=Vector2.from_angle(j*2.41)*(13+j%4*9)*power
					var p=target+v*f+Vector2(0,26*f*f)
					draw_line(p,p+v*.113,Color(.9,.93,.78,1.-f),1.3)
