extends Control
## Screen-space Spine Boss meter. The barrage also shows copper-core progress.

const FONT := preload("res://assets/fonts/noto_sans_sc_spine_boss_hud.ttf")
const SPINE_THEME := preload("res://scenes/gameplay/spine_flow_theme.tres")
const INK := Color("#20181b")
const TITLE := Color("#f3e1d2")
const STAMP := Color("#d6b8a8")
const EMPTY := Color("#21181c")
const FILLED_HIGH := Color("#f06a54")
const FILLED_LOW := Color("#a1323b")
const SHADOW_HIGH := Color("#a83035")
const SHADOW_LOW := Color("#551421")
const RIM_HIGH := Color("#ff9e80")
const RIM_LOW := Color("#be4b52")
const HIT := Color("#ffd4b9")
const COPPER := Color("#e6a16b")
const CORE_HOT := Color("#fff0ce")
const CORE_EMPTY := Color("#3b2928")
const CELL_SPACING := 1.0
const PHASE_SPACING := 5.0
const BAR_WIDTH := 476.0
const CORE_COUNT := 3
const CORE_WIDTH := 22.0
const CORE_GAP := 5.0
const CORE_PULSE_SECONDS := 0.66
const HIT_SECONDS := 0.28
const PROMPT_HOLD_SECONDS := 2.0
const DIVINE_PROMPT_SIZE := 18
const DIVINE_PROMPT_OUTLINE := 4

var health := 0
var completed_cores := 0
var open_core := -1
var prompt := ""
var tactical_prompt := ""
var refill_status := ""
var _maximum_health := 0
var _phase_breaks: Array[int] = []
var _trail_health := 0
var _hit_left := 0.0
var _pulse_time := 0.0
var _prompt_hold_left := 0.0
var _victory_fade: Tween
var _bold := FontVariation.new()
var _prompt_font := FontVariation.new()


func configure(capacity: int, phase_breaks: Array[int]) -> void:
	_maximum_health = capacity
	_phase_breaks = phase_breaks


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	_bold.base_font = FONT
	_bold.variation_embolden = 0.38
	_prompt_font.base_font = FONT
	_prompt_font.fallbacks = [SPINE_THEME.default_font]
	reset()


func reset() -> void:
	if _victory_fade != null:
		_victory_fade.kill()
		_victory_fade = null
	hide()
	modulate.a = 1.0
	health = _maximum_health
	completed_cores = 0
	open_core = -1
	_trail_health = health
	_hit_left = 0.0
	_pulse_time = 0.0
	prompt = ""
	tactical_prompt = ""
	_prompt_hold_left = 0.0
	refill_status = ""
	set_process(false)


func update_round(body: int, body_floor: int, form: int, core_left: int, core_is_open: bool) -> void:
	_update_health(body)
	completed_cores = form + int(core_left == 0)
	var exposed := form if core_is_open else -1
	if exposed != open_core:
		_pulse_time = 0.0
	open_core = exposed
	if completed_cores == CORE_COUNT:
		prompt = "靠近亮起的锁臂"
	elif core_left == 0:
		prompt = "铜芯已摧毁 · 等待换形"
	elif open_core == CORE_COUNT - 1:
		prompt = "最后铜芯开放 · 攻击亮起的铜芯"
	elif open_core >= 0:
		prompt = "铜芯开放 · 攻击亮起的铜芯"
	elif health == 0:
		prompt = "机体已耗尽 · 等待铜芯开放"
	elif health == body_floor:
		prompt = "机体耐久锁定 · 等待铜芯开放"
	else:
		prompt = "攻击机体"
	set_process(_hit_left > 0.0 or open_core >= 0 or _prompt_hold_left > 0.0)
	queue_redraw()


func set_tactical_prompt(value: String, interrupt := false) -> void:
	if tactical_prompt == value or (_prompt_hold_left > 0.0 and not interrupt):
		return
	tactical_prompt = value
	_prompt_hold_left = PROMPT_HOLD_SECONDS if not value.is_empty() else 0.0
	if _prompt_hold_left > 0.0:
		set_process(true)
	queue_redraw()


func set_refill_status(value: String) -> void:
	if refill_status == value:
		return
	refill_status = value
	queue_redraw()


func _update_health(body: int) -> void:
	if not visible:
		show()
	elif body < health:
		_trail_health = maxi(_trail_health, health) if _hit_left > 0.0 else health
		_hit_left = HIT_SECONDS
	health = body


func finish() -> void:
	health = 0
	completed_cores = CORE_COUNT
	open_core = -1
	_hit_left = 0.0
	prompt = "炮阵停机 · 胸腔闸解锁"
	tactical_prompt = ""
	_prompt_hold_left = 0.0
	refill_status = ""
	set_process(false)
	queue_redraw()
	_victory_fade = create_tween()
	_victory_fade.tween_interval(1.2)
	_victory_fade.tween_property(self, "modulate:a", 0.0, 0.32)
	_victory_fade.tween_callback(hide)


func _process(delta: float) -> void:
	var animating := _hit_left > 0.0 or open_core >= 0
	_hit_left = maxf(_hit_left - delta, 0.0)
	_pulse_time += delta
	_prompt_hold_left = maxf(_prompt_hold_left - delta, 0.0)
	set_process(_hit_left > 0.0 or open_core >= 0 or _prompt_hold_left > 0.0)
	if animating:
		queue_redraw()


func _draw() -> void:
	if _maximum_health == 0:
		return
	_draw_frame("机体 %d / %d" % [health, _maximum_health])
	_draw_cells()
	_draw_cores()
	var speaking := not tactical_prompt.is_empty()
	_draw_prompt(96 if speaking else 92, Color("#ffcf9d") if open_core >= 0 else STAMP)
	if refill_status.begins_with("神明："):
		_draw_centered_text(refill_status, 132, DIVINE_PROMPT_SIZE, CORE_HOT, DIVINE_PROMPT_OUTLINE)
	elif not refill_status.is_empty():
		_draw_centered_text(refill_status, 124 if speaking else 109, 12, STAMP)


func _draw_frame(count: String, shell_fill := Color("#362529"), shell_edge := Color("#82564d")) -> void:
	var scale_factor := minf(clampf(size.x / 1152.0, 0.78, 1.25), size.x / 530.0)
	draw_set_transform(Vector2(roundf(size.x * 0.5), 0), 0, Vector2.ONE * scale_factor)
	_draw_text(_bold, Vector2(-245, 36), "回流清运机", 19, TITLE)
	var count_width := FONT.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_draw_text(FONT, Vector2(244 - count_width, 36), count, 14, STAMP)

	var shell := PackedVector2Array([
		Vector2(-250, 43), Vector2(250, 43), Vector2(250, 48),
		Vector2(242, 61), Vector2(-242, 61), Vector2(-250, 48),
	])
	draw_colored_polygon(shell, shell_fill)
	var edge := shell.duplicate()
	edge.append(shell[0])
	draw_polyline(edge, shell_edge, 1.0, true)


func _draw_prompt(y: float, color: Color) -> void:
	if tactical_prompt.is_empty():
		_draw_centered_text(prompt, y, 14, color)
	else:
		draw_tactical_prompt(self, _prompt_font, tactical_prompt, y)


static func draw_tactical_prompt(hud: Control, font: Font, text: String, y: float) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, DIVINE_PROMPT_SIZE).x
	var at := Vector2(-width * 0.5, y)
	hud.draw_string_outline(font, at + Vector2.DOWN, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DIVINE_PROMPT_SIZE, DIVINE_PROMPT_OUTLINE, INK)
	hud.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, DIVINE_PROMPT_SIZE, CORE_HOT)


func _draw_centered_text(value: String, y: float, font_size: int, color: Color, outline_size := 3) -> void:
	var width := _prompt_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	_draw_text(_prompt_font, Vector2(-width * 0.5, y), value, font_size, color, outline_size)


func _draw_cells() -> void:
	var fraction := float(health) / _maximum_health
	var light := FILLED_LOW.lerp(FILLED_HIGH, fraction)
	var shade := SHADOW_LOW.lerp(SHADOW_HIGH, fraction)
	var rim := RIM_LOW.lerp(RIM_HIGH, fraction)
	var width := (BAR_WIDTH - (_maximum_health - 1) * CELL_SPACING - _phase_breaks.size() * PHASE_SPACING) / _maximum_health
	var x := -BAR_WIDTH * 0.5
	for index in _maximum_health:
		if index in _phase_breaks:
			x += PHASE_SPACING
		var cell := Rect2(x, 47, width, 9)
		if index < health:
			var red := light.lerp(shade, 0.64 * index / maxi(1, _maximum_health - 1))
			draw_polygon(PackedVector2Array([
				cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y),
			]), PackedColorArray([red, red, red.darkened(0.24), red.darkened(0.24)]))
			draw_rect(Rect2(x, 47, width, 1), rim)
		else:
			var hit := clampf(_hit_left / 0.18, 0.0, 1.0) if index < _trail_health else 0.0
			draw_rect(cell, EMPTY.lerp(Color("#683431"), hit))
			draw_rect(Rect2(x, 47, width, 1), Color("#3d282c").lerp(HIT, hit))
		x += width + CELL_SPACING


func _draw_cores() -> void:
	var span := CORE_COUNT * CORE_WIDTH + (CORE_COUNT - 1) * CORE_GAP
	for index in CORE_COUNT:
		var x := -span * 0.5 + index * (CORE_WIDTH + CORE_GAP)
		var color := COPPER if index >= completed_cores else CORE_EMPTY
		if index == open_core:
			var pulse := 0.5 + 0.5 * cos(_pulse_time / CORE_PULSE_SECONDS * TAU)
			color = Color("#8a4931").lerp(CORE_HOT, pulse)
			draw_rect(Rect2(x - 2, 64, CORE_WIDTH + 4, 9), Color(COPPER, pulse * 0.20))
		draw_rect(Rect2(x, 65, CORE_WIDTH, 6), color.darkened(0.22))
		draw_rect(Rect2(x, 65, CORE_WIDTH, 1), color)


func _draw_text(font: Font, at: Vector2, value: String, font_size: int, color: Color, outline_size := 3) -> void:
	draw_string_outline(font, at + Vector2.DOWN, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_size, INK)
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
