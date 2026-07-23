class_name CombatContinuousSimEngine
extends RefCounted

## Direction 2 spike (§4.9 step 1): fixed-timestep continuous sim skeleton.
## Disconnected from TurnManager / CombatResolutionEngine — walk-only, no combat.

## Spike-local keyframe. Do not conflate with CombatPlaybackStep.
class Sample extends RefCounted:
	var tick_index: int = 0
	var time_seconds: float = 0.0
	## combatant_id → Vector2 (tile units)
	var positions: Dictionary = {}


class _FighterCursor extends RefCounted:
	var queue_index: int = 0
	## 0 = need next action, 1 = windup, 2 = duration
	var phase: int = 0
	var phase_elapsed: float = 0.0
	var phase_duration: float = 0.0
	var active_queued: QueuedCombatAction = null
	var time_per_point: float = 0.0
	var move_speed: float = 0.0


const TURN_DURATION: float = TurnPacingCalculator.DEMO_TURN_DURATION_SECONDS
const TICK_COUNT: int = 60

## Includes the t=0 snapshot → length is TICK_COUNT + 1.
var samples: Array = []
## combatant_id → final float position in tile units after simulate().
var final_positions: Dictionary = {}

var _turn_duration: float = TURN_DURATION
var _dt: float = TURN_DURATION / float(TICK_COUNT)
## Spike-local float positions; not written onto CombatantState.
var _positions: Dictionary = {}
var _cursors: Dictionary = {}


func simulate(
	combatants: Array[CombatantState],
	turn_duration: float = TURN_DURATION
) -> void:
	_turn_duration = turn_duration
	_dt = turn_duration / float(TICK_COUNT)
	samples.clear()
	final_positions.clear()
	_positions.clear()
	_cursors.clear()

	for combatant in combatants:
		if combatant == null or combatant.combatant_id.is_empty():
			continue
		_positions[combatant.combatant_id] = Vector2(combatant.grid_position)
		var cursor := _FighterCursor.new()
		var budget := maxi(1, combatant.swiftness)
		cursor.time_per_point = TurnPacingCalculator.get_time_per_point(budget, turn_duration)
		cursor.move_speed = float(budget) / turn_duration
		_cursors[combatant.combatant_id] = cursor

	_record_sample(0, 0.0)

	var ordered := _sorted_combatants(combatants)
	for tick in range(TICK_COUNT):
		for combatant in ordered:
			_advance_fighter(combatant, _dt)
		_record_sample(tick + 1, float(tick + 1) * _dt)

	for combatant_id in _positions.keys():
		final_positions[combatant_id] = _positions[combatant_id]


func get_dt() -> float:
	return _dt


func _sorted_combatants(combatants: Array[CombatantState]) -> Array[CombatantState]:
	var ordered: Array[CombatantState] = []
	for combatant in combatants:
		if combatant != null and not combatant.combatant_id.is_empty():
			ordered.append(combatant)
	ordered.sort_custom(func(a: CombatantState, b: CombatantState) -> bool:
		return a.combatant_id < b.combatant_id
	)
	return ordered


func _record_sample(tick_index: int, time_seconds: float) -> void:
	var sample := Sample.new()
	sample.tick_index = tick_index
	sample.time_seconds = time_seconds
	for combatant_id in _positions.keys():
		sample.positions[combatant_id] = _positions[combatant_id]
	samples.append(sample)


func _advance_fighter(combatant: CombatantState, dt: float) -> void:
	var cursor: _FighterCursor = _cursors[combatant.combatant_id]
	var remaining := dt
	while remaining > 0.0000001:
		if cursor.phase == 0:
			if not _start_next_action(combatant, cursor):
				break
		var phase_left := cursor.phase_duration - cursor.phase_elapsed
		var step := minf(remaining, phase_left)
		if cursor.phase == 2 and _is_active_walk(cursor):
			_integrate_walk(combatant.combatant_id, cursor, step)
		cursor.phase_elapsed += step
		remaining -= step
		if cursor.phase_elapsed + 0.0000001 >= cursor.phase_duration:
			_advance_phase(cursor)


func _start_next_action(combatant: CombatantState, cursor: _FighterCursor) -> bool:
	while cursor.queue_index < combatant.queued_actions.size():
		var queued: QueuedCombatAction = combatant.queued_actions[cursor.queue_index]
		cursor.queue_index += 1
		if queued == null or queued.action == null:
			continue
		cursor.active_queued = queued
		var windup_points := queued.action.windup_points
		if windup_points > 0:
			cursor.phase = 1
			cursor.phase_elapsed = 0.0
			cursor.phase_duration = float(windup_points) * cursor.time_per_point
			return true
		cursor.phase = 2
		cursor.phase_elapsed = 0.0
		cursor.phase_duration = float(_runtime_duration_points(queued)) * cursor.time_per_point
		if cursor.phase_duration <= 0.0:
			cursor.phase = 0
			cursor.active_queued = null
			continue
		return true
	cursor.active_queued = null
	cursor.phase = 0
	return false


func _advance_phase(cursor: _FighterCursor) -> void:
	if cursor.phase == 1:
		cursor.phase = 2
		cursor.phase_elapsed = 0.0
		cursor.phase_duration = float(_runtime_duration_points(cursor.active_queued)) * cursor.time_per_point
		if cursor.phase_duration <= 0.0:
			cursor.phase = 0
			cursor.active_queued = null
		return
	cursor.phase = 0
	cursor.active_queued = null
	cursor.phase_elapsed = 0.0
	cursor.phase_duration = 0.0


func _runtime_duration_points(queued: QueuedCombatAction) -> int:
	if queued == null or queued.action == null:
		return 0
	if queued.action.is_movement():
		var tile_budget := queued.movement_point_budget
		if tile_budget <= 0:
			tile_budget = queued.movement_path.size()
		return tile_budget * maxi(1, queued.action.duration_points)
	return queued.action.duration_points


func _is_active_walk(cursor: _FighterCursor) -> bool:
	if cursor.active_queued == null or cursor.active_queued.action == null:
		return false
	if not cursor.active_queued.action.is_movement():
		return false
	return cursor.active_queued.movement_intent == CombatEnums.MovementIntent.GO_TO_TILE


func _integrate_walk(combatant_id: String, cursor: _FighterCursor, step_dt: float) -> void:
	var position: Vector2 = _positions[combatant_id]
	var target := Vector2(cursor.active_queued.target_grid_position)
	var to_target := target - position
	var distance := to_target.length()
	if distance <= 0.000001:
		_positions[combatant_id] = target
		return
	var step := cursor.move_speed * step_dt
	if step >= distance:
		_positions[combatant_id] = target
	else:
		_positions[combatant_id] = position + to_target * (step / distance)
