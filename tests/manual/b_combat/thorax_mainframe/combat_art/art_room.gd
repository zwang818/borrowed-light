extends "../thorax_mainframe_playtest.gd"

## Visuals for the shared Boss arena.
const PORTRAIT_MOTION := preload("art_motion.gd")
const SCORE_FX := preload("overture.gd")
# The journey scene replaces the arena script before it enters the tree.
# Allocate the cue node only once the final instance can adopt it.
@onready var overture := SCORE_FX.new()
const ENCOUNTER := preload("../four_phase/encounter.gd")
const PH := ENCOUNTER.Phase
const FORM := ENCOUNTER.Form
# World-space margins around the walkable rectangle, independent of the
# moving shoulders, the dispatch ring and the length of an attack.
const DECK_PADDING := Vector2(108, 348)
const WIDE_ATTACKS := [&"search", &"blackout", &"head_fan", &"eyes"]
const WIDE_SCALE := 0.84


func _ready() -> void:
	await super._ready()
	var tracks := PORTRAIT_MOTION.new()
	tracks.setup(boss)
	boss.motion = tracks
	$ReactionArt.bind(self)
	add_child(overture)
	overture.bind(self)
	$HUD/Panel.scale = Vector2.ONE * 0.87
	$HUD/Help.scale = Vector2.ONE * 0.87


func camera_frame_for_size(viewport: Vector2) -> Dictionary:
	if not entry_ready or not _encounter_started or (player.is_dead and not boss.grip.visible):
		return super.camera_frame_for_size(viewport)
	var foot: Vector2 = player.global_position
	var deck := _deck_frame(viewport, foot)
	if boss.form == FORM.PALMS and boss.phase in [PH.READY, PH.WINDUP, PH.LOCKED, PH.STRIKE, PH.RECOVERY]:
		return _palm_frame(viewport)
	if boss.phase in [PH.INTRO, PH.TRANSITION, PH.SHUTDOWN]:
		var wide := _presentation_frame(viewport)
		if boss.phase == PH.SHUTDOWN:
			return wide
		# Finish moving before the first live warning. The room smooths the
		# actual camera, including the handoff from a practice start.
		var weight := smoothstep(boss.duration - 0.72, boss.duration - 0.06, boss.elapsed)
		if boss.phase == PH.INTRO:
			# Pull back before the HUD lights up, so the visor never passes
			# behind the wrist pins as the user regains control.
			deck = _palm_frame(viewport)
			weight = smoothstep(boss.duration - 1.05, boss.duration - 0.4, boss.elapsed)
		if boss.form == FORM.MAINTENANCE and boss.phase == PH.TRANSITION:
			# Reach the vent row before the inspection lights wash out the eyes.
			weight = smoothstep(3.03, 4.36, boss.elapsed)
		wide.position = wide.position.lerp(deck.position, weight)
		wide.zoom = lerpf(wide.zoom, deck.zoom, weight)
		return wide

	if boss.phase == PH.CAPTURE or boss.grip.visible:
		var grip: Vector2 = boss.grab_center + Vector2.UP * 12.0
		return _detail_frame(viewport, deck, grip, grip, 0.98)
	match boss.phase:
		PH.DOCK, PH.FOCUS, PH.UNLOCK, PH.FOCUS_MISSED:
			return _detail_frame(viewport, deck, foot, boss.core.global_position, 0.76)
		PH.WRIST_LOCK:
			var wrist := _detail_frame(viewport, deck, foot, left_seat.global_position + Vector2.UP * 82.0, 0.78)
			wrist.response = 4.7
			return wrist
		PH.PALM_LOCK:
			return _detail_frame(viewport, deck, foot, right_seat.global_position + Vector2.UP * 125.0, 0.85)
		PH.OPENING, PH.EXPOSED:
			return _detail_frame(viewport, deck, foot, boss.core.global_position, 0.76)
		PH.STOPPED:
			return _detail_frame(viewport, deck, foot, map.get_node("Markers/CoreDoor").global_position, 0.77)
	if boss.phase == PH.MAINTAIN and boss.service._both_revived() and boss.service.laser.is_displaying():
		# Keep the lens and the escape routes together. Do not follow the
		# moving hands or the aim point while the line locks and fires.
		# Leave the emitter below the top meter, even during the muzzle flash.
		var top: float = boss.rig.anchor(&"lens").y - 316.0
		var bottom := arena_bounds.end.y + 104.0
		deck.position = Vector2(arena_bounds.get_center().x, (top + bottom) * 0.5)
		deck.zoom = minf(deck.zoom * WIDE_SCALE, viewport.y / (bottom - top))
		deck.response = 9.0
	elif _needs_both_sides():
		# Use one steady view from windup through impact, even if the player
		# crosses the arena or several aim points move in different directions.
		deck.zoom *= WIDE_SCALE
		deck.position = arena_bounds.get_center() + Vector2.UP * 172.0
		deck.response = 11.0
	return deck


func _palm_frame(viewport: Vector2) -> Dictionary:
	# Compose the whole sequence once. Keep both raised arms and the full
	# deck visible. The locked shot and its scale are unchanged.
	var top: float = boss.rig.anchor(&"gate_top").y - 620.0
	var bottom := arena_bounds.end.y + 147.0
	var center := Vector2(arena_bounds.get_center().x, (top + bottom) * 0.5)
	var zoom := minf(viewport.x / 2190.0, viewport.y / (bottom - top))
	return {"position": center, "zoom": zoom, "subjects": arena_bounds, "response": 6.4}


func _needs_both_sides() -> bool:
	if boss.phase == PH.MAINTAIN:
		var sides: Array = boss.service.sides
		return sides[0].revived and sides[1].revived
	if boss.phase == PH.RECOVERY:
		# Don't punch in between the two consecutive attacks of a pair.
		return boss.attack_name in [&"search", &"head_fan"]
	return boss.phase in [PH.WINDUP, PH.LOCKED, PH.STRIKE] and boss.attack_name in WIDE_ATTACKS


func _deck_frame(viewport: Vector2, foot: Vector2) -> Dictionary:
	# Keep aiming still in the middle. Near either end, reserve space for
	# the locator above the player and room to retreat below the feet.
	var span := arena_bounds.size + DECK_PADDING
	var magnification := minf(viewport.x / span.x, viewport.y / span.y)
	var center := arena_bounds.get_center()
	var depth := (foot.y - arena_bounds.position.y) / arena_bounds.size.y
	center.y -= 96.0
	center.y -= 54.0 * (1.0 - smoothstep(0.0, 0.30, depth))
	center.y += 126.0 * smoothstep(0.50, 0.96, depth)
	return {"position": center, "zoom": magnification, "subjects": arena_bounds}


func _presentation_frame(viewport: Vector2) -> Dictionary:
	var frame := super.camera_frame_for_size(viewport)
	if boss.form == FORM.MAINTENANCE and boss.phase == PH.TRANSITION:
		# Follow the blast to the lamp. Pull back before both vents light up.
		var top: Vector2 = boss.rig.anchor(&"gate_top")
		var full := Rect2(top + Vector2(-1060, -862), Vector2(2120, arena_bounds.end.y - top.y + 964))
		var end_zoom := minf((viewport.x - 56.0) / full.size.x, (viewport.y - 50.0) / full.size.y)
		var wide := smoothstep(2.00, 3.10, boss.elapsed)
		var rise := smoothstep(1.05, 2.00, boss.elapsed)
		var start := (right_seat.global_position + Vector2(0, -144)).lerp(top + Vector2(0, -220), rise)
		frame.position = start.lerp(full.get_center(), wide)
		frame.zoom = lerpf(0.67 * viewport.y / 648.0, end_zoom, wide)
	elif boss.form == FORM.OVERLOAD and boss.phase == PH.TRANSITION:
		# Hold the arch until the last node trips, then frame the old lens
		# closing and the shoulders shearing before we follow the carriage.
		var mount: Vector2 = boss.rig.anchor(&"gate_top")
		var push := smoothstep(2.32, 3.11, boss.elapsed)
		frame.position = mount + Vector2(0, lerpf(275.0, -157.0, push))
		frame.zoom = lerpf(minf(viewport.x / 2200.0, viewport.y / 2190.0),
			minf(viewport.x / 1750.0, viewport.y / 920.0), push)
	elif boss.phase == PH.INTRO and boss.elapsed > 9.2:
		var focus := (left_seat.global_position + right_seat.global_position) * 0.5
		frame.position = focus.lerp(player.global_position, 0.39) + Vector2.UP * 90.0
		frame.zoom = minf(0.46 * viewport.y / 648.0, (viewport.x - 100.0) / 1850.0)
	else:
		var extent: Rect2 = frame.subjects.merge(arena_bounds)
		if boss.form == FORM.PULSE and boss.phase == PH.TRANSITION:
			extent = extent.expand(boss.rig.anchor(&"lens") + Vector2.UP * 354.0)
		if boss.form == FORM.OVERLOAD:
			for joint in [&"left_shoulder", &"right_shoulder"]:
				extent = extent.expand(boss.rig.anchor(joint) + Vector2.UP * 253)
		frame.position = extent.get_center()
		frame.zoom = minf(viewport.x / (extent.size.x + 45.0), viewport.y / (extent.size.y + 76.0))
	return frame


func _detail_frame(viewport: Vector2, deck: Dictionary, foot: Vector2, focus: Vector2, close: float) -> Dictionary:
	# Only push in when the player and target fit together. For a distant
	# target the regular deck shot already contains both.
	var span := (foot - focus).abs() * 1.3 + Vector2(620, 550)
	var zoom_limit := minf(viewport.x / span.x, viewport.y / span.y)
	var target_zoom := minf(close * viewport.y / 648.0, zoom_limit)
	var weight := smoothstep(0.0, 0.12, target_zoom / deck.zoom - 1.0)
	if boss.phase in [PH.PALM_LOCK, PH.WRIST_LOCK, PH.EXPOSED]:
		weight *= smoothstep(0.0, 0.47, boss.duration - boss.elapsed)
	var middle := focus.lerp(foot, 0.39) + Vector2.UP * 90.0
	deck.position = deck.position.lerp(middle, weight)
	deck.zoom = lerpf(deck.zoom, target_zoom, weight)
	return deck


func show_intro_line(message: String, seconds := 2.4) -> void:
	# The two silhouettes and their health bars sit directly over the south vents.
	# Keep the maintenance guidance off the interactive deck.
	var banner := _caption.get_parent() as Control
	var cut: bool = boss.form == FORM.OVERLOAD and boss.phase == PH.TRANSITION
	var overhead: bool = (boss.form == FORM.MAINTENANCE and boss.service.clock >= 2.2) or cut
	banner.anchor_top = 0.0 if overhead else 1.0
	banner.anchor_bottom = banner.anchor_top
	banner.offset_top = 1 if overhead else -132
	banner.offset_bottom = 44 if overhead else -62
	if cut:
		banner.anchor_top = 1.0
		banner.anchor_bottom = 1.0
		banner.offset_top = -55.0
		banner.offset_bottom = -9.0
	_caption.add_theme_font_size_override("font_size", 20 if overhead else 25)
	_caption.add_theme_constant_override("outline_size", 4 if overhead else 0)
	_caption.add_theme_color_override("font_outline_color", Color("080D19"))
	super.show_intro_line(message, seconds)
