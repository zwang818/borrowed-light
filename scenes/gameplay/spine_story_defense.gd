extends "res://tests/manual/a_map/spine_hazard_preview.gd"
## Preview geometry now drives real damage; all shots/rings retain wall clipping.
const MECHANICS := preload("res://scenes/gameplay/journey_mechanics.gd")
const CANNON_CHARGE := preload("res://assets/audio/journey_mechanics/cannon_charge.wav")
const RING_CHARGE := preload("res://assets/audio/journey_mechanics/ring_charge.wav")
const RING_ARC := preload("res://assets/audio/journey_mechanics/ring_arc.wav")
const SNAPSHOT := preload("res://scenes/gameplay/journey_snapshot.gd")
var flow: Node
var blockade_time := 0.0
var pulse_warning := false
@export_range(0.01,1.0) var damage_ratio := 1.0

func _ready() -> void:
	cycle_speed = 4.0 / 3.0
	actor_hit.connect(_hit)

func uses_bright_art() -> bool:
	return true

func _hit(_device: String) -> void:
	if actor.is_dead or not actor.controls_enabled: return
	actor.apply_damage(ceili(actor.max_health*damage_ratio))

func _physics_process(delta: float) -> void:
	if flow == null or not flow.story_ready or actor.is_dead: return
	var before := elapsed
	super._physics_process(delta)
	if not actor.is_dead:
		_play_device_cues(before)
	if not flow.state.first_fall and actor.global_position.distance_to(flow.anchor("IsolationGate")) < 210:
		blockade_time += delta
		pulse_warning = true
		if blockade_time >= 3.0: _hit("封锁脉冲")
	else:
		blockade_time = 0
		pulse_warning = false
	visuals.update_blockade(flow.anchor("DefenseElectrode03"), 35.0 + blockade_time * 28.0 if pulse_warning else 0.0)

# Cross the same phase boundaries as the visuals without replaying them on load.
func _play_device_cues(before: float) -> void:
	for i in emitters.size():
		var previous := fposmod(before + i * ORB_PHASE_STEP, ORB_PERIOD) / cycle_speed
		var start := cannon_period() - ORB_WARNING
		if previous < start and cannon_age(i) >= start:
			_device_sound(muzzle_at(emitters[i]), CANNON_CHARGE, -14.0)
	for i in electrodes.size():
		var previous := fposmod(before + i * RING_PHASE_STEP, RING_PERIOD) / cycle_speed
		var age := electrode_age(i)
		if age < previous or (before == 0.0 and i == 0):
			_device_sound(electrodes[i].global_position, RING_CHARGE, -15.0)
		elif previous < RING_WARNING and age >= RING_WARNING:
			_device_sound(electrodes[i].global_position, RING_ARC, -12.0)


func _device_sound(point: Vector2, clip: AudioStream, db: float) -> void:
	if actor.global_position.distance_squared_to(point) < 480.0 * 480.0:
		MECHANICS.at(self, point, clip, db, 480.0)


func reset_motion() -> void:
	super.reset_motion()
	blockade_time = 0
	pulse_warning = false

func capture_journey_state() -> Dictionary:
	var active_orbs := []
	for orb in orbs:
		active_orbs.append(SNAPSHOT.capture_fields(orb, [&"position", &"direction", &"travel_left"]))
	return {"elapsed": elapsed, "ring_hit_cycle": ring_hit_cycle.duplicate(), "orbs": active_orbs, "blockade_time": blockade_time, "pulse_warning": pulse_warning}

func restore_journey_state(data: Dictionary) -> void:
	orbs.clear()
	SNAPSHOT.restore_fields(self, [&"elapsed", &"blockade_time", &"pulse_warning"], data)
	var cycles = data.get("ring_hit_cycle")
	if cycles is Array and cycles.size() == ring_hit_cycle.size():
		for i in range(cycles.size()):
			if SNAPSHOT.number(cycles[i]):
				ring_hit_cycle[i] = int(cycles[i])
	var active_orbs = data.get("orbs")
	if active_orbs is Array:
		for state in active_orbs:
			if not state is Dictionary or not SNAPSHOT.point(state.get("position")) or not SNAPSHOT.point(state.get("direction")):
				continue
			var orb := Orb.new()
			SNAPSHOT.restore_fields(orb, [&"position", &"direction", &"travel_left"], state)
			orbs.append(orb)
	visuals.clear()
	visuals.sync()
	visuals.update_blockade(flow.anchor("DefenseElectrode03"), 35.0 + blockade_time * 28.0 if pulse_warning else 0.0)
