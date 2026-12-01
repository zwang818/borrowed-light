extends RefCounted
## Fixed deck anchors, authored frames and the clipped interior of the electric wave.

const TOWER := preload("res://assets/vfx/spine_entrance_bright/tower.tres")
const MUZZLE := preload("res://assets/vfx/spine_entrance_bright/muzzle.tres")
const SHELL := preload("res://assets/vfx/spine_entrance_bright/shell.tres")
const IMPACT := preload("res://assets/vfx/spine_entrance_bright/impact.tres")
const FIELD := preload("res://assets/vfx/spine_entrance_bright/tower_wave.tres")
const CANNONS := [
	preload("res://assets/vfx/spine_entrance_bright/cannon_01.tres"),
	preload("res://assets/vfx/spine_entrance_bright/cannon_02.tres"),
	preload("res://assets/vfx/spine_entrance_bright/cannon_03.tres"),
	preload("res://assets/vfx/spine_entrance_bright/cannon_04.tres"),
	preload("res://assets/vfx/spine_entrance_bright/cannon_05.tres"),
	preload("res://assets/vfx/spine_entrance_bright/cannon_06.tres"),
	preload("res://assets/vfx/spine_entrance_bright/cannon_07.tres"),
	preload("res://assets/vfx/spine_entrance_bright/cannon_08.tres"),
]
const CLIP_SHELL_SIZE := 0.57
const SECTORS := 128
const INTERIOR := 0.78

var mounts := {}
var foundations := {}
var directions := PackedVector2Array()
var hazard: Node2D


func setup(owner: Node2D, map: Node2D) -> void:
	hazard = owner
	var map_art := map.get_node("SpineArt")
	for i in range(SECTORS):
		directions.append(Vector2.from_angle(TAU * i / SECTORS))
	for marker in hazard.emitters:
		var clip: SpriteFrames = CANNONS[str(marker.name).right(2).to_int() - 1]
		var foot: Vector2 = marker.footprint
		# These bases were rendered against the longitudinal deck seams. Fit the visible width.
		var ratio := (foot.x * 0.906 + foot.y * 0.423) / float(clip.get_meta("base_width"))
		var pivot: Vector2 = clip.get_meta("anchor")
		var muzzles: PackedVector2Array = clip.get_meta("muzzles")
		var fire_frame: int = clip.get_meta("release_frame")
		var anchor: Vector2 = hazard.muzzle_at(marker) - (muzzles[fire_frame] - pivot) * ratio
		mounts[marker] = {"clip": clip, "anchor": anchor, "pivot": pivot, "scale": ratio, "muzzles": muzzles}
		map_art.fit_defense_cannon_feed(marker, anchor)
	for marker in hazard.electrodes:
		var ratio: float = marker.footprint.x / float(TOWER.get_meta("base_width"))
		var anchor: Vector2 = marker.global_position
		var pivot: Vector2 = TOWER.get_meta("anchor")
		var port: Vector2 = anchor + (TOWER.get_meta("power_port") - pivot) * ratio
		foundations[marker] = {"clip": TOWER, "anchor": anchor, "pivot": pivot, "scale": ratio,
			"port": port, "edge_limits": arena_limits(anchor)}
		map_art.fit_defense_electrode(marker, port)


static func clip_resource(frames: SpriteFrames) -> Dictionary:
	return {"frames": frames, "pivot": frames.get_meta("pivot")}


func cannon_frame(age: float, warning: bool, began_cycle: bool, just_fired: bool) -> int:
	if just_fired:
		return 24
	if warning:
		var approach: float = (age - (hazard.cannon_period() - hazard.ORB_WARNING)) / hazard.ORB_WARNING
		return mini(23, floori(approach * 24.0))
	if not began_cycle:
		return 0
	var fps := MUZZLE.get_animation_speed(&"default")
	var played := floori(maxf(0.0, age) * fps)
	return 24 + played if played < 12 else maxi(0, 19 - (played - 12))


func tower_frame(age: float, just_discharged: bool) -> int:
	if just_discharged:
		return 23
	if age < hazard.RING_WARNING:
		return mini(22, floori(age / hazard.RING_WARNING * 23.0))
	var fps := TOWER.get_animation_speed(&"default")
	if age < hazard.RING_WARNING + hazard.RING_SWEEP:
		return mini(35, 23 + floori((age - hazard.RING_WARNING) * fps))
	return maxi(0, 18 - floori((age - hazard.RING_WARNING - hazard.RING_SWEEP) * fps))


func field_frame(age: float, just_discharged: bool) -> int:
	var release: int = FIELD.get_meta("release_frame")
	var elapsed: float = maxf(0.0, age - hazard.RING_WARNING)
	var index := release if just_discharged else release + floori(elapsed * FIELD.get_animation_speed(&"default"))
	return mini(FIELD.get_frame_count(&"default") - 1, index)


func arena_limits(center: Vector2) -> PackedFloat32Array:
	var limits := PackedFloat32Array()
	for direction in directions:
		var reach := INF
		for i in range(hazard.arena.size()):
			var contact = Geometry2D.segment_intersects_segment(center, center + direction * 600.0,
				hazard.arena[i], hazard.arena[(i + 1) % hazard.arena.size()])
			if contact != null:
				reach = minf(reach, center.distance_to(contact))
		limits.append(reach)
	return limits


func draw_device(canvas: Node2D, mount: Dictionary, frame: int) -> void:
	var texture: AtlasTexture = mount.clip.get_frame_texture(&"default", frame)
	var local := canvas.to_local(mount.anchor)
	var ratio: float = mount.scale
	canvas.draw_texture_rect_region(texture.atlas, Rect2(local - mount.pivot * ratio,
		texture.region.size * ratio), texture.region, Color.WHITE)


func sample_interior(marker: Marker2D, radius: float, ray: PhysicsRayQueryParameters2D,
		space: PhysicsDirectSpaceState2D) -> PackedFloat32Array:
	var center := marker.global_position
	var limits: PackedFloat32Array = foundations[marker].edge_limits
	var lengths := PackedFloat32Array()
	ray.from = center
	for i in directions.size():
		var length := minf(radius * INTERIOR, limits[i])
		ray.to = center + directions[i] * length
		var hit := space.intersect_ray(ray)
		lengths.append(length if hit.is_empty() else center.distance_to(hit.position))
	return lengths


func draw_interior(canvas: Node2D, ring: Dictionary) -> void:
	var lengths: PackedFloat32Array = ring.field_lengths
	if lengths.size() != SECTORS:
		return
	var index: int = ring.field_frame
	var texture: AtlasTexture = FIELD.get_frame_texture(&"default", index)
	var projection: Vector2 = FIELD.get_meta("projection")
	var radii: PackedFloat32Array = FIELD.get_meta("source_radii")
	var ratio: float = radii[index] / maxf(1.0, ring.radius)
	var pivot: Vector2 = FIELD.get_meta("pivot") + texture.region.position
	var atlas_size := texture.atlas.get_size()
	var center: Vector2 = canvas.to_local(ring.marker.global_position)
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in SECTORS:
		# Be conservative across the edge of a blocked spoke as well as on the ray itself.
		var distance := minf(lengths[i], minf(lengths[posmod(i - 1, SECTORS)], lengths[(i + 1) % SECTORS]))
		var offset := directions[i] * maxf(0.05, distance - 0.35)
		points.append(center + offset)
		var pixel := Vector2(offset.x + offset.y * projection.x, offset.y * projection.y) * ratio
		uv.append((pivot + pixel) / atlas_size)
	canvas.draw_polygon(points, PackedColorArray([Color(0.87, 0.97, 1.0, 0.77)]), uv, texture.atlas)


func sample_shell(orb, elapsed: float, ray: PhysicsRayQueryParameters2D, space: PhysicsDirectSpaceState2D) -> Dictionary:
	var travel: float = hazard.ORB_RANGE - orb.travel_left
	if travel < 0.5:
		return {}
	var frame := int(elapsed * SHELL.get_animation_speed(&"default")) % SHELL.get_frame_count(&"default")
	var texture: AtlasTexture = SHELL.get_frame_texture(&"default", frame)
	var pivot: Vector2 = SHELL.get_meta("pivot")
	var rect := Rect2(-pivot, texture.region.size)
	var start := maxf(rect.position.x, -travel / CLIP_SHELL_SIZE)
	var points := PackedVector2Array([Vector2(start, rect.position.y), Vector2(rect.end.x, rect.position.y),
		Vector2(rect.end.x, rect.end.y), Vector2(start, rect.end.y)])
	ray.from = orb.position
	ray.to = orb.position + orb.direction * rect.end.x * CLIP_SHELL_SIZE
	var wall := space.intersect_ray(ray)
	if not wall.is_empty():
		var normal: Vector2 = wall.normal
		var side: Vector2 = orb.direction.orthogonal()
		var plane := Vector2(normal.dot(orb.direction), normal.dot(side)) * CLIP_SHELL_SIZE
		points = clip_polygon(points, plane, normal.dot(Vector2(orb.position) - Vector2(wall.position)))
	if points.size() < 3:
		return {}
	var uv := PackedVector2Array()
	var atlas_size := texture.atlas.get_size()
	for point in points:
		uv.append((texture.region.position + pivot + point.clamp(rect.position + Vector2.ONE * 0.25,
			rect.end - Vector2.ONE * 0.25)) / atlas_size)
	return {"at": orb.position, "angle": orb.direction.angle(), "texture": texture.atlas, "points": points, "uv": uv}


func clip_polygon(points: PackedVector2Array, normal: Vector2, offset: float) -> PackedVector2Array:
	var kept := PackedVector2Array()
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var da := normal.dot(a) + offset
		var db := normal.dot(b) + offset
		if da >= 0.0:
			kept.append(a)
		if (da >= 0.0) != (db >= 0.0):
			kept.append(a.lerp(b, da / (da - db)))
	return kept
