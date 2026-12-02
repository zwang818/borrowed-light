extends CanvasLayer

signal finished

const CLEANER := preload("res://assets/backgrounds/enemy_intro/cleaner-card-v2.png")
const BOSS := preload("res://assets/backgrounds/enemy_intro/parallel-cleaner-card.png")
const COLLISION := preload("res://assets/audio/mechanicals/02_shell_hit.wav")
const CARD_SIZE := Vector2(836, 470.5)
const IMPACT_SCALE := 0.70
const FRAGMENT_GRID := Vector2i(4, 3)

var _stage := Control.new()

func _ready() -> void:
	layer = 24
	process_mode = Node.PROCESS_MODE_ALWAYS
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	get_viewport().size_changed.connect(_layout)
	_layout()

	var left := _make_card(CLEANER, -CARD_SIZE.x * 0.54, 1.0)
	var right := _make_card(CLEANER, CARD_SIZE.x * 0.54, 1.0)
	var boss := _make_card(BOSS, 0.0, 1.48)
	boss.hide()
	boss.scale = Vector2.ONE * 1.12
	var flash := ColorRect.new()
	flash.color = Color("ffe2a1")
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.size = CARD_SIZE * 1.48
	flash.position = -flash.size * 0.5
	flash.modulate.a = 0.0
	_stage.add_child(flash)
	var sound := AudioStreamPlayer.new()
	sound.stream = COLLISION
	sound.volume_db = -5.0
	add_child(sound)

	var contact := CARD_SIZE.x * IMPACT_SCALE * 0.5
	var sequence := create_tween()
	sequence.tween_interval(0.38)
	sequence.tween_method(func(progress: float):
		var scale_factor := lerpf(1.0, IMPACT_SCALE, progress)
		var distance := lerpf(CARD_SIZE.x * 0.54, contact, progress)
		left.scale = Vector2.ONE * scale_factor
		right.scale = left.scale
		left.position.x = -CARD_SIZE.x * 0.5 - distance
		right.position.x = -CARD_SIZE.x * 0.5 + distance
	, 0.0, 1.0, 1.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sequence.tween_callback(func():
		sound.play()
		flash.modulate.a = 0.24)
	sequence.tween_method(func(progress: float):
		var shake := sin(progress * TAU * 2.0) * (1.0 - progress)
		left.rotation = shake * 0.12
		right.rotation = -left.rotation
		left.position.y = -CARD_SIZE.y * 0.5 + shake * 12.0
		right.position.y = -CARD_SIZE.y * 0.5 - shake * 12.0
	, 0.0, 1.0, 0.28)
	sequence.parallel().tween_property(flash, "modulate:a", 0.0, 0.18)
	var fragments := _make_fragments(contact)
	var sparks := _make_sparks()
	sequence.tween_callback(func():
		left.hide()
		right.hide()
		for fragment in fragments:
			fragment.show()
		for spark in sparks:
			spark.show())
	sequence.tween_method(_move_fragments.bind(fragments, sparks), 0.0, 1.0, 0.68)
	sequence.tween_callback(func():
		for fragment in fragments:
			fragment.hide()
		for spark in sparks:
			spark.hide()
		boss.show()
		_stage.move_child(flash, -1)
		flash.modulate.a = 0.48)
	sequence.tween_property(boss, "scale", Vector2.ONE * 1.48, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	sequence.parallel().tween_property(flash, "modulate:a", 0.0, 0.28)
	sequence.tween_interval(1.02)
	sequence.tween_property(boss, "modulate:a", 0.0, 0.50)
	sequence.finished.connect(func(): finished.emit())

func _make_fragments(contact: float) -> Array[Polygon2D]:
	var fragments: Array[Polygon2D] = []
	var cell := CARD_SIZE / Vector2(FRAGMENT_GRID)
	var uv_scale := CLEANER.get_size() / CARD_SIZE
	for side in [-1.0, 1.0]:
		for row in FRAGMENT_GRID.y:
			for column in FRAGMENT_GRID.x:
				var corner := Vector2(column, row) * cell
				var top_right := corner + Vector2(cell.x, 0)
				var bottom_left := corner + Vector2(0, cell.y)
				var bottom_right := corner + cell
				for triangle in [[corner, top_right, bottom_right], [corner, bottom_right, bottom_left]]:
					var center: Vector2 = (triangle[0] + triangle[1] + triangle[2]) / 3.0
					var fragment := Polygon2D.new()
					fragment.texture = CLEANER
					fragment.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					var points := PackedVector2Array()
					var uv := PackedVector2Array()
					for vertex: Vector2 in triangle:
						points.append((vertex - center) * IMPACT_SCALE)
						uv.append(vertex * uv_scale)
					fragment.polygon = points
					fragment.uv = uv
					var start := (center - CARD_SIZE * 0.5) * IMPACT_SCALE + Vector2(side * contact, 0)
					fragment.position = start
					fragment.set_meta("start", start)
					fragment.hide()
					_stage.add_child(fragment)
					fragments.append(fragment)
	return fragments

func _make_sparks() -> Array[Line2D]:
	var sparks: Array[Line2D] = []
	for index in 22:
		var spark := Line2D.new()
		spark.rotation = float(index) * 2.39996
		spark.width = 3.0 if index % 3 == 0 else 1.5
		spark.default_color = Color("fff3b0") if index % 3 == 0 else Color("ff9744")
		spark.hide()
		_stage.add_child(spark)
		sparks.append(spark)
	return sparks

func _move_fragments(progress: float, fragments: Array[Polygon2D], sparks: Array[Line2D]) -> void:
	var burst := sin(PI * minf(progress / 0.64, 1.0))
	var pull := smoothstep(0.22, 1.0, progress)
	for index in fragments.size():
		var fragment := fragments[index]
		var start: Vector2 = fragment.get_meta("start")
		var direction := start.normalized().rotated(sin(index * 2.4) * 0.64)
		var scatter := 38.0 + float(index % 7) * 11.0
		fragment.position = start.lerp(Vector2.ZERO, pull) + direction * burst * scatter
		fragment.rotation = sin(index * 2.4) * (burst + pull) * 1.2
		fragment.scale = Vector2.ONE * lerpf(1.0, 0.12, pull)
		fragment.modulate.a = 1.0 - smoothstep(0.88, 1.0, progress)
	for index in sparks.size():
		var spark := sparks[index]
		var reach := (25.0 + float(index % 7) * 9.0) * (1.0 + progress * 4.0)
		spark.points = PackedVector2Array([Vector2(reach, 0), Vector2(reach + 24.0 * (1.0 - progress), 0)])
		spark.modulate.a = 1.0 - progress


func _make_card(art: Texture2D, center_x: float, scale_factor: float) -> TextureRect:
	var card := TextureRect.new()
	card.texture = art
	card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.size = CARD_SIZE
	card.pivot_offset = CARD_SIZE * 0.5
	card.position = Vector2(center_x, 0.0) - card.pivot_offset
	card.scale = Vector2.ONE * scale_factor
	_stage.add_child(card)
	return card

func _layout() -> void:
	var viewport := get_viewport().get_visible_rect().size
	_stage.position = viewport * 0.5
	_stage.scale = Vector2.ONE * minf(viewport.x * 0.46 / CARD_SIZE.x, viewport.y * 0.44 / CARD_SIZE.y)
