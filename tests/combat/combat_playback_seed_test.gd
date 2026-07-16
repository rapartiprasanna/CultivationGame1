extends SceneTree

## Headless smoke test for C5 playback-step recording.
## Run: godot --headless -s res://tests/combat/combat_playback_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_walk_records_move_steps())
	failures.append_array(_test_block_records_flash())
	if failures.is_empty():
		print("combat_playback_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("combat_playback_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_walk_records_move_steps() -> PackedStringArray:
	var failures: PackedStringArray = []
	var player := CombatantState.new()
	player.combatant_id = "player"
	player.display_name = "Player"
	player.is_player = true
	player.swiftness = 4
	player.grid_position = Vector2i(0, 0)
	player.max_health = 20
	player.current_health = 20

	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_path = [Vector2i(1, 0), Vector2i(2, 0)]
	player.queued_actions.append(queued)
	player.allocated_points += queued.get_point_cost()

	var timeline := CombatTimeline.new()
	timeline.build_for_combatant(player, 3.0)
	timeline.sort_events()

	var engine := CombatResolutionEngine.new()
	var combatants: Array[CombatantState] = [player]
	engine.resolve(combatants, timeline, Vector2i(8, 8), {walk.id: walk})

	var move_count := 0
	for step in engine.playback_steps:
		if step.kind == CombatEnums.PlaybackStepKind.MOVE:
			move_count += 1
	if move_count < 2:
		failures.append("expected ≥2 MOVE playback steps for 2-tile Walk, got %d" % move_count)
	if player.grid_position != Vector2i(2, 0):
		failures.append("player should end at (2,0) after Walk")
	return failures


func _test_block_records_flash() -> PackedStringArray:
	var failures: PackedStringArray = []
	var player := CombatantState.new()
	player.combatant_id = "player"
	player.display_name = "Player"
	player.is_player = true
	player.swiftness = 3
	player.grid_position = Vector2i(1, 1)
	player.max_health = 20
	player.current_health = 20

	var block := ActionLibrary.create_block()
	var queued := QueuedCombatAction.new()
	queued.action = block
	player.queued_actions.append(queued)
	player.allocated_points += queued.get_point_cost()

	var timeline := CombatTimeline.new()
	timeline.build_for_combatant(player, 3.0)
	timeline.sort_events()

	var engine := CombatResolutionEngine.new()
	var combatants: Array[CombatantState] = [player]
	engine.resolve(combatants, timeline, Vector2i(8, 8), {block.id: block})

	var flash_count := 0
	for step in engine.playback_steps:
		if step.kind == CombatEnums.PlaybackStepKind.BLOCK_FLASH:
			flash_count += 1
	if flash_count < 1:
		failures.append("expected ≥1 BLOCK_FLASH playback step, got %d" % flash_count)
	return failures
