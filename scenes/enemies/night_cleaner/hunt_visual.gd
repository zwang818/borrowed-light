extends RefCounted
## All anchors are local offsets from the deck root. The resolution of a normal
## pose is eight directions. Active contacts also have intermediate baked yaws.
const ROOT := "res://assets/sprites/enemies/night_cleaner/hunt/"
const PATROL_CYCLE := 76.0
const CHASE_CYCLE := 104.0
const CONTACT := {
	&"melee_sweep": [30, 13, [30,55,84,88,81,61], [-25,-25,-12,0,21,49]],
	&"lunge_attack": [10, 5, [10,30,58,82,91], [-24,-15,-7,0,10]],
	&"rear_counter": [24, 12, [20,52,68,60,46], [-44,-21,0,26,60]],
}

static var _frames: Dictionary
static var _points: Dictionary
static var _loaded := false
static var _textures: Dictionary
var _pose: Dictionary
var _shift := Vector2.ZERO
var current_action: StringName
var current_frame := -1
var current_direction := -1


static func available() -> bool:
	if not _loaded:
		_loaded = true
		if ResourceLoader.exists(ROOT + "frames.json") and ResourceLoader.exists(ROOT + "anchors.json"):
			_frames = (load(ROOT + "frames.json") as JSON).data.clips
			_points = (load(ROOT + "anchors.json") as JSON).data.poses
	return not _frames.is_empty()


static func _vector(p: Array) -> Vector2:
	return Vector2(p[0], p[1])


static func _plant_residual(action: StringName, index: Vector3i, pose: Dictionary) -> Vector2:
	# Each packed sole was rounded to the nearest texel during rasterisation.
	# Restore that fractional offset at the root for the complete stance interval.
	if action != &"patrol_drag" and action != &"chase_run":
		return Vector2.ZERO
	var clip: Dictionary = _frames[action]
	var left: bool = pose.support == "left"
	var phase := float(index.x) / float(clip.frames)
	var stance := phase if left else phase - 0.5
	var local := Vector2((0.25 - stance) * float(clip.stride), -10 if left else 10)
	var planted := local.rotated(index.y * TAU / 40.0)
	return planted - _vector(pose.foot_l if left else pose.foot_r)


static func _index(action: StringName, facing: Vector2, progress: float) -> Vector3i:
	var clip: Dictionary = _frames[action]
	var frame := clampi(floori(progress * int(clip.frames) + 0.00001), 0, int(clip.frames) - 1)
	var section: Dictionary = clip.get("subframes", {})
	if not section.is_empty() and frame >= int(section.first) and frame <= int(section.last):
		var heading := posmod(roundi(facing.angle() * 40.0 / TAU), 40)
		var pose := int(section.offset) + (frame - int(section.first)) * 40 + heading
		return Vector3i(frame, heading, pose)
	var heading := posmod(roundi(facing.angle() * 8.0 / TAU), 8)
	return Vector3i(frame, heading * 5, heading * int(clip.frames) + frame)


static func sample(action: StringName, facing: Vector2, progress: float, key: StringName) -> Vector2:
	if available() and _frames.has(action):
		var index := _index(action, facing, progress)
		var pose: Dictionary = _points[action][index.z]
		return _plant_residual(action, index, pose) + _vector(pose.get(key, [0, 0]))
	# Missing-atlas development preview. No generated data needed for combat tests.
	if CONTACT.has(action) and key in [&"baton_tip", &"ground_tip"]:
		var profile: Array = CONTACT[action]
		var i := clampi(floori(progress * profile[0]) - int(profile[1]), 0, profile[2].size()-1)
		var tip := facing.normalized().rotated(deg_to_rad(profile[3][i])) * float(profile[2][i])
		return tip if key == &"ground_tip" else tip + Vector2.UP * 9.0
	return Vector2.ZERO


func present(sprite: Sprite2D, action: StringName, facing: Vector2, progress: float, intensity := 1.0) -> void:
	if not available():
		return
	if not _frames.has(action):
		action = &"patrol_drag"
	var clip: Dictionary = _frames[action]
	var idx := _index(action, facing, progress)
	_pose = _points[action][idx.z]
	current_frame = idx.x
	current_direction = posmod(roundi(idx.y * 0.2), 8)
	current_action = action
	var rect: Array = clip.rects[idx.z]
	var page: String = clip.pages[int(rect[0])]
	if not _textures.has(page):
		_textures[page] = load(ROOT + page) as Texture2D
	sprite.texture = _textures[page]
	sprite.hframes = 1
	sprite.vframes = 1
	sprite.region_enabled = true
	sprite.region_filter_clip_enabled = true
	sprite.region_rect = Rect2(rect[1], rect[2], rect[3], rect[4])
	sprite.centered = false
	sprite.flip_h = false
	sprite.flip_v = false
	sprite.offset = -Vector2(rect[5], rect[6])
	_shift = _plant_residual(action, idx, _pose)
	sprite.position = _shift
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.use_parent_material = true
	sprite.self_modulate = Color(1.0, 1.0, 1.0, clampf(intensity, 0.0, 1.0))


func anchor(key: StringName) -> Vector2:
	return _shift + _vector(_pose.get(key, [0, 0]))


func optics_visible() -> bool:
	return _pose.get("eyes_visible", false)


func optics_intensity() -> float:
	return _pose.get("optic_strength", 0.0)


func supporting_foot() -> String:
	return _pose.get("support", "")


func event_names() -> Array:
	return _pose.get("events", [])
