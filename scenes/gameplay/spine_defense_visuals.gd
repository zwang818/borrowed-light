extends Node2D
## The hazard owns the clock, spawn point and collision. This layer only shows them.
const ART := "res://assets/vfx/spine_entrance_inset/"
const BRIGHT_ART := preload("res://scenes/gameplay/spine_defense_bright_art.gd")
const WALL_CLIP := preload("res://scenes/gameplay/spine_defense_wall_clip.gdshader")
const MUZZLE := preload("res://assets/vfx/spine_entrance_inset/spine-cannon-muzzle.png")
const IMPACT := preload("res://assets/vfx/spine_entrance_inset/spine-wall-impact.png")
const CROWN := preload("res://assets/vfx/spine_entrance_inset/spine-electrode-crown.png")
const CANNON_REPORT := preload("res://tests/manual/b_combat/audio/sentry_fire.wav")
const ELECTRODE_COLUMNS := [
	preload("res://assets/vfx/spine_entrance_inset/electrode/03.png"),
	preload("res://assets/vfx/spine_entrance_inset/electrode/04.png"),
	preload("res://assets/vfx/spine_entrance_inset/electrode/05.png"),
	preload("res://assets/vfx/spine_entrance_inset/electrode/08.png"),
]
const RING_STEPS := 128
const WARNING_LENGTH := 108.0
const FLASH_LENGTH := 11.0
const FLASH_TIME := 0.045
const ELECTRODE_FOOT := Vector2(192, 267)
const ELECTRODE_TOP := Vector2(192, 94)
# Trace the rising column in the source frames, leaving the baked floor disk out.
const COLUMN_OUTLINE := [
	Vector2(144, 68), Vector2(240, 68), Vector2(240, 130), Vector2(227, 144),
	Vector2(227, 203), Vector2(220, 228), Vector2(219, 261), Vector2(211, 269),
	Vector2(173, 269), Vector2(166, 262), Vector2(164, 228), Vector2(157, 203),
	Vector2(157, 144), Vector2(144, 130),
]

static var legacy_clips: Dictionary
var muzzle_flash: Dictionary
var impact: Dictionary
var crown: Dictionary
var hazard: Node2D
var use_bright_art := false
var bright: BRIGHT_ART
var shot_events: Dictionary = {}
var discharge_events: Dictionary = {}
var shells: Array[Dictionary] = []
var column_points := PackedVector2Array()
var column_uv := PackedVector2Array()
var guns: Array[Dictionary] = []
var rings: Array[Dictionary] = []
var fading_heads: Array[Dictionary] = []
var blockade := PackedVector2Array()

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_as_relative = false
	z_index = 4
	if use_bright_art:
		bright = BRIGHT_ART.new()
		muzzle_flash = BRIGHT_ART.clip_resource(BRIGHT_ART.MUZZLE)
		impact = BRIGHT_ART.clip_resource(BRIGHT_ART.IMPACT)
		return
	if legacy_clips.is_empty():
		legacy_clips = {"muzzle": read_atlas("spine-cannon-muzzle", MUZZLE),
			"impact": read_atlas("spine-wall-impact", IMPACT), "crown": read_atlas("spine-electrode-crown", CROWN)}
	muzzle_flash = legacy_clips.muzzle
	impact = legacy_clips.impact
	crown = legacy_clips.crown
	var source_size: Vector2 = ELECTRODE_COLUMNS[0].get_size()
	for point in COLUMN_OUTLINE:
		column_points.append(point - ELECTRODE_FOOT)
		column_uv.append(point / source_size)

func mount_devices(map: Node2D) -> void:
	if bright != null:
		bright.setup(hazard, map)

static func read_atlas(id: String, atlas: Texture2D) -> Dictionary:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART + id + ".json"))
	var metadata: Dictionary = manifest.meta.pixelfx
	var clip := SpriteFrames.new()
	clip.set_animation_speed(&"default", metadata.fps)
	clip.set_animation_loop(&"default", metadata.loop)
	for entry in manifest.frames:
		var box: Dictionary = entry.frame
		var frame := AtlasTexture.new()
		frame.atlas = atlas
		frame.region = Rect2(box.x, box.y, box.w, box.h)
		frame.filter_clip = true
		clip.add_frame(&"default", frame)
	return {"frames": clip, "pivot": Vector2(metadata.pivot[0], metadata.pivot[1])}

func sync() -> void:
	if not is_visible_in_tree() or muzzle_flash.is_empty():
		return
	guns.clear()
	rings.clear()
	var space := get_world_2d().direct_space_state
	var ray := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO, 1)
	for i in range(hazard.emitters.size()):
		var marker: Marker2D = hazard.emitters[i]
		var age: float = hazard.cannon_age(i)
		var warning: bool = age >= hazard.cannon_period() - hazard.ORB_WARNING
		var fired: bool = hazard.elapsed + i * hazard.ORB_PHASE_STEP >= hazard.ORB_PERIOD
		var flash := clampf(1.0 - age / FLASH_TIME, 0.0, 1.0) if fired else 0.0
		var muzzle: Vector2 = hazard.muzzle_at(marker)
		var endpoint := muzzle
		if warning or flash > 0.0:
			ray.from = muzzle
			ray.to = muzzle + Vector2.from_angle(marker.global_rotation) * (WARNING_LENGTH if warning else FLASH_LENGTH)
			var contact := space.intersect_ray(ray)
			endpoint = ray.to if contact.is_empty() else contact.position
		var gun := {"angle": marker.global_rotation, "warning": warning,
			"flash": flash, "from": muzzle, "to": endpoint}
		if bright != null:
			var mount: Dictionary = bright.mounts[marker]
			var frame := bright.cannon_frame(age, warning, fired, shot_events.has(marker))
			gun["mount"] = mount
			gun["frame"] = frame
			gun["pose_muzzle"] = mount.anchor + (mount.muzzles[frame] - mount.pivot) * mount.scale
		guns.append(gun)
	for i in range(hazard.electrodes.size()):
		var marker: Marker2D = hazard.electrodes[i]
		var age: float = hazard.electrode_age(i)
		var warning: bool = age < hazard.RING_WARNING
		var live: bool = not warning and age < hazard.RING_WARNING + hazard.RING_SWEEP
		var wave := PackedVector2Array()
		var wake := PackedVector2Array()
		var radius := 0.0
		if warning:
			wave = sample_ring(marker.global_position, float(marker.get_meta("pulse_radius")), ray, space)
		elif live:
			radius = hazard._wave_radius(marker, age)
			wave = sample_ring(marker.global_position, radius, ray, space)
			if bright == null and radius > 18.0:
				wake = sample_ring(marker.global_position, radius - 7.0, ray, space)
		var ring := {"marker": marker, "warning": warning, "wave": wave, "wake": wake, "radius": radius}
		if bright != null:
			var released := discharge_events.has(marker)
			ring["frame"] = bright.tower_frame(age, released)
			ring["field_frame"] = bright.field_frame(age, released) if live or released else -1
			ring["field_lengths"] = bright.sample_interior(marker, radius, ray, space) if live else PackedFloat32Array()
		else:
			ring["frame"] = electrode_frame(age)
		rings.append(ring)
	shot_events.clear()
	discharge_events.clear()
	shells.clear()
	if bright != null:
		for orb in hazard.orbs:
			var shell := bright.sample_shell(orb, hazard.elapsed / hazard.cycle_speed, ray, space)
			if not shell.is_empty():
				shells.append(shell)
	for i in range(fading_heads.size() - 1, -1, -1):
		if hazard.elapsed - fading_heads[i].at_time >= 0.12 * hazard.cycle_speed:
			fading_heads.remove_at(i)
	queue_redraw()

func electrode_frame(age: float) -> int:
	if age < hazard.RING_WARNING:
		return mini(4, floori(age / hazard.RING_WARNING * 5.0))
	if age < hazard.RING_WARNING + hazard.RING_SWEEP:
		return 5
	return maxi(0, 3 - floori((age - hazard.RING_WARNING - hazard.RING_SWEEP) * 10.0))

func electrode_scale(marker: Marker2D) -> float:
	return marker.footprint.x * 0.86 / 150.0

func sample_ring(center: Vector2, radius: float, ray: PhysicsRayQueryParameters2D, space: PhysicsDirectSpaceState2D) -> PackedVector2Array:
	var points := PackedVector2Array()
	ray.from = center
	for i in range(RING_STEPS):
		ray.to = center + Vector2.from_angle(TAU * i / RING_STEPS) * radius
		var visible := Geometry2D.is_point_in_polygon(ray.to, hazard.arena) and space.intersect_ray(ray).is_empty()
		points.append(to_local(ray.to) if visible else Vector2.INF)
	return points

func update_blockade(center: Vector2, radius: float) -> void:
	blockade.clear()
	if radius > 0.0 and is_visible_in_tree():
		var ray := PhysicsRayQueryParameters2D.create(center, center, 1)
		blockade = sample_ring(center, radius, ray, get_world_2d().direct_space_state)
	queue_redraw()

func _draw() -> void:
	if bright != null:
		for ring in rings:
			bright.draw_interior(self, ring)
	for ring in rings:
		if ring.warning:
			draw_ring(ring.wave, Color("ba8752"), 1.3, 1)
		else:
			draw_ring(ring.wake, Color("395e65"), 1.2, 2)
			draw_ring(ring.wave, Color(0.28, 0.70, 0.73, 0.26), 4.0)
			draw_ring(ring.wave, Color("8fd2cf"), 1.5)
		if bright != null:
			bright.draw_device(self, bright.foundations[ring.marker], ring.frame)
		elif ring.frame >= 2:
			var marker: Marker2D = ring.marker
			var size := electrode_scale(marker)
			draw_set_transform(to_local(marker.global_position), 0.0, Vector2.ONE * size)
			draw_polygon(column_points, PackedColorArray([Color.WHITE]), column_uv, ELECTRODE_COLUMNS[ring.frame - 2])
			draw_set_transform(Vector2.ZERO)
	draw_ring(blockade, Color("96734c"), 1.25, 1)
	for gun in guns:
		var start := to_local(gun.from)
		if bright != null:
			bright.draw_device(self, gun.mount, gun.frame)
		else:
			# The compatibility preview has no composited cannon body.
			draw_set_transform(start, gun.angle)
			draw_rect(Rect2(-6, -7, 7, 14), Color("362b2d"))
			draw_line(Vector2(-5, -6), Vector2(-5, 6), Color("957564"), 1.0)
			if gun.warning:
				draw_line(Vector2(-1, -5), Vector2(-1, 5), Color("cb925d"), 2.0)
			draw_set_transform(Vector2.ZERO)
		if gun.from != gun.to:
			var end := to_local(gun.to)
			if gun.warning:
				draw_dashed_line(start, end, Color("d49a60"), 1.5, 6.0, false)
			elif bright == null:
				draw_line(start, end, Color(1.0, 0.51, 0.19, gun.flash), 4.0)
				draw_line(start, start.lerp(end, 0.65), Color(1.0, 0.90, 0.67, gun.flash), 2.0)
	if bright != null:
		for shell in shells:
			draw_set_transform(to_local(shell.at), shell.angle, Vector2.ONE * BRIGHT_ART.CLIP_SHELL_SIZE)
			draw_polygon(shell.points, PackedColorArray([Color.WHITE]), shell.uv, shell.texture)
		draw_set_transform(Vector2.ZERO)
	else:
		for orb in hazard.orbs:
			draw_orb(orb.position, orb.direction, hazard.ORB_RANGE - orb.travel_left)
	for end in fading_heads:
		var strength: float = 1.0 - (hazard.elapsed - end.at_time) / (0.12 * hazard.cycle_speed)
		var paint := Color("f6aa69") if end.hit else Color("a96945")
		draw_circle(to_local(end.at), 3.0 * strength, Color(paint, strength))

func draw_orb(world_tip: Vector2, axis: Vector2, travelled: float) -> void:
	if travelled < 0.5:
		return
	var tip := to_local(world_tip)
	var shell_length := minf(travelled, 12.0)
	var shell := axis * shell_length
	# Reveal the shell as it clears the muzzle, including its trail.
	var width := clampf(travelled / 9.0, 0.25, 1.0)
	var side := axis.orthogonal() * width
	var tail_length := minf(travelled - shell_length, 13.0)
	if tail_length > 0.0:
		draw_line(tip - shell - axis * tail_length, tip - shell * 0.80, Color("ac633c"), 2.0)
	draw_colored_polygon(PackedVector2Array([tip, tip - shell * 0.44 + side * 4.5, tip - shell + side * 2.5,
		tip - shell - side * 2.5, tip - shell * 0.44 - side * 4.5]), Color("2b2024"))
	draw_line(tip - shell * 0.82, tip - shell * 0.14, Color("e89a52"), 3.5 * width)
	draw_line(tip - shell * 0.52, tip - shell * 0.14, Color("ffe2a2"), 1.5 * width)

func draw_ring(points: PackedVector2Array, paint: Color, width: float, pattern := 0) -> void:
	for i in range(points.size()):
		if (pattern == 1 and i % 4 >= 2) or (pattern == 2 and i % 7 != 0):
			continue
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		if a.is_finite() and b.is_finite():
			draw_line(a, b, paint, width)

func play_effect(clip: Dictionary, at: Vector2, facing: float, size: float) -> AnimatedSprite2D:
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = clip.frames
	sprite.centered = false
	sprite.offset = -clip.pivot
	sprite.position = to_local(at)
	sprite.rotation = facing
	sprite.scale = Vector2.ONE * size
	add_child(sprite)
	sprite.animation_finished.connect(sprite.queue_free, CONNECT_ONE_SHOT)
	sprite.play()
	return sprite

func fire(at: Vector2, axis: Vector2, marker: Marker2D) -> void:
	if is_visible_in_tree():
		var flash := play_effect(muzzle_flash, at, axis.angle(), 0.56)
		if bright != null:
			shot_events[marker] = true
			var ray := PhysicsRayQueryParameters2D.create(at, at + axis * 47.0, 1)
			var wall := get_world_2d().direct_space_state.intersect_ray(ray)
			if not wall.is_empty():
				flash.material = wall_clip(wall.position, wall.normal)
		else:
			flash.modulate.a = 0.72
		var report := AudioStreamPlayer2D.new()
		report.stream = CANNON_REPORT
		report.pitch_scale = 0.78
		report.volume_db = -8.0
		report.max_distance = 640.0
		flash.add_child(report)
		report.play()

func hit_wall(at: Vector2, normal: Vector2) -> void:
	if not is_visible_in_tree():
		return
	var sprite := play_effect(impact, at, 0.0 if bright != null else (-normal).angle(), 0.55 if bright != null else 0.68)
	sprite.material = wall_clip(at, normal)

func wall_clip(at: Vector2, normal: Vector2) -> ShaderMaterial:
	var clip := ShaderMaterial.new()
	clip.shader = WALL_CLIP
	clip.set_shader_parameter("surface", Vector3(normal.x, normal.y, -at.dot(normal)))
	return clip

func discharge(marker: Marker2D) -> void:
	if is_visible_in_tree():
		if bright != null:
			discharge_events[marker] = true
			return
		var scale_at_mount := electrode_scale(marker)
		var top := marker.global_position + (ELECTRODE_TOP - ELECTRODE_FOOT) * scale_at_mount
		play_effect(crown, top, 0.0, scale_at_mount * 1.1)

func expire(at: Vector2, hit := false) -> void:
	if is_visible_in_tree():
		if hit and bright != null:
			play_effect(impact, at, 0.0, 0.40)
		else:
			fading_heads.append({"at": at, "at_time": hazard.elapsed, "hit": hit})

func clear() -> void:
	fading_heads.clear()
	shot_events.clear()
	discharge_events.clear()
	shells.clear()
	blockade.clear()
	for effect in get_children():
		effect.hide()
		effect.queue_free()
