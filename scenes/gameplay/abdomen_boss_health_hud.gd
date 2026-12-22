extends Control
## Screen-space health for the abdomen encounter.

const SPINE_HUD := preload("res://scenes/gameplay/spine_hauler_health_hud.gd")
const FONT := preload("res://assets/fonts/noto_sans_sc_gameplay_ui.ttf")
const INK := Color("121b20")
const FRAME := Color("526a6c")
const DETAIL := Color("8aa7a1")
const TITLE := Color("e0e9e1")
const COPPER := Color("cfa05a")
const LIGHT_RIM := Color("f1ce8d")
const EMBER := Color("a94130")
const PALE_HIT := Color("fff0cd")
const CELL_SPACING := 1.0
const PHASE_SPACING := 5.0
const BAR_INSET_WIDTH := 476.0

var health := 0
var max_health := 20
var phase_threshold := 10
var trailing_health := 0
var chip_alpha := 0.0
var chip_tween: Tween
var visibility_tween: Tween
var bold := FontVariation.new()
var tactical_prompt := ""
var _prompt_font := FontVariation.new()
var _prompt_timer: Tween
var _speech := AudioStreamPlayer.new()


func configure(starting_health: int, capacity: int, threshold: int) -> void:
	max_health = capacity
	phase_threshold = threshold
	health = starting_health
	trailing_health = starting_health


func _ready() -> void:
	_speech.volume_db = -2.0
	_speech.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_speech)
	hidden.connect(_speech.stop)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_font.base_font = SPINE_HUD.FONT
	_prompt_font.fallbacks = [SPINE_HUD.SPINE_THEME.default_font, preload("res://assets/fonts/lxgw_wenkai.ttf")]
	bold.base_font = FONT
	bold.variation_embolden = 0.38
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	modulate.a = 0.0
	visibility_tween = create_tween()
	visibility_tween.tween_property(self, "modulate:a", 1.0, 0.18)


func set_tactical_prompt(text: String, voice: AudioStream = null) -> void:
	_speech.stop()
	if is_instance_valid(_prompt_timer):
		_prompt_timer.kill()
	tactical_prompt = text
	queue_redraw()
	if not text.is_empty():
		var duration := 2.8
		if voice != null:
			_speech.stream = voice
			_speech.play()
			duration = maxf(duration, voice.get_length() + 0.2)
		_prompt_timer = create_tween()
		_prompt_timer.tween_interval(duration)
		_prompt_timer.tween_callback(set_tactical_prompt.bind(""))


func update_health(value: int) -> void:
	var updated := clampi(value, 0, max_health)
	if updated == health:
		return
	if is_instance_valid(chip_tween):
		chip_tween.kill()
	if updated < health:
		trailing_health = maxi(health, trailing_health) if chip_alpha > 0.0 else health
		_set_chip_alpha(1.0)
		chip_tween = create_tween()
		chip_tween.tween_interval(0.10)
		chip_tween.tween_method(_set_chip_alpha, 1.0, 0.0, 0.18)
	else:
		trailing_health = updated
		_set_chip_alpha(0.0)
	health = updated
	queue_redraw()

	if health == 0:
		set_tactical_prompt("")
		visibility_tween.kill()
		visibility_tween = create_tween()
		visibility_tween.tween_interval(0.10)
		visibility_tween.tween_property(self, "modulate:a", 0.0, 0.24)
		visibility_tween.tween_callback(hide)


func _set_chip_alpha(value: float) -> void:
	chip_alpha = value
	queue_redraw()


func _draw() -> void:
	var scale_factor := clampf(size.x / 1152.0, 0.78, 1.25)
	draw_set_transform(Vector2(roundf(size.x * 0.5), 0.0), 0, Vector2.ONE * scale_factor)
	if not tactical_prompt.is_empty():
		SPINE_HUD.draw_tactical_prompt(self, _prompt_font, tactical_prompt, 91)
	var title := "并联清扫者"
	var title_size := 19
	var widths := bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size)
	var origin := Vector2(-247, 36)
	for i in range(title.length()):
		var glyph := title.substr(i, 1)
		var at := origin + Vector2(i * (widths.x / title.length() + 1.5), 0)
		draw_string_outline(bold, at + Vector2(0, 1), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, 3, Color(INK, 0.98))
		draw_string(bold, at, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, TITLE)

	var shell := PackedVector2Array([
		Vector2(-250, 43), Vector2(250, 43), Vector2(244, 58), Vector2(-244, 58)
	])
	var shadow := PackedVector2Array()
	for point in shell:
		shadow.append(point + Vector2(0, 2))
	draw_colored_polygon(shadow, Color("0e171c"))
	draw_colored_polygon(shell, Color("1c282b"))
	var edge := shell.duplicate()
	edge.append(shell[0])
	draw_polyline(edge, FRAME, 1.0, true)
	draw_line(Vector2(-241, 44), Vector2(241, 44), Color(DETAIL, 0.30), 1.0)

	var cell_width := (BAR_INSET_WIDTH - (max_health - 1) * CELL_SPACING - PHASE_SPACING) / max_health
	var left := -BAR_INSET_WIDTH * 0.5
	var stride := cell_width + CELL_SPACING
	var heat := smoothstep(0.12, 0.95, 1.0 - float(health) / max_health)
	for i in max_health:
		var x := left + i * stride + (PHASE_SPACING if i >= phase_threshold else 0.0)
		if i < health:
			var start := float(i) / health
			var stop := float(i + 1) / health
			_draw_metal_cell(x, cell_width, start, stop, heat)
		else:
			var chip := chip_alpha if i < trailing_health else 0.0
			draw_rect(Rect2(x, 47, cell_width, 7), Color("11191d").lerp(Color("6c4a34"), chip))
			draw_rect(Rect2(x, 47, cell_width, 1), Color("253435").lerp(PALE_HIT, chip))

	var marker_x := left + phase_threshold * stride + (PHASE_SPACING - CELL_SPACING) * 0.5
	var marker := Color("a0b1a9").lerp(Color("edb16c"), heat * 0.64)
	if health <= phase_threshold and trailing_health > phase_threshold:
		marker = marker.lerp(PALE_HIT, chip_alpha)
	draw_line(Vector2(marker_x, 45), Vector2(marker_x, 58), marker, 1.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(marker_x - 3, 62), Vector2(marker_x + 3, 62), Vector2(marker_x, 59)
	]), marker.darkened(0.12))
	if chip_alpha > 0.0:
		var edge_x := left + health * stride + (PHASE_SPACING if health >= phase_threshold else 0.0)
		draw_rect(Rect2(edge_x, 47, 2, 7), Color(PALE_HIT, chip_alpha))


func _draw_metal_cell(x: float, width: float, start: float, stop: float, heat: float) -> void:
	var base_left := _metal_at(start, heat)
	var base_right := _metal_at(stop, heat)
	var top_left := base_left.lerp(LIGHT_RIM, 0.41)
	var top_right := base_right.lerp(LIGHT_RIM, 0.41)
	var bottom_left := base_left.darkened(0.25)
	var bottom_right := base_right.darkened(0.25)
	draw_polygon(
		PackedVector2Array([Vector2(x, 47), Vector2(x + width, 47), Vector2(x + width, 54), Vector2(x, 54)]),
		PackedColorArray([top_left, top_right, bottom_right, bottom_left])
	)
	draw_line(Vector2(x, 47.5), Vector2(x + width, 47.5), Color(LIGHT_RIM, 0.81), 1.0)


func _metal_at(progress: float, heat: float) -> Color:
	var copper := COPPER.lerp(Color("e5b775"), progress * 0.46)
	var ember_weight := heat * (0.10 + 0.79 * smoothstep(0.26, 1.0, progress))
	return copper.lerp(EMBER, ember_weight)
