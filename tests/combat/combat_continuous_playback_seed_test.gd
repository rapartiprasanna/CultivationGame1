extends SceneTree

## Headless seed for CombatContinuousPlayback interpolator (§4.9 step 5).
## Logic-only: exercises static helpers + engine sample/event streams (no wall-clock wait).
## Run: godot --headless -s res://tests/combat/combat_continuous_playback_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_midpoint_lerp_equals_average())
	failures.append_array(_test_interpolate_at_time_midpoint())
	failures.append_array(_test_event_ordering_after_sample())
	failures.append_array(_test_engine_stream_tick_boundary_order())
	failures.append_array(_test_playback_determinism_matches_engine())
	if failures.is_empty():
		print("combat_continuous_playback_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("combat_continuous_playback_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_midpoint_lerp_equals_average() -> PackedStringArray:
	var failures: PackedStringArray = []
	var a := {"player": Vector2(0, 0), "enemy": Vector2(2, 0)}
	var b := {"player": Vector2(2, 0), "enemy": Vector2(2, 2)}
	var mid := CombatContinuousPlayback.lerp_position_dicts(a, b, 0.5)
	var expected_player := Vector2(1, 0)
	var expected_enemy := Vector2(2, 1)
	if mid["player"].distance_to(expected_player) > 0.0001:
		failures.append(
			"midpoint lerp player should be %s, got %s" % [str(expected_player), str(mid["player"])]
		)
	if mid["enemy"].distance_to(expected_enemy) > 0.0001:
		failures.append(
			"midpoint lerp enemy should be %s, got %s" % [str(expected_enemy), str(mid["enemy"])]
		)
	return failures


func _test_interpolate_at_time_midpoint() -> PackedStringArray:
	var failures: PackedStringArray = []
	var s0 := CombatContinuousSimEngine.Sample.new()
	s0.tick_index = 0
	s0.time_seconds = 0.0
	s0.positions = {"player": Vector2(0, 0)}

	var s1 := CombatContinuousSimEngine.Sample.new()
	s1.tick_index = 1
	s1.time_seconds = 1.0
	s1.positions = {"player": Vector2(4, 0)}

	var samples: Array = [s0, s1]
	var mid := CombatContinuousPlayback.interpolate_positions_at_time(samples, 0.5)
	var expected := Vector2(2, 0)
	if not mid.has("player") or mid["player"].distance_to(expected) > 0.0001:
		failures.append(
			"interpolate_positions_at_time midpoint should be %s, got %s"
			% [str(expected), str(mid.get("player", Vector2.INF))]
		)

	var at_start := CombatContinuousPlayback.interpolate_positions_at_time(samples, 0.0)
	if at_start["player"].distance_to(Vector2(0, 0)) > 0.0001:
		failures.append("t=0 should snap to first sample")

	var at_end := CombatContinuousPlayback.interpolate_positions_at_time(samples, 1.0)
	if at_end["player"].distance_to(Vector2(4, 0)) > 0.0001:
		failures.append("t=end should snap to last sample")
	return failures


func _test_event_ordering_after_sample() -> PackedStringArray:
	var failures: PackedStringArray = []
	var s0 := CombatContinuousSimEngine.Sample.new()
	s0.tick_index = 0
	s0.time_seconds = 0.0
	s0.positions = {"a": Vector2(0, 0)}

	var s1 := CombatContinuousSimEngine.Sample.new()
	s1.tick_index = 1
	s1.time_seconds = 0.05
	s1.positions = {"a": Vector2(1, 0)}

	var hit := CombatContinuousSimEngine.CombatEvent.new()
	hit.tick_index = 1
	hit.kind = "hit"
	hit.attacker_id = "a"
	hit.defender_id = "b"
	hit.damage = 3

	var miss := CombatContinuousSimEngine.CombatEvent.new()
	miss.tick_index = 1
	miss.kind = "miss"
	miss.attacker_id = "a"

	var samples: Array = [s0, s1]
	var events: Array = [hit, miss]
	var actions := CombatContinuousPlayback.tick_boundary_actions(samples, events, 1)

	if actions.is_empty():
		failures.append("tick 1 boundary should include sample + events")
		return failures

	if actions[0].get("type", "") != "sample":
		failures.append("first tick-boundary action must be sample (positions before events)")
	if actions.size() < 3:
		failures.append("expected sample + 2 events, got %d actions" % actions.size())
		return failures
	if actions[1].get("type", "") != "event" or actions[1]["event"].kind != "hit":
		failures.append("second action should be hit event")
	if actions[2].get("type", "") != "event" or actions[2]["event"].kind != "miss":
		failures.append("third action should be miss event")

	## Simulate apply order: positions from sample, then event payloads.
	var applied_pos: Vector2 = Vector2.INF
	var event_kinds: PackedStringArray = []
	for action in actions:
		if action["type"] == "sample":
			applied_pos = action["sample"].positions["a"]
		elif action["type"] == "event":
			if applied_pos == Vector2.INF:
				failures.append("event fired before sample positions applied")
			event_kinds.append(action["event"].kind)
	if applied_pos.distance_to(Vector2(1, 0)) > 0.0001:
		failures.append("sample positions should be applied at tick 1")
	if event_kinds != PackedStringArray(["hit", "miss"]):
		failures.append("events should retain engine order after sample")
	return failures


func _test_engine_stream_tick_boundary_order() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(1, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	_queue_punch(attacker, "defender")

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	var hit_ticks: Array[int] = []
	for event in engine.combat_events:
		if event.kind == "hit" or event.kind == "miss":
			hit_ticks.append(event.tick_index)

	if hit_ticks.is_empty():
		failures.append("expected at least one hit/miss in adjacent punch scenario")
		return failures

	for tick in hit_ticks:
		var actions := CombatContinuousPlayback.tick_boundary_actions(
			engine.samples,
			engine.combat_events,
			tick
		)
		if actions.is_empty() or actions[0].get("type", "") != "sample":
			failures.append("tick %d: sample must precede combat events" % tick)
			continue
		var saw_event := false
		for action in actions:
			if action["type"] == "event":
				saw_event = true
				break
		if not saw_event:
			failures.append("tick %d: expected combat event after sample" % tick)
	return failures


func _test_playback_determinism_matches_engine() -> PackedStringArray:
	var failures: PackedStringArray = []
	var a := _run_walk_once()
	var b := _run_walk_once()

	if a.samples.size() != b.samples.size():
		failures.append("playback determinism: sample counts differ")
		return failures

	for i in a.samples.size():
		var sa: CombatContinuousSimEngine.Sample = a.samples[i]
		var next_index := mini(i + 1, a.samples.size() - 1)
		var next_sample: CombatContinuousSimEngine.Sample = a.samples[next_index]
		var mid_t: float = sa.time_seconds
		if i < a.samples.size() - 1:
			mid_t = (sa.time_seconds + next_sample.time_seconds) * 0.5
		var pa: Dictionary = CombatContinuousPlayback.interpolate_positions_at_time(a.samples, mid_t)
		var pb: Dictionary = CombatContinuousPlayback.interpolate_positions_at_time(b.samples, mid_t)
		if pa["player"].distance_to(pb["player"]) > 0.0001:
			failures.append(
				"playback determinism: interpolated player differs at sample[%d] mid"
				% i
			)
			return failures
	return failures


func _run_walk_once() -> CombatContinuousSimEngine:
	var player := _combatant("player", Vector2i(0, 0))
	player.swiftness = 10
	_queue_walk_to_tile(player, Vector2i(2, 0), 2)
	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [player]
	engine.simulate(combatants)
	return engine


func _combatant(id: String, tile: Vector2i, is_player: bool = true) -> CombatantState:
	var combatant := CombatantState.new()
	combatant.combatant_id = id
	combatant.display_name = id
	combatant.is_player = is_player
	combatant.grid_position = tile
	combatant.max_health = 40
	combatant.current_health = 40
	combatant.swiftness = 10
	return combatant


func _queue_walk_to_tile(combatant: CombatantState, target: Vector2i, budget: int) -> void:
	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_intent = CombatEnums.MovementIntent.GO_TO_TILE
	queued.movement_point_budget = budget
	queued.target_grid_position = target
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _queue_punch(attacker: CombatantState, target_id: String) -> void:
	var punch := ActionLibrary.create_punch()
	var queued := QueuedCombatAction.new()
	queued.action = punch
	queued.target_combatant_id = target_id
	attacker.queued_actions.append(queued)
	attacker.allocated_points += queued.get_point_cost()
