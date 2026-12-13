extends Node2D

const ART := preload("rig_art.gd")
const EYE_OFFSETS := [Vector2(-22, -34), Vector2(22, -34)]
const CROWN_OFFSET := Vector2(0, -78)

class OverloadMechanism extends Node2D:
	var fins := 0.0
	var deploy := 0.0
	var charge := 0.0
	var recoil := 0.0
	var shutdown := 0.0

	func _draw() -> void:
		for side: float in [-1.0, 1.0]:
			if fins > 0.005:
				_draw_fins(side)
			if deploy > 0.005:
				var guide := CROWN_OFFSET + Vector2(side * 16, 10)
				ART.strut(self, guide, guide + Vector2.UP * (8.0 + 41.0 * deploy - 14.0 * recoil), 14.0, true)
		if deploy <= 0.005:
			return
		var bore := CROWN_OFFSET + Vector2.DOWN * 14.0 * recoil
		var ring_scale := clampf(deploy * 1.08, 0.0, 1.0)
		var weights := [33.0, 29.0, 26.0, 22.0, 19.0, 16.0, 13.0]
		var colors := [ART.INK, ART.EDGE, ART.STEEL, ART.INK, Color("a87a49"), Color("50352e"), ART.INK]
		for i in range(weights.size()):
			_octagon(bore, weights[i] * ring_scale, colors[i])
		if shutdown < 0.9:
			var live := (1.0 - shutdown) * deploy
			var radius := Vector2.ONE * (14.0 + 26.0 * charge) * ring_scale
			draw_texture_rect(ART.aura(), Rect2(bore - radius, radius * 2.0), false, Color(1.0, 0.48, 0.14, (0.15 + 0.57 * charge) * live))
			draw_rect(Rect2(bore - Vector2.ONE * 4.0 * ring_scale, Vector2.ONE * 8.0 * ring_scale), Color(1.0, 0.73 + charge * 0.22, 0.4, live))
		else:
			draw_polyline(PackedVector2Array([bore + Vector2(-16, -27), bore + Vector2(-7, -8), bore + Vector2(12, 2), bore + Vector2(8, 24)]), ART.INK, 4.0)

	func _draw_fins(side: float) -> void:
		for i in range(3):
			var base := Vector2(side * (48.0 + 9.0 * fins), -46.0 + 13.0 * i)
			var axis := Vector2.UP.rotated(side * deg_to_rad(16.0 + 23.0 * i) * fins)
			var length := (72.0 - 10.0 * i) * fins
			ART.strut(self, base, base + axis * length, 23.0)
			for vent in range(3):
				var at := base + axis * length * (0.29 + 0.16 * vent)
				draw_line(at - axis.orthogonal() * 6.0, at + axis.orthogonal() * 6.0,
					ART.GOLD.lerp(Color("5d423a"), shutdown), 3.0)

	func _octagon(at: Vector2, radius: float, color: Color) -> void:
		if radius < 0.4:
			return
		var corners := PackedVector2Array()
		for i in range(8):
			corners.append(at + Vector2.from_angle(PI / 8.0 + i * TAU / 8.0) * radius)
		draw_colored_polygon(corners, color)


class EyeLight extends Node2D:
	var charge := 0.0
	var brightness := 0.0

	func _draw() -> void:
		if brightness <= 0.005:
			return
		var radius := Vector2.ONE * (17.0 + 17.0 * charge)
		draw_texture_rect(ART.aura(), Rect2(-radius, radius * 2.0), false, Color(1.0, 0.44, 0.16, brightness * (0.14 + charge * 0.42)))
		if charge > 0.07:
			draw_rect(Rect2(-10, -3, 20, 6), Color(1.0, 0.49, 0.22, charge * brightness))
			draw_rect(Rect2(-8, -2, 16, 4), Color(1.0, 0.89, 0.56, charge * brightness))


var _skull: Sprite2D
var _jaw: Sprite2D
var _cheeks: Array[Sprite2D] = []
var _brows: Array[Sprite2D] = []
var _eyes: Array[Sprite2D] = []
var _eye_glows: Array[EyeLight] = []
var _crown: OverloadMechanism
var _emissive: CanvasItemMaterial
var _eye_slide := 0.0


func setup() -> void:
	_emissive = CanvasItemMaterial.new()
	_emissive.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_skull = ART.piece(self, "head_cranium")
	_jaw = ART.piece(self, "head_jaw")
	for i in range(2):
		var suffix := "L" if i == 0 else "R"
		_cheeks.append(ART.piece(self, "head_cheek_" + suffix))
		var eye := ART.sprite(self, "Eye" + suffix, "head_eyes_lit.png", Vector2(48 - i * 48, 16), Rect2(i * 48, 0, 48, 32))
		eye.material = _emissive
		_eyes.append(eye)
		var flare := EyeLight.new()
		flare.name = "EyeLight" + suffix
		flare.material = _emissive
		add_child(flare)
		_eye_glows.append(flare)
		_brows.append(ART.sprite(self, "Brow" + suffix, "head_brow.png", Vector2(82 - i * 82, 16), Rect2(i * 82, 0, 82, 66)))
	_crown = OverloadMechanism.new()
	_crown.name = "CrownCannon"
	add_child(_crown)


func present(pose: Dictionary, target_px: Vector2, t: float, rise: float, eye_power: float, chest_rise: float) -> void:
	var waking := t < 69.0
	var overload := clampf(float(pose.get("overload", 0.0)), 0.0, 1.0)
	var breakdown := clampf(float(pose.get("breakdown", 0.0)), 0.0, 1.0)
	var eye_charge := clampf(float(pose.get("eye_charge", 0.0)), 0.0, 1.0)
	var head_charge := clampf(float(pose.get("head_charge", 0.0)), 0.0, 1.0)
	var head_recoil := clampf(float(pose.get("head_recoil", 0.0)), 0.0, 1.0)
	var eye_recoil := clampf(float(pose.get("eye_recoil", 0.0)), 0.0, 1.0)
	var nod := ART.ramp(t, 31.0, 34.0) * 5.0
	var tilt := clampf(target_px.x / 180.0, -1.0, 1.0) if target_px.is_finite() else 0.0
	var slump := ART.ramp(breakdown, 0.33, 0.84)
	var base_y := lerpf(lerpf(374.0, 294.0, rise), 200.0, chest_rise) + nod - 310.0
	var upper := overload * 30.0 + slump * 44.0 - head_recoil * 22.0 - eye_recoil * 8.0
	position = Vector2(tilt * (11.0 + 19.0 * overload) + slump * 9.0, base_y + upper)
	rotation = deg_to_rad(-tilt * (2.8 + 5.0 * overload) + slump * 10.0)
	# Power loss lowers the head by one short stroke. The helmet stays on its mount.
	position.y += 16.0 * clampf(float(pose.get("head_dip", 0.0)), 0.0, 1.0)
	visible = rise > 0.001
	modulate.a = smoothstep(0.0, 0.32, rise)
	var jaw_lock := ART.ramp(t, 25.0, 30.0) if waking else 1.0
	var cheek_lock := ART.ramp(t, 24.0, 29.0) if waking else 1.0
	var brow_lock := ART.ramp(t, 24.0, 29.0) if waking else 1.0
	var focus := maxf(eye_charge, head_charge * 0.55)
	var brow_split := smoothstep(0.27, 0.8, overload)
	_jaw.position = Vector2(0.0, -16.0 + (1.0 - jaw_lock) * 14.0 + focus * 7.0 + slump * 6.0)
	# The post-wake helmet is an atlas with fixed lens centres.
	_eye_slide = tilt * 2.0 if waking else 0.0
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var cheek_width := 46.0 + (1.0 - cheek_lock) * 18.0 + overload * 13.0 + focus * 4.0
		_cheeks[i].position = Vector2(side * cheek_width, -32.0 + focus * 2.0)
		_cheeks[i].rotation = deg_to_rad(side * ((1.0 - cheek_lock) * -20.0 - 7.0 * overload))
		_brows[i].position = Vector2(side * 20.0 * brow_split, -86.0 - (1.0 - brow_lock) * 16.0 + focus * 3.0)
		_brows[i].rotation = deg_to_rad(-side * 6.0 * brow_split)
		var off := 0.55 + 0.14 * i
		var glowing := eye_power * (1.0 - ART.ramp(breakdown, off, off + 0.11))
		_eyes[i].position = Vector2(_eye_slide, -34.0)
		_eyes[i].self_modulate.a = glowing
		_eye_glows[i].position = EYE_OFFSETS[i] + Vector2(_eye_slide, 0.0)
		_eye_glows[i].charge = eye_charge
		_eye_glows[i].brightness = glowing
		_eye_glows[i].queue_redraw()
	_crown.fins = smoothstep(0.08, 0.89, overload) * (1.0 - 0.31 * slump)
	_crown.deploy = smoothstep(0.37, 1.0, overload) * (1.0 - 0.30 * slump)
	_crown.charge = head_charge
	_crown.recoil = head_recoil
	_crown.shutdown = breakdown
	_crown.queue_redraw()


func eye_world(index: int) -> Vector2:
	return _eye_glows[clampi(index, 0, 1)].global_position


func muzzle_world() -> Vector2:
	return to_global(CROWN_OFFSET + Vector2.DOWN * 14.0 * _crown.recoil)
