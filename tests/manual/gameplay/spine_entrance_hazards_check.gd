extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func(): quit(1))
	var room = load("res://scenes/gameplay/spine_level.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	for frame in range(600):
		if room.is_entry_ready(): break
		await process_frame
	assert(room.is_entry_ready())
	var hazard = room.entrance_hazards
	var player = hazard.actor
	assert(hazard.emitters.size() == 8 and hazard.electrodes.size() == 7)
	var defense = room.defense
	var art = defense.visuals
	art.sync()
	assert(art.use_bright_art and art.guns.size() == 8 and art.rings.size() == 7)
	for index in range(defense.emitters.size()):
		var mount: Marker2D = defense.emitters[index]
		assert(art.guns[index].from.distance_to(defense.muzzle_at(mount)) < 0.01)
		assert(not room.map.has_node("SpineArt/EntranceFittings/" + String(mount.name)))
		var planted: Dictionary = art.guns[index].mount
		var facing: Vector2 = planted.clip.get_meta("axis")
		assert(planted.clip.get_frame_count(&"default") == 36 and facing.dot(Vector2.from_angle(mount.global_rotation)) > 0.999)
		assert((planted.anchor + (planted.muzzles[24] - planted.pivot) * planted.scale).distance_to(defense.muzzle_at(mount)) < 0.01)
	for ring in art.rings:
		var old_base := "SpineArt/EntranceFittings/" + String(ring.marker.name)
		assert(not room.map.get_node(old_base).visible)
		var fit: Dictionary = art.bright.foundations[ring.marker]
		var lead: Line2D = room.map.get_node(old_base + "DeckLead").get_child(0)
		assert(lead.to_global(lead.points[-1]).distance_to(fit.port) < 0.01 and fit.anchor == ring.marker.global_position)
	assert(art.bright.foundations[defense.electrodes[2]].scale > art.bright.foundations[defense.electrodes[0]].scale)
	assert(art.muzzle_flash.frames.get_frame_count(&"default") == 19)
	assert(art.impact.frames.get_frame_count(&"default") == 25)
	paused = true
	var time: float = hazard.elapsed
	await create_timer(0.05,true).timeout
	assert(hazard.elapsed == time)
	paused = false
	room.process_mode = Node.PROCESS_MODE_DISABLED
	var emitters = hazard.emitters.duplicate()
	var electrodes = hazard.electrodes.duplicate()
	var emitter: Marker2D = emitters[0]
	var forward := Vector2.from_angle(emitter.global_rotation)
	hazard.emitters.assign([emitter])
	hazard.electrodes.clear()
	player.global_position = emitter.global_position+forward*96.0
	hazard.reset_motion()
	for frame in range(300):
		hazard._physics_process(1.0/60.0)
		if player.health < player.max_health: break
	assert(player.health == player.max_health-1,"Laser orb must deal real damage")
	hazard.actor_hit.emit("激光球")
	assert(player.health == player.max_health-1,"Same-frame hits respect player immunity")

	# A solid obstacle between muzzle and player stops the projectile.
	var wall := StaticBody2D.new()
	wall.process_mode = Node.PROCESS_MODE_ALWAYS
	wall.collision_layer = 1
	wall.position = emitter.global_position+forward*65.0
	wall.rotation = forward.angle()
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(6,80)
	collision.shape = shape
	wall.add_child(collision)
	room.add_child(wall)
	player.health = player.max_health
	player.invulnerability_remaining = 0.0
	await physics_frame
	await process_frame
	hazard.reset_motion()
	for frame in range(300): hazard._physics_process(1.0/60.0)
	assert(player.health == player.max_health,"Wall must block laser orbs")
	player.global_position = room.anchor("DefenseSafePocket")
	defense.reset_motion()
	defense.elapsed = defense.ORB_PERIOD - 0.06 * defense.cycle_speed
	art.sync()
	var cue: Dictionary = art.guns[0]
	var near_face := wall.global_position - forward * 3.0
	assert(cue.from.distance_to(defense.muzzle_at(emitter)) < 0.01)
	assert(cue.to.distance_to(near_face) < 0.01, "Warning and actual wall use the same line")
	defense.elapsed = defense.ORB_PERIOD - 0.004 * defense.cycle_speed
	defense._physics_process(0.014)
	var muzzle: Vector2 = defense.muzzle_at(emitter)
	assert(defense.orbs.size() == 1)
	assert(defense.orbs[0].position.distance_to(muzzle + forward * defense.ORB_SPEED * 0.01) < 0.01,
		"The new round must travel only for the fraction of the tick after release")
	assert(art.guns[0].flash > 0.0 and not art.guns[0].warning and art.guns[0].frame == 24)
	var flashes: Array[Node] = art.get_children().filter(func(sprite): return sprite.sprite_frames == art.muzzle_flash.frames)
	assert(flashes.size() == 1 and flashes[0].global_position.distance_to(muzzle) < 0.01)
	assert(flashes[0].get_child(0) is AudioStreamPlayer2D and flashes[0].get_child(0).playing)
	var saved: Dictionary = defense.capture_journey_state()
	defense.restore_journey_state(saved)
	assert(art.get_children().all(func(effect): return not effect.visible), "Reading an in-flight save must not replay a flash")
	assert(defense.orbs.size() == 1 and art.shells.size() == 1)
	defense._physics_process(0.06)
	assert(art.guns[0].frame >= 25 and art.guns[0].pose_muzzle.distance_to(muzzle) > 0.5)
	for shell in art.shells:
		for local in shell.points:
			var point: Vector2 = shell.at + (local * art.bright.CLIP_SHELL_SIZE).rotated(shell.angle)
			assert((point - near_face).dot(forward) < 0.05, "No shell pixel may cross the contact half-plane")
	defense._physics_process(0.15)
	var impacts: Array[Node] = art.get_children().filter(func(sprite): return sprite.sprite_frames == art.impact.frames)
	assert(impacts.any(func(sprite): return sprite.global_position.distance_to(near_face) < 0.01 and sprite.material != null))
	# Place a rail across the east spoke of a real floor electrode.
	var electrode_center: Vector2 = electrodes[0].global_position
	wall.global_position = electrode_center + Vector2(22, 0)
	wall.rotation = 0.0
	await physics_frame
	await process_frame
	var query := PhysicsRayQueryParameters2D.create(electrode_center, electrode_center, 1)
	var space: PhysicsDirectSpaceState2D = room.get_world_2d().direct_space_state
	var wave: PackedVector2Array = art.sample_ring(electrode_center, 45.0, query, space)
	assert(not wave[0].is_finite() and wave[64].is_finite(), "Wall hides only the obstructed side of the wave")
	var field: PackedFloat32Array = art.bright.sample_interior(electrodes[0], 45.0, query, space)
	assert(absf(field[0] - 19.0) < 0.01 and field[64] > 30.0, "Atlas interior stops at the same wall")
	defense.elapsed = (defense.RING_WARNING - 0.004) * defense.cycle_speed
	defense._physics_process(0.014)
	assert(art.rings[0].frame == 23 and art.rings[0].field_frame == 14)
	saved = defense.capture_journey_state()
	defense.restore_journey_state(saved)
	assert(art.rings[0].frame == 23 and art.rings[0].field_frame == 14)
	assert(art.get_children().all(func(effect): return not effect.visible), "Reading a live electric ring samples its phase")
	wall.queue_free()
	await physics_frame
	await process_frame

	hazard.emitters.clear()
	hazard.electrodes.assign([electrodes[0]])
	player.global_position = electrodes[0].global_position+Vector2(0.9063078,-0.4226183)*40.0
	hazard.reset_motion()
	for frame in range(120):
		hazard._physics_process(1.0/60.0)
		if player.health < player.max_health: break
	assert(player.health == player.max_health-1,"Expanding ring must deal real damage")
	player.invulnerability_remaining = 0.0
	hazard._physics_process(1.0/60.0)
	assert(player.health == player.max_health-1,"One ring cannot hit twice in the same cycle")

	hazard.emitters.assign(emitters)
	hazard.electrodes.assign(electrodes)
	player.global_position = room.map.get_node("Markers/DefenseSafePocket").global_position
	player.health = player.max_health
	hazard.reset_motion()
	for frame in range(300): hazard._physics_process(1.0/60.0)
	assert(player.health == player.max_health,"Safe pocket must remain safe")
	room.state.first_fall = true # First-fall dialogue is exercised by spine_story_check.
	player.health = 1
	player.invulnerability_remaining = 0.0
	hazard.actor_hit.emit("扩散电圈")
	assert(player.is_dead and paused)
	time = hazard.elapsed
	hazard._physics_process(1.0)
	assert(hazard.elapsed == time)
	room._retry()
	assert(not player.is_dead and player.health == player.max_health and not paused)
	assert(room.state.checkpoint == room.FLOW.SPAWN_CHECKPOINT
		and player.global_position.is_equal_approx(room.anchor("PlayerSpawn")))
	assert(hazard.elapsed == 0.0 and hazard.orbs.is_empty())
	assert(defense.elapsed == 0.0 and defense.orbs.is_empty())
	assert(art.get_children().all(func(effect): return not effect.visible))
	for cycle in hazard.ring_hit_cycle: assert(cycle == -1)
	room.queue_free()
	await process_frame
	print("Entrance hazards: 8 emitters/7 electrodes, orb/ring damage, immunity, walls, safe pocket, pause, death/retry: PASS")
	quit()
