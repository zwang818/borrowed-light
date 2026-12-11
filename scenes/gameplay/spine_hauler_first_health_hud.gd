extends "res://scenes/gameplay/spine_hauler_health_hud.gd"
## Replace the armor plates with the body meter only when the head armor opens.

const ARMOR_SHELL := Color("#2a3437")
const ARMOR_EDGE := Color("#738687")
const PLATE_LIGHT := Color("#c1dad6")
const PLATE_MID := Color("#89a5a4")
const PLATE_SHADE := Color("#455c65")
const PLATE_SPENT := Color("#3b3136")
const PLATE_CRACK := Color("#a08480")
const PLATE_GAP := 5.0

const LURE := "神明：锁定就侧闪，引它撞墙或阀体，三次正撞破甲。"
const DODGE := "神明：方向锁定，小一，往侧面闪！"
const BREAK := "头甲正在开裂"
const EXPOSED := "头甲破裂 · 用脉冲攻击机身"

var armor_remaining := -1
var _armor_capacity := 0


func configure_first(body_capacity: int, armor_capacity: int) -> void:
	configure(body_capacity, [])
	_armor_capacity = armor_capacity


func reset() -> void:
	super.reset()
	armor_remaining = -1


func show_armor(remaining: int, charge_locked: bool) -> void:
	var plates_changed := armor_remaining != remaining
	armor_remaining = remaining
	show()
	prompt = BREAK if remaining == 0 else ""
	var advice := "" if remaining == 0 else (DODGE if charge_locked else LURE)
	set_tactical_prompt(advice, charge_locked or remaining == 0)
	if plates_changed:
		queue_redraw()


func show_body(body: int) -> void:
	if visible and armor_remaining < 0 and health == body:
		return
	if armor_remaining >= 0:
		armor_remaining = -1
		health = body
		_trail_health = body
	_update_health(body)
	prompt = EXPOSED
	set_tactical_prompt("", true)
	set_process(_hit_left > 0.0)
	queue_redraw()


func _draw() -> void:
	if armor_remaining >= 0:
		_draw_frame("装甲 %d / %d" % [armor_remaining, _armor_capacity], ARMOR_SHELL, ARMOR_EDGE)
		_draw_armor()
	else:
		_draw_frame("机体 %d / %d" % [health, _maximum_health])
		_draw_cells()
	_draw_prompt(91 if not tactical_prompt.is_empty() else 81, STAMP)


func _draw_armor() -> void:
	var width := (BAR_WIDTH - (_armor_capacity - 1) * PLATE_GAP) / _armor_capacity
	for index in _armor_capacity:
		var x := -BAR_WIDTH * 0.5 + index * (width + PLATE_GAP)
		var plate := PackedVector2Array([
			Vector2(x, 46), Vector2(x + width, 46), Vector2(x + width, 54),
			Vector2(x + width - 3, 57), Vector2(x + 3, 57), Vector2(x, 54),
		])
		if index >= armor_remaining:
			draw_colored_polygon(plate, PLATE_SPENT)
			var crack := Vector2(x + width * 0.5, 47)
			draw_polyline(PackedVector2Array([
				crack + Vector2(3, 0), crack + Vector2(-3, 4),
				crack + Vector2(2, 6), crack + Vector2(-4, 9),
			]), PLATE_CRACK, 1.0, true)
		else:
			draw_polygon(plate, PackedColorArray([
				PLATE_MID, PLATE_MID, PLATE_SHADE, PLATE_SHADE, PLATE_SHADE, PLATE_SHADE,
			]))
			draw_rect(Rect2(x, 46, width, 1), PLATE_LIGHT)
			draw_rect(Rect2(x + 6, 50, 2, 3), PLATE_LIGHT)
			draw_rect(Rect2(x + width - 8, 50, 2, 3), PLATE_LIGHT)
