extends Node2D
## Render-only throw. The encounter owns aiming, hit confirmation, input and death.
## "point" is the captured robot's lifted foot position, in world coordinates.

const FRAMES := 42
const FPS := 24.0
const SECONDS := FRAMES / FPS
const CRUSH_FRAME := 26
const CRUSH_AT := float(CRUSH_FRAME) / float(FRAMES - 1)
const PIXEL := 2.0
const ROOT := "res://tests/manual/b_combat/thorax_mainframe/four_phase/grip/"

var _boss
var _wrist: Node2D
var _restore_visibility := false
var _pages: Array[Sprite2D] = []
var _two_hands: Array[bool] = []


func setup(boss: Node2D) -> void:
	reset()
	_boss = boss
	if not _pages.is_empty():
		return
	name = "FiveFingerGrip"
	z_index = 15
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var clips := (load(ROOT + "grip.json") as JSON).data as Dictionary
	for layer: Dictionary in clips.layers:
		var page := Sprite2D.new()
		page.name = layer.name
		page.material = unlit
		page.centered = false
		page.texture = load(ROOT + String(layer.file))
		page.offset = -Vector2(layer.pivot[0], layer.pivot[1])
		page.hframes = int(layer.columns)
		page.vframes = int(layer.rows)
		page.scale = Vector2.ONE * PIXEL
		add_child(page)
		_pages.append(page)
		_two_hands.append(bool(layer.paired))


func present(progress: float, side: int, point: Vector2) -> void:
	if not is_instance_valid(_boss) or not point.is_finite():
		reset()
		return
	var wrist: Node2D = _boss.rig._left.wrist if side < 0 else _boss.rig._right.wrist
	if wrist != _wrist:
		_restore_hand()
		_wrist = wrist
		_restore_visibility = wrist.visible
	# Hide the original palm and its optional skin together. Preserve the forearm.
	wrist.hide()
	global_position = point
	var frame := roundi(clampf(progress, 0.0, 1.0) * (FRAMES - 1))
	for i in _pages.size():
		_pages[i].frame = frame + (FRAMES if side > 0 and _two_hands[i] else 0)
	show()


func reset() -> void:
	hide()
	_restore_hand()


func _restore_hand() -> void:
	if is_instance_valid(_wrist):
		_wrist.visible = _restore_visibility
	_wrist = null


func _exit_tree() -> void:
	_restore_hand()
