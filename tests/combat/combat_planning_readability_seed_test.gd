extends SceneTree

## Headless smoke test for C5b.6 planning readability data.
## Run: godot --headless -s res://tests/combat/combat_planning_readability_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_extract_movement_trail_from_walk())
	failures.append_array(_test_record_last_turn_motion_flags_ghost())
	failures.append_array(_test_melee_threat_ring_is_chebyshev_adjacency())
	if failures.is_empty():
		print("combat_planning_readability_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("combat_planning_readability_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_extract_movement_trail_from_walk() -> PackedStringArray:
	var failures: PackedStringArray = []
	var mover := _combatant("enemy_1", Vector2i(2, 2), false)
	mover.swiftness = 4
	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_intent = CombatEnums.MovementIntent.GO_TO_TILE
	queued.movement_point_budget = 2
	queued.target_grid_position = Vector2i(4, 2)
	queued.movement_path = [Vector2i(3, 2), Vector2i(4, 2)]
	mover.queued_actions.append(queued)
	mover.allocated_points += queued.get_point_cost()

	var timeline := CombatTimeline.new()
	timeline.build_for_combatant(mover, 3.0)
	timeline.sort_events()
	var engine := CombatResolutionEngine.new()
	var combatants: Array[CombatantState] = [mover]
	engine.resolve(combatants, timeline, Vector2i(8, 8), {walk.id: walk})

	var trail := CombatTurnManager.extract_movement_trail(
		mover.combatant_id,
		engine.playback_steps
	)
	if trail != [Vector2i(3, 2), Vector2i(4, 2)]:
		failures.append("Walk trail should list each entered tile in order: %s" % str(trail))

	mover.record_last_turn_motion(Vector2i(2, 2), trail)
	if not mover.has_last_turn_ghost:
		failures.append("Moved combatant should flag a last-turn ghost")
	if mover.last_turn_start_position != Vector2i(2, 2):
		failures.append("Ghost start should match pre-resolve tile")
	if mover.grid_position != Vector2i(4, 2):
		failures.append("Mover should end at Walk destination")
	return failures


func _test_record_last_turn_motion_flags_ghost() -> PackedStringArray:
	var failures: PackedStringArray = []
	var idle := _combatant("enemy_2", Vector2i(5, 5), false)
	idle.record_last_turn_motion(Vector2i(5, 5), [])
	if idle.has_last_turn_ghost:
		failures.append("Stationary combatant with empty trail should not show a ghost")

	var blinker := _combatant("enemy_3", Vector2i(1, 1), false)
	blinker.grid_position = Vector2i(4, 4)
	blinker.record_last_turn_motion(Vector2i(1, 1), [Vector2i(4, 4)])
	if not blinker.has_last_turn_ghost:
		failures.append("Blink relocation should flag a last-turn ghost")
	return failures


func _test_melee_threat_ring_is_chebyshev_adjacency() -> PackedStringArray:
	var failures: PackedStringArray = []
	var origin := Vector2i(3, 3)
	var counted := 0
	for offset in GridUtils.ALL_DIRECTIONS:
		var tile: Vector2i = origin + offset
		if not GridUtils.is_melee_adjacent(origin, tile):
			failures.append("ALL_DIRECTIONS neighbor %s should be melee-adjacent" % str(tile))
		counted += 1
	if counted != 8:
		failures.append("Threat ring should consider all 8 adjacent tiles")
	if GridUtils.is_melee_adjacent(origin, origin):
		failures.append("Occupied enemy tile itself is not a threat ring tile")
	return failures


func _combatant(id: String, tile: Vector2i, is_player: bool) -> CombatantState:
	var combatant := CombatantState.new()
	combatant.combatant_id = id
	combatant.display_name = id
	combatant.is_player = is_player
	combatant.grid_position = tile
	combatant.max_health = 50
	combatant.current_health = 50
	combatant.swiftness = 10
	combatant.might = 15
	combatant.physique = 12
	return combatant
