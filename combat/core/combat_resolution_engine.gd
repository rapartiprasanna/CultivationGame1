class_name CombatResolutionEngine
extends RefCounted

## Deprecated for production (§4.9 step 6): CombatTurnManager now resolves via
## CombatContinuousSimEngine. Retained for archived headless seed tests that call
## resolve() directly. Do not wire new production paths through this class.

## Full turn resolution: block windows, simultaneous damage, interrupts,
## movement collision, and aggressive/defensive out-of-range substitution.

signal log_message(message: String)

const BASIC_BLOCK_SKILL_FACTOR := 0.45

var _combatants: Array[CombatantState] = []
var _grid_size: Vector2i = Vector2i(8, 8)
var _action_catalog: Dictionary = {}
## Structured visual beats for C5 replay (logic stays instant).
var playback_steps: Array[CombatPlaybackStep] = []

## combatant_id → QueuedCombatAction cancelled by interrupt (not soft bumps).
var _cancelled_actions: Dictionary = {}
## combatant_id → active block CombatAction (mitigation window).
var _active_blocks: Dictionary = {}
## combatant_id → { queued_action, phase: "windup"|"duration" }
var _active_windows: Dictionary = {}
## queued-action instance id → successful steps taken for that movement intent.
var _walk_path_cursor: Dictionary = {}
var _current_timestamp_seconds: float = -1.0


func resolve(
	combatants: Array[CombatantState],
	timeline: CombatTimeline,
	grid_size: Vector2i,
	action_catalog: Dictionary
) -> void:
	_combatants = combatants
	_grid_size = grid_size
	_action_catalog = action_catalog
	_cancelled_actions.clear()
	_active_blocks.clear()
	_active_windows.clear()
	_walk_path_cursor.clear()
	_current_timestamp_seconds = -1.0
	playback_steps.clear()

	var last_timestamp := -1.0
	for event in timeline.events:
		if not is_equal_approx(event.timestamp_seconds, last_timestamp):
			_current_timestamp_seconds = event.timestamp_seconds
			_process_timestamp_group(timeline.get_events_at(event.timestamp_seconds))
			last_timestamp = event.timestamp_seconds


func _emit_log(message: String) -> void:
	playback_steps.append(CombatPlaybackStep.make_log(message, _current_timestamp_seconds))
	log_message.emit(message)


func _emit_move(combatant: CombatantState, tile: Vector2i, message: String) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_move(
			combatant.combatant_id,
			tile,
			message,
			_current_timestamp_seconds
		)
	)
	log_message.emit(message)


func _emit_blink(combatant: CombatantState, tile: Vector2i, message: String) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_blink(
			combatant.combatant_id,
			tile,
			message,
			_current_timestamp_seconds
		)
	)
	log_message.emit(message)


func _emit_block_flash(combatant: CombatantState, message: String) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_block_flash(
			combatant.combatant_id,
			combatant.grid_position,
			message,
			_current_timestamp_seconds
		)
	)
	log_message.emit(message)


func _emit_interrupt_flash(combatant: CombatantState, message: String) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_interrupt_flash(
			combatant.combatant_id,
			combatant.grid_position,
			message,
			_current_timestamp_seconds
		)
	)
	log_message.emit(message)


func _emit_attack_swing(
	attacker: CombatantState,
	target: CombatantState,
	action: CombatAction
) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_attack_swing(
			attacker.combatant_id,
			target.combatant_id,
			attacker.grid_position,
			target.grid_position,
			action,
			_current_timestamp_seconds
		)
	)


func _emit_hit_impact(
	target: CombatantState,
	action: CombatAction,
	damage: int,
	damage_channel: CombatEnums.DamageStatChannel,
	message: String
) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_hit_impact(
			target.combatant_id,
			target.grid_position,
			damage,
			damage_channel,
			action,
			message,
			_current_timestamp_seconds
		)
	)
	log_message.emit(message)


func _emit_beam_line(
	attacker: CombatantState,
	end_tile: Vector2i,
	action: CombatAction
) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_beam_line(
			attacker.combatant_id,
			attacker.grid_position,
			end_tile,
			action,
			_current_timestamp_seconds
		)
	)


func _emit_miss_whiff(
	attacker: CombatantState,
	target_tile: Vector2i,
	action: CombatAction,
	message: String
) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_miss_whiff(
			attacker.combatant_id,
			attacker.grid_position,
			target_tile,
			action,
			message,
			_current_timestamp_seconds
		)
	)
	log_message.emit(message)


func _emit_block_visual(combatant: CombatantState) -> void:
	playback_steps.append(
		CombatPlaybackStep.make_block_flash(
			combatant.combatant_id,
			combatant.grid_position,
			"",
			_current_timestamp_seconds
		)
	)


func _process_timestamp_group(group: Array[CombatTimelineEvent]) -> void:
	if group.is_empty():
		return

	var move_ticks: Array[CombatTimelineEvent] = []
	var damage_jobs: Array[Dictionary] = []
	var duration_ends: Array[CombatTimelineEvent] = []

	for event in group:
		if event.queued_action == null or event.queued_action.action == null:
			continue
		if _is_action_cancelled(event.combatant_id, event.queued_action):
			continue

		var action := event.queued_action.action
		match event.event_type:
			CombatEnums.TimelineEventType.WINDUP_START:
				_active_windows[event.combatant_id] = {
					"queued_action": event.queued_action,
					"phase": "windup",
				}
			CombatEnums.TimelineEventType.DURATION_START:
				_active_windows[event.combatant_id] = {
					"queued_action": event.queued_action,
					"phase": "duration",
				}
				if action.is_block():
					_active_blocks[event.combatant_id] = action
					var blocker := _get_combatant(event.combatant_id)
					if blocker != null:
						_emit_block_flash(
							blocker,
							"%s raises a guard." % blocker.display_name
						)
				elif action.is_movement():
					_walk_path_cursor[_movement_state_key(event.queued_action)] = 0
				elif action.technique_type == CombatEnums.TechniqueType.RANGED_LINE:
					var caster := _get_combatant(event.combatant_id)
					if caster != null:
						_emit_log("%s projects a Qi Beam." % caster.display_name)
			CombatEnums.TimelineEventType.WINDUP_END:
				## Instant techniques also emit EXECUTION at this timestamp — resolve there only.
				_clear_window_if_matching(event.combatant_id, event.queued_action, "windup")
			CombatEnums.TimelineEventType.DURATION_TICK:
				if action.is_movement():
					move_ticks.append(event)
				elif action.technique_type == CombatEnums.TechniqueType.RANGED_LINE:
					## Sustained beam: one damage pulse per duration point while on the line.
					_collect_beam_pulse(event, damage_jobs)
			CombatEnums.TimelineEventType.EXECUTION:
				_collect_execution_job(event, damage_jobs)
			CombatEnums.TimelineEventType.DURATION_END:
				duration_ends.append(event)

	if not move_ticks.is_empty():
		_resolve_movement_ticks(move_ticks)

	if not damage_jobs.is_empty():
		_resolve_simultaneous_damage(damage_jobs)

	for event in duration_ends:
		_finish_duration(event)


func _collect_execution_job(event: CombatTimelineEvent, damage_jobs: Array[Dictionary]) -> void:
	var attacker := _get_combatant(event.combatant_id)
	if attacker == null or not attacker.is_alive():
		return

	var action := event.queued_action.action
	match action.technique_type:
		CombatEnums.TechniqueType.MELEE:
			_prepare_melee_job(attacker, event.queued_action, damage_jobs)
		CombatEnums.TechniqueType.RANGED_LINE:
			## Instant beam (duration 0): single pulse using windup as attack weight.
			_prepare_beam_jobs(
				attacker,
				event.queued_action,
				damage_jobs,
				maxi(1, action.windup_points)
			)
		CombatEnums.TechniqueType.TELEPORT:
			_apply_teleport(attacker, event.queued_action)
		CombatEnums.TechniqueType.MOVE:
			pass
		CombatEnums.TechniqueType.BLOCK:
			## Duration blocks already flash on DURATION_START; keep instant-block coverage.
			if not _active_blocks.has(attacker.combatant_id):
				_emit_block_flash(attacker, "%s holds a defensive stance." % attacker.display_name)
			else:
				_emit_log("%s holds a defensive stance." % attacker.display_name)
		_:
			pass


func _collect_beam_pulse(event: CombatTimelineEvent, damage_jobs: Array[Dictionary]) -> void:
	var attacker := _get_combatant(event.combatant_id)
	if attacker == null or not attacker.is_alive():
		return
	_prepare_beam_jobs(attacker, event.queued_action, damage_jobs, 1)


func _prepare_melee_job(
	attacker: CombatantState,
	queued_action: QueuedCombatAction,
	damage_jobs: Array[Dictionary]
) -> void:
	var target := _find_target_for_action(attacker, queued_action)
	if target == null:
		_emit_miss_whiff(
			attacker,
			attacker.grid_position + Vector2i.RIGHT,
			queued_action.action,
			"%s swings through empty air — no target." % attacker.display_name
		)
		_apply_out_of_range_substitution(attacker, queued_action, null)
		return

	if not GridUtils.is_melee_adjacent(attacker.grid_position, target.grid_position):
		_try_close_with_floating(attacker, target)
		if not GridUtils.is_melee_adjacent(attacker.grid_position, target.grid_position):
			_emit_miss_whiff(
				attacker,
				target.grid_position,
				queued_action.action,
				"%s swings through empty air — %s has moved."
				% [attacker.display_name, target.display_name]
			)
			_apply_out_of_range_substitution(attacker, queued_action, target)
			return

	damage_jobs.append({
		"attacker": attacker,
		"target": target,
		"queued_action": queued_action,
		"attack_points": maxi(1, queued_action.action.windup_points),
		"is_beam": false,
	})


func _prepare_beam_jobs(
	attacker: CombatantState,
	queued_action: QueuedCombatAction,
	damage_jobs: Array[Dictionary],
	attack_points: int
) -> void:
	var line_tiles := GridUtils.get_line_tiles(
		attacker.grid_position,
		queued_action.beam_direction,
		queued_action.action.beam_length_tiles
	)
	var beam_end := attacker.grid_position + (
		queued_action.beam_direction * queued_action.action.beam_length_tiles
	)
	beam_end.x = clampi(beam_end.x, 0, _grid_size.x - 1)
	beam_end.y = clampi(beam_end.y, 0, _grid_size.y - 1)
	_emit_beam_line(attacker, beam_end, queued_action.action)
	var hit_any := false

	for combatant in _combatants:
		if not combatant.is_alive():
			continue
		if combatant.combatant_id == attacker.combatant_id:
			continue
		if not line_tiles.has(combatant.grid_position):
			continue
		hit_any = true
		damage_jobs.append({
			"attacker": attacker,
			"target": combatant,
			"queued_action": queued_action,
			"attack_points": attack_points,
			"is_beam": true,
		})

	if not hit_any:
		_emit_log("%s's beam burns through empty space." % attacker.display_name)


func _resolve_simultaneous_damage(jobs: Array[Dictionary]) -> void:
	## Snapshot all hits before applying so fist-clash mutual KOs work.
	var results: Array[Dictionary] = []
	for job in jobs:
		var attacker: CombatantState = job["attacker"]
		var target: CombatantState = job["target"]
		var queued_action: QueuedCombatAction = job["queued_action"]
		if attacker == null or target == null or not attacker.is_alive() or not target.is_alive():
			continue

		var block_factor := _get_active_block_factor(target.combatant_id)
		var attack_points: int = int(job.get(
			"attack_points",
			maxi(1, queued_action.action.windup_points)
		))
		var damage_channel := DamageCalculator.channel_for_technique(
			queued_action.action.technique_type
		)
		var damage := DamageCalculator.calculate_final_damage(
			attack_points,
			queued_action.action.technique_power,
			attacker,
			target,
			block_factor,
			queued_action.action.penetration,
			damage_channel
		)
		results.append({
			"attacker": attacker,
			"target": target,
			"queued_action": queued_action,
			"damage": damage,
			"damage_channel": damage_channel,
			"blocked": block_factor > 0.0,
			"is_beam": job.get("is_beam", false),
		})
		if not bool(job.get("is_beam", false)):
			_emit_attack_swing(attacker, target, queued_action.action)

	for result in results:
		var attacker: CombatantState = result["attacker"]
		var target: CombatantState = result["target"]
		var queued_action: QueuedCombatAction = result["queued_action"]
		var damage: int = result["damage"]
		var damage_channel: CombatEnums.DamageStatChannel = result["damage_channel"]
		target.apply_damage(damage)
		attacker.last_target_id = target.combatant_id

		var blocked_note := " (blocked)" if result["blocked"] else ""
		var hit_message: String
		if result["is_beam"]:
			hit_message = (
				"%s's beam hits %s for %d damage%s."
				% [attacker.display_name, target.display_name, damage, blocked_note]
			)
		else:
			hit_message = (
				"%s hits %s for %d damage%s."
				% [attacker.display_name, target.display_name, damage, blocked_note]
			)
		_emit_hit_impact(
			target,
			queued_action.action,
			damage,
			damage_channel,
			hit_message
		)
		if result["blocked"]:
			_emit_block_visual(target)

		_try_interrupt(attacker, target, queued_action)


func _try_interrupt(
	attacker: CombatantState,
	target: CombatantState,
	attack_queued: QueuedCombatAction
) -> void:
	if attack_queued.action == null:
		return
	if not _active_windows.has(target.combatant_id):
		return

	var window: Dictionary = _active_windows[target.combatant_id]
	var target_queued: QueuedCombatAction = window["queued_action"]
	if target_queued == null or target_queued.action == null:
		return
	if _is_action_cancelled(target.combatant_id, target_queued):
		return

	var interrupt_value: int = attack_queued.action.interrupt_value
	var stability: int = target_queued.action.stability
	if interrupt_value <= stability:
		return

	var phase: String = window["phase"]
	if phase == "windup":
		var duration_refund := _duration_point_budget(target_queued)
		_cancel_action(target, target_queued)
		_grant_floating(target, duration_refund)
		_active_windows.erase(target.combatant_id)
		_emit_interrupt_flash(
			target,
			"%s interrupts %s's windup — action cancelled%s."
			% [attacker.display_name, target.display_name, _float_note(duration_refund)]
		)
	elif phase == "duration":
		var refund := _interrupt_duration(target, target_queued)
		_emit_interrupt_flash(
			target,
			"%s interrupts %s mid-action%s."
			% [attacker.display_name, target.display_name, _float_note(refund)]
		)


func _interrupt_duration(combatant: CombatantState, queued_action: QueuedCombatAction) -> int:
	var action := queued_action.action
	var refund := 0

	if action.is_movement():
		var state_key := _movement_state_key(queued_action)
		var cursor: int = int(_walk_path_cursor.get(state_key, 0))
		var remaining: int = maxi(0, _movement_tile_budget(queued_action) - cursor)
		refund = remaining * maxi(1, action.duration_points)
		_walk_path_cursor.erase(state_key)
	elif action.is_block():
		## Demo: drop the block window; leftover duration is not clock-tracked precisely.
		_active_blocks.erase(combatant.combatant_id)
		refund = 0
	elif action.technique_type == CombatEnums.TechniqueType.RANGED_LINE:
		## Approximate unfinished beam pulses as full remaining duration budget.
		refund = maxi(0, action.duration_points)
	else:
		refund = maxi(0, action.duration_points)

	_cancel_action(combatant, queued_action)
	_grant_floating(combatant, refund)
	_active_windows.erase(combatant.combatant_id)
	return refund


func _duration_point_budget(queued_action: QueuedCombatAction) -> int:
	if queued_action.action == null:
		return 0
	if queued_action.action.is_movement():
		return (
			_movement_tile_budget(queued_action)
			* maxi(1, queued_action.action.duration_points)
		)
	return maxi(0, queued_action.action.duration_points)


func _try_close_with_floating(attacker: CombatantState, target: CombatantState) -> void:
	var movement_intent := _make_target_movement_intent(
		CombatEnums.MovementIntent.APPROACH_TARGET,
		target,
		attacker.floating_points
	)
	while attacker.floating_points > 0:
		if GridUtils.is_melee_adjacent(attacker.grid_position, target.grid_position):
			return
		var path := _get_live_movement_path(
			attacker,
			movement_intent,
			{},
			attacker.floating_points
		)
		if path.is_empty() or path.size() > attacker.floating_points:
			return
		var next_tile: Vector2i = path[0]
		attacker.floating_points -= 1
		attacker.grid_position = next_tile
		_emit_move(
			attacker,
			next_tile,
			"%s spends a floating point to step to %s." % [attacker.display_name, str(next_tile)]
		)


func _apply_out_of_range_substitution(
	attacker: CombatantState,
	queued_action: QueuedCombatAction,
	target: CombatantState
) -> void:
	var budget: int = queued_action.get_point_cost()
	if budget <= 0:
		_emit_log("%s's melee attack misses." % attacker.display_name)
		return

	if attacker.default_mode == CombatEnums.DefaultMode.AGGRESSIVE:
		_substitute_walk(attacker, budget, target)
	else:
		_substitute_block(attacker, budget)


func _substitute_walk(
	attacker: CombatantState,
	budget: int,
	target: CombatantState
) -> void:
	var preferred := target
	if preferred == null or not preferred.is_alive():
		preferred = _pick_chase_target(attacker)
	if preferred == null:
		_grant_floating(attacker, budget)
		_emit_log(
			"%s's attack fails; %d points float (no chase target)."
			% [attacker.display_name, budget]
		)
		return

	var movement_intent := _make_target_movement_intent(
		CombatEnums.MovementIntent.APPROACH_TARGET,
		preferred,
		budget
	)
	var steps_taken := 0
	while steps_taken < budget:
		if GridUtils.is_melee_adjacent(attacker.grid_position, preferred.grid_position):
			break
		var remaining_budget := budget - steps_taken
		var path := _get_live_movement_path(
			attacker,
			movement_intent,
			{},
			remaining_budget
		)
		if path.is_empty() or path.size() > remaining_budget:
			break
		var next_tile: Vector2i = path[0]
		attacker.grid_position = next_tile
		steps_taken += 1
		_emit_move(
			attacker,
			next_tile,
			"%s aggressively advances to %s." % [attacker.display_name, str(next_tile)]
		)

	var leftover := budget - steps_taken
	_grant_floating(attacker, leftover)
	if steps_taken == 0 and leftover > 0:
		_emit_log(
			"%s's melee misses; %d points float." % [attacker.display_name, leftover]
		)
	elif leftover > 0:
		_emit_log(
			"%s has %d floating points left after chasing." % [attacker.display_name, leftover]
		)


func _substitute_block(attacker: CombatantState, budget: int) -> void:
	var block_action := _action_catalog.get(ActionLibrary.BLOCK_ID) as CombatAction
	if block_action == null:
		_grant_floating(attacker, budget)
		_emit_log(
			"%s's melee misses; %d points float." % [attacker.display_name, budget]
		)
		return

	## Instant defensive fallback: activate block window for this timestamp group.
	_active_blocks[attacker.combatant_id] = block_action
	_grant_floating(attacker, maxi(0, budget - 1))
	_emit_block_flash(
		attacker,
		"%s shifts to a defensive stance instead of striking%s."
		% [attacker.display_name, _float_note(maxi(0, budget - 1))]
	)


func _resolve_movement_ticks(ticks: Array[CombatTimelineEvent]) -> void:
	var moving_ids: Dictionary = {}
	for tick in ticks:
		if _is_action_cancelled(tick.combatant_id, tick.queued_action):
			continue
		moving_ids[tick.combatant_id] = true

	var intents: Dictionary = {}
	for tick in ticks:
		if _is_action_cancelled(tick.combatant_id, tick.queued_action):
			continue
		var combatant := _get_combatant(tick.combatant_id)
		if combatant == null or not combatant.is_alive():
			continue
		var queued_action: QueuedCombatAction = tick.queued_action
		var remaining_tiles := maxi(
			0,
			_movement_tile_budget(queued_action) - tick.path_step_index
		)
		if remaining_tiles <= 0:
			continue

		var path := _get_live_movement_path(
			combatant,
			queued_action,
			moving_ids,
			remaining_tiles
		)
		if path.is_empty():
			if not _is_movement_goal_reached(combatant, queued_action):
				_emit_log(
					"%s has no open route and waits." % combatant.display_name
				)
			continue
		if (
			queued_action.movement_intent == CombatEnums.MovementIntent.GO_TO_TILE
			and path.size() > remaining_tiles
		):
			_emit_log(
				"%s cannot finish the detour with %d movement points and waits."
				% [combatant.display_name, remaining_tiles]
			)
			continue

		intents[tick.combatant_id] = {
			"dest": path[0],
			"event": tick,
		}

	if intents.is_empty():
		return

	var claims: Dictionary = {}
	for combatant_id in intents.keys():
		var dest: Vector2i = intents[combatant_id]["dest"]
		if not claims.has(dest):
			claims[dest] = []
		(claims[dest] as Array).append(combatant_id)

	var bumped_ids: Dictionary = {}
	for combatant_id in intents.keys():
		var dest: Vector2i = intents[combatant_id]["dest"]
		var claimants: Array = claims[dest]
		if claimants.size() > 1:
			bumped_ids[combatant_id] = true

	## Resolve occupancy dependencies to a fixed point. If B cannot vacate, then
	## A cannot enter B's tile either; that rejection propagates backward through
	## the chain. Closed cycles and chains ending in an empty tile survive.
	var valid_movers: Dictionary = {}
	for combatant_id in intents.keys():
		if not bumped_ids.has(combatant_id):
			valid_movers[combatant_id] = true

	var removed_dependency := true
	while removed_dependency:
		removed_dependency = false
		var invalid_movers: Array[String] = []
		for combatant_id in valid_movers.keys():
			var dest: Vector2i = intents[combatant_id]["dest"]
			var occupant := _get_combatant_at(dest)
			if (
				occupant != null
				and occupant.combatant_id != combatant_id
				and not valid_movers.has(occupant.combatant_id)
			):
				invalid_movers.append(combatant_id)
		for combatant_id in invalid_movers:
			valid_movers.erase(combatant_id)
			bumped_ids[combatant_id] = true
			removed_dependency = true

	for combatant_id in intents.keys():
		var dest: Vector2i = intents[combatant_id]["dest"]
		var combatant := _get_combatant(combatant_id)
		if combatant == null:
			continue

		if bumped_ids.has(combatant_id):
			_emit_log(
				"%s is blocked at %s — waits for the path to clear."
				% [combatant.display_name, str(dest)]
			)
			continue

		combatant.grid_position = dest
		var event: CombatTimelineEvent = intents[combatant_id]["event"]
		var state_key := _movement_state_key(event.queued_action)
		var steps_taken: int = int(_walk_path_cursor.get(state_key, 0))
		_walk_path_cursor[state_key] = steps_taken + 1
		_emit_move(
			combatant,
			dest,
			"%s steps to %s." % [combatant.display_name, str(dest)]
		)


func _finish_duration(event: CombatTimelineEvent) -> void:
	var combatant := _get_combatant(event.combatant_id)
	if combatant == null:
		return
	var action := event.queued_action.action
	_clear_window_if_matching(event.combatant_id, event.queued_action, "duration")
	if action.is_block():
		if _active_blocks.get(event.combatant_id) == action:
			_active_blocks.erase(event.combatant_id)
		_emit_log("%s ends their defensive stance." % combatant.display_name)
	elif action.is_movement():
		_refund_unfinished_walk(combatant, event.queued_action)
	elif action.technique_type == CombatEnums.TechniqueType.RANGED_LINE:
		_emit_log("%s's Qi Beam dissipates." % combatant.display_name)


func _refund_unfinished_walk(combatant: CombatantState, queued_action: QueuedCombatAction) -> void:
	var tile_budget := _movement_tile_budget(queued_action)
	var state_key := _movement_state_key(queued_action)
	var steps_taken: int = int(_walk_path_cursor.get(state_key, 0))
	_walk_path_cursor.erase(state_key)
	var remaining_tiles: int = maxi(0, tile_budget - steps_taken)
	if remaining_tiles <= 0:
		return
	var points_per_tile: int = 1
	if queued_action.action != null:
		points_per_tile = maxi(1, queued_action.action.duration_points)
	var refund: int = remaining_tiles * points_per_tile
	_grant_floating(combatant, refund)
	_emit_log(
		"%s's Walk ends early (%d points float from unfinished tiles)."
		% [combatant.display_name, refund]
	)


func _apply_teleport(combatant: CombatantState, queued_action: QueuedCombatAction) -> void:
	var destination := queued_action.target_grid_position
	var occupant := _get_combatant_at(destination)
	if occupant != null and occupant.combatant_id != combatant.combatant_id:
		_emit_log(
			"%s fails to Blink — %s occupies %s."
			% [combatant.display_name, occupant.display_name, str(destination)]
		)
		_grant_floating(combatant, queued_action.get_point_cost())
		return
	combatant.grid_position = destination
	_emit_blink(
		combatant,
		destination,
		"%s blinks to %s." % [combatant.display_name, str(destination)]
	)


func _pick_chase_target(attacker: CombatantState) -> CombatantState:
	if not attacker.last_target_id.is_empty():
		var last := _get_combatant(attacker.last_target_id)
		if last != null and last.is_alive():
			return last

	var nearest: CombatantState = null
	var best_dist := 999999
	for combatant in _combatants:
		if combatant.combatant_id == attacker.combatant_id or not combatant.is_alive():
			continue
		if combatant.is_player == attacker.is_player:
			continue
		var dist := GridUtils.manhattan_distance(attacker.grid_position, combatant.grid_position)
		if dist < best_dist:
			best_dist = dist
			nearest = combatant
	return nearest


func _find_target_for_action(
	attacker: CombatantState,
	queued_action: QueuedCombatAction
) -> CombatantState:
	if not queued_action.target_combatant_id.is_empty():
		var explicit := _get_combatant(queued_action.target_combatant_id)
		if explicit != null and explicit.is_alive():
			return explicit

	return _pick_chase_target(attacker)


func _get_live_movement_path(
	mover: CombatantState,
	queued_action: QueuedCombatAction,
	moving_ids: Dictionary,
	remaining_tiles: int
) -> Array[Vector2i]:
	var blocked_tiles: Dictionary = {}
	for combatant in _combatants:
		if (
			not combatant.is_alive()
			or combatant.combatant_id == mover.combatant_id
			or moving_ids.has(combatant.combatant_id)
		):
			continue
		blocked_tiles[combatant.grid_position] = true

	match queued_action.movement_intent:
		CombatEnums.MovementIntent.APPROACH_TARGET:
			var approach_target := _get_movement_target(queued_action)
			if approach_target == null:
				var no_target_path: Array[Vector2i] = []
				return no_target_path
			var adjacent_goals: Dictionary = {}
			for direction in GridUtils.ALL_DIRECTIONS:
				var goal := approach_target.grid_position + direction
				if GridUtils.is_within_bounds(goal, _grid_size):
					adjacent_goals[goal] = true
			return GridUtils.get_shortest_path_to_any(
				mover.grid_position,
				adjacent_goals,
				_grid_size,
				blocked_tiles
			)
		CombatEnums.MovementIntent.RETREAT_FROM_TARGET:
			var retreat_target := _get_movement_target(queued_action)
			if retreat_target == null:
				var no_retreat_path: Array[Vector2i] = []
				return no_retreat_path
			return GridUtils.get_retreat_path(
				mover.grid_position,
				retreat_target.grid_position,
				_grid_size,
				blocked_tiles,
				remaining_tiles
			)
		_:
			return GridUtils.get_shortest_path_avoiding(
				mover.grid_position,
				_get_go_to_tile_goal(queued_action),
				_grid_size,
				blocked_tiles
			)


func _is_movement_goal_reached(
	mover: CombatantState,
	queued_action: QueuedCombatAction
) -> bool:
	match queued_action.movement_intent:
		CombatEnums.MovementIntent.APPROACH_TARGET:
			var approach_target := _get_movement_target(queued_action)
			return (
				approach_target != null
				and GridUtils.is_melee_adjacent(
					mover.grid_position,
					approach_target.grid_position
				)
			)
		CombatEnums.MovementIntent.RETREAT_FROM_TARGET:
			return false
		_:
			return mover.grid_position == _get_go_to_tile_goal(queued_action)


func _get_movement_target(queued_action: QueuedCombatAction) -> CombatantState:
	if queued_action.target_combatant_id.is_empty():
		return null
	var target := _get_combatant(queued_action.target_combatant_id)
	if target != null and target.is_alive():
		return target
	return null


func _make_target_movement_intent(
	intent: CombatEnums.MovementIntent,
	target: CombatantState,
	point_budget: int
) -> QueuedCombatAction:
	var queued_action := QueuedCombatAction.new()
	queued_action.movement_intent = intent
	queued_action.movement_point_budget = point_budget
	queued_action.target_grid_position = target.grid_position
	queued_action.target_combatant_id = target.combatant_id
	return queued_action


func _movement_tile_budget(queued_action: QueuedCombatAction) -> int:
	if queued_action.movement_point_budget > 0:
		return queued_action.movement_point_budget
	return queued_action.movement_path.size()


func _movement_state_key(queued_action: QueuedCombatAction) -> int:
	return queued_action.get_instance_id()


func _get_go_to_tile_goal(queued_action: QueuedCombatAction) -> Vector2i:
	if GridUtils.is_within_bounds(queued_action.target_grid_position, _grid_size):
		return queued_action.target_grid_position
	if not queued_action.movement_path.is_empty():
		return queued_action.movement_path.back()
	return queued_action.target_grid_position


func _get_active_block_factor(combatant_id: String) -> float:
	if not _active_blocks.has(combatant_id):
		return 0.0
	var block_action: CombatAction = _active_blocks[combatant_id]
	if block_action == null:
		return 0.0
	if block_action.block_skill_factor > 0.0:
		return block_action.block_skill_factor
	return BASIC_BLOCK_SKILL_FACTOR


func _grant_floating(combatant: CombatantState, amount: int) -> void:
	if amount <= 0:
		return
	combatant.floating_points += amount


func _float_note(amount: int) -> String:
	if amount <= 0:
		return ""
	return " (%d float)" % amount


func _cancel_action(combatant: CombatantState, queued_action: QueuedCombatAction) -> void:
	_cancelled_actions[combatant.combatant_id] = queued_action


func _is_action_cancelled(combatant_id: String, queued_action: QueuedCombatAction) -> bool:
	if not _cancelled_actions.has(combatant_id):
		return false
	return _cancelled_actions[combatant_id] == queued_action


func _clear_window_if_matching(
	combatant_id: String,
	queued_action: QueuedCombatAction,
	phase: String
) -> void:
	if not _active_windows.has(combatant_id):
		return
	var window: Dictionary = _active_windows[combatant_id]
	if window.get("queued_action") == queued_action and window.get("phase") == phase:
		_active_windows.erase(combatant_id)


func _get_combatant_at(tile: Vector2i) -> CombatantState:
	for combatant in _combatants:
		if combatant.is_alive() and combatant.grid_position == tile:
			return combatant
	return null


func _get_combatant(combatant_id: String) -> CombatantState:
	for combatant in _combatants:
		if combatant.combatant_id == combatant_id:
			return combatant
	return null
