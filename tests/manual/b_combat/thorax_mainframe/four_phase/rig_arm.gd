extends Node2D

const ART := preload("rig_art.gd")
const PISTON_REACH := 136.0 # Collar edge measured from the piston sprite pivot
const PALM_PIVOT := Vector2(192, 158)
const CONTACT := Vector2(0, 94)
const LATCHES := [Vector2(-30, -12), Vector2(30, -12)]
const PINS := [Vector2(-25, 39), Vector2(25, 39), Vector2(0, 39)]
const STRIPS := [Vector2i(10, 27), Vector2i(37, 26), Vector2i(63, 27), Vector2i(90, 28)]

class HandLinks extends Node2D:
	var roots: PackedVector2Array
	var knuckles: PackedVector2Array
	var heat := 0.0

	func _draw() -> void:
		for i in range(knuckles.size()):
			ART.strut(self, roots[i], knuckles[i], 21.0, heat > 0.45)
			ART.dial(self, knuckles[i], 8.0, heat > 0.65)


class WristCollar extends Node2D:
	var lock_amount := 0.0
	var pins := 7
	var heat := 0.0

	func _draw() -> void:
		if lock_amount <= 0.001 and pins == 7:
			return
		var at := Vector2(0, 39 + 9.0 * (1.0 - lock_amount))
		draw_rect(Rect2(at - Vector2(57, 12), Vector2(114, 25)), ART.INK)
		draw_rect(Rect2(at - Vector2(54, 9), Vector2(108, 19)), Color("795338"))
		draw_rect(Rect2(at - Vector2(51, 8), Vector2(102, 2)), Color("c69463"))
		draw_rect(Rect2(at - Vector2(46, 6), Vector2(92, 14)), Color("172135"))
		for i in range(PINS.size()):
			var point := at + Vector2(PINS[i].x, 0.0)
			var intact := (pins & (1 << i)) != 0
			ART.dial(self, point, 10.0, intact and lock_amount > 0.7)
			if not intact:
				draw_circle(point, 7.0, Color("070e19"))
			if intact and heat > 0.01:
				draw_circle(point, 14.0, Color(1.0, 0.67, 0.28, heat * 0.18))


var wrist: Node2D
var shoulder := Vector2.ZERO
var elbow := Vector2.ZERO
var palm_frame := -1
var palm_muzzle := CONTACT

var _side := -1.0
var _suffix := "L"
var _rib: Dictionary
var _rim_origin := Vector2.ZERO
var _guide_origin := Vector2.ZERO
var _upper: Sprite2D
var _lower: Sprite2D
var _cap: Sprite2D
var _piston: Sprite2D
var _inner_sleeve: Sprite2D
var _piston_pivot: Vector2
var _pauldrons: Array[Sprite2D] = []
var _links: HandLinks
var _collar: WristCollar
var _fingers: Array[Sprite2D] = []
var _finger_nodes: Array[Marker2D] = []
var _hand_art: Node2D
var _atlas: Sprite2D
var _latch_hole: Sprite2D
var _page := -1
var _guide := 0.0
var _extension := 0.0
var _heat := 0.0
var _failure := 0.0
var _left_lock := 0.0
var _setup := false


func setup(is_right: bool) -> void:
	_side = 1.0 if is_right else -1.0
	_suffix = "R" if is_right else "L"
	_rib = ART.PARTS.data.ribs["right" if is_right else "left"]
	_rim_origin = ART.point(_rib.shoulder) - Vector2(230.0, 0.0)
	for tier in [3, 2]:
		_pauldrons.append(ART.piece(self, "pauldron_t%d_%s" % [tier, _suffix]))
	# Draw both sleeves over the narrow sliding rails drawn by this node,
	# but beneath the elbow cap. The smaller section nests inside the outer one.
	_inner_sleeve = ART.piece(self, "forearm_piston_core_" + _suffix)
	_inner_sleeve.name = "TelescopingSleeve"
	_inner_sleeve.scale = Vector2(0.76, 0.90)
	_inner_sleeve.self_modulate = Color("bdcbe0")
	_piston = ART.piece(self, "forearm_piston_core_" + _suffix)
	_piston_pivot = -_piston.offset
	_upper = _rib_sprite("upper")
	_lower = _rib_sprite("lower")
	var tier_one := ART.piece(self, "pauldron_t1_" + _suffix)
	_pauldrons.append(tier_one)
	_cap = _rib_sprite("cap")
	_cap.z_index = 2
	wrist = Node2D.new()
	wrist.name = "Wrist"
	wrist.z_index = 3
	add_child(wrist)

	_hand_art = Node2D.new()
	_hand_art.name = "ArticulatedHand"
	wrist.add_child(_hand_art)
	_links = HandLinks.new()
	_hand_art.add_child(_links)
	_fingers.append(ART.piece(_hand_art, "fist_thumb_" + _suffix))
	for i in range(STRIPS.size()):
		var strip: Vector2i = STRIPS[i]
		_fingers.append(ART.sprite(_hand_art, "Finger%d" % (i + 1), "fist_knuckles_%s.png" % _suffix,
			Vector2(strip.y / 2.0, 8.0), Rect2(strip.x, 0.0, strip.y, 58.0)))
	ART.piece(_hand_art, "fist_body_" + _suffix)
	for i in range(5):
		var marker := Marker2D.new()
		marker.name = "FingerTip%d" % i
		wrist.add_child(marker)
		_finger_nodes.append(marker)
	if is_right:
		_atlas = ART.sprite(wrist, "PalmCannon", "", PALM_PIVOT, Rect2(0, 0, 384, 384))
		_atlas.hide()
		_latch_hole = ART.sprite(wrist, "RightLatchDamage", "", Vector2.ZERO, Rect2(0, 0, 26, 26))
		_latch_hole.hide()
	else:
		_collar = WristCollar.new()
		_collar.name = "PinHousing"
		wrist.add_child(_collar)
	_setup = true


func present(pose: Dictionary, wrist_px: Vector2, angle: float, from: Dictionary, to: Dictionary, blend: float, wake_frame: float, side_power: float) -> void:
	var is_right := _side > 0.0
	var prefix := "right" if is_right else "left"
	_heat = clampf(float(pose.get(prefix + "_heat", 0.0)), 0.0, 1.0)
	var wake_up := wake_frame < 69.0
	var start_frame := 39.0 if is_right else 35.0
	var pauldron := ART.ramp(wake_frame, start_frame + 5.0, start_frame + 14.0)
	var fist := ART.ramp(wake_frame, start_frame + 8.0, start_frame + 15.0)
	_guide_origin = _rim_origin.lerp(Vector2(_side * 92.0, 33.0), ART.ramp(wake_frame, 50.0, 61.0))
	var shutdown := float(pose.get("breakdown", 0.0))
	var slip_start := 0.25 if is_right else 0.14
	_failure = ART.ramp(shutdown, slip_start, slip_start + 0.29)
	var bend_angle := 0.0
	var lower_angle := 0.0
	if wake_up:
		shoulder = _sample(from, to, "shoulder", blend)
		elbow = _sample(from, to, "elbow", blend)
		wrist_px = _sample(from, to, "wrist", blend)
		bend_angle = -deg_to_rad(lerpf(float(from.upper_deg), float(to.upper_deg), blend))
		lower_angle = -deg_to_rad(lerpf(float(from.forearm_deg), float(to.forearm_deg), blend))
		_guide = ART.ramp(wake_frame, start_frame + 2.0, start_frame + 12.0)
		_extension = ART.ramp(wake_frame, start_frame + 4.0, start_frame + 13.0)
		angle = lerp_angle((wrist_px - elbow).angle() - PI / 2.0, angle, ART.ramp(wake_frame, 52.0, 61.0))
	else:
		var rise := clampf((251.0 - wrist_px.y) / 99.0, -0.62, 1.0)
		var rest := _sample(from, to, "wrist", blend)
		var movement := maxf(_failure, ART.ramp(rest.distance_to(wrist_px), 0.0, 100.0))
		var live_shoulder := Vector2(_side * (204.0 + 18.0 * _failure), -28.0 - 25.0 * rise + 29.0 * _failure)
		# Take up the impact in the shoulder linkage while the palm stays planted.
		live_shoulder += Vector2(-_side * 6.0, 20.0) * float(pose.get(prefix + "_load", 0.0))
		shoulder = _sample(from, to, "shoulder", blend).lerp(live_shoulder, movement)
		var rib_axis := ART.point(_rib.elbow) - ART.point(_rib.shoulder)
		var rest_axis := _sample(from, to, "elbow", blend) - _sample(from, to, "shoulder", blend)
		elbow = _solve_elbow(wrist_px, rest_axis, rib_axis.length(), movement)
		bend_angle = (elbow - shoulder).angle() - rib_axis.angle()
		lower_angle = (wrist_px - elbow).angle() - (ART.point(_rib.wrist) - ART.point(_rib.elbow)).angle()
		_guide = 1.0
		_extension = 1.0
	var shaft_angle := (wrist_px - elbow).angle() - PI / 2.0
	wrist.position = wrist_px
	wrist.rotation = angle
	_place_rib(_upper, "upper", shoulder, bend_angle, side_power)
	_place_rib(_lower, "lower", elbow, lower_angle, side_power)
	var cap_angle := lerp_angle(lower_angle, angle - _side * PI / 2.0, fist)
	_place_rib(_cap, "cap", wrist_px + Vector2(_side * 8.0, -11.0) * fist, cap_angle, side_power)
	_place_piston(wrist_px, shaft_angle)
	for i in range(_pauldrons.size()):
		var piece := _pauldrons[i]
		var detach := _failure * float(3 - i)
		piece.visible = pauldron > 0.02
		piece.position = shoulder + Vector2(_side * (detach * 17.0 - (1.0 - pauldron) * 15.0), 26.0 * (1.0 - pauldron) + detach * detach * 4.0)
		piece.rotation = _side * ((1.0 - pauldron) * (0.9 - 0.26 * i) + detach * 0.35 + _heat * 0.067)
		piece.self_modulate = Color.WHITE.lerp(Color("8d7791"), _failure * 0.5)
		# Stagger the original layers. Each clears the joint before falling
		# behind the deck, with its own weight and angular momentum.
		var age := float(pose.get("shell_loss", -1.0)) - i * 0.065 - (0.07 if _side > 0 else 0.0)
		if age > 0.0:
			piece.visible = age < 0.69
			piece.position += Vector2(_side * (133.0 + 37.0 * i) * age, age * (669.0 * age - 94.0 + 21.0 * i))
			piece.rotation += _side * (1.65 + i * 1.12) * age
			piece.self_modulate.a = 1.0 - smoothstep(0.46, 0.68, age)

	var action := StringName(pose.get(prefix + "_hand", &"fist"))
	var spreads: Variant = pose.get(prefix + "_fingers", [])
	var targets: Variant = pose.get(prefix + "_finger_targets", [])
	_present_digits(action, spreads, targets, fist)
	_hand_art.visible = fist > 0.025
	_hand_art.modulate.a = smoothstep(0.02, 0.24, fist)
	_hand_art.scale = Vector2(lerpf(0.78, 1.0, fist), lerpf(0.52, 1.0, fist))
	_hand_art.position = Vector2.UP * (1.0 - fist) * 18.0
	if is_right:
		_present_cannon(pose)
	else:
		_left_lock = float(pose.get("left_lock", 1.0 if bool(pose.get("left_locked", false)) or action == &"trap" else 0.0))
		_collar.lock_amount = _left_lock
		_collar.pins = int(pose.get("left_pins", 7))
		_collar.heat = _heat
		_collar.queue_redraw()
	queue_redraw()


func _solve_elbow(goal: Vector2, rest_axis: Vector2, upper: float, movement: float) -> Vector2:
	# Keep the upper arm rigid. The telescoping forearm takes up the reach
	# while the elbow stays on its own side, including high windups.
	var offset := goal - shoulder
	var reach := maxf(0.1, offset.length())
	var excess := reach - 310.0
	var lower := 167.0 + 0.5 * (excess + sqrt(excess * excess + 784.0))
	var cosine := (reach * reach + upper * upper - lower * lower) / (2.0 * reach * upper)
	var axis := atan2(offset.x * _side, maxf(58.0, offset.y))
	var outwards := axis + acos(clampf(cosine, -1.0, 1.0))
	# Projected wrists can pass in front of the shoulder when lifting. Leave
	# space for the collar instead of flipping through the shoulder hinge.
	var clearance := lerpf(62.0, 11.0, smoothstep(68.0, 304.0, offset.y))
	outwards = clampf(outwards, deg_to_rad(clearance), deg_to_rad(126.0))
	var rest := atan2(rest_axis.x * _side, rest_axis.y)
	return shoulder + Vector2.DOWN.rotated(-_side * lerpf(rest, outwards, movement)) * upper


func _place_piston(goal: Vector2, angle: float) -> void:
	var reach := elbow.distance_to(goal)
	_piston.visible = _extension > 0.02 and reach > 36.0
	_inner_sleeve.hide()
	if not _piston.visible:
		return
	# The sleeve slides into the elbow. Crop the recessed pixels, never
	# stretch the collar or let its free end project through the hand.
	var slide := reach * 0.20 + maxf(0.0, reach - 205.0) * 0.71
	slide = minf(slide, reach - PISTON_REACH)
	var axis := elbow.direction_to(goal)
	if slide > 94.0:
		_inner_sleeve.position = elbow + axis * (94.0 + (slide - 94.0) * 0.15)
		_inner_sleeve.rotation = angle
		_inner_sleeve.show()
	var hidden_px := maxf(0.0, ceilf(_piston_pivot.y - slide))
	_piston.position = elbow + axis * slide
	_piston.rotation = angle
	_piston.region_enabled = hidden_px > 0.0
	_piston.offset = -_piston_pivot + Vector2.DOWN * hidden_px
	if _piston.region_enabled:
		var size := _piston.texture.get_size()
		_piston.region_rect = Rect2(0, hidden_px, size.x, size.y - hidden_px)


func pin_world(index: int) -> Vector2:
	var at: Vector2 = PINS[clampi(index, 0, 2)]
	return wrist.to_global(at + Vector2(0, 9.0 * (1.0 - _left_lock)))


func latch_world(index: int) -> Vector2:
	return wrist.to_global(palm_muzzle + LATCHES[clampi(index, 0, 1)])


func finger_world(index: int) -> Vector2:
	return _finger_nodes[clampi(index, 0, 4)].global_position


func _sample(from: Dictionary, to: Dictionary, part: String, blend: float) -> Vector2:
	return ART.point(from[part]).lerp(ART.point(to[part]), blend) - Vector2(600, 310)


func _rib_sprite(part: String) -> Sprite2D:
	var entry: Dictionary = _rib.parts[part]
	return ART.sprite(self, "Rib_%s" % part, entry.file, ART.point(entry.pivot_local))


func _place_rib(sprite: Sprite2D, part: String, at: Vector2, angle: float, power: float) -> void:
	var file: String = _rib.parts[part].file
	sprite.texture = ART.texture(file if power >= 0.28 else file.replace(".png", "_dormant.png"))
	sprite.position = at
	sprite.rotation = angle
	# Wake timeline carries the color handoff. Keep the original alpha/pivot.
	sprite.self_modulate = Color.WHITE.lerp(Color(0.74, 0.79, 0.89), clampf(0.3 - power, 0.0, 0.3))


func _present_digits(action: StringName, spreads: Variant, targets: Variant, extension: float) -> void:
	var spread := 0.52
	match action:
		&"fist", &"closed", &"lock", &"trap": spread = 0.12
		&"brace": spread = 0.35
		&"cage": spread = 0.95
		&"slam", &"sweep": spread = 0.84
	_links.roots.resize(5)
	_links.knuckles.resize(5)
	_links.heat = _heat
	for i in range(5):
		var digit := float(i) - 2.5
		var thumb := i == 0
		var root_pos := Vector2(_side * 44.0, 31.0) if thumb else Vector2(digit * 26.0, 56.0)
		var display_spread := spread
		var grip := 0.0
		if spreads.size() > i:
			grip = clampf(float(spreads[i]), 0.0, 1.0)
			if targets.size() <= i:
				display_spread = grip
		var angle := -_side * display_spread * 0.34 if thumb else -digit * display_spread * 0.16
		var joint := Vector2(_side * (50.0 + 16.0 * display_spread), 32.0) if thumb else root_pos + Vector2(0, (37.0 - absf(digit) * 7.0) * display_spread)
		joint = root_pos.lerp(joint, extension)
		var reach := 45.0 if thumb else 48.0
		var tip := joint + Vector2.DOWN.rotated(angle) * reach
		if targets.size() > i and targets[i] is Vector2 and targets[i].is_finite():
			tip = tip.lerp(wrist.to_local(targets[i]), grip)
			angle = lerp_angle(angle, (tip - root_pos).angle() - PI / 2.0, grip)
			joint = tip - Vector2.DOWN.rotated(angle) * reach
		_fingers[i].position = joint
		_fingers[i].rotation = angle
		_finger_nodes[i].position = tip
		_links.roots[i] = root_pos
		_links.knuckles[i] = joint
	_links.queue_redraw()


func _present_cannon(pose: Dictionary) -> void:
	var index := clampi(int(pose.get("right_palm_frame", -1)), -1, ART.PALM.data.frames.size() - 1)
	var mask := int(pose.get("right_latches", 3)) & 3
	var broken := bool(pose.get("palm_broken", false))
	# A redirected right hand stows the disabled cannon. In that pose the
	# normal palm, not the last damage frame, is the contact surface.
	if broken and index >= 0:
		index = maxi(index, 435)
	elif bool(pose.get("right_clamped", false)):
		match mask:
			0: index = 420
			2: index = 400
			_: index = clampi(index if index >= 388 else 394, 388, 396)
	palm_frame = index
	_atlas.visible = index >= 0
	_latch_hole.hide()
	palm_muzzle = Vector2(0, 26)
	if index < 0:
		_atlas.texture = null
		_page = -1
		return
	_hand_art.hide()
	var frame: Dictionary = ART.PALM.data.frames[index]
	var page := int(frame.page)
	if page != _page:
		_page = page
		_atlas.texture = load(ART.ART + "palm_%02d.png" % page) as Texture2D
	_atlas.region_rect = ART.rect(frame.rect)
	palm_muzzle = ART.point(frame.muzzle_local) - PALM_PIVOT
	if bool(pose.get("right_clamped", false)) and mask == 1 and not broken:
		# The authored playback breaks the left latch first. The intact left latch
		# gets its own path by taking the right socket from the fully cleared palm.
		var cleared_frame: Dictionary = ART.PALM.data.frames[420]
		var crop_at := ART.point(cleared_frame.muzzle_local) + LATCHES[1] - Vector2(13, 13)
		_latch_hole.texture = _atlas.texture
		_latch_hole.region_rect = Rect2(ART.rect(cleared_frame.rect).position + crop_at, Vector2(26, 26))
		_latch_hole.position = crop_at - PALM_PIVOT
		_latch_hole.show()


func _draw() -> void:
	if not _setup:
		return
	if _guide > 0.02:
		ART.strut(self, _guide_origin, shoulder, 31.0, _heat > 0.7)
	if _extension > 0.04:
		var wrist_at := elbow.lerp(wrist.position, _extension)
		var shift := elbow.direction_to(wrist_at).orthogonal() * 20.0
		ART.strut(self, elbow + shift, wrist_at + shift, 14.0, true)
		ART.strut(self, elbow - shift, wrist_at - shift, 14.0, true)
		ART.strut(self, elbow, wrist_at, 33.0)
		ART.dial(self, elbow, 19.0, _heat > 0.65)
		ART.dial(self, wrist_at, 17.0, _heat > 0.78)
	if _failure > 0.02 and _failure < 0.87:
		for i in range(18):
			var direction := Vector2.from_angle((i * 13.0) + _side * PI * 0.14)
			var at := shoulder + direction * _failure * (48.0 + float(i % 6) * 29.0) + Vector2.DOWN * 55.0 * _failure * _failure
			draw_line(at, at - direction * (6.0 + float(i % 4) * 3.0) * (1.0 - _failure), Color(1.0, 0.65, 0.33, 1.0 - _failure), 2.0)
