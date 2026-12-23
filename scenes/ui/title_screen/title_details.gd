extends Control
## Title-only ornament and environmental light. No save or gameplay state.
const GOLD := Color("f8cd85")
const BRIGHT := Color("fff1bd")
const INK := Color("09152a")
const ROW_TEXT := Color("e3e8e8")
const SELECTED_TEXT := Color("14222b")
const INSET := 20.0
const HAND := preload("res://assets/fonts/lxgw_wenkai.ttf")

@onready var rows: VBoxContainer = $Buttons
@onready var first: Button = $Buttons/StartButton
@onready var status: Label = $Status
@onready var highlight: ColorRect = $Selection
@onready var haze: Node2D = $"../WorldLayers/DustHaze"
@onready var motes: Node2D = $"../WorldLayers/Wind"
@onready var archive: Button = $"../WorldLayers/RobotAnchor/SaveButton"
@onready var dusk: ShaderMaterial = $"../WorldLayers/Landscape".material
@onready var glow: Texture2D = $"../WorldLayers/RobotAnchor/LampGlow".texture
var time := 0.0
var focus_age := 0.0
var selected: Button
var archive_light := 0.0
var trim := Color("b6d9ee")

func _ready() -> void:
	haze.draw.connect(_draw_dust)
	motes.draw.connect(_draw_motes)
	archive.draw.connect(_draw_plaque)
	var face := FontVariation.new()
	face.base_font = preload("res://assets/fonts/noto_sans_sc_gameplay_ui.ttf")
	face.fallbacks = [HAND]
	face.spacing_glyph = 3
	for button: Button in rows.get_children():
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = INSET
		for state in ["normal","hover","pressed","disabled","focus"]:
			button.add_theme_stylebox_override(state, pad)
		button.add_theme_font_override("font", face)
		button.add_theme_font_size_override("font_size", 23)
		button.add_theme_color_override("font_color", ROW_TEXT)
		button.add_theme_color_override("font_hover_color", ROW_TEXT)
		button.add_theme_color_override("font_focus_color", SELECTED_TEXT)
		button.add_theme_color_override("font_pressed_color", INK)
		button.add_theme_color_override("font_hover_pressed_color", INK)
		button.focus_entered.connect(_select.bind(button))
		button.focus_exited.connect(_deselect.bind(button))

func set_after_sync(after_sync: bool) -> void:
	dusk.set_shader_parameter("after_sync", after_sync)
	$GameTitle.material.set_shader_parameter("after_sync", after_sync)
	trim = GOLD if after_sync else Color("b6d9ee")
	$EnglishTitle.add_theme_color_override("font_color", Color("ffe0a8") if after_sync else Color("d4e3f6"))
	$GameTitle.add_theme_color_override("font_shadow_color", Color("523721") if after_sync else Color("152335"))
	$"../WorldLayers/RobotAnchor/GroundGlow".modulate.a = 0.7 if after_sync else 1.0
	$"../WorldLayers/FootShadow".scale.x = 1.6 if after_sync else 1.0

func layout_status(chapter: bool) -> void:
	# The whole row, including its subtitle, is one hit target.
	var extra := 22.0 if status.visible else 0.0
	first.custom_minimum_size.y = 52.0 + extra
	first.get_theme_stylebox("normal").content_margin_bottom = extra
	status.position = rows.position + Vector2(INSET, 40.0)
	status.size.x = first.custom_minimum_size.x - INSET
	status.add_theme_font_size_override("font_size", 14 if chapter else 13)
	_refresh_status_color()

func _refresh_status_color() -> void:
	var ink := Color("263949") if first.has_focus() else Color("c3d0d5")
	status.add_theme_color_override("font_color", ink)

func _select(button: Button) -> void:
	selected = button
	focus_age = 0.0
	# Hover takes precedence over focus in Godot. Both states need the same ink.
	button.add_theme_color_override("font_hover_color", SELECTED_TEXT)
	archive.focus_neighbor_left = archive.get_path_to(button)
	_refresh_status_color()

func _deselect(button: Button) -> void:
	button.add_theme_color_override("font_hover_color", ROW_TEXT)
	_refresh_status_color()

func animate(delta: float, elapsed: float, emphasis: float, pulse: float) -> void:
	time = elapsed
	archive_light = emphasis
	dusk.set_shader_parameter("pulse", pulse)
	dusk.set_shader_parameter("archive_focus", emphasis)
	focus_age += delta
	highlight.visible = is_instance_valid(selected) and selected.has_focus()
	if highlight.visible:
		highlight.position = rows.position + selected.position
		highlight.size = selected.size
		var mat: ShaderMaterial = highlight.material
		mat.set_shader_parameter("extent", highlight.size)
		mat.set_shader_parameter("age", focus_age)
		mat.set_shader_parameter("pressed", selected.button_pressed)
		mat.set_shader_parameter("keep_solid", 231.0 if selected == first and status.visible else 143.0)
	queue_redraw()
	haze.queue_redraw()
	motes.queue_redraw()
	archive.queue_redraw()

func _draw_dust() -> void:
	# Low dust across the plain, below the distant ridge.
	for i in 6:
		var t := fposmod(i * 0.618 + time * (0.031 + (i % 3) * 0.012), 1.0)
		var p := Vector2(1130.0 - 1040.0*t, 491 + (i*41)%59 + 7*sin(time*0.35 + i))
		var extent := Vector2(305 + (i * 91)%127, 17 + i * 4)
		haze.draw_texture_rect(glow,Rect2(p - extent * 0.5,extent),false,Color(0.77,0.79,0.83,0.13*sin(PI*t)))

func _draw_motes() -> void:
	for i in 27:
		var age := fposmod(i * 0.618 + time * (0.085 + 0.006 * (i % 9)), 1.0)
		var p := Vector2(503 + (i * 131) % 821, 485 + (i * 37) % 172)
		p += Vector2(-age * (101 + i % 7 * 22), 10 * sin(time + i) + age * 19.0)
		var alpha := sin(PI * age) * (0.32 + 0.17 * sin(time * 2.1 + i))
		var tint := BRIGHT if i % 3 == 0 else Color("b6ac95")
		motes.draw_line(p,p+Vector2(1.0+i%3,0.35),Color(tint,alpha),1.0,true)
	if archive_light > 0.0:
		# Small glints carry Xiao Yi's signal back towards the deity.
		var start: Vector2 = $"../WorldLayers/RobotAnchor".position + Vector2(29, 37)
		var place: Vector3 = dusk.get_shader_parameter("resting_place")
		var core := Vector2(place.x, place.y) + Vector2(0.591, 0.268) * place.z
		for i in 3:
			var t := fposmod(time * 0.42 + float(i)/3.0,1.0)
			var point := start.lerp(core,t) - Vector2(0,52*sin(PI*t))
			var c := Color(BRIGHT,archive_light*sin(PI*t))
			motes.draw_texture_rect(glow,Rect2(point-Vector2(22,22),Vector2(44,44)),false,c)
			motes.draw_circle(point,1.8,c,true,-1.0,true)

func _draw_plaque() -> void:
	var p := Vector2(archive.size.x * 0.5,183)
	var edge := Color(GOLD, 0.65 + 0.35 * archive_light)
	var border := PackedVector2Array()
	for v in [Vector2(-87,0),Vector2(-69,-19),Vector2(69,-19),Vector2(87,0),Vector2(69,19),Vector2(-69,19),Vector2(-87,0)]:
		border.append(p + v)
	archive.draw_colored_polygon(border, Color(INK.lerp(Color("624121"), archive_light * 0.65),0.94))
	archive.draw_polyline(border, edge,1.4,true)
	for side in [-1,1]:
		var q := p + Vector2(side * 64,0)
		archive.draw_colored_polygon([q-Vector2(4,0),q-Vector2(0,6),q+Vector2(4,0),q+Vector2(0,6)],edge)
	if archive_light > 0.01:
		archive.draw_texture_rect(glow, Rect2(p - Vector2(92,30),Vector2(184,60)),false,Color(Color.WHITE,archive_light))

func _key(p: Vector2, symbol: String, width: float = 20.0) -> void:
	var rect := Rect2(p,Vector2(width,19))
	draw_rect(rect,Color(INK,0.8))
	draw_rect(rect,Color(GOLD,0.68),false,1.0)
	if symbol == "Enter":
		draw_string(HAND,p+Vector2(0,14),symbol,HORIZONTAL_ALIGNMENT_CENTER,width,14,BRIGHT)
	else:
		var dir: Vector2 = {"up":Vector2.UP,"down":Vector2.DOWN,"left":Vector2.LEFT,"right":Vector2.RIGHT}[symbol]
		var mid := rect.get_center()
		var tip := mid+dir*5
		draw_line(mid-dir*5,tip,BRIGHT,1.2,true)
		draw_polyline([mid+dir.orthogonal()*4,tip,mid-dir.orthogonal()*4],BRIGHT,1.2,true)

func _controls() -> void:
	var color := Color("e9e5db")
	_key(Vector2(972,674),"up")
	_key(Vector2(996,674),"down")
	draw_string(HAND,Vector2(1023,689),"选择",HORIZONTAL_ALIGNMENT_LEFT,-1,16,color)
	if not archive.disabled:
		_key(Vector2(1076,674),"left" if archive.has_focus() else "right")
		draw_string(HAND,Vector2(1103,689),"返回" if archive.has_focus() else "档案",HORIZONTAL_ALIGNMENT_LEFT,-1,16,color)
	_key(Vector2(1156,674),"Enter",46)
	draw_string(HAND,Vector2(1209,689),"确认",HORIZONTAL_ALIGNMENT_LEFT,-1,16,color)

func _draw() -> void:
	_controls()
	_wordmark()
	# A small rule separates the epigraph from the controls.
	draw_texture_rect(glow,Rect2(-155,525,680,217),false,Color(0.02,0.05,0.08,1))
	var a: Vector2 = $Tagline.position + Vector2(0,-12)
	draw_line(a, a+Vector2(26,0), Color(trim,0.9), 2.0)
	draw_polyline_colors([a+Vector2(31,0), a+Vector2(245,0)], [Color(trim,0.45), Color(trim,0.0)],1.0,true)

func _wordmark() -> void:
	# The same concentric rings and quarter marks as the lens on the giant.
	var c := Vector2(248,138)
	var line := Color(trim,0.52)
	draw_arc(c,75,-2.67,-0.10,72,Color(trim,0.32),1.0,true)
	draw_arc(c,75,0.10,0.88,28,Color(trim,0.32),1.0,true)
	draw_arc(c,79,-1.47,-0.12,52,line,1.0,true)
	draw_arc(c,79,0.12,0.67,22,line,1.0,true)
	for i in range(-12,6):
		if i == 0: continue
		var ray := Vector2.from_angle(i*PI/28.0)
		draw_line(c+ray*79,c+ray*(84 if i%4 == 0 else 81),line,0.9,true)
	var p := c + Vector2(76,0)
	var lum := 0.70+0.22*sin(time*1.6)
	draw_texture_rect(glow,Rect2(p-Vector2(59,40),Vector2(118,80)),false,Color(Color.WHITE,lum))
	draw_polyline_colors([p-Vector2(34,0),p,p+Vector2(65,0)],[Color(GOLD,0),Color(BRIGHT,lum),Color(GOLD,0)],1.0,true)
	draw_colored_polygon([p-Vector2(10,0),p-Vector2(1,1),p-Vector2(0,8),p+Vector2(1,-1),
		p+Vector2(10,0),p+Vector2(1,1),p+Vector2(0,8),p+Vector2(-1,1)],BRIGHT)
