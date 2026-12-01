extends RefCounted
## Frame events imported from the authored take. Physics uses the same boundaries.
const FPS := 24.0
const DASH := {"windup_lane_a": 1, "dash_lane_a_start": 12, "dash_lane_a_end": 43, "full_stop_a": 44, "turn_start": 56, "head_enters_lane_b": 82, "all_segments_lane_b": 108, "windup_lane_b": 109, "dash_lane_b_start": 117, "dash_lane_b_end": 141, "full_stop_b": 142}
const ARMOR := {"valve_contact": 10, "armor_break": 12, "vulnerable": 20, "end_frame": 26}
const TAIL := {"aim_lock": 14, "sweep_start": 16, "sweep_peak": 19, "sweep_end": 24, "end_frame": 34}
const BITE := {"aim_lock": 19, "bite_contact": 23, "swallow": 27, "death": 29, "end_frame": 39}
const FIRE := {"charge_start": 6, "fire": 25, "end_frame": 41}
const GRAB := {"grab": 1, "draw_in": 4, "hidden": 12, "end_frame": 13}
const BITE_LIFT := [0.0, 1.28, 4.65, 9.41, 14.87, 20.33, 25.09, 28.46, 29.74, 30.28, 31.74, 33.9, 36.52, 39.37, 42.21, 44.83, 46.99, 48.45, 48.99, 39.91, 38.53, 0.0, 0.0, 0.0, 8.91, 21.31, 26.94, 26.23, 24.33, 21.57, 18.31, 14.87, 11.6, 8.84, 6.94, 6.23, 6.23, 6.23]

static func at(frame: int) -> float:
	return (frame - 1) / FPS
