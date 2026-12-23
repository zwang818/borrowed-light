extends Node2D
## The map owns local lighting only. A caller supplies its player's interaction position.
signal switch_pulled(switch_id: String)
signal switch_timing_changed(switch_id: StringName, phase: int)

const TIMED_LIGHTING := preload("res://scenes/levels/thorax/timed_lighting.gd")
const REACH := 96.0
const DARK_AMBIENT := Color("626c82")

@onready var _markers: Node2D = $"../Markers"
@onready var _beacon_material: ShaderMaterial = $"../Art/CoreBeacon".material
@onready var _reflection_material: ShaderMaterial = $"../Art/CoreReflection".material
@onready var _ambient: CanvasModulate = $Ambient

var _inspection := false
var _core_spill: PointLight2D
var _light_clock := 0.0
var _switches: Array[Marker2D] = []
var _circuits: Dictionary[String, Array] = {}
var _active: Dictionary[String, bool] = {}
var timed_clock := TIMED_LIGHTING.new()
var _timed_switches: Dictionary[String, Marker2D] = {}

func _ready() -> void:
	timed_clock.phase_changed.connect(_on_timed_phase_changed)
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	falloff.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.52), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	texture.gradient = falloff
	var spill_texture: GradientTexture2D = texture.duplicate()
	spill_texture.height = 512
	_core_spill = PointLight2D.new()
	_core_spill.name = "CoreSpill"
	_core_spill.position = _markers.get_node("CoreBeacon").position
	_core_spill.offset = Vector2(0, 148)
	_core_spill.texture = spill_texture
	_core_spill.texture_scale = 1.5
	_core_spill.color = Color(1.0, 0.69, 0.36)
	_core_spill.shadow_enabled = true
	_core_spill.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	add_child(_core_spill)
	var zone_texture: GradientTexture2D = texture.duplicate()
	var zone_falloff := Gradient.new()
	zone_falloff.offsets = PackedFloat32Array([0.0, 0.32, 0.76, 1.0])
	zone_falloff.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.76), Color(1, 1, 1, 0.28), Color(1, 1, 1, 0)])
	zone_texture.gradient = zone_falloff
	for marker in _markers.get_children():
		match marker.get_meta("role", ""):
			"zone_light":
				var fixtures := marker.get_children()
				for fixture in fixtures:
					fixture.configure_pool(zone_texture)
				_circuits[marker.object_id] = fixtures
			"light_switch":
				_switches.append(marker)
	_refresh()
	_update_core_glow()

func _process(delta: float) -> void:
	_light_clock += delta
	_update_core_glow()
	var flash := 0.35 if floori(_light_clock * 8.0) % 2 == 0 else 1.0
	for id in _timed_switches:
		var caution: bool = timed_clock.phase(StringName(id)) == TIMED_LIGHTING.Phase.WARNING
		_set_warning_flash(_timed_switches[id], flash if caution else 1.0)

func _physics_process(delta: float) -> void:
	timed_clock.advance(delta)

func _update_core_glow() -> void:
	# Uneven dips, with a steady minimum so the door remains a landmark.
	var dip := pow((sin(_light_clock * 1.65) + 1.0) * 0.5, 10.0)
	var level := 0.97 + 0.055 * sin(_light_clock * 4.4) + 0.032 * sin(_light_clock * 13.7) - 0.125 * dip
	_beacon_material.set_shader_parameter("lamp_level", level)
	_reflection_material.set_shader_parameter("phase", _light_clock)
	_reflection_material.set_shader_parameter("lamp_level", level * (0.64 if _inspection else 1.0))
	_core_spill.energy = level * (0.32 if _inspection else 0.71)

func set_inspection_mode(enabled: bool) -> void:
	_inspection = enabled
	_refresh()

func reset_lighting() -> void:
	reset_timed_switches()
	_active.clear()
	_light_clock = 0.0
	_refresh()
	_update_core_glow()

func switch_near(world_position: Vector2) -> Marker2D:
	var chosen: Marker2D
	var closest := REACH
	for marker in _switches:
		var distance := world_position.distance_to(marker.global_position)
		if distance <= closest:
			closest = distance
			chosen = marker
	if chosen != null:
		var ray := PhysicsRayQueryParameters2D.create(world_position, chosen.global_position, 1)
		if not get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			return null
	return chosen

# A handle owns its timer. Its optional circuit metadata identifies the shared lamp zone.
func circuit_id(marker: Marker2D) -> String:
	return marker.object_id

func pull_switch(world_position: Vector2) -> bool:
	var marker := switch_near(world_position)
	if marker == null:
		return false
	var id := circuit_id(marker)
	if not can_pull_switch(id):
		return false
	if _timed_switches.has(id):
		if not timed_clock.pull(StringName(id)):
			return false
	else:
		_active[id] = true
		_refresh()
	switch_pulled.emit(id)
	return true

func can_pull_switch(switch_id: String) -> bool:
	if _timed_switches.has(switch_id):
		return timed_clock.phase(StringName(switch_id)) == TIMED_LIGHTING.Phase.READY
	return not _active.has(switch_id)

func register_timed_switch(switch_id: String) -> void:
	if _timed_switches.has(switch_id):
		return
	for marker in _switches:
		if marker.get_meta("circuit", marker.object_id) != switch_id:
			continue
		var id: String = marker.object_id
		_timed_switches[id] = marker
		timed_clock.register(id, switch_id)
		if _active.has(id):
			timed_clock.pull(id)


func reset_timed_switches() -> void:
	timed_clock.reset()
	for id in _timed_switches:
		_set_warning_flash(_timed_switches[id], 1.0)
		_on_timed_phase_changed(StringName(id), TIMED_LIGHTING.Phase.READY)


func _set_warning_flash(marker: Marker2D, brightness: float) -> void:
	marker.get_node("Breaker/PowerWindow").self_modulate.a = brightness
	var zone := StringName(marker.get_meta("circuit", marker.object_id))
	if timed_clock.light_source(zone) != marker.object_id:
		return
	for fixture in _circuits[marker.linked_ids[0]]:
		fixture.set_warning_brightness(brightness)


func _on_timed_phase_changed(switch_id: StringName, phase: int) -> void:
	var id := String(switch_id)
	if phase == TIMED_LIGHTING.Phase.LIT or phase == TIMED_LIGHTING.Phase.WARNING:
		_active[id] = true
	else:
		_active.erase(id)
	_refresh()
	var zone := StringName(_timed_switches[id].get_meta("circuit", id))
	var source := timed_clock.light_source(zone)
	if source == switch_id or not is_switch_on(source):
		switch_timing_changed.emit(zone, timed_clock.phase(source))

func is_switch_on(switch_id: String) -> bool:
	return _active.has(switch_id)


func circuit_covers(switch_id: StringName, foot: Vector2) -> bool:
	if _zone_covers(switch_id, foot):
		return true
	return switch_id == &"p3_left_far_switch" and _zone_covers(&"p3_left_near_switch", foot)


# The upper cleaner can chase into the middle lamps. Keep its pipe warning
# tied to the last light that will go out over the mouth.
func pipe_light_source(zone: StringName, mouth: Vector2) -> StringName:
	var source := timed_clock.light_source(zone)
	if zone == &"p3_left_far_switch" and _zone_covers(&"p3_left_near_switch", mouth):
		var other := timed_clock.light_source(&"p3_left_near_switch")
		if not is_switch_on(source) or timed_clock.seconds_remaining(other) > timed_clock.seconds_remaining(source):
			return other
	return source


func _zone_covers(switch_id: StringName, foot: Vector2) -> bool:
	# Only live breaker-fed lamp footprints count, never player or decorative lights.
	var id := String(switch_id)
	if not is_switch_on(timed_clock.light_source(switch_id)) or not _timed_switches.has(id):
		return false
	var marker: Marker2D = _timed_switches[id]
	for lamp in _circuits[marker.linked_ids[0]]:
		var center: Vector2 = lamp.to_global(lamp.spill_offset)
		if center.distance_squared_to(foot) <= lamp.light_radius * lamp.light_radius:
			return true
	return false

func lit_switch_ids() -> Array:
	return _active.keys()

func restore_lit_switches(ids: Array, timed_state: Variant = null) -> void:
	reset_timed_switches()
	_active.clear()
	for marker in _switches:
		if marker.object_id in ids:
			if _timed_switches.has(marker.object_id):
				if not (timed_state is Dictionary) or not timed_state.has(marker.object_id):
					timed_clock.pull(StringName(marker.object_id))
			else:
				_active[marker.object_id] = true
	if timed_state is Dictionary:
		timed_clock.restore_remaining(timed_clock.snapshot_remaining().merged(timed_state, true))
	_refresh()

func _refresh() -> void:
	var ambient := Color.WHITE if _inspection else DARK_AMBIENT
	_ambient.color = ambient
	_beacon_material.set_shader_parameter("ambient_steel", Vector3(ambient.r, ambient.g, ambient.b))
	for marker in _switches:
		var on := is_switch_on(marker.object_id)
		if not marker.has_meta("circuit"):
			var lit := is_switch_on(timed_clock.light_source(marker.object_id))
			if not _timed_switches.has(marker.object_id):
				for handle in _switches:
					if handle.get_meta("circuit", "") == marker.object_id and is_switch_on(handle.object_id):
						lit = true
			for fixture in _circuits[marker.linked_ids[0]]:
				fixture.set_powered(lit, not _inspection)
		marker.get_node("Breaker").set_powered(on)
