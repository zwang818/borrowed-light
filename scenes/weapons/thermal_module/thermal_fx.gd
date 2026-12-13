extends Node2D
## Plays the authored thermal atlases at positions supplied by the host weapon.

const MANIFEST := preload("art/thermal_fx.json")
const ATLASES := {
	&"fire_stream": preload("art/fire_stream.png"),
	&"tank_ignition": preload("art/tank_ignition.png"),
	&"tank_contact": preload("art/tank_contact.png"),
	&"core_burn": preload("art/core_burn.png"),
}


class AtlasEffect extends Sprite2D:
	signal finished

	const FRAME_EPSILON := 0.000001

	var clip: StringName
	var _spec: Dictionary
	var _pivot: Vector2
	var _frames: Array
	var _next: StringName
	var _elapsed := 0.0
	var _duration := 0.0
	var _loop := false
	var _start_tick := -1
	var _visible_width := INF
	var _has_span := true
	var _span_transform: Transform2D
	var _stationary := false
	var _attached_to: Node2D
	var _local_anchor: Vector2


	func configure(spec: Dictionary, atlas: Texture2D) -> void:
		_spec = spec
		_pivot = Vector2(spec.origin[0], spec.origin[1])
		texture = atlas
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		centered = false
		offset = -_pivot
		region_enabled = true
		region_filter_clip_enabled = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		stop()


	func play(next_clip: StringName, following := &"") -> void:
		_select_clip(next_clip, following)
		_start_tick = Engine.get_physics_frames()
		_present_frame()
		set_physics_process(true)
		visible = _has_span


	func stop() -> void:
		clip = &""
		hide()
		set_physics_process(false)


	func set_span(muzzle: Vector2, endpoint: Vector2, authored_length: float) -> void:
		var span := endpoint - muzzle
		_has_span = not span.is_zero_approx()
		# Retain the muzzle margin and crop every frame at the gameplay endpoint.
		_visible_width = _pivot.x + authored_length
		if _has_span:
			_span_transform = Transform2D(span.angle(), Vector2(span.length() / authored_length, 1.0), 0.0, muzzle)
			global_transform = _span_transform
		visible = clip != &"" and _has_span


	func attach(world_at: Vector2, anchor: Node2D) -> void:
		_stationary = true
		_attached_to = anchor
		_local_anchor = anchor.to_local(world_at) if anchor != null else world_at
		_update_attachment()


	func _select_clip(next_clip: StringName, following: StringName) -> void:
		var entry: Dictionary = _spec.clips[String(next_clip)]
		clip = next_clip
		_frames = entry.frames
		_loop = bool(entry.loop)
		_next = following
		_elapsed = 0.0
		_duration = 0.0
		for index in _frames:
			_duration += _frame_seconds(index)


	func _physics_process(delta: float) -> void:
		if _stationary:
			_update_attachment()
		elif _has_span:
			global_transform = _span_transform
		# An action triggered during physics must keep its launch frame for that tick.
		if _start_tick == Engine.get_physics_frames():
			return
		_elapsed += delta
		if _elapsed + FRAME_EPSILON >= _duration and not _loop:
			if _next == &"":
				stop()
				finished.emit()
				return
			var overflow := maxf(0.0, _elapsed - _duration)
			_select_clip(_next, &"")
			_elapsed = overflow
		if _loop and _elapsed + FRAME_EPSILON >= _duration:
			_elapsed = fposmod(maxf(_elapsed, _duration), _duration)
		_present_frame()


	func _update_attachment() -> void:
		var at := _attached_to.to_global(_local_anchor) if is_instance_valid(_attached_to) else _local_anchor
		global_transform = Transform2D(0.0, at)


	func _frame_seconds(index: int) -> float:
		return float(_spec.frames[index].duration_ms) * 0.001


	func _present_frame() -> void:
		var time := _elapsed
		for index: int in _frames:
			var seconds := _frame_seconds(index)
			if time + FRAME_EPSILON < seconds or index == _frames[-1]:
				var rect: Array = _spec.frames[index].rect
				region_rect = Rect2(rect[0], rect[1], minf(float(rect[2]), _visible_width), rect[3])
				return
			time -= seconds


var _stream: AtlasEffect
var _ignition: AtlasEffect
var _contacts: Array[AtlasEffect] = []
var _burns: Dictionary[int, AtlasEffect] = {}
var _unshaded: CanvasItemMaterial


static func ignition_arrival_seconds() -> float:
	return float(MANIFEST.data.tank_ignition.contact_time_ms) * 0.001


static func clip_duration(effect: StringName, clip: StringName) -> float:
	var spec: Dictionary = MANIFEST.data.get(String(effect), {})
	var clips: Dictionary = spec.get("clips", {})
	var entry: Dictionary = clips.get(String(clip), {})
	var seconds := 0.0
	for index in entry.get("frames", []):
		seconds += float(spec.frames[index].duration_ms) * 0.001
	return seconds


func start_stream(muzzle: Vector2, endpoint: Vector2) -> void:
	if _stream == null:
		_stream = _make_effect(&"fire_stream", self, 0)
	update_stream(muzzle, endpoint)
	if _stream.clip not in [&"start", &"sustain"]:
		_stream.play(&"start", &"sustain")


func update_stream(muzzle: Vector2, endpoint: Vector2) -> void:
	if _stream != null:
		_stream.set_span(muzzle, endpoint, float(MANIFEST.data.fire_stream.reference_length))


func stop_stream() -> void:
	if _stream != null and _stream.clip in [&"start", &"sustain"]:
		_stream.play(&"stop")


func start_ignition(muzzle: Vector2, tank_port: Vector2) -> void:
	if _ignition == null:
		_ignition = _make_effect(&"tank_ignition", self, 0)
	update_ignition(muzzle, tank_port)
	_ignition.play(&"pulse_only")


func update_ignition(muzzle: Vector2, tank_port: Vector2) -> void:
	if _ignition != null:
		var spec: Dictionary = MANIFEST.data.tank_ignition
		_ignition.set_span(muzzle, tank_port, float(spec.contact[0]) - float(spec.origin[0]))


func cancel_ignition() -> void:
	if _ignition != null:
		_ignition.stop()


func play_tank_contact(world_at: Vector2, anchor: Node2D = null, z_offset := 1) -> void:
	if not is_instance_valid(anchor) or not anchor.is_inside_tree():
		anchor = null
	var effect := _make_effect(&"tank_contact", anchor if anchor != null else self, z_offset)
	_contacts.append(effect)
	effect.tree_exiting.connect(_discard_contact.bind(effect), CONNECT_ONE_SHOT)
	effect.finished.connect(effect.queue_free, CONNECT_ONE_SHOT)
	effect.attach(world_at, anchor)
	effect.play(&"contact")


func start_core_burn(target: Node2D, world_at: Vector2, z_offset := 1) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	var key := target.get_instance_id()
	var effect: AtlasEffect = _burns.get(key)
	if not is_instance_valid(effect) or effect.is_queued_for_deletion():
		effect = _make_effect(&"core_burn", target, z_offset)
		_burns[key] = effect
		effect.tree_exiting.connect(_discard_core_burn.bind(key, effect), CONNECT_ONE_SHOT)
		effect.finished.connect(effect.queue_free, CONNECT_ONE_SHOT)
		effect.attach(world_at, target)
	if effect.clip not in [&"catch", &"sustain"]:
		effect.play(&"catch", &"sustain")


func stop_core_burn(target: Node2D) -> void:
	if not is_instance_valid(target):
		return
	var effect: AtlasEffect = _burns.get(target.get_instance_id())
	if is_instance_valid(effect) and effect.clip in [&"catch", &"sustain"]:
		effect.play(&"fade")


func reset() -> void:
	if is_instance_valid(_stream):
		_stream.stop()
	cancel_ignition()
	for effect in _contacts:
		_remove_effect(effect)
	for effect in _burns.values():
		_remove_effect(effect)
	_contacts.clear()
	_burns.clear()


func _exit_tree() -> void:
	reset()


func _make_effect(id: StringName, parent: Node2D, z_offset: int) -> AtlasEffect:
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var effect := AtlasEffect.new()
	effect.name = id
	effect.material = _unshaded
	effect.z_as_relative = true
	effect.z_index = z_offset
	effect.configure(MANIFEST.data[String(id)], ATLASES[id])
	parent.add_child(effect)
	return effect


func _discard_core_burn(key: int, effect: AtlasEffect) -> void:
	if _burns.get(key) == effect:
		_burns.erase(key)


func _discard_contact(effect: AtlasEffect) -> void:
	_contacts.erase(effect)


func _remove_effect(effect: AtlasEffect) -> void:
	if is_instance_valid(effect):
		effect.stop()
		effect.queue_free()
