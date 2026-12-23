extends Node2D
## The cradle. Coordinates follow the 1672 x 941 composition.
const ROWS := [0,213,428,644,867,1082,1302,1516,1774]
const START := Vector2(836,822)
const ENAMEL := preload("enamel.gdshader")
@onready var stage := $Stage
@onready var feet := $Stage/Feet
@onready var rig := $Orbit/Armillary
var clock := 0.0
var stride := 0.0
var facing := 4
@export_range(1.0, 1.6, 0.01) var approach_zoom := 1.42
var focus := 0.0
var locked := false
var _sync := 0.0
var _power := 1.0
var _motes := Node2D.new()

func _ready():
	for wheel in $Vault/Train.get_children():
		for index in wheel.mesh.get_surface_count():
			var base = wheel.mesh.surface_get_material(index)
			var metal := ShaderMaterial.new()
			metal.shader = preload("vault.gdshader")
			metal.set_shader_parameter("pigment", base.albedo_color)
			metal.set_shader_parameter("depth", .97 if wheel.name == "Outer" else .65)
			wheel.set_surface_override_material(index,metal)
	stage.add_child(_motes)
	_motes.draw.connect(_draw_motes)
	var points := PackedVector2Array()
	for i in 32:
		points.append(Vector2.from_angle(i*TAU/32)*31)
	$Stage/Feet/Shadow.polygon = points
	for node in rig.get_children():
		if node is MeshInstance3D:
			for i in node.mesh.get_surface_count():
				var base = node.mesh.surface_get_material(i)
				var mat := ShaderMaterial.new()
				mat.shader = ENAMEL
				mat.set_shader_parameter("pigment",base.albedo_color)
				mat.set_shader_parameter("luminous",base.resource_name in ["Hot","Thread"])
				node.set_surface_override_material(i,mat)

func reset_room() -> void:
	feet.position = START
	clock = 0.0
	stride = 0.0
	facing = 4
	focus = 0.0
	set_sync(0.0)
	set_power(1.0)
	_update_stage(0.0)

func _process(delta):
	_update_stage(delta)

func _update_stage(delta: float) -> void:
	var dt := minf(delta,.05)
	clock += dt * (1.0 - _sync)
	_motes.queue_redraw()
	var tilt := Basis(Vector3.RIGHT,deg_to_rad(-62.))
	$Vault/Train/Outer.basis = tilt*Basis(Vector3.BACK,clock*.035)
	$Vault/Train/Deep.basis = tilt*Basis(Vector3.BACK,-clock*.056)
	$Vault/Train/Deep.position = Vector3(0,-2.06,-3.5)
	var axis := Vector2.ZERO if locked else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var old: Vector2 = feet.position
	var p := old+axis*dt*Vector2(190,119)
	p.y = clampf(p.y,473,909)
	# Elliptical floor joined to a narrow bridge. Keep both feet on the rim.
	var bridge := 61.+(p.y-590.)*.083
	if absf(old.x-836)>bridge and p.y>old.y:
		p.y = minf(p.y,493.+106.*sqrt(maxf(0.,1.-pow((old.x-836.)/317.,2))))
	var reach := maxf(bridge,317.*sqrt(maxf(0.,1.-pow((p.y-493.)/106.,2))))
	p.x = clampf(p.x,836.-reach,836.+reach)
	feet.position = p
	$Stage/Platform.material.set_shader_parameter("feet",p)
	var step := p-old
	if step.length()>.01:
		stride += step.length()/14.
		facing = posmod(roundi((axis.angle()-PI/2.)/(PI/4.)),8)
	var col:int = [1,2,3,2][int(stride)%4] if step.length()>.01 else 0
	var h:int = ROWS[facing+1]-ROWS[facing]
	var actor := $Stage/Feet/Xiaoyi
	actor.region_rect = Rect2(roundf(221.75*col),ROWS[facing],221,h)
	actor.scale = Vector2.ONE*114./h
	actor.position.y = -51. + sin(clock*2.)*.8 + 7.0 * (1.0 - _power)
	actor.rotation = -0.13 * (1.0 - _power)
	actor.modulate = Color('493955').lerp(Color.WHITE, _power)
	feet.scale = Vector2.ONE*lerpf(.71,1.07,(p.y-473.)/436.)
	var approach := smoothstep(0.0, START.y - 473.0, START.y - p.y)
	focus = lerpf(focus, approach, 1.0 - exp(-dt * 5.0))
	var screen := get_viewport_rect().size
	var canvas := Vector2($Stage/Platform.texture.get_size())
	var fit := minf(screen.x / canvas.x, screen.y / canvas.y)
	var zoom := fit * lerpf(1.0, approach_zoom, focus)
	# Pin the upper edge to keep the crown visible throughout the push-in.
	var pan := (836.0 - p.x) * 0.115 * focus * zoom
	stage.scale = Vector2.ONE * zoom
	stage.position = Vector2((screen.x - canvas.x * zoom) * 0.5 + pan,
			(screen.y - canvas.y * fit) * 0.5).round()
	$Stage/Platform.material.set_shader_parameter("drift",Vector2((836.-p.x)*.064,focus*16.))
	$Stage/Platform.material.set_shader_parameter("time",clock)
	$Stage/Light.material.set_shader_parameter("time",clock)
	rig.get_node("Ecliptic").basis = Basis(Vector3.BACK,deg_to_rad(21.)+.04*sin(clock*.32))*Basis(Vector3.RIGHT,deg_to_rad(-77.)+.038*sin(clock*.4))*Basis(Vector3.BACK,clock*.124)
	rig.get_node("Meridian").basis = Basis(Vector3.BACK,deg_to_rad(-20.))*Basis(Vector3.RIGHT,deg_to_rad(74.)+.042*sin(clock*.53))*Basis(Vector3.BACK,-clock*.17)
	rig.get_node("Crown").rotation.y = deg_to_rad(46.)+.09*sin(clock*.33)
	for i in 3:
		rig.get_node("Filament"+str(i)).rotation = Vector3(.34*sin(clock+i),.45*cos(clock*.78+i),clock*(.38+i*.22)*(-1 if i==1 else 1))
	rig.get_node("Heart").scale = Vector3.ONE*(1.+.13*sin(clock*1.7))

func set_sync(progress: float) -> void:
	_sync = clampf(progress, 0.0, 1.0)
	var remaining := 1.0 - smoothstep(0.15, 0.96, _sync)
	$Stage/Light.modulate.a = remaining
	$Stage/Gyroscope.modulate = Color("504362").lerp(Color.WHITE, remaining)
	$Stage/Platform.material.set_shader_parameter("energy", remaining)
	for i in 3:
		rig.get_node("Filament"+str(i)).visible = remaining > 0.01
	rig.get_node("Heart").visible = remaining > 0.01


func set_power(value: float) -> void:
	_power = clampf(value, 0.0, 1.0)


func _draw_motes() -> void:
	var anchor := Vector2(836, 187)
	var chest: Vector2 = feet.position - Vector2(0, 45) * feet.scale.y
	for i in 58:
		var phase := i * 2.4 + clock * 0.6
		var t := smoothstep(i * 0.012, i * 0.012 + 0.31, _sync)
		var radius := (22.0 + i % 7 * 6.0) * (1.0 - t)
		var pos := anchor.lerp(chest, t) + Vector2.from_angle(phase + t * TAU) * radius
		var a := (0.55 + 0.35 * sin(phase + clock)) * (1.0 - smoothstep(0.94, 1.0, t))
		_motes.draw_circle(pos, 4.0, Color(1, .58, .18, a * .21))
		_motes.draw_circle(pos, 1.7, Color(1, .92, .68, a))
	if _sync > 0.0:
		var glow := _power * smoothstep(0.0, 0.65, _sync)
		_motes.draw_circle(chest, 10, Color(1, .66, .23, glow*.4))
		_motes.draw_circle(chest, 4, Color(1, .93, .7, glow))
