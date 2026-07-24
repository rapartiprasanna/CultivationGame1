extends SceneTree

## Headless smoke test for CombatContinuousSimEngine (§4.9 steps 1–4 spike).
## Sample stream includes the t=0 snapshot → length is TICK_COUNT + 1.
## HP / floating mutate on CombatantState during simulate — use dedicated instances.
## Floating expires at end of simulate (like TurnManager._finalize_turn); assert grants
## via combat_events (`float_grant` / `float_spend` / `float_expire`).
## Run: godot --headless -s res://tests/combat/combat_continuous_sim_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_walk_reaches_target())
	failures.append_array(_test_sample_stream_shape_and_monotonic_time())
	failures.append_array(_test_approach_stops_in_punch_range())
	failures.append_array(_test_retreat_increases_distance())
	failures.append_array(_test_separation_prevents_overlap())
	failures.append_array(_test_determinism())
	failures.append_array(_test_punch_in_range_deals_damage())
	failures.append_array(_test_punch_out_of_range_misses())
	failures.append_array(_test_block_reduces_damage())
	failures.append_array(_test_interrupt_cancels_windup_punch())
	failures.append_array(_test_determinism_with_damage())
	failures.append_array(_test_aggressive_oor_substitutes_chase())
	failures.append_array(_test_defensive_oor_substitutes_block())
	failures.append_array(_test_interrupt_grants_floating())
	failures.append_array(_test_early_goto_grants_floating())
	failures.append_array(_test_float_close_then_hit())
	failures.append_array(_test_floating_expires_end_of_turn())
	failures.append_array(_test_blink_teleports_to_target())
	failures.append_array(_test_blink_lands_nearest_free_when_occupied())
	failures.append_array(_test_simulate_syncs_grid_position())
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
	_queue_walk_to_tile(player, Vector2i(2, 0), 2)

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
	_queue_walk_to_tile(player, Vector2i(2, 0), 2)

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


func _test_approach_stops_in_punch_range() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _combatant("mover", Vector2i(0, 0))
	var target := _combatant("target", Vector2i(4, 0), false)
	mover.swiftness = 10
	target.swiftness = 10
	_queue_approach(mover, "target", 4)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [mover, target]
	engine.simulate(combatants)

	var end_m: Vector2 = engine.final_positions["mover"]
	var end_t: Vector2 = engine.final_positions["target"]
	var dist := end_m.distance_to(end_t)
	var punch := CombatContinuousSimEngine.PUNCH_RANGE
	if dist > punch + 0.05:
		failures.append(
			"APPROACH_TARGET should stop within ~%.2f of target, got dist=%.6f (mover=%s target=%s)"
			% [punch, dist, str(end_m), str(end_t)]
		)
	if dist < 0.5:
		failures.append(
			"APPROACH_TARGET should not collapse onto target; dist=%.6f" % dist
		)
	return failures


func _test_retreat_increases_distance() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _combatant("mover", Vector2i(2, 0))
	var threat := _combatant("threat", Vector2i(0, 0), false)
	mover.swiftness = 10
	threat.swiftness = 10
	var start_dist := Vector2(2, 0).distance_to(Vector2(0, 0))
	_queue_retreat(mover, "threat", 2)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [mover, threat]
	engine.simulate(combatants)

	var end_m: Vector2 = engine.final_positions["mover"]
	var end_t: Vector2 = engine.final_positions["threat"]
	var end_dist := end_m.distance_to(end_t)
	if end_dist <= start_dist + 0.05:
		failures.append(
			"RETREAT_FROM_TARGET should increase distance (start=%.3f end=%.3f mover=%s)"
			% [start_dist, end_dist, str(end_m)]
		)
	return failures


func _test_separation_prevents_overlap() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Head-on movers: ids sort alpha < beta so iteration order is fixed.
	var alpha := _combatant("alpha", Vector2i(0, 0))
	var beta := _combatant("beta", Vector2i(4, 0))
	alpha.swiftness = 10
	beta.swiftness = 10
	_queue_walk_to_tile(alpha, Vector2i(4, 0), 4)
	_queue_walk_to_tile(beta, Vector2i(0, 0), 4)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [beta, alpha] ## intentional reverse insert order
	engine.simulate(combatants)

	var min_sep := CombatContinuousSimEngine.MIN_SEPARATION
	for i in engine.samples.size():
		var sample = engine.samples[i]
		var pa: Vector2 = sample.positions["alpha"]
		var pb: Vector2 = sample.positions["beta"]
		var dist := pa.distance_to(pb)
		if dist + 0.001 < min_sep:
			failures.append(
				"separation: sample[%d] overlap dist=%.6f < %.2f (%s vs %s)"
				% [i, dist, min_sep, str(pa), str(pb)]
			)
			break

	var end_a: Vector2 = engine.final_positions["alpha"]
	var end_b: Vector2 = engine.final_positions["beta"]
	if end_a.distance_to(end_b) + 0.001 < min_sep:
		failures.append(
			"separation: final overlap dist=%.6f" % end_a.distance_to(end_b)
		)

	## Determinism under reversed combatant insert order (fresh combatants — simulate
	## syncs grid_position onto state, so reused objects would start from rounded ends).
	var alpha2 := _combatant("alpha", Vector2i(0, 0))
	var beta2 := _combatant("beta", Vector2i(4, 0))
	alpha2.swiftness = 10
	beta2.swiftness = 10
	_queue_walk_to_tile(alpha2, Vector2i(4, 0), 4)
	_queue_walk_to_tile(beta2, Vector2i(0, 0), 4)
	var engine2 := CombatContinuousSimEngine.new()
	var combatants2: Array[CombatantState] = [alpha2, beta2]
	engine2.simulate(combatants2)
	for i in engine.samples.size():
		var sa = engine.samples[i]
		var sb = engine2.samples[i]
		if sa.positions["alpha"] != sb.positions["alpha"] or sa.positions["beta"] != sb.positions["beta"]:
			failures.append(
				"separation determinism: sample[%d] differs under insert-order swap" % i
			)
			break
	return failures


func _test_determinism() -> PackedStringArray:
	var failures: PackedStringArray = []
	var a := _run_mixed_scenario_once()
	var b := _run_mixed_scenario_once()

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
		for id in ["alpha", "beta", "threat"]:
			var pa: Vector2 = sa.positions[id]
			var pb: Vector2 = sb.positions[id]
			if pa != pb:
				failures.append(
					"determinism: sample[%d] %s positions differ %s vs %s"
					% [i, id, str(pa), str(pb)]
				)
				return failures

	for id in ["alpha", "beta", "threat"]:
		var fa: Vector2 = a.final_positions[id]
		var fb: Vector2 = b.final_positions[id]
		if fa != fb:
			failures.append("determinism: final %s differ %s vs %s" % [id, str(fa), str(fb)])
	return failures


func _test_punch_in_range_deals_damage() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(1, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	var hp_before := defender.current_health
	_queue_punch(attacker, "defender")

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	if defender.current_health >= hp_before:
		failures.append(
			"punch in range should deal damage (hp %d → %d)"
			% [hp_before, defender.current_health]
		)
	var hit := _find_event(engine.combat_events, "hit", "attacker", "defender")
	if hit == null:
		failures.append("punch in range should emit a hit combat_event")
	elif hit.damage <= 0:
		failures.append("hit event damage should be > 0, got %d" % hit.damage)
	return failures


func _test_punch_out_of_range_misses() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(3, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	var hp_before := defender.current_health
	_queue_punch(attacker, "defender")

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	if defender.current_health != hp_before:
		failures.append(
			"punch out of range should not change HP (was %d, now %d)"
			% [hp_before, defender.current_health]
		)
	var miss := _find_event(engine.combat_events, "miss", "attacker", "defender")
	if miss == null:
		failures.append("punch out of range should emit a miss combat_event")
	var hit := _find_event(engine.combat_events, "hit", "attacker", "defender")
	if hit != null:
		failures.append("punch out of range should not emit a hit")
	return failures


func _test_block_reduces_damage() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Same ids → same RNG seed; 4 merged blocks cover punch fire at windup=3.
	var unblocked_dmg := _punch_damage_once(false)
	var blocked_dmg := _punch_damage_once(true)
	if unblocked_dmg <= 0:
		failures.append("unblocked punch should deal >0 damage, got %d" % unblocked_dmg)
	if blocked_dmg <= 0:
		failures.append("blocked punch should still deal ≥1 (floor), got %d" % blocked_dmg)
	if blocked_dmg >= unblocked_dmg:
		failures.append(
			"active block should reduce damage (blocked=%d unblocked=%d)"
			% [blocked_dmg, unblocked_dmg]
		)
	return failures


func _punch_damage_once(with_block: bool) -> int:
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(1, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	var hp_before := defender.current_health
	_queue_punch(attacker, "defender")
	if with_block:
		## 4× Block (1 pt each) merges to duration 4 — open through punch fire at t=3 pts.
		for _i in 4:
			_queue_block(defender)
	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)
	return hp_before - defender.current_health


func _test_interrupt_cancels_windup_punch() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Faster attacker lands first while defender is still winding up.
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(1, 0), false)
	attacker.swiftness = 20
	defender.swiftness = 10
	## Default punch interrupt_value=0 cannot interrupt; bump for this scenario.
	_queue_punch(attacker, "defender", 2)
	_queue_punch(defender, "attacker")

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	var interrupt := _find_event(engine.combat_events, "interrupt", "attacker", "defender")
	if interrupt == null:
		failures.append("expected windup interrupt event from attacker → defender")
	elif interrupt.interrupt_phase != "windup":
		failures.append(
			"interrupt phase should be windup, got '%s'" % interrupt.interrupt_phase
		)

	## Defender's cancelled punch must not land a hit.
	var defender_hit := _find_event(engine.combat_events, "hit", "defender", "attacker")
	if defender_hit != null:
		failures.append("interrupted windup punch should not fire a hit")

	var attacker_hit := _find_event(engine.combat_events, "hit", "attacker", "defender")
	if attacker_hit == null:
		failures.append("attacker punch should still hit")
	elif not attacker_hit.interrupted:
		failures.append("attacker hit event should mark interrupted=true")

	if defender.floating_points != 0:
		failures.append(
			"floating should expire by end of simulate, got %d" % defender.floating_points
		)
	return failures


func _test_determinism_with_damage() -> PackedStringArray:
	var failures: PackedStringArray = []
	var a := _run_damage_scenario_once()
	var b := _run_damage_scenario_once()

	if a["events"].size() != b["events"].size():
		failures.append(
			"damage determinism: event counts differ (%d vs %d)"
			% [a["events"].size(), b["events"].size()]
		)
		return failures

	for i in a["events"].size():
		var ea = a["events"][i]
		var eb = b["events"][i]
		if (
			ea.kind != eb.kind
			or ea.tick_index != eb.tick_index
			or ea.attacker_id != eb.attacker_id
			or ea.defender_id != eb.defender_id
			or ea.damage != eb.damage
			or ea.blocked != eb.blocked
			or ea.interrupted != eb.interrupted
		):
			failures.append(
				"damage determinism: event[%d] differs (%s vs %s)"
				% [i, ea.kind, eb.kind]
			)
			return failures

	if a["hp_attacker"] != b["hp_attacker"] or a["hp_defender"] != b["hp_defender"]:
		failures.append(
			"damage determinism: final HP differ (A %d/%d vs B %d/%d)"
			% [a["hp_attacker"], a["hp_defender"], b["hp_attacker"], b["hp_defender"]]
		)

	for i in a["samples"].size():
		var sa = a["samples"][i]
		var sb = b["samples"][i]
		if sa.positions["attacker"] != sb.positions["attacker"]:
			failures.append("damage determinism: sample[%d] attacker pos differs" % i)
			return failures
		if sa.positions["defender"] != sb.positions["defender"]:
			failures.append("damage determinism: sample[%d] defender pos differs" % i)
			return failures
	return failures


func _test_aggressive_oor_substitutes_chase() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(4, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	attacker.default_mode = CombatEnums.DefaultMode.AGGRESSIVE
	_queue_punch(attacker, "defender")

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	var miss := _find_event(engine.combat_events, "miss", "attacker", "defender")
	if miss == null:
		failures.append("AGGRESSIVE OOR punch should miss before chase substitute")
	var sub := _find_event(engine.combat_events, "substitute_walk", "attacker", "defender")
	if sub == null:
		failures.append("AGGRESSIVE OOR should emit substitute_walk")
	var end_pos: Vector2 = engine.final_positions["attacker"]
	if end_pos.x <= 0.5:
		failures.append(
			"AGGRESSIVE chase should advance toward defender, got %s" % str(end_pos)
		)
	if _find_event(engine.combat_events, "hit", "attacker", "defender") != null:
		failures.append("substitution chase must not auto-fire a second punch")
	return failures


func _test_defensive_oor_substitutes_block() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(4, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	attacker.default_mode = CombatEnums.DefaultMode.DEFENSIVE
	_queue_punch(attacker, "defender")

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	var miss := _find_event(engine.combat_events, "miss", "attacker", "defender")
	if miss == null:
		failures.append("DEFENSIVE OOR punch should miss")
	var sub := _find_event(
		engine.combat_events,
		"substitute_block",
		"attacker",
		"attacker"
	)
	if sub == null:
		failures.append("DEFENSIVE OOR should emit substitute_block")
	var block_start := _find_event(
		engine.combat_events,
		"block_start",
		"attacker",
		"attacker"
	)
	if block_start == null:
		failures.append("DEFENSIVE substitute should open a block window (block_start)")
	var end_pos: Vector2 = engine.final_positions["attacker"]
	if end_pos.distance_to(Vector2(0, 0)) > 0.05:
		failures.append(
			"DEFENSIVE substitute should not chase; attacker ended at %s" % str(end_pos)
		)
	return failures


func _test_interrupt_grants_floating() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Slow walker stays in punch range until the fast punch lands mid-duration.
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(1, 0), false)
	attacker.swiftness = 20
	defender.swiftness = 3
	_queue_punch(attacker, "defender", 2)
	_queue_walk_to_tile(defender, Vector2i(5, 0), 5)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	var interrupt := _find_event(engine.combat_events, "interrupt", "attacker", "defender")
	if interrupt == null:
		failures.append("expected duration interrupt while defender walks")
	elif interrupt.interrupt_phase != "duration":
		failures.append(
			"interrupt phase should be duration, got '%s'" % interrupt.interrupt_phase
		)
	elif interrupt.float_amount <= 0 and interrupt.float_refund_stub <= 0:
		failures.append("interrupted walk should refund floating > 0 on interrupt event")

	var grant_total := _sum_float_events(engine.combat_events, "float_grant", "defender")
	if grant_total <= 0:
		failures.append(
			"interrupted walk should emit float_grant for defender (got %d)" % grant_total
		)
	if defender.floating_points != 0:
		failures.append(
			"floating expires end of simulate; defender still has %d"
			% defender.floating_points
		)
	return failures


func _test_early_goto_grants_floating() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Already at goal with leftover budget → floor leftover into floating.
	var mover := _combatant("mover", Vector2i(0, 0))
	mover.swiftness = 10
	_queue_walk_to_tile(mover, Vector2i(0, 0), 4)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [mover]
	engine.simulate(combatants)

	var grant_total := _sum_float_events(engine.combat_events, "float_grant", "mover")
	if grant_total < 3:
		failures.append(
			"early GO_TO_TILE arrival should grant ~4 leftover float (got %d)" % grant_total
		)
	if mover.floating_points != 0:
		failures.append("early-arrival floating should expire by end of simulate")
	return failures


func _test_float_close_then_hit() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Idle walk refunds floating, then OOR punch spends it to close and hit.
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(2, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	attacker.default_mode = CombatEnums.DefaultMode.DEFENSIVE
	## Budget 2 at current tile → 2 floating before punch windup.
	_queue_walk_to_tile(attacker, Vector2i(0, 0), 2)
	_queue_punch(attacker, "defender")

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)

	var spend := _sum_float_events(engine.combat_events, "float_spend", "attacker")
	if spend <= 0:
		failures.append("float close should spend floating points (spend=%d)" % spend)
	var hit := _find_event(engine.combat_events, "hit", "attacker", "defender")
	if hit == null:
		failures.append("after float close, punch should hit (dist start was 2.0 > 1.5)")
	return failures


func _test_floating_expires_end_of_turn() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _combatant("mover", Vector2i(0, 0))
	mover.swiftness = 10
	_queue_walk_to_tile(mover, Vector2i(0, 0), 3)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [mover]
	engine.simulate(combatants)

	var granted := _sum_float_events(engine.combat_events, "float_grant", "mover")
	var expired := _sum_float_events(engine.combat_events, "float_expire", "mover")
	if granted <= 0:
		failures.append("expected float_grant before expiry")
	if expired != granted:
		failures.append(
			"float_expire should clear granted leftover (grant=%d expire=%d)"
			% [granted, expired]
		)
	if mover.floating_points != 0:
		failures.append("combatant.floating_points must be 0 after simulate")
	return failures


func _test_blink_teleports_to_target() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _combatant("mover", Vector2i(0, 0))
	mover.swiftness = 10
	_queue_blink(mover, Vector2i(3, 2))

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [mover]
	engine.simulate(combatants)

	var blink := _find_event(engine.combat_events, "blink", "mover", "")
	if blink == null:
		failures.append("blink should emit a blink combat_event")
	elif blink.to_position.distance_to(Vector2(3, 2)) > 0.01:
		failures.append(
			"blink should land at target (got %s)" % str(blink.to_position)
		)
	if engine.final_positions.get("mover", Vector2.ZERO).distance_to(Vector2(3, 2)) > 0.01:
		failures.append("final float position should match blink target")
	if mover.grid_position != Vector2i(3, 2):
		failures.append(
			"grid_position should sync to blink tile (got %s)" % str(mover.grid_position)
		)
	return failures


func _test_blink_lands_nearest_free_when_occupied() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _combatant("mover", Vector2i(0, 0))
	var blocker := _combatant("blocker", Vector2i(2, 0), false)
	mover.swiftness = 10
	blocker.swiftness = 10
	_queue_blink(mover, Vector2i(2, 0))

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [mover, blocker]
	engine.simulate(combatants)

	var blink := _find_event(engine.combat_events, "blink", "mover", "")
	if blink == null:
		failures.append("occupied blink should still emit blink event")
		return failures
	var land: Vector2 = blink.to_position
	if land.distance_to(Vector2(2, 0)) < 0.01:
		failures.append("occupied blink must not land exactly on blocker")
	if land.distance_to(Vector2(2, 0)) > 1.5:
		failures.append(
			"occupied blink should land near target (dist=%s)" % land.distance_to(Vector2(2, 0))
		)
	var blocker_pos: Vector2 = engine.final_positions.get("blocker", Vector2(2, 0))
	if land.distance_to(blocker_pos) < CombatContinuousSimEngine.MIN_SEPARATION - 0.001:
		failures.append("blink landing must respect min separation")
	return failures


func _test_simulate_syncs_grid_position() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _combatant("mover", Vector2i(0, 0))
	mover.swiftness = 10
	_queue_walk_to_tile(mover, Vector2i(2, 0), 2)

	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [mover]
	engine.simulate(combatants)

	var final_pos: Vector2 = engine.final_positions["mover"]
	var expected := Vector2i(roundi(final_pos.x), roundi(final_pos.y))
	if mover.grid_position != expected:
		failures.append(
			"grid_position should sync from float (got %s expected %s)"
			% [str(mover.grid_position), str(expected)]
		)
	if mover.world_position.distance_to(final_pos) > 0.01:
		failures.append("world_position should sync from float position")
	return failures


func _sum_float_events(events: Array, kind: String, combatant_id: String) -> int:
	var total := 0
	for event in events:
		var combat_event := event as CombatContinuousSimEngine.CombatEvent
		if combat_event == null:
			continue
		if combat_event.kind == kind and combat_event.attacker_id == combatant_id:
			total += combat_event.float_amount
	return total


func _run_damage_scenario_once() -> Dictionary:
	var attacker := _combatant("attacker", Vector2i(0, 0))
	var defender := _combatant("defender", Vector2i(1, 0), false)
	attacker.swiftness = 10
	defender.swiftness = 10
	_queue_punch(attacker, "defender")
	for _i in 2:
		_queue_block(defender)
	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [attacker, defender]
	engine.simulate(combatants)
	return {
		"events": engine.combat_events.duplicate(),
		"samples": engine.samples.duplicate(),
		"hp_attacker": attacker.current_health,
		"hp_defender": defender.current_health,
	}


func _run_mixed_scenario_once() -> CombatContinuousSimEngine:
	var alpha := _combatant("alpha", Vector2i(0, 0))
	var beta := _combatant("beta", Vector2i(3, 1))
	var threat := _combatant("threat", Vector2i(1, 0), false)
	alpha.swiftness = 10
	beta.swiftness = 10
	threat.swiftness = 10
	_queue_walk_to_tile(alpha, Vector2i(3, 0), 3)
	_queue_approach(beta, "threat", 3)
	_queue_retreat(threat, "alpha", 2)
	var engine := CombatContinuousSimEngine.new()
	var combatants: Array[CombatantState] = [alpha, beta, threat]
	engine.simulate(combatants)
	return engine


func _find_event(
	events: Array,
	kind: String,
	attacker_id: String,
	defender_id: String
) -> CombatContinuousSimEngine.CombatEvent:
	for event in events:
		var combat_event := event as CombatContinuousSimEngine.CombatEvent
		if combat_event == null:
			continue
		if (
			combat_event.kind == kind
			and combat_event.attacker_id == attacker_id
			and combat_event.defender_id == defender_id
		):
			return combat_event
	return null


func _queue_walk_to_tile(combatant: CombatantState, target: Vector2i, budget: int) -> void:
	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_intent = CombatEnums.MovementIntent.GO_TO_TILE
	queued.movement_point_budget = budget
	queued.target_grid_position = target
	queued.movement_path = []
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _queue_approach(combatant: CombatantState, target_id: String, budget: int) -> void:
	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_intent = CombatEnums.MovementIntent.APPROACH_TARGET
	queued.movement_point_budget = budget
	queued.target_combatant_id = target_id
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _queue_retreat(combatant: CombatantState, target_id: String, budget: int) -> void:
	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_intent = CombatEnums.MovementIntent.RETREAT_FROM_TARGET
	queued.movement_point_budget = budget
	queued.target_combatant_id = target_id
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _queue_blink(combatant: CombatantState, target: Vector2i) -> void:
	var blink := ActionLibrary.create_blink()
	var queued := QueuedCombatAction.new()
	queued.action = blink
	queued.target_grid_position = target
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _queue_punch(
	combatant: CombatantState,
	target_id: String,
	interrupt_value: int = -1
) -> void:
	var punch := ActionLibrary.create_punch()
	if interrupt_value >= 0:
		punch.interrupt_value = interrupt_value
	var queued := QueuedCombatAction.new()
	queued.action = punch
	queued.target_combatant_id = target_id
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _queue_block(combatant: CombatantState) -> void:
	var block := ActionLibrary.create_block()
	var queued := QueuedCombatAction.new()
	queued.action = block
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _combatant(id: String, tile: Vector2i, is_player: bool = true) -> CombatantState:
	var combatant := CombatantState.new()
	combatant.combatant_id = id
	combatant.display_name = id.capitalize()
	combatant.is_player = is_player
	combatant.grid_position = tile
	combatant.max_health = 50
	combatant.current_health = 50
	combatant.swiftness = 10
	combatant.might = 15
	combatant.physique = 12
	combatant.spirit = 20
	combatant.warding = 10
	return combatant
