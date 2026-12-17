extends RefCounted
## Test inputs go through the viewport. Do not write masks, phase or progress.
const LESSON := [4, 8, 9, 10, 7, 15]


static func key(tree: SceneTree, code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		tree.root.push_input(event, true)


static func click_cell(tree: SceneTree, panel, index: int, reverse := false) -> void:
	var position: Vector2 = panel.cell_screen_position(index)
	var move := InputEventMouseMotion.new()
	move.position = position
	tree.root.push_input(move, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.button_index = MOUSE_BUTTON_RIGHT if reverse else MOUSE_BUTTON_LEFT
		event.pressed = down
		tree.root.push_input(event, true)


static func wait_until(tree: SceneTree, predicate: Callable, ticks := 300) -> bool:
	for i in ticks:
		if predicate.call():
			return true
		await tree.physics_frame
	return predicate.call()


static func solve_station(tree: SceneTree, panel) -> bool:
	for index in LESSON:
		if not await wait_until(tree, func(): return panel.visible and panel.phase == &"idle", 130):
			return false
		click_cell(tree, panel, index)
		await tree.physics_frame
	return await wait_until(tree, func(): return not panel.visible and panel.complete, 530)


static func solve_cores(tree: SceneTree, panel) -> bool:
	for n in 3:
		if not await wait_until(tree, func(): return panel.visible and panel.can_sync() and panel.stage == n, 360):
			return false
		key(tree, KEY_SPACE if n == 1 else KEY_E)
		await tree.physics_frame
	return await wait_until(tree, func(): return not panel.visible and panel.complete, 270)


static func close_breaker(tree: SceneTree, panel) -> bool:
	if not panel.is_open():
		return false
	for i in 600:
		var index: int = panel.current_reel()
		if index >= 0 and panel.is_lockable(index):
			key(tree, KEY_SPACE)
		await tree.physics_frame
		if not panel.is_open():
			return true
	return false
