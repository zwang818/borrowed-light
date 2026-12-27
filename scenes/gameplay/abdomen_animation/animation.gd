extends RefCounted

const ROOT := "res://scenes/gameplay/abdomen_animation/"
const SIZE := Vector2(1672, 941)
const HEAD_ORIGINS := [Vector2(668,29), Vector2(698,586), Vector2(718,479), Vector2(698,296), Vector2(875,571)]

var frame: TextureRect
var crop: Control
var puppet
var effect: ShaderMaterial
var opening := false

func _init(art: TextureRect) -> void:
	frame = art
	frame.resized.connect(_layout)

func clear() -> void:
	if crop:
		crop.hide()
		crop.queue_free()
		crop = null
		puppet = null
	frame.material = null
	effect = null

func _layout() -> void:
	if not crop:
		return
	# Match KEEP_ASPECT_CENTERED even when the subtitle wraps.
	var factor := minf(frame.size.x / SIZE.x, frame.size.y / SIZE.y)
	crop.scale = Vector2.ONE * factor
	crop.position = (frame.size - SIZE * factor) * 0.5

func _texture(file: String) -> Texture2D:
	return load(ROOT + file + ".png")

func _attach(node: Node2D, page: int) -> void:
	crop = Control.new()
	crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crop.clip_contents = true
	crop.size = SIZE
	frame.add_child(crop)
	_layout()
	puppet = node
	puppet.page = page
	puppet.sheet = frame.texture
	puppet.actor = _texture("actor")
	puppet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	crop.add_child(node)

func show_shot(shot: int, page: int) -> void:
	effect = ShaderMaterial.new()
	opening = shot < 0
	var id := "%02d" % (page + 1)
	if opening:
		effect.shader = preload("call.gdshader")
		if page in [0, 4]:
			effect.set_shader_parameter("head", _texture("call_head" + id))
			effect.set_shader_parameter("body", _texture("body" + id))
			effect.set_shader_parameter("shade", _texture("shadow" + id))
	elif shot < 5:
		effect.shader = preload("blueprint.gdshader")
		effect.set_shader_parameter("pos", HEAD_ORIGINS[page])
		effect.set_shader_parameter("head", _texture("head" + id))
		effect.set_shader_parameter("part", _texture("move" + id))
		if page >= 2:
			_attach(preload("blueprint.gd").new(), page)
	elif shot >= 8:
		var record_id: int = 41 + page if shot < 11 else (51 + page if shot < 13 else 53)
		effect.shader = preload("records.gdshader")
		effect.set_shader_parameter("id", record_id)
		if record_id == 53:
			effect.set_shader_parameter("hall", preload("res://assets/backgrounds/abdomen_dialogue/weapon-03.webp"))
		if record_id in [41, 53]:
			_attach(preload("records_actor.gd").new(), record_id)
	elif shot == 5:
		effect.shader = preload("blue.gdshader")
	else:
		effect.shader = preload("bg.gdshader")
		var steel := preload("steel.webp")
		effect.set_shader_parameter("steel", steel)
		_attach(preload("rig.gd").new(), page)
		puppet.face = _texture("face")
		puppet.front = _texture("front")
		puppet.modules = _texture("modules")
		puppet.socket = preload("res://assets/backgrounds/abdomen_dialogue/weapon-02.webp")
		var metal := ShaderMaterial.new()
		metal.shader = preload("metal.gdshader")
		metal.set_shader_parameter("patina", steel)
		metal.set_shader_parameter("scene", page)
		puppet.material = metal
	if shot < 8 and shot != 5:
		effect.set_shader_parameter("page", page)
	frame.material = effect
	animate(0.0)

func animate(seconds: float) -> void:
	effect.set_shader_parameter("time_s" if opening else "t", seconds)
	if puppet:
		puppet.time = seconds
		if puppet.material:
			puppet.material.set_shader_parameter("seconds", seconds)
		puppet.queue_redraw()
