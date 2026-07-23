extends SceneTree

## Headless smoke test for combat playback-step recording.
## Run: godot --headless -s res://tests/combat/combat_playback_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_walk_records_move_steps())
	failures.append_array(_test_move_steps_group_into_concurrent_paths())
	failures.append_array(_test_block_records_flash())
	failures.append_array(_test_melee_records_swing_and_impact())
	failures.append_array(_test_out_of_range_melee_records_whiff())
	failures.append_array(_test_empty_beam_records_each_line_pulse())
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
	var player := _combatant("player", Vector2i(0, 0), true)
	player.swiftness = 4
	player.max_health = 20
	player.current_health = 20

	var walk := ActionLibrary.create_walk()
	var queued := QueuedCombatAction.new()
	queued.action = walk
	queued.movement_intent = CombatEnums.MovementIntent.GO_TO_TILE
	queued.movement_point_budget = 2
	queued.target_grid_position = Vector2i(2, 0)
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
	var move_timestamps: Array[float] = []
	for step in engine.playback_steps:
		if step.kind == CombatEnums.PlaybackStepKind.MOVE:
			move_count += 1
			move_timestamps.append(step.timeline_timestamp_seconds)
	if move_count < 2:
		failures.append("expected ≥2 MOVE playback steps for 2-tile Walk, got %d" % move_count)
	if player.grid_position != Vector2i(2, 0):
		failures.append("player should end at (2,0) after Walk")
	if move_timestamps.size() == 2 and move_timestamps[1] <= move_timestamps[0]:
		failures.append("consecutive MOVE steps should preserve increasing timeline timestamps")
	return failures


func _test_move_steps_group_into_concurrent_paths() -> PackedStringArray:
	var failures: PackedStringArray = []
	var steps: Array[CombatPlaybackStep] = [
		CombatPlaybackStep.make_move("a", Vector2i(1, 0), "a1", 0.5),
		CombatPlaybackStep.make_move("b", Vector2i(2, 0), "b1", 0.5),
		CombatPlaybackStep.make_move("a", Vector2i(2, 0), "a2", 1.0),
	]
	var grouped := CombatResolutionPlayback.group_move_steps_by_combatant(steps)
	if not grouped.has("a") or (grouped["a"] as Array).size() != 2:
		failures.append("movement batching should merge consecutive steps for combatant a")
	if not grouped.has("b") or (grouped["b"] as Array).size() != 1:
		failures.append("movement batching should retain combatant b's concurrent path")
	return failures


func _test_block_records_flash() -> PackedStringArray:
	var failures: PackedStringArray = []
	var player := _combatant("player", Vector2i(1, 1), true)
	player.swiftness = 3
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


func _test_melee_records_swing_and_impact() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("attacker", Vector2i(1, 1), true)
	var target := _combatant("target", Vector2i(2, 1), false)
	var punch := ActionLibrary.create_punch()
	var queued := QueuedCombatAction.new()
	queued.action = punch
	queued.target_combatant_id = target.combatant_id
	attacker.queued_actions.append(queued)
	attacker.allocated_points = queued.get_point_cost()

	var timeline := CombatTimeline.new()
	timeline.build_for_combatant(attacker, 3.0)
	timeline.sort_events()
	var engine := CombatResolutionEngine.new()
	var combatants: Array[CombatantState] = [attacker, target]
	engine.resolve(combatants, timeline, Vector2i(8, 8), {punch.id: punch})

	var swing: CombatPlaybackStep
	var impact: CombatPlaybackStep
	for step in engine.playback_steps:
		if step.kind == CombatEnums.PlaybackStepKind.ATTACK_SWING:
			swing = step
		elif step.kind == CombatEnums.PlaybackStepKind.HIT_IMPACT:
			impact = step
	if swing == null:
		failures.append("adjacent Punch should record ATTACK_SWING")
	elif swing.action_id != punch.id or swing.vfx_color != punch.vfx_color:
		failures.append("ATTACK_SWING should preserve action VFX metadata")
	if impact == null:
		failures.append("adjacent Punch should record HIT_IMPACT")
	elif impact.damage <= 0 or impact.combatant_id != target.combatant_id:
		failures.append("HIT_IMPACT should identify its target and positive damage")
	elif impact.damage_channel != CombatEnums.DamageStatChannel.PHYSICAL:
		failures.append("Punch HIT_IMPACT should preserve the PHYSICAL damage channel")
	return failures


func _test_out_of_range_melee_records_whiff() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("attacker", Vector2i(1, 1), true)
	var target := _combatant("target", Vector2i(5, 1), false)
	attacker.default_mode = CombatEnums.DefaultMode.DEFENSIVE
	var punch := ActionLibrary.create_punch()
	var queued := QueuedCombatAction.new()
	queued.action = punch
	queued.target_combatant_id = target.combatant_id
	attacker.queued_actions.append(queued)
	attacker.allocated_points = queued.get_point_cost()

	var timeline := CombatTimeline.new()
	timeline.build_for_combatant(attacker, 3.0)
	timeline.sort_events()
	var engine := CombatResolutionEngine.new()
	var combatants: Array[CombatantState] = [attacker, target]
	engine.resolve(combatants, timeline, Vector2i(8, 8), {
		punch.id: punch,
		ActionLibrary.BLOCK_ID: ActionLibrary.create_block(),
	})

	var whiff_count := 0
	var impact_count := 0
	for step in engine.playback_steps:
		if step.kind == CombatEnums.PlaybackStepKind.MISS_WHIFF:
			whiff_count += 1
			if not step.log_message.contains("swings through empty air"):
				failures.append("MISS_WHIFF should provide explicit empty-air feedback")
			if step.origin_tile != Vector2i(1, 1) or step.tile != Vector2i(5, 1):
				failures.append("MISS_WHIFF should snapshot source and intended target tiles")
			if step.action_id != punch.id or step.vfx_color != punch.vfx_color:
				failures.append("MISS_WHIFF should preserve action VFX metadata")
		elif step.kind == CombatEnums.PlaybackStepKind.HIT_IMPACT:
			impact_count += 1
	if whiff_count != 1:
		failures.append("out-of-range Punch should record exactly one MISS_WHIFF")
	if impact_count != 0:
		failures.append("out-of-range Punch should not record HIT_IMPACT")
	return failures


func _test_empty_beam_records_each_line_pulse() -> PackedStringArray:
	var failures: PackedStringArray = []
	var attacker := _combatant("caster", Vector2i(1, 1), true)
	var beam := ActionLibrary.create_beam()
	var queued := QueuedCombatAction.new()
	queued.action = beam
	queued.beam_direction = Vector2i.RIGHT
	attacker.queued_actions.append(queued)
	attacker.allocated_points = queued.get_point_cost()

	var timeline := CombatTimeline.new()
	timeline.build_for_combatant(attacker, 3.0)
	timeline.sort_events()
	var engine := CombatResolutionEngine.new()
	var combatants: Array[CombatantState] = [attacker]
	engine.resolve(combatants, timeline, Vector2i(8, 8), {beam.id: beam})

	var line_count := 0
	var impact_count := 0
	for step in engine.playback_steps:
		if step.kind == CombatEnums.PlaybackStepKind.BEAM_LINE:
			line_count += 1
		elif step.kind == CombatEnums.PlaybackStepKind.HIT_IMPACT:
			impact_count += 1
	if line_count != beam.duration_points:
		failures.append(
			"Qi Beam should record %d BEAM_LINE pulses, got %d"
			% [beam.duration_points, line_count]
		)
	if impact_count != 0:
		failures.append("an empty Qi Beam line should not record HIT_IMPACT")
	return failures


func _combatant(id: String, tile: Vector2i, is_player: bool) -> CombatantState:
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
