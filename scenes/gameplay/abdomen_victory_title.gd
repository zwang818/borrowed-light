extends CanvasLayer
## First-level victory title and its synchronized musical hit.
signal finished

const SHADE := preload("res://scenes/gameplay/abdomen_victory_shade.gdshader")
const CADENCE := preload("res://assets/audio/mechanicals/disconnect_cadence.wav")
const SETTINGS := preload("res://scenes/ui/user_settings.gd")
const HOLD := 0.65

var surface := Control.new()
var audio := AudioStreamPlayer.new()
var spine_style := false


func _ready() -> void:
	# Above the HUD, below the pause and interaction menus.
	layer = 12
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = SHADE
	if spine_style:
		material.set_shader_parameter("shade_tint", Vector3(0.148, 0.045, 0.073))
	shade.material = material
	surface.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var title := TitleArt.new()
	if spine_style:
		title.configure_spine()
	surface.add_child(title)
	title.spread = -9.0
	title.spark = 1.30
	var reveal := create_tween()
	reveal.tween_property(title, "spread", 5.0, 0.10).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	reveal.tween_property(title, "spread", 0.0, 0.18).set_ease(Tween.EASE_IN_OUT)
	create_tween().tween_property(title, "spark", 0.60, 0.34)

	audio.stream = CADENCE
	audio.volume_db = -5.0
	audio.bus = SETTINGS.MUSIC_BUS
	add_child(audio)
	audio.play()

	var lifetime := create_tween()
	lifetime.tween_interval(HOLD)
	lifetime.tween_property(surface, "modulate:a", 0.0, CADENCE.get_length() - HOLD).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lifetime.tween_callback(_finish)


func _finish() -> void:
	finished.emit()
	queue_free()


class TitleArt extends Control:
	const BASE_FONT := preload("res://assets/fonts/noto_sans_sc_gameplay_ui.ttf")
	const WARM := Color("e9f0e5")
	const COOL := Color("bed5d0")
	const TRACE := Color("5c9288")
	const ARC := Color("f6b288")
	const INK := Color("080e11")

	var headline := FontVariation.new()
	var label_font: Font = BASE_FONT
	var title_font: Font = BASE_FONT
	var title_embolden := 1.12
	var label := "并联清扫者"
	var left_word := "并联"
	var right_word := "断开"
	var label_tint := Color("a6bdb6")
	var glyph_tint := WARM
	var trace_tint := TRACE
	var terminal_tint := COOL
	var arc_tint := ARC
	var ink_tint := INK
	var spread := 0.0:
		set(value):
			spread = value
			queue_redraw()
	var spark := 1.0:
		set(value):
			spark = value
			queue_redraw()

	func configure_spine() -> void:
		label_font = preload("res://assets/fonts/noto_sans_sc_spine_boss_hud.ttf")
		title_font = preload("res://assets/fonts/noto_serif_sc_spine_victory.ttf")
		title_embolden = 0.0
		label = "回流清运机"
		left_word = "回流"
		right_word = "终止"
		label_tint = Color("e6a08d")
		glyph_tint = Color("ffc1ae")
		trace_tint = Color("ce6554")
		terminal_tint = Color("e6a08d")
		arc_tint = Color("ff976c")
		ink_tint = Color("491823")

	func _ready() -> void:
		headline.base_font = title_font
		headline.variation_embolden = title_embolden
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		queue_redraw()

	func _draw() -> void:
		var middle := Vector2(size.x * 0.5, size.y * 0.273).round()
		var fit := minf(size.x / 1152.0, size.y / 648.0)
		draw_set_transform(middle, 0.0, Vector2.ONE * fit)
		_draw_title(Vector2.ZERO)

	func _draw_title(at: Vector2) -> void:
		var small := at + Vector2(0, -49)
		var width := label_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		draw_string(label_font, small + Vector2(-width * 0.5, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, label_tint)
		for side: float in [-1.0, 1.0]:
			var sign_axis := Vector2(side, 0)
			_straight(small + Vector2(0, -5), sign_axis, 59.0, 127.0, Color(trace_tint, 0.56))
			draw_rect(Rect2((small + Vector2(59.0 * side, -5)).round() - Vector2(1, 1), Vector2(2, 2)), Color("9ab9af"))

		var left := at + Vector2(-122 - spread, 25)
		var right := at + Vector2(124 + spread, 29)
		_glyphs(left_word, left, glyph_tint)
		_glyphs(right_word, right, glyph_tint)

		for side: float in [-1.0, 1.0]:
			var extent := Vector2(side, 0)
			_straight(at + Vector2(0, -1), extent, 24.0, 41.0, Color(terminal_tint, 0.69))
			draw_rect(Rect2(at + Vector2(side * 40 - 1, -2), Vector2(2, 3)), terminal_tint)
			var tail := at + Vector2(side * 54, 45)
			draw_polyline(PackedVector2Array([tail, tail + Vector2(side * 156, 0), tail + Vector2(side * 163, -6), tail + Vector2(side * 179, -6)]), Color(trace_tint, 0.54), 1.0)
			var end := at + Vector2(side * 257, 2)
			draw_polyline(PackedVector2Array([end + Vector2(side * 9, -13), end + Vector2(side * 14, -13), end + Vector2(side * 14, 13), end + Vector2(side * 9, 13)]), Color(trace_tint, 0.55), 1.0)

		# The opening in the trace has a warm edge and a cold core.
		var fault := PackedVector2Array([
			at + Vector2(8, -20), at + Vector2(-6, -3), at + Vector2(4, -3), at + Vector2(-9, 18)
		])
		draw_polyline(fault, Color(arc_tint, 0.12 * spark), 16.0, true)
		draw_polyline(fault, Color(arc_tint, 0.30 * spark), 8.0, true)
		draw_polyline(fault, Color(arc_tint, spark), 3.0, true)
		draw_polyline(fault, Color(Color("fff4e0"), spark), 1.0, true)
		for data in [Vector2(-20, -12), Vector2(18, 10), Vector2(10, -27), Vector2(-14, 23)]:
			var point: Vector2 = data
			draw_line(at + point * 0.90, at + point * 1.16, Color(arc_tint, 0.65 * spark), 1.0)

	func _glyphs(value: String, baseline: Vector2, tint: Color) -> void:
		for i in range(value.length()):
			var glyph := value.substr(i, 1)
			var at := baseline + Vector2((i - 0.5) * 78.0, 0)
			var width := headline.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 70).x
			var origin := at - Vector2(width * 0.5, 0)
			draw_string_outline(headline, origin + Vector2(0, 3), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 70, 3, Color(ink_tint, 0.93))
			draw_string(headline, origin, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 70, tint)

	func _straight(at: Vector2, axis: Vector2, start: float, stop: float, tint: Color) -> void:
		draw_line(at + axis * start, at + axis * stop, tint, 1.0)
