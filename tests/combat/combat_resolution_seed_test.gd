extends SceneTree

## Headless regression seed for core resolution behaviors.
## Run: godot --headless -s res://tests/combat/combat_resolution_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_block_chain_merge())
	failures.append_array(_test_walk_collision_path())
	if failures.is_empty():
		print("combat_resolution_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("combat_resolution_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_block_chain_merge() -> PackedStringArray:
	var failures: PackedStringArray = []
	var combatant := CombatantState.new()
	combatant.combatant_id = "p"
	combatant.max_points = 4
	combatant.grid_position = Vector2i(1, 1)
	var block := ActionLibrary.create_block()
	for _i in 3:
		var queued := QueuedCombatAction.new()
		queued.action = block
		combatant.queued_actions.append(queued)
		combatant.allocated_points += queued.get_point_cost()

	var timeline := CombatTimeline.new()
	timeline.build_for_combatant(combatant, 4.0)
	timeline.sort_events()
	## Chained blocks should collapse into a single continuous block window.
	var block_events := 0
	for event in timeline.events:
		if event.event_type == CombatEnums.TimelineEventType.DURATION_START:
			block_events += 1
	if block_events != 1:
		failures.append(
			"block-chain merge expected 1 DURATION_START, got %d" % block_events
		)
	return failures


func _test_walk_collision_path() -> PackedStringArray:
	var failures: PackedStringArray = []
	var path := GridUtils.get_manhattan_path(Vector2i(0, 0), Vector2i(2, 1))
	if path.is_empty():
		failures.append("walk path empty for (0,0)->(2,1)")
		return failures
	if path.back() != Vector2i(2, 1):
		failures.append("walk path should end at destination")
	return failures
