extends Node2D
## Mechanical cues in the intro. Only the second form gets the lens flourish.
const ATLAS := preload("atlas/score/score.png")
const PLAN := preload("atlas/score/score.json")
const CLOCK := preload("../score/conductor.gd")
const PH := preload("../four_phase/encounter.gd").Phase

var _boss
var _events: Array[Dictionary] = []
var _last := -1


func bind(room: Node2D) -> void:
	name = "ScoreOverture"
	_boss = room.boss
	z_index = 14
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var metal := CanvasItemMaterial.new()
	metal.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = metal
	room.music.subdivision.connect(_beat)
	room.music.cleared.connect(reset)
	_boss.phase_changed.connect(_phase_changed)
	reset()


func reset() -> void:
	_events.clear()
	_last = -1
	hide()
	queue_redraw()


func _phase_changed(_next: int) -> void:
	reset()


func _flash(id: StringName, size: float, beats: float) -> void:
	_events.append({"id":id, "size":size, "age":0.0, "length":beats * CLOCK.BEAT})
	show()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _events.is_empty():
		return
	for i in range(_events.size() - 1, -1, -1):
		var event := _events[i]
		event.age += delta
		if event.age >= event.length:
			_events.remove_at(i)
	visible = not _events.is_empty()
	queue_redraw()


func _beat(_step: int) -> void:
	if _boss.phase != PH.INTRO and not (_boss.phase == PH.TRANSITION and _boss.form == _boss.Form.PULSE):
		return
	var now := roundi(_boss.elapsed / CLOCK.TICK)
	for i in range(maxi(_last + 1, now - 2), now + 1):
		if _boss.phase == PH.INTRO:
			if i == 48:
				_boss.effects.sound(&"unlock", 1.0, -15)
			elif i == 64:
				_boss.effects.sound(&"power", 1.0, -14)
		elif i == 10:
			_flash(&"seal", 1.78, 1.27)
		elif i == 16:
			_flash(&"lens", 2.55, 1.18)
			_boss.effects.sound(&"coil")
	_last = now


func _draw() -> void:
	var pos: Vector2 = _boss.rig.anchor(&"lens")
	var cols := int(PLAN.data.columns)
	var size := Vector2(PLAN.data.cell[0], PLAN.data.cell[1])
	var origin := Vector2(PLAN.data.pivot[0], PLAN.data.pivot[1])
	for event in _events:
		var clip: Dictionary = PLAN.data.clips[event.id]
		var frame := int(clip.start) + mini(int(clip.count) - 1, int(event.age * clip.count / event.length))
		draw_texture_rect_region(ATLAS, Rect2((pos - origin * event.size).round(), size * event.size),
			Rect2(Vector2(frame % cols, floori(float(frame) / cols)) * size, size))
