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
		draw_circle(Vector2.ZERO,1,Color(.015,.021,.026,.091))
	draw_set_transform(Vector2.ZERO)
func _draw():
	var t=time
	var k=.243 if page==41 else .258
	var foot=Vector2(836,757 if page==41 else 898)
	var turn=smoothstep(.52,1.57,t)-.67*smoothstep(2.1,3.31,t)
	var tilt=.108*turn if page==41 else -.066*smoothstep(.24,.81,t)+.08*smoothstep(1.28,2.25,t)
	var world=Transform2D(0.,Vector2.ONE*k,0.,foot)*Transform2D(0.,-Vector2(270,810))
	shade(foot,Vector2(78,16))
	shade(foot+Vector2(-20,11),Vector2(41,16))
	shade(foot+Vector2(21,11),Vector2(41,16))
	var base=world*hinge(Vector2(270,555),tilt*.25)
	piece([165,574,222,555,231,624,269,648,270,839,99,840,102,720,141,689,164,617,164,610],world)
	piece([270,650,305,625,313,553,377,562,384,635,412,688,451,833,271,839],world)
	piece([177,377,352,377,380,477,381,540,344,551,317,616,270,630,224,618,194,555,183,542,170,500],base)
	piece([58,398,182,398,180,484,167,502,170,540,150,589,152,705,54,705],base*hinge(Vector2(155,444),.074*turn))
	piece([339,385,500,388,502,704,395,703,396,585,383,546,378,498,340,482],base*hinge(Vector2(404,441),-.16*turn))
	piece([0,0,525,0,525,380,0,380],base*hinge(Vector2(270,368),tilt))
