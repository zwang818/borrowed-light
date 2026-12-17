extends RefCounted
## All distances use the real deck's world units. Times are physics seconds.

const PIN_HP := 2
const PALM_HP := 6
const RELAY_HP := 6
const OVERLOAD_AT := 14
# The original health signal covers the two repair controllers and the final core.
const CORE_HP := RELAY_HP * 2 + OVERLOAD_AT
const MAX_BURST := 3
const EXPOSURE := 3.15
const DOCK_TIME := 0.38
const FOCUS_TIME := 4.0
const FOCUS_RADIUS := 42.0
const RELEASE_TIME := 0.44
const PIN_WINDOW := 4.0
const CLASP_WINDOW := 4.5
# Lock time includes a reaction allowance and enough travel at a 160 px/s walk.
const TELL := {
	&"slam": 0.31, &"sweep": 0.30, &"cage": 0.36, &"clamp": 0.40, &"hammer": 0.22,
	&"bait": 0.32, &"fan": 0.34, &"bands": 0.30, &"heavy": 0.39,
	&"columns": 0.37, &"rows": 0.30, &"eyes": 0.39, &"cannon": 0.36,
	&"search": 0.87, &"snatch": 0.42, &"blackout": 0.46, &"inhale": 0.36,
	&"exhale": 0.38, &"shock": 0.39, &"steam": 0.38, &"head_fan": 1.12,
}
const LOCK := {
	&"slam": 0.69, &"sweep": 0.70, &"cage": 0.67, &"clamp": 0.73, &"hammer": 0.59,
	&"bait": 0.84, &"fan": 0.73, &"bands": 0.94, &"heavy": 0.78,
	&"columns": 1.05, &"rows": 0.87, &"eyes": 0.68, &"cannon": 0.88,
	&"search": 0.56, &"snatch": 0.82, &"blackout": 0.81, &"inhale": 0.72,
	&"exhale": 0.72, &"shock": 0.68, &"steam": 0.76, &"head_fan": 0.18,
}
const CRUSH_RADIUS := 84.0
const CAPTURE_CUE := 0.62
const IMPACT_RADII := {&"slam": 83.0, &"hammer": 67.0, &"bait": 96.0, &"heavy": 90.0, &"cannon": 105.0}
const PALM_DROPS := [&"slam", &"hammer", &"bait"]
const HAMMER_WEIGHT := [0.77, 0.87, 1.08]
const SEAT_SEEK := 6.6
# Heavy pulse only. Continued progress toward the right pad buys time to
# reach it. A stationary player outside it gets a shot after the short tell.
const HEAVY_SEEK := 1.20
const HEAVY_APPROACH_STEP := 24.0
const HEAVY_APPROACH_GRACE := 0.50
const HEAVY_SEAT_LOCK := 0.54
const TRACK_SPEED := 350.0
const RECOVERY := 0.26
const TRANSITIONS := [0.0, 0.0, 2.95, 4.50, 4.50]
const CARRIAGE_LOCK := 4.43
const INTRO_ASSEMBLY := 70.0 / 12.0
# Only the unplayable entrance is choreographed to the 80 BPM downbeats.
const SMASH_LEFT := 7.50
const SMASH_RIGHT := 9.00
const LIGHT_SPLIT := 9.75
const DEPLOY := 10.875
const INTRO_LENGTH := 13.18
# Count-in after control returns. At 60 Hz the clamp lands at 21 s and
# the second hammer coincides with the original drum entrance at 24 s.
const INTRO_COUNT_IN := 1.05
const SHUTDOWN_LENGTH := 6.95
const FAN_SPEED := 820.0
const HEAVY_SPEED := 1000.0
const FAN_WIDTH := 17.0
# Only the final head volley steers. The five lanes bracket Xiaoyi instead
# of collapsing onto one point. The last 0.32 s are a straight dodge window.
const HEAD_FAN_GAP := 156.0
const HEAD_FAN_TURN := deg_to_rad(85.0)
const HEAD_FAN_RELEASE := 0.32
const EYE_WIDTH := 23.0
const EYE_AIM_OFFSET := 16.0
# Widths are measured from the beam axis to one edge.
const SEARCH_HALF_WIDTH := 46.0
const SEARCH_BEAM_TIME := 0.31
const SERVICE_HALF_WIDTH := 32.0
const SERVICE_BEAM_TIME := 0.35
const FINGER_RADIUS := 40.0
const FINGER_INTERVAL := 0.115
const FINGER_LIFE := 0.42
const SWEEP_HALF := 67.0
const CLAMP_HALF := 79.0
const COLUMN_LIFE := 0.24
const COLUMN_GAP := 230.0
const ROW_INTERVAL := 1.04
const SCATTER_MEMORY := 24
const SEAT_PLAYER_RADIUS := 12.0
const SEAT_IMPACT_RADIUS := 24.0
const WEAK_RADII := {&"pin0": 19.0, &"pin1": 19.0, &"pin2": 19.0,
	&"latch0": 23.0, &"latch1": 23.0, &"palm": 37.0, &"core": 35.0}


# Rebooted hands use the same attack IDs and damage as their original forms.
# The entire spread or beam shares one hit. A completed grab has its own rule.
static func skill_damage(kind: StringName) -> int:
	match kind:
		&"cannon":
			return 3
		&"slam", &"bait", &"sweep", &"clamp", &"heavy", &"disc", &"search", &"service_laser", &"eyes":
			return 2
		_:
			return 1
