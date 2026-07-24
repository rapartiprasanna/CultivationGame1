class_name CombatTimeline
extends RefCounted

## Deprecated for production (§4.9 step 6): continuous sim uses per-fighter cursors.
## Retained for archived CombatResolutionEngine seed tests.

var events: Array[CombatTimelineEvent] = []


func clear() -> void:
	events.clear()


func build_for_combatant(combatant: CombatantState, turn_duration: float) -> void:
	var merged_queue := _collapse_consecutive_blocks(combatant.queued_actions)
	var cursor_points := 0

	for queued_action in merged_queue:
		if queued_action.action == null:
			continue

		var action := queued_action.action
		var windup_points := action.windup_points
		var duration_points := _get_runtime_duration_points(queued_action)

		_append_event(
			cursor_points,
			CombatEnums.TimelineEventType.WINDUP_START,
			combatant,
			queued_action,
			turn_duration
		)
		cursor_points += windup_points
		_append_event(
			cursor_points,
			CombatEnums.TimelineEventType.WINDUP_END,
			combatant,
			queued_action,
			turn_duration
		)

		if duration_points > 0:
			_append_event(
				cursor_points,
				CombatEnums.TimelineEventType.DURATION_START,
				combatant,
				queued_action,
				turn_duration
			)
			if action.is_movement():
				var points_per_tile: int = maxi(1, action.duration_points)
				var tile_budget: int = _get_movement_tile_budget(queued_action)
				for step_index in tile_budget:
					cursor_points += points_per_tile
					_append_event(
						cursor_points,
						CombatEnums.TimelineEventType.DURATION_TICK,
						combatant,
						queued_action,
						turn_duration,
						step_index
					)
			elif _emits_duration_ticks(action):
				## Sustained effects (e.g. Qi Beam): one tick per duration point.
				for tick_index in duration_points:
					cursor_points += 1
					_append_event(
						cursor_points,
						CombatEnums.TimelineEventType.DURATION_TICK,
						combatant,
						queued_action,
						turn_duration,
						tick_index
					)
			else:
				cursor_points += duration_points
			_append_event(
				cursor_points,
				CombatEnums.TimelineEventType.DURATION_END,
				combatant,
				queued_action,
				turn_duration
			)
		else:
			_append_event(
				cursor_points,
				CombatEnums.TimelineEventType.EXECUTION,
				combatant,
				queued_action,
				turn_duration
			)


func sort_events() -> void:
	events.sort_custom(CombatTimeline._compare_events)


func get_events_at(timestamp_seconds: float, tolerance: float = 0.0001) -> Array[CombatTimelineEvent]:
	var matches: Array[CombatTimelineEvent] = []
	for event in events:
		if absf(event.timestamp_seconds - timestamp_seconds) <= tolerance:
			matches.append(event)
	return matches


func _append_event(
	point_cursor: int,
	event_type: CombatEnums.TimelineEventType,
	combatant: CombatantState,
	queued_action: QueuedCombatAction,
	turn_duration: float,
	path_step_index: int = -1
) -> void:
	var timestamp := TurnPacingCalculator.points_to_seconds(
		point_cursor,
		combatant.swiftness,
		turn_duration
	)
	events.append(CombatTimelineEvent.new(
		timestamp,
		event_type,
		combatant.combatant_id,
		queued_action,
		point_cursor,
		path_step_index
	))


func _get_runtime_duration_points(queued_action: QueuedCombatAction) -> int:
	if queued_action.action.is_movement():
		return (
			_get_movement_tile_budget(queued_action)
			* maxi(1, queued_action.action.duration_points)
		)
	return queued_action.action.duration_points


static func _get_movement_tile_budget(queued_action: QueuedCombatAction) -> int:
	if queued_action.movement_point_budget > 0:
		return queued_action.movement_point_budget
	return queued_action.movement_path.size()


## Techniques that apply an effect once per duration point (beam on the field, etc.).
static func _emits_duration_ticks(action: CombatAction) -> bool:
	return action.technique_type == CombatEnums.TechniqueType.RANGED_LINE


func _collapse_consecutive_blocks(queue: Array[QueuedCombatAction]) -> Array[QueuedCombatAction]:
	var merged_queue: Array[QueuedCombatAction] = []
	var index := 0

	while index < queue.size():
		var current := queue[index]
		if current.action == null or not current.action.is_block():
			merged_queue.append(current)
			index += 1
			continue

		var merged := current.duplicate_shallow()
		var total_block_points := current.action.get_total_point_cost()
		index += 1

		while index < queue.size():
			var next_entry := queue[index]
			if next_entry.action == null or not next_entry.action.is_block():
				break
			total_block_points += next_entry.action.get_total_point_cost()
			index += 1

		merged.action = current.action.duplicate()
		merged.action.duration_points = total_block_points
		merged_queue.append(merged)

	return merged_queue


static func _compare_events(left: CombatTimelineEvent, right: CombatTimelineEvent) -> bool:
	if is_equal_approx(left.timestamp_seconds, right.timestamp_seconds):
		return int(left.event_type) < int(right.event_type)
	return left.timestamp_seconds < right.timestamp_seconds
