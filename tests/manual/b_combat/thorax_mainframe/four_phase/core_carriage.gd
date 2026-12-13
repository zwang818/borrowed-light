extends "res://scenes/enemies/thorax_mainframe/mainframe_visual.gd"
## Reuse the authored two-layer shutter timeline around an independent carriage.

func _ready() -> void:
	super._ready()
	_gate.hide()
	z_index = 5
	for piece in [_bay, _shutters]:
		piece.position *= 1.52 / ART_SCALE
		piece.scale = Vector2.ONE * 1.52
	# The burn is parented to the core hit area at effective z=6.
	_shutters.z_index = 2
	set_operating(true)


func _draw() -> void:
	var rim := Color("10192e")
	for x in [-84.0, 84.0]:
		draw_rect(Rect2(x - 12, -150, 24, 166), rim)
		draw_rect(Rect2(x - 6, -148, 12, 158), Color("594936"))
		for i in 7:
			draw_rect(Rect2(x - 5,-142.0 + i * 18.0,10,4), Color("b28b5a"))
	draw_circle(Vector2.ZERO, 94, rim)
	draw_arc(Vector2.ZERO, 91.0, 0, TAU, 48, Color("7a6753"), 6.0)
