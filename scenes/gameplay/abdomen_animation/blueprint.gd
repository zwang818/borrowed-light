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
func shade(p,r):
	for n in 6:
		draw_set_transform(p,0,r*(1.-n*.1))
		draw_circle(Vector2.ZERO,1,Color(.015,.021,.026,.15))
	draw_set_transform(Vector2.ZERO)
func _draw():
	if page<2:return
	var t=time
	var lift=smoothstep(.15,.68,t)-smoothstep(.73,1.32,t) if page==3 else 0.
	var scale_factor=[0.,0.,.554,.706,.71][page]
	var origin=[Vector2.ZERO,Vector2.ZERO,Vector2(836,427),Vector2(841,293),Vector2(1055,478)][page]
	var world=Transform2D(0.,Vector2.ONE*scale_factor,0.,origin)*Transform2D(0.,Vector2(-270,0))
	var base=world*Transform2D(0.,Vector2(5,-4)*lift)
	if page!=4:
		shade(world*Vector2(295,807),Vector2(198,32)*scale_factor)
		shade(world*Vector2(190,812),Vector2(86,17)*scale_factor*(1.-lift*.46))
		shade(world*Vector2(362,812),Vector2(86,17)*scale_factor)
	var leg=world*Transform2D(0.,Vector2(0,-11*lift))*hinge(Vector2(218,588),.11*lift)*hinge(Vector2(190,678),.16*lift)
	piece([165,574,222,555,231,624,269,648,270,839,99,840,102,720,141,689,164,617,164,610],leg)
	piece([270,650,305,625,313,553,377,562,384,635,412,688,451,833,271,839],world)
	piece([177,377,352,377,380,477,381,540,344,551,317,616,270,630,224,618,194,555,183,542,170,500],base)
	var left=base*hinge(Vector2(155,444),.135*lift)
	if page==4:
		var sh=base*Vector2(155,445)
		var wrist=Vector2(871,662)
		var mid=(sh+wrist)*.5+Vector2(-27,14)
		link(sh,mid,0)
		link(mid,wrist,1)
		draw_line(wrist,wrist+Vector2(8,18),Color("221b17"),34)
		draw_line(wrist,wrist+Vector2(8,18),Color("826d53"),26)
		var palm=Transform2D(0.,Vector2.ONE*.66,0.,wrist)*Transform2D(0.,Vector2(-870,-685))
		piece([820,661,829,643,844,634,848,627,860,625,854,581,862,566,875,565,881,572,890,620,905,624,917,642,913,666,889,685,851,697,838,692],palm,sheet)
		piece([106,401,187,400,193,482,103,481],base)
	else:
		piece([58,398,182,398,180,484,167,502,170,540,150,589,152,705,54,705],left)
	if page==3:
		var roll=base*Transform2D(0.,Vector2.ONE*1.28,0.,Vector2(453,639))*Transform2D(0.,Vector2(-964,-650))
		piece([865,676,875,665,974,564,993,566,1018,586,1025,610,913,724,897,728,876,717,863,697],roll,sheet)
	piece([339,385,500,388,502,704,395,703,396,585,383,546,378,498,340,482],base)
	var tilt=[0.,0.,-.038*sin(PI*smoothstep(.5,2.25,t)),-.04*lift,-.052*smoothstep(.16,.91,t)+.057*smoothstep(4.4,5.16,t)][page]
	piece([0,0,525,0,525,380,0,380],base*hinge(Vector2(270,368),tilt))
func link(a,b,kind):
	var pivot=Vector2(160,440) if kind==0 else Vector2(134,526)
	var v=Vector2(-26,86) if kind==0 else Vector2(-27,94)
	var xf=Transform2D((b-a).angle()-v.angle(),Vector2.ONE*.71,0.,a)*Transform2D(0.,-pivot)
	draw_line(a,b,Color("211c19"),34)
	draw_circle(a,21,Color("231e1c"))
	if kind==0:piece([107,403,175,403,171,493,151,530,115,521],xf)
	else:piece([61,506,130,501,172,528,145,621,60,621],xf)
