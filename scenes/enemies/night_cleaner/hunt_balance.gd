extends RefCounted
## Ground units and physics seconds. Patrol bounds are distinct from the chase leash.

const PATROL := 75.0
const PURSUE := 185.0
const CATCH_UP := 220.0
const LUNGE_SPEED := 280.0
const BACK := 205.0
const EYES := 600.0
const PROXIMITY := 150.0
const FOV := 150.0
const HEARING := 420.0
const MEMORY := 4.0
const SEARCH := 2.60
const ACCEL := 0.35
const CONFIRM := 0.20
const DETECT := 0.23
const PATROL_TURN := 150.0
const CHASE_TURN := 300.0
const REPLAN := 0.19
const STUCK := 0.35
const EXPOSURE := 1.0
const SHIELD := 0.65
const ATTACK_GAP := 0.55
const TIP_RADIUS := 29.0 # Head of the baton plus the player's foot radius.
const DASH := 120.0
const REAR_DWELL := 0.34
const STRIKES := {
	&"sweep": {"anim":&"melee_sweep", "wind":0.55, "lock":0.32, "active":0.22, "recover":0.45, "rest":1.10},
	&"lunge": {"anim":&"lunge_attack", "wind":0.45, "lock":0.25, "active":DASH/LUNGE_SPEED, "recover":0.55, "rest":3.0},
	&"rear": {"anim":&"rear_counter", "wind":0.48, "lock":0.24, "active":0.21, "recover":0.45, "rest":2.5},
}
const ROUTES := {
	&"p3_left_near_switch": {
		"bounds":Rect2(312, 891, 755, 428),
		"points":[Vector2(515,1020),Vector2(578,1190),Vector2(449,1265),Vector2(467,1038),Vector2(579,977)]},
	&"p3_left_far_switch": {
		"bounds":Rect2(354, 706, 500, 294),
		"points":[Vector2(578,794),Vector2(628,755),Vector2(553,823),Vector2(514,876),Vector2(458,857)]},
	&"p3_right_near_switch": {
		"bounds":Rect2(1780, 960, 990, 475),
		"points":[Vector2(2160,1221),Vector2(2310,1296),Vector2(2560,1270),Vector2(2670,1180),Vector2(2525,1268)]},
	&"p3_right_far_switch": {
		"bounds":Rect2(1748, 492, 1005, 523),
		"points":[Vector2(1930,720),Vector2(2210,695),Vector2(2320,755),Vector2(2115,853),Vector2(1920,807)]}
}
