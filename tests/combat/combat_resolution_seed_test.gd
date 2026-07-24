extends SceneTree

## Headless regression seed for core resolution behaviors.
## Run: godot --headless -s res://tests/combat/combat_resolution_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_starter_action_reprice())
	failures.append_array(_test_repriced_damage_pacing())
	failures.append_array(_test_block_chain_merge())
	failures.append_array(_test_walk_collision_path())
	failures.append_array(_test_npc_approach_queues_and_lands_punch())
	failures.append_array(_test_turn_manager_continuous_walk_punch())
	failures.append_array(_test_aggressive_fill_handles_target_tile_preview())
	failures.append_array(_test_live_repath_around_stationary_blocker())
	failures.append_array(_test_same_tick_movement_chain_remains_legal())
	failures.append_array(_test_blocked_chain_rejection_propagates())
	failures.append_array(_test_same_tick_swap_remains_legal())
	failures.append_array(_test_same_tile_claim_makes_both_wait())
	failures.append_array(_test_enclosed_mover_waits_and_refunds())
	failures.append_array(_test_retreat_intent_increases_distance())
	if failures.is_empty():
		print("combat_resolution_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("combat_resolution_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_starter_action_reprice() -> PackedStringArray:
	var failures: PackedStringArray = []
	var expected_costs: Dictionary = {
		ActionLibrary.WALK_ID: 1,
		ActionLibrary.PUNCH_ID: 3,
		ActionLibrary.BLOCK_ID: 1,
		ActionLibrary.BEAM_ID: 6,
		ActionLibrary.BLINK_ID: 4,
	}
	for action in ActionLibrary.get_starter_kit():
		var expected_cost: int = int(expected_costs.get(action.id, -1))
		if action.get_total_point_cost() != expected_cost:
			failures.append(
				"%s expected %d-point cost, got %d"
				% [action.display_name, expected_cost, action.get_total_point_cost()]
			)

	var punch := ActionLibrary.create_punch()
	if 3 + punch.get_total_point_cost() > 6:
		failures.append("bandit budget should allow a 3-tile approach plus one Punch")
	return failures


func _test_repriced_damage_pacing() -> PackedStringArray:
	var failures: PackedStringArray = []
	var punch := ActionLibrary.create_punch()
	var base_damage := DamageCalculator.calculate_base_damage(
		punch.windup_points,
		punch.technique_power,
		15
	)
	var mitigation := DamageCalculator.calculate_passive_mitigation(15, 8)
	var average_hit := maxi(1, roundi(base_damage * (1.0 - mitigation)))
	var hits_per_turn := floori(10.0 / float(punch.get_total_point_cost()))
	var turns_to_defeat_rival := ceili(50.0 / float(average_hit * hits_per_turn))
	if turns_to_defeat_rival < 3 or turns_to_defeat_rival > 5:
		failures.append(
			"repriced Punch pacing expected rival defeat in 3–5 turns, estimated %d"
			% turns_to_defeat_rival
		)
	return failures


func _test_block_chain_merge() -> PackedStringArray:
	var failures: PackedStringArray = []
	var combatant := CombatantState.new()
	combatant.combatant_id = "p"
	combatant.swiftness = 4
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


func _test_npc_approach_queues_and_lands_punch() -> PackedStringArray:
	var failures: PackedStringArray = []
	var player := CombatantState.new()
	player.combatant_id = "player"
	player.display_name = "Player"
	player.is_player = true
	player.swiftness = 10
	player.physique = 12
	player.max_health = 100
	player.current_health = 100
	player.grid_position = Vector2i(4, 0)
	player.default_mode = CombatEnums.DefaultMode.DEFENSIVE

	var enemy := CombatantState.new()
	enemy.combatant_id = "enemy"
	enemy.display_name = "Bandit"
	enemy.swiftness = 6
	enemy.might = 6
	enemy.max_health = 18
	enemy.current_health = 18
	enemy.grid_position = Vector2i(0, 0)
	enemy.default_mode = CombatEnums.DefaultMode.AGGRESSIVE

	var manager := CombatTurnManager.new()
	manager._register_starter_actions()
	var enemies: Array[CombatantState] = [enemy]
	manager.setup_demo_encounter(player, enemies)
	manager.lock_in_turn()

	var queued_punches := 0
	for queued_action in enemy.queued_actions:
		if queued_action.action != null and queued_action.action.id == ActionLibrary.PUNCH_ID:
			queued_punches += 1
		if queued_action.action != null and queued_action.action.is_movement():
			if queued_action.movement_path.has(player.grid_position):
				failures.append("NPC approach path must not include the target's occupied tile")

	if queued_punches < 1:
		failures.append("6-point NPC should queue a Punch after approaching 3 tiles")
	## Continuous resolve: stop in punch range (≤1.5). Prefer world_position — rounded
	## grid tiles can read as Chebyshev 2 while float distance is still ≤1.5.
	var enemy_pos: Vector2 = enemy.world_position
	var player_pos: Vector2 = player.world_position
	if enemy_pos == Vector2.ZERO:
		enemy_pos = Vector2(enemy.grid_position)
	if player_pos == Vector2.ZERO:
		player_pos = Vector2(player.grid_position)
	if enemy_pos.distance_to(player_pos) > CombatContinuousSimEngine.PUNCH_RANGE + 0.05:
		failures.append(
			"NPC should finish its approach in punch range (dist=%.3f)"
			% enemy_pos.distance_to(player_pos)
		)
	if player.current_health >= player.max_health:
		failures.append("NPC's queued Punch should land after its approach")
	manager.free()
	return failures


func _test_turn_manager_continuous_walk_punch() -> PackedStringArray:
	## Direction 2 §4.9 step 6: lock_in resolves via continuous sim (mutates HP/pos).
	var failures: PackedStringArray = []
	var player := CombatantState.new()
	player.combatant_id = "player"
	player.display_name = "Player"
	player.is_player = true
	player.swiftness = 10
	player.might = 15
	player.physique = 12
	player.max_health = 100
	player.current_health = 100
	player.grid_position = Vector2i(0, 0)
	player.default_mode = CombatEnums.DefaultMode.DEFENSIVE

	var enemy := CombatantState.new()
	enemy.combatant_id = "enemy"
	enemy.display_name = "Bandit"
	enemy.swiftness = 6
	enemy.might = 6
	enemy.physique = 8
	enemy.max_health = 40
	enemy.current_health = 40
	enemy.grid_position = Vector2i(2, 0)
	enemy.default_mode = CombatEnums.DefaultMode.DEFENSIVE

	var manager := CombatTurnManager.new()
	manager._register_starter_actions()
	var enemies: Array[CombatantState] = [enemy]
	manager.setup_demo_encounter(player, enemies)

	var walk := manager.get_action(ActionLibrary.WALK_ID)
	var punch := manager.get_action(ActionLibrary.PUNCH_ID)
	var queued_walk := QueuedCombatAction.new()
	queued_walk.action = walk
	queued_walk.movement_intent = CombatEnums.MovementIntent.GO_TO_TILE
	queued_walk.movement_point_budget = 1
	queued_walk.target_grid_position = Vector2i(1, 0)
	queued_walk.movement_path = [Vector2i(1, 0)]
	manager.queue_action_for_player(queued_walk)

	var queued_punch := QueuedCombatAction.new()
	queued_punch.action = punch
	queued_punch.target_combatant_id = enemy.combatant_id
	manager.queue_action_for_player(queued_punch)

	var playback_result := {"got": false, "sample_count": 0}
	manager.continuous_resolution_playback_requested.connect(
		func(samples: Array, _events: Array, _starts: Dictionary) -> void:
			playback_result["got"] = true
			playback_result["sample_count"] = samples.size()
	)

	manager.lock_in_turn()

	if not bool(playback_result["got"]):
		failures.append("lock_in should emit continuous_resolution_playback_requested")
	if int(playback_result["sample_count"]) < 2:
		failures.append("continuous playback should include sample keyframes")
	if player.grid_position == Vector2i(0, 0):
		failures.append("continuous walk should move player off start tile")
	if enemy.current_health >= enemy.max_health:
		failures.append("continuous punch should damage the enemy")
	manager.free()
	return failures


func _test_aggressive_fill_handles_target_tile_preview() -> PackedStringArray:
	var failures: PackedStringArray = []
	var player := CombatantState.new()
	player.combatant_id = "player"
	player.is_player = true
	player.grid_position = Vector2i(4, 0)

	var enemy := CombatantState.new()
	enemy.combatant_id = "enemy"
	enemy.swiftness = 7
	enemy.grid_position = Vector2i(0, 0)
	enemy.last_target_id = player.combatant_id

	var manager := CombatTurnManager.new()
	manager._register_starter_actions()
	var enemies: Array[CombatantState] = [enemy]
	manager.setup_demo_encounter(player, enemies)

	var queued_walk := QueuedCombatAction.new()
	queued_walk.action = manager.get_action(ActionLibrary.WALK_ID)
	queued_walk.movement_path = [
		Vector2i(1, 0),
		Vector2i(2, 0),
		Vector2i(3, 0),
		player.grid_position,
	]
	enemy.queued_actions.append(queued_walk)
	enemy.allocated_points = queued_walk.get_point_cost()
	enemy.last_target_id = player.combatant_id
	manager._fill_aggressive_leftover(enemy, enemy.get_remaining_points())

	var queued_punches := 0
	for queued_action in enemy.queued_actions:
		if queued_action.action != null and queued_action.action.id == ActionLibrary.PUNCH_ID:
			queued_punches += 1
	if queued_punches != 1:
		failures.append(
			"aggressive fill should queue Punch when planned position equals target tile"
		)
	manager.free()
	return failures


func _test_live_repath_around_stationary_blocker() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _movement_test_combatant("mover", Vector2i(0, 0), 4)
	var blocker := _movement_test_combatant("blocker", Vector2i(1, 0), 1)
	_queue_test_movement(
		mover,
		CombatEnums.MovementIntent.GO_TO_TILE,
		4,
		Vector2i(2, 0)
	)
	_resolve_test_movement([mover, blocker])
	if mover.grid_position != Vector2i(2, 0):
		failures.append("GO_TO_TILE should BFS around a stationary blocker")
	return failures


func _test_same_tick_swap_remains_legal() -> PackedStringArray:
	var failures: PackedStringArray = []
	var left := _movement_test_combatant("left", Vector2i(0, 0), 1)
	var right := _movement_test_combatant("right", Vector2i(1, 0), 1)
	_queue_test_movement(
		left,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(1, 0)
	)
	_queue_test_movement(
		right,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(0, 0)
	)
	_resolve_test_movement([left, right])
	if left.grid_position != Vector2i(1, 0) or right.grid_position != Vector2i(0, 0):
		failures.append("same-timestamp movers should be allowed to swap tiles")
	return failures


func _test_same_tick_movement_chain_remains_legal() -> PackedStringArray:
	var failures: PackedStringArray = []
	var rear := _movement_test_combatant("rear", Vector2i(0, 0), 1)
	var front := _movement_test_combatant("front", Vector2i(1, 0), 1)
	_queue_test_movement(
		rear,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(1, 0)
	)
	_queue_test_movement(
		front,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(2, 0)
	)
	_resolve_test_movement([rear, front])
	if rear.grid_position != Vector2i(1, 0) or front.grid_position != Vector2i(2, 0):
		failures.append("same-timestamp movement chains should enter vacated tiles")
	return failures


func _test_blocked_chain_rejection_propagates() -> PackedStringArray:
	var failures: PackedStringArray = []
	var rear := _movement_test_combatant("rear", Vector2i(0, 0), 1)
	var middle := _movement_test_combatant("middle", Vector2i(1, 0), 1)
	var challenger := _movement_test_combatant("challenger", Vector2i(3, 0), 1)
	_queue_test_movement(
		rear,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(1, 0)
	)
	_queue_test_movement(
		middle,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(2, 0)
	)
	_queue_test_movement(
		challenger,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(2, 0)
	)
	_resolve_test_movement([rear, middle, challenger])
	if (
		rear.grid_position != Vector2i(0, 0)
		or middle.grid_position != Vector2i(1, 0)
		or challenger.grid_position != Vector2i(3, 0)
	):
		failures.append("failed downstream claims must block every dependent mover")
	return failures


func _test_same_tile_claim_makes_both_wait() -> PackedStringArray:
	var failures: PackedStringArray = []
	var left := _movement_test_combatant("left", Vector2i(0, 0), 1)
	var right := _movement_test_combatant("right", Vector2i(2, 0), 1)
	_queue_test_movement(
		left,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(1, 0)
	)
	_queue_test_movement(
		right,
		CombatEnums.MovementIntent.GO_TO_TILE,
		1,
		Vector2i(1, 0)
	)
	_resolve_test_movement([left, right])
	if left.grid_position != Vector2i(0, 0) or right.grid_position != Vector2i(2, 0):
		failures.append("two movers claiming one tile should both wait")
	if left.floating_points != 1 or right.floating_points != 1:
		failures.append("contested movement points should refund as floating")
	return failures


func _test_enclosed_mover_waits_and_refunds() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _movement_test_combatant("mover", Vector2i(1, 1), 2)
	_queue_test_movement(
		mover,
		CombatEnums.MovementIntent.GO_TO_TILE,
		2,
		Vector2i(3, 1)
	)
	var combatants: Array[CombatantState] = [mover]
	combatants.append(_movement_test_combatant("up", Vector2i(1, 0), 1))
	combatants.append(_movement_test_combatant("down", Vector2i(1, 2), 1))
	combatants.append(_movement_test_combatant("left", Vector2i(0, 1), 1))
	combatants.append(_movement_test_combatant("right", Vector2i(2, 1), 1))
	_resolve_test_movement(combatants)
	if mover.grid_position != Vector2i(1, 1):
		failures.append("fully enclosed mover should wait in place")
	if mover.floating_points != 2:
		failures.append("enclosed mover should refund both unused movement points")
	return failures


func _test_retreat_intent_increases_distance() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _movement_test_combatant("mover", Vector2i(1, 1), 2)
	var target := _movement_test_combatant("target", Vector2i(2, 1), 1)
	var starting_distance := GridUtils.manhattan_distance(
		mover.grid_position,
		target.grid_position
	)
	_queue_test_movement(
		mover,
		CombatEnums.MovementIntent.RETREAT_FROM_TARGET,
		2,
		target.grid_position,
		target.combatant_id
	)
	_resolve_test_movement([mover, target])
	var ending_distance := GridUtils.manhattan_distance(
		mover.grid_position,
		target.grid_position
	)
	if ending_distance <= starting_distance:
		failures.append("RETREAT_FROM_TARGET should increase distance when an exit is open")
	return failures


func _movement_test_combatant(
	combatant_id: String,
	position: Vector2i,
	swiftness: int
) -> CombatantState:
	var combatant := CombatantState.new()
	combatant.combatant_id = combatant_id
	combatant.display_name = combatant_id
	combatant.grid_position = position
	combatant.swiftness = swiftness
	combatant.max_health = 20
	combatant.current_health = 20
	return combatant


func _queue_test_movement(
	combatant: CombatantState,
	intent: CombatEnums.MovementIntent,
	point_budget: int,
	target_tile: Vector2i,
	target_id: String = ""
) -> void:
	var queued := QueuedCombatAction.new()
	queued.action = ActionLibrary.create_walk()
	queued.movement_intent = intent
	queued.movement_point_budget = point_budget
	queued.target_grid_position = target_tile
	queued.target_combatant_id = target_id
	queued.movement_path = GridUtils.get_manhattan_path(
		combatant.grid_position,
		target_tile
	)
	combatant.queued_actions.append(queued)
	combatant.allocated_points += queued.get_point_cost()


func _resolve_test_movement(combatants: Array[CombatantState]) -> void:
	var timeline := CombatTimeline.new()
	for combatant in combatants:
		if not combatant.queued_actions.is_empty():
			timeline.build_for_combatant(combatant, 3.0)
	timeline.sort_events()
	var walk := ActionLibrary.create_walk()
	var action_catalog: Dictionary = {walk.id: walk}
	var engine := CombatResolutionEngine.new()
	engine.resolve(combatants, timeline, Vector2i(8, 8), action_catalog)
