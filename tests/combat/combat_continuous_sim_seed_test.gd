extends SceneTree

## Headless smoke test for CombatContinuousSimEngine (§4.9 step 1 spike).
## Sample stream includes the t=0 snapshot → length is TICK_COUNT + 1.
## Run: godot --headless -s res://tests/combat/combat_continuous_sim_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_walk_reaches_target())
	failures.append_array(_test_sample_stream_shape_and_monotonic_time())
	failures.append_array(_test_determinism())
	if failures.is_empty():
		print("combat_continuous_sim_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("combat_continuous_sim_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_walk_reaches_target() -> PackedStringArray:
	var failures: PackedStringArray = []
	var player := _combatant("player", Vector2i(0, 0))
	player.swiftness = 10
	_queue_walk(player, Vector2i(2, 0), 2)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [player]
	engine.simulate(combatants)

	if not engine.final_positions.has("player"):
		failures.append("final_positions should include player")
		return failures

	var end_pos: Vector2 = engine.final_positions["player"]
	var expected := Vector2(2, 0)
	if end_pos.distance_to(expected) > 0.01:
		failures.append(
			"player should end near (2,0), got %s (dist=%.6f)"
			% [str(end_pos), end_pos.distance_to(expected)]
		)
	return failures


func _test_sample_stream_shape_and_monotonic_time() -> PackedStringArray:
	var failures: PackedStringArray = []
	var player := _combatant("player", Vector2i(0, 0))
	_queue_walk(player, Vector2i(2, 0), 2)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [player]
	engine.simulate(combatants)

	var expected_count := CombatContinuousSimEngine.TICK_COUNT + 1
	if engine.samples.size() != expected_count:
		failures.append(
			"sample count should be TICK_COUNT+1 (%d), got %d"
			% [expected_count, engine.samples.size()]
		)

	var prev_time := -1.0
	for i in engine.samples.size():
		var sample = engine.samples[i]
		if sample.tick_index != i:
			failures.append("sample[%d].tick_index should be %d, got %d" % [i, i, sample.tick_index])
		if sample.time_seconds < prev_time - 0.000001:
			failures.append(
				"sample timestamps must be monotonic; sample[%d]=%.6f after %.6f"
				% [i, sample.time_seconds, prev_time]
			)
		prev_time = sample.time_seconds
		if not sample.positions.has("player"):
			failures.append("sample[%d] missing player position" % i)

	if engine.samples.size() >= 2:
		var first = engine.samples[0]
		var last = engine.samples[engine.samples.size() - 1]
		if not is_equal_approx(first.time_seconds, 0.0):
			failures.append("first sample time should be 0, got %.6f" % first.time_seconds)
		var expected_end := CombatContinuousSimEngine.TURN_DURATION
		if absf(last.time_seconds - expected_end) > 0.0001:
			failures.append(
				"last sample time should be turn_duration (%.3f), got %.6f"
				% [expected_end, last.time_seconds]
			)
	return failures


func _test_determinism() -> PackedStringArray:
	var failures: PackedStringArray = []
	var a := _run_walk_once()
	var b := _run_walk_once()

	if a.samples.size() != b.samples.size():
		failures.append(
			"determinism: sample counts differ (%d vs %d)" % [a.samples.size(), b.samples.size()]
		)
		return failures

	for i in a.samples.size():
		var sa = a.samples[i]
		var sb = b.samples[i]
		if sa.tick_index != sb.tick_index or not is_equal_approx(sa.time_seconds, sb.time_seconds):
			failures.append("determinism: sample[%d] header mismatch" % i)
			continue
		var pa: Vector2 = sa.positions["player"]
		var pb: Vector2 = sb.positions["player"]
		if pa != pb:
			failures.append(
				"determinism: sample[%d] positions differ %s vs %s" % [i, str(pa), str(pb)]
			)
			break

	var fa: Vector2 = a.final_positions["player"]
	var fb: Vector2 = b.final_positions["player"]
	if fa != fb:
		failures.append("determinism: final_positions differ %s vs %s" % [str(fa), str(fb)])
	return failures


func _run_walk_once() -> CombatContinuousSimEngine:
	var player := _combatant("player", Vector2i(0, 0))
	player.swiftness = 10
	_queue_walk(player, Vector2i(2, 0), 2)
	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [player]
	engine.simulate(combatants)
	return engine


func _queue_walk(combatant: CombatantState, target: Vector2i, budget: int) -> void:
	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_intent = CombatEnums.MovementIntent.GO_TO_TILE
	queued.movement_point_budget = budget
	queued.target_grid_position = target
	queued.movement_path = [Vector2i(1, 0), Vector2i(2, 0)]
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _combatant(id: String, tile: Vector2i) -> CombatantState:
	var combatant := CombatantState.new()
	combatant.combatant_id = id
	combatant.display_name = id.capitalize()
	combatant.is_player = true
	combatant.grid_position = tile
	combatant.max_health = 50
	combatant.current_health = 50
	combatant.swiftness = 10
	combatant.might = 15
	combatant.physique = 12
	combatant.spirit = 20
	combatant.warding = 10
	return combatant
