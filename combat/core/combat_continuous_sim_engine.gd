class_name CombatContinuousSimEngine
extends RefCounted

## Direction 2 §4.9 continuous sim (production resolve via CombatTurnManager).
## Playback: `CombatContinuousPlayback`.
##
## Position convention: float positions are **integer tile coords as floats**
## (e.g. tile (2,0) → Vector2(2, 0)), not tile centers. Matches grid_position /
## target_grid_position. GO_TO_TILE steers toward that point.
##
## HP: mutates `CombatantState.current_health` via `apply_damage` during simulate.
## Floating: mutates `CombatantState.floating_points` during the turn (grants / spends);
## cleared at end of simulate like TurnManager._finalize_turn. Prefer combat_events
## (`float_grant` / `float_spend` / `float_expire`) for assertions after simulate.
## After simulate, syncs each combatant's `grid_position` (and optional `world_position`)
## from float positions. Tests should use dedicated combatant instances.

## Keyframe sample. Do not conflate with CombatPlaybackStep.
class Sample extends RefCounted:
	var tick_index: int = 0
	var time_seconds: float = 0.0
	## combatant_id → Vector2 (tile units)
	var positions: Dictionary = {}


## Discrete combat event for playback / assertions (not CombatPlaybackStep VFX).
class CombatEvent extends RefCounted:
	var tick_index: int = 0
	## hit | miss | beam_hit | beam_empty | interrupt | block_start | block_end |
	## float_grant | float_spend | float_expire | substitute_walk | substitute_block |
	## blink | teleport
	var kind: String = ""
	var attacker_id: String = ""
	var defender_id: String = ""
	var damage: int = 0
	var blocked: bool = false
	## True on hit/beam_hit when an interrupt was applied to the defender.
	var interrupted: bool = false
	## "windup" | "duration" on interrupt events / interrupted hits.
	var interrupt_phase: String = ""
	## Points granted / spent / expired / leftover (also set on interrupt refunds).
	var float_amount: int = 0
	## Deprecated alias of float_amount (interrupt refunds); kept for older assertions.
	var float_refund_stub: int = 0
	## Blink/teleport landing (tile units). Unset for other kinds.
	var to_position: Vector2 = Vector2.ZERO


class _FighterCursor extends RefCounted:
	var queue_index: int = 0
	## 0 = need next action, 1 = windup, 2 = duration
	var phase: int = 0
	var phase_elapsed: float = 0.0
	var phase_duration: float = 0.0
	var active_queued: QueuedCombatAction = null
	var time_per_point: float = 0.0
	var move_speed: float = 0.0
	## Duration phase still open but steering stopped (goal reached); leftover → floating.
	var move_goal_reached: bool = false
	## Windup interrupt: idle remaining windup, skip execution / duration.
	var cancelled_windup: bool = false
	## Beam: pulses fired so far during this duration phase.
	var beam_pulses_fired: int = 0


const TURN_DURATION: float = TurnPacingCalculator.DEMO_TURN_DURATION_SECONDS
const TICK_COUNT: int = 60
## Circle body radius in tile units (§4.2 / §4.4).
const BODY_RADIUS: float = 0.45
const MIN_SEPARATION: float = BODY_RADIUS * 2.0
## Punch Euclidean hit / stop band (§4.5).
const PUNCH_RANGE: float = 1.5
## Beam point-to-segment hit radius (§4.5).
const BEAM_HIT_RADIUS: float = 0.5
## Matches CombatResolutionEngine when block_skill_factor is unset.
const BASIC_BLOCK_SKILL_FACTOR: float = 0.45
## One floating / substitution step ≈ one tile of continuous travel (production tile step).
const FLOAT_STEP_TILES: float = 1.0
const _EPS: float = 0.000001

## Includes the t=0 snapshot → length is TICK_COUNT + 1.
var samples: Array = []
## Discrete combat events in sim order (hits, misses, interrupts, block windows, floats).
var combat_events: Array = []
## combatant_id → final float position in tile units after simulate().
var final_positions: Dictionary = {}

var _turn_duration: float = TURN_DURATION
var _dt: float = TURN_DURATION / float(TICK_COUNT)
## Runtime float positions; synced onto CombatantState after simulate().
var _positions: Dictionary = {}
var _cursors: Dictionary = {}
var _ordered_ids: PackedStringArray = PackedStringArray()
var _combatants_by_id: Dictionary = {}
var _ordered_combatants: Array[CombatantState] = []
## combatant_id → CombatAction while duration block window is open.
var _active_blocks: Dictionary = {}
## Jobs collected during a tick; snapshot-then-apply like production.
var _pending_damage_jobs: Array[Dictionary] = []
var _event_tick: int = 0
var _grid_size: Vector2i = Vector2i(8, 8)


func simulate(
	combatants: Array[CombatantState],
	turn_duration: float = TURN_DURATION,
	arena_grid_size: Vector2i = Vector2i(8, 8)
) -> void:
	_turn_duration = turn_duration
	_dt = turn_duration / float(TICK_COUNT)
	_grid_size = arena_grid_size if arena_grid_size.x > 0 and arena_grid_size.y > 0 else Vector2i(8, 8)
	samples.clear()
	combat_events.clear()
	final_positions.clear()
	_positions.clear()
	_cursors.clear()
	_combatants_by_id.clear()
	_ordered_combatants.clear()
	_active_blocks.clear()
	_pending_damage_jobs.clear()
	_ordered_ids = PackedStringArray()
	_event_tick = 0

	var ordered := _sorted_combatants(combatants)
	_ordered_combatants = ordered
	for combatant in ordered:
		## Same-turn floating accrues during resolution; planning starts at 0.
		combatant.floating_points = 0
		var start_pos := _clamp_to_grid(Vector2(combatant.grid_position))
		_positions[combatant.combatant_id] = start_pos
		_combatants_by_id[combatant.combatant_id] = combatant
		var cursor := _FighterCursor.new()
		var budget := maxi(1, combatant.swiftness)
		cursor.time_per_point = TurnPacingCalculator.get_time_per_point(budget, turn_duration)
		cursor.move_speed = float(budget) / turn_duration
		_cursors[combatant.combatant_id] = cursor
		_ordered_ids.append(combatant.combatant_id)

	## Deterministic damage RNG for same inputs → same combat_events / HP.
	seed(_scenario_seed())

	_record_sample(0, 0.0)

	for tick in range(TICK_COUNT):
		_event_tick = tick + 1
		_pending_damage_jobs.clear()
		for combatant in ordered:
			if combatant.is_alive():
				_advance_fighter(combatant, _dt)
		_resolve_pending_damage()
		_resolve_separation()
		_clamp_all_positions()
		_record_sample(tick + 1, float(tick + 1) * _dt)

	for combatant_id in _positions.keys():
		final_positions[combatant_id] = _positions[combatant_id]

	_sync_combatant_positions()

	## Mirror TurnManager._finalize_turn: floating expires after the resolution turn.
	_expire_floating_points()


func get_dt() -> float:
	return _dt


func _scenario_seed() -> int:
	var acc := 1
	for combatant_id in _ordered_ids:
		acc = int((acc * 31 + combatant_id.hash()) & 0x7fffffff)
	return acc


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


func _record_event(
	kind: String,
	attacker_id: String = "",
	defender_id: String = "",
	damage: int = 0,
	blocked: bool = false,
	interrupted: bool = false,
	interrupt_phase: String = "",
	float_amount: int = 0,
	to_position: Vector2 = Vector2.ZERO
) -> CombatEvent:
	var event := CombatEvent.new()
	event.tick_index = _event_tick
	event.kind = kind
	event.attacker_id = attacker_id
	event.defender_id = defender_id
	event.damage = damage
	event.blocked = blocked
	event.interrupted = interrupted
	event.interrupt_phase = interrupt_phase
	event.float_amount = float_amount
	event.float_refund_stub = float_amount
	event.to_position = to_position
	combat_events.append(event)
	return event


func _sync_combatant_positions() -> void:
	for combatant in _ordered_combatants:
		if combatant == null or not _positions.has(combatant.combatant_id):
			continue
		var pos: Vector2 = _positions[combatant.combatant_id]
		combatant.world_position = pos
		combatant.grid_position = Vector2i(roundi(pos.x), roundi(pos.y))


func _clamp_to_grid(pos: Vector2) -> Vector2:
	var max_x := float(maxi(0, _grid_size.x - 1))
	var max_y := float(maxi(0, _grid_size.y - 1))
	return Vector2(clampf(pos.x, 0.0, max_x), clampf(pos.y, 0.0, max_y))


func _clamp_all_positions() -> void:
	for combatant_id in _ordered_ids:
		_positions[combatant_id] = _clamp_to_grid(_positions[combatant_id] as Vector2)


func _advance_fighter(combatant: CombatantState, dt: float) -> void:
	var cursor: _FighterCursor = _cursors[combatant.combatant_id]
	var remaining := dt
	while remaining > _EPS:
		if cursor.phase == 0:
			if not _start_next_action(combatant, cursor):
				break
		var phase_left := cursor.phase_duration - cursor.phase_elapsed
		var step := minf(remaining, phase_left)
		if (
			cursor.phase == 2
			and _is_active_movement(cursor)
			and not cursor.move_goal_reached
			and not cursor.cancelled_windup
		):
			_integrate_movement(combatant.combatant_id, cursor, step)
		cursor.phase_elapsed += step
		remaining -= step

		if cursor.phase == 2 and _is_beam_action(cursor.active_queued):
			_try_beam_pulses(combatant, cursor)

		## Goal reached mid-duration: stop steering; leftover point-time → floating.
		if (
			cursor.phase == 2
			and cursor.move_goal_reached
			and cursor.phase_elapsed + _EPS < cursor.phase_duration
		):
			_refund_and_end_move(combatant.combatant_id, cursor)
			continue
		if cursor.phase_elapsed + _EPS >= cursor.phase_duration:
			_advance_phase(combatant, cursor)


func _start_next_action(combatant: CombatantState, cursor: _FighterCursor) -> bool:
	while cursor.queue_index < combatant.queued_actions.size():
		var queued: QueuedCombatAction = combatant.queued_actions[cursor.queue_index]
		cursor.queue_index += 1
		if queued == null or queued.action == null:
			continue

		## Optional merge of consecutive basic blocks into one duration window.
		if queued.action.is_block():
			queued = _merge_consecutive_blocks(combatant, cursor, queued)

		cursor.active_queued = queued
		cursor.move_goal_reached = false
		cursor.cancelled_windup = false
		cursor.beam_pulses_fired = 0
		var windup_points := queued.action.windup_points
		if windup_points > 0:
			cursor.phase = 1
			cursor.phase_elapsed = 0.0
			cursor.phase_duration = float(windup_points) * cursor.time_per_point
			return true
		_enter_duration(combatant, cursor, queued)
		if cursor.phase == 0:
			## Zero-duration non-execution (shouldn't happen) or immediate move refund.
			continue
		return true
	cursor.active_queued = null
	cursor.phase = 0
	return false


func _merge_consecutive_blocks(
	combatant: CombatantState,
	cursor: _FighterCursor,
	first: QueuedCombatAction
) -> QueuedCombatAction:
	var total_duration := first.action.duration_points
	while cursor.queue_index < combatant.queued_actions.size():
		var next_q: QueuedCombatAction = combatant.queued_actions[cursor.queue_index]
		if next_q == null or next_q.action == null or not next_q.action.is_block():
			break
		total_duration += next_q.action.duration_points
		cursor.queue_index += 1
	if total_duration == first.action.duration_points:
		return first
	var merged := first.duplicate_shallow()
	merged.action = first.action.duplicate()
	merged.action.duration_points = total_duration
	return merged


func _enter_duration(
	combatant: CombatantState,
	cursor: _FighterCursor,
	queued: QueuedCombatAction
) -> void:
	cursor.phase = 2
	cursor.phase_elapsed = 0.0
	cursor.phase_duration = float(_runtime_duration_points(queued)) * cursor.time_per_point
	cursor.move_goal_reached = false
	cursor.beam_pulses_fired = 0
	if cursor.phase_duration <= 0.0:
		## Instant execution at windup end / zero-duration technique.
		_execute_instant(combatant, cursor, queued)
		cursor.phase = 0
		cursor.active_queued = null
		return
	if queued.action.is_block():
		_active_blocks[combatant.combatant_id] = queued.action
		_record_event("block_start", combatant.combatant_id, combatant.combatant_id)
	if _is_active_movement(cursor) and _movement_goal_already_met(combatant.combatant_id, cursor):
		cursor.move_goal_reached = true
		_refund_and_end_move(combatant.combatant_id, cursor)


func _advance_phase(combatant: CombatantState, cursor: _FighterCursor) -> void:
	if cursor.phase == 1:
		if cursor.cancelled_windup:
			## Spec: idle remaining windup (already elapsed); skip duration; next action.
			cursor.phase = 0
			cursor.active_queued = null
			cursor.cancelled_windup = false
			cursor.phase_elapsed = 0.0
			cursor.phase_duration = 0.0
			return
		var queued := cursor.active_queued
		_enter_duration(combatant, cursor, queued)
		return
	## Duration end.
	_finish_duration(combatant, cursor)
	cursor.phase = 0
	cursor.active_queued = null
	cursor.phase_elapsed = 0.0
	cursor.phase_duration = 0.0
	cursor.move_goal_reached = false
	cursor.beam_pulses_fired = 0


func _finish_duration(combatant: CombatantState, cursor: _FighterCursor) -> void:
	if cursor.active_queued == null or cursor.active_queued.action == null:
		return
	var action := cursor.active_queued.action
	if action.is_block():
		if _active_blocks.get(combatant.combatant_id) == action:
			_active_blocks.erase(combatant.combatant_id)
		_record_event("block_end", combatant.combatant_id, combatant.combatant_id)


func _execute_instant(
	combatant: CombatantState,
	cursor: _FighterCursor,
	queued: QueuedCombatAction
) -> void:
	if queued == null or queued.action == null or cursor.cancelled_windup:
		return
	match queued.action.technique_type:
		CombatEnums.TechniqueType.MELEE:
			_enqueue_melee_job(combatant, queued)
		CombatEnums.TechniqueType.RANGED_LINE:
			## Instant beam (duration 0): single pulse weighted by windup.
			_enqueue_beam_jobs(combatant, queued, maxi(1, queued.action.windup_points))
		CombatEnums.TechniqueType.TELEPORT:
			_apply_teleport(combatant, queued)
		_:
			pass


## Blink: snap to target at windup end (duration 0). Occupied landings resolve to
## the nearest free point within separation (§4.4); nowhere free → stay + float refund.
func _apply_teleport(combatant: CombatantState, queued: QueuedCombatAction) -> void:
	var desired := _clamp_to_grid(Vector2(queued.target_grid_position))
	var landing: Variant = _find_free_blink_landing(combatant.combatant_id, desired)
	if landing == null:
		var stay: Vector2 = _positions[combatant.combatant_id] as Vector2
		_grant_floating(combatant, queued.get_point_cost())
		_record_event(
			"blink",
			combatant.combatant_id,
			"",
			0,
			false,
			false,
			"",
			queued.get_point_cost(),
			stay
		)
		return
	var land_pos: Vector2 = landing as Vector2
	_positions[combatant.combatant_id] = land_pos
	_record_event(
		"blink",
		combatant.combatant_id,
		"",
		0,
		false,
		false,
		"",
		0,
		land_pos
	)


## Returns Vector2 landing, or null if no free point exists (stay put).
func _find_free_blink_landing(mover_id: String, desired: Vector2) -> Variant:
	var goal := _clamp_to_grid(desired)
	if not _would_overlap(mover_id, goal):
		return goal

	var best: Variant = null
	var best_dist := INF
	## Deterministic spiral: increasing radius, angle samples proportional to circumference.
	for radius_i in range(1, 48):
		var radius := float(radius_i) * 0.25
		var sample_count := maxi(8, int(ceil(radius * TAU / 0.25)))
		for sample_i in range(sample_count):
			var angle := TAU * float(sample_i) / float(sample_count)
			var candidate := _clamp_to_grid(
				goal + Vector2(cos(angle), sin(angle)) * radius
			)
			if _would_overlap(mover_id, candidate):
				continue
			var dist := candidate.distance_to(goal)
			if dist + _EPS < best_dist:
				best_dist = dist
				best = candidate
		if best != null:
			return best
	return null


func _try_beam_pulses(combatant: CombatantState, cursor: _FighterCursor) -> void:
	if cursor.active_queued == null or cursor.active_queued.action == null:
		return
	if cursor.time_per_point <= _EPS:
		return
	var total_pulses := cursor.active_queued.action.duration_points
	while cursor.beam_pulses_fired < total_pulses:
		var next_at := float(cursor.beam_pulses_fired + 1) * cursor.time_per_point
		if cursor.phase_elapsed + _EPS < next_at:
			break
		cursor.beam_pulses_fired += 1
		_enqueue_beam_jobs(combatant, cursor.active_queued, 1)


func _enqueue_melee_job(attacker: CombatantState, queued: QueuedCombatAction) -> void:
	var target := _find_melee_target(attacker, queued)
	if target == null:
		_record_event("miss", attacker.combatant_id, "", 0)
		_apply_out_of_range_substitution(attacker, queued, null)
		return
	if not _in_punch_range(attacker.combatant_id, target.combatant_id):
		_try_close_with_floating(attacker, target)
		if not _in_punch_range(attacker.combatant_id, target.combatant_id):
			_record_event("miss", attacker.combatant_id, target.combatant_id, 0)
			_apply_out_of_range_substitution(attacker, queued, target)
			return
	_pending_damage_jobs.append({
		"attacker": attacker,
		"target": target,
		"queued_action": queued,
		"attack_points": maxi(1, queued.action.windup_points),
		"is_beam": false,
	})


func _in_punch_range(attacker_id: String, target_id: String) -> bool:
	if not _positions.has(attacker_id) or not _positions.has(target_id):
		return false
	var attacker_pos: Vector2 = _positions[attacker_id]
	var target_pos: Vector2 = _positions[target_id]
	return attacker_pos.distance_to(target_pos) <= PUNCH_RANGE + _EPS


func _enqueue_beam_jobs(
	attacker: CombatantState,
	queued: QueuedCombatAction,
	attack_points: int
) -> void:
	if queued.action == null:
		return
	var origin: Vector2 = _positions[attacker.combatant_id]
	var dir := Vector2(queued.beam_direction)
	if dir.length_squared() <= _EPS * _EPS:
		_record_event("beam_empty", attacker.combatant_id)
		return
	var length := float(queued.action.beam_length_tiles)
	var segment_end := origin + dir.normalized() * length
	var hit_any := false
	for combatant in _ordered_combatants:
		if not combatant.is_alive() or combatant.combatant_id == attacker.combatant_id:
			continue
		var pos: Vector2 = _positions[combatant.combatant_id]
		if _point_to_segment_distance(pos, origin, segment_end) > BEAM_HIT_RADIUS + _EPS:
			continue
		hit_any = true
		_pending_damage_jobs.append({
			"attacker": attacker,
			"target": combatant,
			"queued_action": queued,
			"attack_points": attack_points,
			"is_beam": true,
		})
	if not hit_any:
		_record_event("beam_empty", attacker.combatant_id)


func _resolve_pending_damage() -> void:
	if _pending_damage_jobs.is_empty():
		return
	## Snapshot all hits before applying so mutual KOs / same-tick clashes work.
	var results: Array[Dictionary] = []
	for job in _pending_damage_jobs:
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
			"blocked": block_factor > 0.0,
			"is_beam": bool(job.get("is_beam", false)),
		})

	for result in results:
		var attacker: CombatantState = result["attacker"]
		var target: CombatantState = result["target"]
		var queued_action: QueuedCombatAction = result["queued_action"]
		var damage: int = result["damage"]
		target.apply_damage(damage)
		attacker.last_target_id = target.combatant_id
		var kind := "beam_hit" if result["is_beam"] else "hit"
		var hit_event := _record_event(
			kind,
			attacker.combatant_id,
			target.combatant_id,
			damage,
			result["blocked"]
		)
		var interrupt_phase := _try_interrupt(attacker, target, queued_action)
		if not interrupt_phase.is_empty():
			hit_event.interrupted = true
			hit_event.interrupt_phase = interrupt_phase

	_pending_damage_jobs.clear()


## Returns interrupt phase ("windup" / "duration") or "" if none.
func _try_interrupt(
	attacker: CombatantState,
	target: CombatantState,
	attack_queued: QueuedCombatAction
) -> String:
	if attack_queued.action == null:
		return ""
	var cursor: _FighterCursor = _cursors.get(target.combatant_id)
	if cursor == null or cursor.active_queued == null or cursor.active_queued.action == null:
		return ""
	if cursor.phase != 1 and cursor.phase != 2:
		return ""
	if cursor.cancelled_windup:
		return ""

	var interrupt_value: int = attack_queued.action.interrupt_value
	var stability: int = cursor.active_queued.action.stability
	if interrupt_value <= stability:
		return ""

	if cursor.phase == 1:
		## Full cancel; idle remaining windup; duration budget → floating.
		var duration_refund := _duration_point_budget(cursor.active_queued)
		_grant_floating(target, duration_refund)
		cursor.cancelled_windup = true
		_record_event(
			"interrupt",
			attacker.combatant_id,
			target.combatant_id,
			0,
			false,
			true,
			"windup",
			duration_refund
		)
		return "windup"

	## Duration interrupt: partial + float refund (floor); advance queue immediately.
	var refund := _interrupt_duration(target, cursor)
	_record_event(
		"interrupt",
		attacker.combatant_id,
		target.combatant_id,
		0,
		false,
		true,
		"duration",
		refund
	)
	return "duration"


func _interrupt_duration(combatant: CombatantState, cursor: _FighterCursor) -> int:
	var queued := cursor.active_queued
	var action := queued.action
	var refund := 0

	if action.is_movement():
		var leftover_time := maxf(0.0, cursor.phase_duration - cursor.phase_elapsed)
		if cursor.time_per_point > _EPS:
			refund = int(floor(leftover_time / cursor.time_per_point))
	elif action.is_block():
		_active_blocks.erase(combatant.combatant_id)
		_record_event("block_end", combatant.combatant_id, combatant.combatant_id)
		refund = 0
	elif action.technique_type == CombatEnums.TechniqueType.RANGED_LINE:
		refund = maxi(0, action.duration_points - cursor.beam_pulses_fired)
	else:
		var leftover_time := maxf(0.0, cursor.phase_duration - cursor.phase_elapsed)
		if cursor.time_per_point > _EPS:
			refund = int(floor(leftover_time / cursor.time_per_point))

	_grant_floating(combatant, refund)
	cursor.phase = 0
	cursor.active_queued = null
	cursor.phase_elapsed = 0.0
	cursor.phase_duration = 0.0
	cursor.move_goal_reached = false
	cursor.beam_pulses_fired = 0
	cursor.cancelled_windup = false
	return refund


func _duration_point_budget(queued_action: QueuedCombatAction) -> int:
	if queued_action == null or queued_action.action == null:
		return 0
	if queued_action.action.is_movement():
		return _runtime_duration_points(queued_action)
	return maxi(0, queued_action.action.duration_points)


func _grant_floating(combatant: CombatantState, amount: int) -> void:
	if amount <= 0 or combatant == null:
		return
	combatant.floating_points += amount
	_record_event("float_grant", combatant.combatant_id, "", 0, false, false, "", amount)


func _spend_floating(combatant: CombatantState, amount: int = 1) -> bool:
	if combatant == null or amount <= 0 or combatant.floating_points < amount:
		return false
	combatant.floating_points -= amount
	_record_event("float_spend", combatant.combatant_id, "", 0, false, false, "", amount)
	return true


func _expire_floating_points() -> void:
	for combatant in _ordered_combatants:
		if combatant == null:
			continue
		var leftover := combatant.floating_points
		if leftover > 0:
			_record_event(
				"float_expire",
				combatant.combatant_id,
				"",
				0,
				false,
				false,
				"",
				leftover
			)
		combatant.floating_points = 0


func _try_close_with_floating(attacker: CombatantState, target: CombatantState) -> void:
	## Production: spend 1 floating point per tile step toward target, then re-check range.
	while attacker.floating_points > 0:
		if _in_punch_range(attacker.combatant_id, target.combatant_id):
			return
		if not _step_toward_target(attacker.combatant_id, target.combatant_id, FLOAT_STEP_TILES):
			return
		_spend_floating(attacker, 1)


func _apply_out_of_range_substitution(
	attacker: CombatantState,
	queued_action: QueuedCombatAction,
	target: CombatantState
) -> void:
	var budget: int = queued_action.get_point_cost()
	if budget <= 0:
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
		_record_event(
			"substitute_walk",
			attacker.combatant_id,
			"",
			0,
			false,
			false,
			"",
			budget
		)
		return

	var steps_taken := 0
	while steps_taken < budget:
		if _in_punch_range(attacker.combatant_id, preferred.combatant_id):
			break
		if not _step_toward_target(
			attacker.combatant_id,
			preferred.combatant_id,
			FLOAT_STEP_TILES
		):
			break
		steps_taken += 1

	var leftover := budget - steps_taken
	_grant_floating(attacker, leftover)
	_record_event(
		"substitute_walk",
		attacker.combatant_id,
		preferred.combatant_id,
		0,
		false,
		false,
		"",
		leftover
	)


func _substitute_block(attacker: CombatantState, budget: int) -> void:
	var block_action := ActionLibrary.create_block()
	## Instant defensive fallback: open block for the rest of the turn (production spirit).
	_active_blocks[attacker.combatant_id] = block_action
	_record_event("block_start", attacker.combatant_id, attacker.combatant_id)
	var leftover := maxi(0, budget - 1)
	_grant_floating(attacker, leftover)
	_record_event(
		"substitute_block",
		attacker.combatant_id,
		attacker.combatant_id,
		0,
		false,
		false,
		"",
		leftover
	)


func _pick_chase_target(attacker: CombatantState) -> CombatantState:
	return _find_melee_target(attacker, QueuedCombatAction.new())


func _step_toward_target(
	mover_id: String,
	target_id: String,
	step_len: float
) -> bool:
	if not _positions.has(mover_id) or not _positions.has(target_id):
		return false
	if step_len <= _EPS:
		return false
	var pos: Vector2 = _positions[mover_id]
	var goal: Vector2 = _positions[target_id]
	var to_goal := goal - pos
	var distance := to_goal.length()
	if distance <= _EPS:
		return false
	## Do not overshoot into the punch band / target body.
	var max_approach := maxf(0.0, distance - PUNCH_RANGE)
	var travel := minf(step_len, max_approach if max_approach > _EPS else distance)
	if travel <= _EPS:
		return false
	var desired := to_goal.normalized() * travel
	var new_pos := _try_move_with_slide(
		mover_id,
		pos,
		desired,
		goal,
		CombatEnums.MovementIntent.APPROACH_TARGET
	)
	if new_pos.distance_to(pos) <= _EPS:
		return false
	_positions[mover_id] = new_pos
	return true


func _get_active_block_factor(combatant_id: String) -> float:
	if not _active_blocks.has(combatant_id):
		return 0.0
	var block_action: CombatAction = _active_blocks[combatant_id]
	if block_action == null:
		return 0.0
	if block_action.block_skill_factor > 0.0:
		return block_action.block_skill_factor
	return BASIC_BLOCK_SKILL_FACTOR


func _find_melee_target(
	attacker: CombatantState,
	queued: QueuedCombatAction
) -> CombatantState:
	if not queued.target_combatant_id.is_empty():
		var explicit: CombatantState = _combatants_by_id.get(queued.target_combatant_id)
		if explicit != null and explicit.is_alive():
			return explicit
	## Auto-target: nearest living foe (opposite is_player).
	var nearest: CombatantState = null
	var best_dist := INF
	var attacker_pos: Vector2 = _positions[attacker.combatant_id]
	for combatant in _ordered_combatants:
		if combatant.combatant_id == attacker.combatant_id or not combatant.is_alive():
			continue
		if combatant.is_player == attacker.is_player:
			continue
		var dist := attacker_pos.distance_to(_positions[combatant.combatant_id] as Vector2)
		if dist < best_dist:
			best_dist = dist
			nearest = combatant
	return nearest


func _is_beam_action(queued: QueuedCombatAction) -> bool:
	return (
		queued != null
		and queued.action != null
		and queued.action.technique_type == CombatEnums.TechniqueType.RANGED_LINE
	)


func _point_to_segment_distance(point: Vector2, seg_a: Vector2, seg_b: Vector2) -> float:
	var ab := seg_b - seg_a
	var ab_len_sq := ab.length_squared()
	if ab_len_sq <= _EPS * _EPS:
		return point.distance_to(seg_a)
	var t := clampf((point - seg_a).dot(ab) / ab_len_sq, 0.0, 1.0)
	return point.distance_to(seg_a + ab * t)


func _runtime_duration_points(queued: QueuedCombatAction) -> int:
	if queued == null or queued.action == null:
		return 0
	if queued.action.is_movement():
		var tile_budget := queued.movement_point_budget
		if tile_budget <= 0:
			tile_budget = queued.movement_path.size()
		return tile_budget * maxi(1, queued.action.duration_points)
	return queued.action.duration_points


func _is_active_movement(cursor: _FighterCursor) -> bool:
	if cursor.active_queued == null or cursor.active_queued.action == null:
		return false
	return cursor.active_queued.action.is_movement()


func _movement_goal_already_met(combatant_id: String, cursor: _FighterCursor) -> bool:
	var intent := cursor.active_queued.movement_intent
	match intent:
		CombatEnums.MovementIntent.GO_TO_TILE:
			var goal := Vector2(cursor.active_queued.target_grid_position)
			return _positions[combatant_id].distance_to(goal) <= _EPS
		CombatEnums.MovementIntent.APPROACH_TARGET:
			var target_pos: Variant = _target_position(cursor)
			if target_pos == null:
				return true
			return _positions[combatant_id].distance_to(target_pos as Vector2) <= PUNCH_RANGE
		CombatEnums.MovementIntent.RETREAT_FROM_TARGET:
			return false
	return false


func _refund_and_end_move(combatant_id: String, cursor: _FighterCursor) -> void:
	## Floor leftover move point-time into floating (same spirit as production unfinished walk).
	var leftover_time := maxf(0.0, cursor.phase_duration - cursor.phase_elapsed)
	if cursor.time_per_point > _EPS and leftover_time > _EPS:
		var refund := int(floor(leftover_time / cursor.time_per_point))
		var combatant_for_grant: CombatantState = _combatants_by_id.get(combatant_id)
		if combatant_for_grant != null:
			_grant_floating(combatant_for_grant, refund)
	cursor.phase_elapsed = cursor.phase_duration
	var combatant: CombatantState = _combatants_by_id.get(combatant_id)
	if combatant != null:
		_advance_phase(combatant, cursor)
	else:
		cursor.phase = 0
		cursor.active_queued = null


func _target_position(cursor: _FighterCursor) -> Variant:
	var target_id := cursor.active_queued.target_combatant_id
	if target_id.is_empty() or not _positions.has(target_id):
		return null
	return _positions[target_id] as Vector2


func _steering_goal(combatant_id: String, cursor: _FighterCursor) -> Variant:
	## Returns Vector2 goal, or null if no valid goal / should idle.
	match cursor.active_queued.movement_intent:
		CombatEnums.MovementIntent.GO_TO_TILE:
			return Vector2(cursor.active_queued.target_grid_position)
		CombatEnums.MovementIntent.APPROACH_TARGET:
			return _target_position(cursor)
		CombatEnums.MovementIntent.RETREAT_FROM_TARGET:
			var target_pos: Variant = _target_position(cursor)
			if target_pos == null:
				return null
			var pos: Vector2 = _positions[combatant_id]
			var away: Vector2 = pos - (target_pos as Vector2)
			if away.length_squared() <= _EPS * _EPS:
				## Coincident: pick a deterministic axis push (id-stable via x preference).
				away = Vector2(1.0, 0.0)
			## Far virtual goal along escape ray — steer maximizes distance this tick.
			return pos + away.normalized() * 1000.0
	return null


func _integrate_movement(combatant_id: String, cursor: _FighterCursor, step_dt: float) -> void:
	var position: Vector2 = _positions[combatant_id]
	var intent := cursor.active_queued.movement_intent

	if intent == CombatEnums.MovementIntent.APPROACH_TARGET:
		var target_pos: Variant = _target_position(cursor)
		if target_pos == null:
			cursor.move_goal_reached = true
			return
		if position.distance_to(target_pos as Vector2) <= PUNCH_RANGE:
			cursor.move_goal_reached = true
			return

	var goal: Variant = _steering_goal(combatant_id, cursor)
	if goal == null:
		return

	var goal_v: Vector2 = goal as Vector2
	var to_goal: Vector2 = goal_v - position
	var distance := to_goal.length()
	if intent == CombatEnums.MovementIntent.GO_TO_TILE and distance <= _EPS:
		_positions[combatant_id] = goal_v
		cursor.move_goal_reached = true
		return

	var step_len := cursor.move_speed * step_dt
	if step_len <= _EPS:
		return

	## Cap GO_TO_TILE / APPROACH so we do not overshoot the goal / punch band.
	if intent == CombatEnums.MovementIntent.GO_TO_TILE:
		step_len = minf(step_len, distance)
	elif intent == CombatEnums.MovementIntent.APPROACH_TARGET:
		var dist_to_target := position.distance_to(goal_v)
		var max_approach := maxf(0.0, dist_to_target - PUNCH_RANGE)
		step_len = minf(step_len, max_approach)
		if step_len <= _EPS:
			cursor.move_goal_reached = true
			return

	if to_goal.length_squared() <= _EPS * _EPS:
		return
	var desired_delta := to_goal.normalized() * step_len
	var new_pos := _try_move_with_slide(combatant_id, position, desired_delta, goal_v, intent)
	_positions[combatant_id] = new_pos

	if intent == CombatEnums.MovementIntent.GO_TO_TILE:
		if new_pos.distance_to(goal_v) <= _EPS:
			_positions[combatant_id] = goal_v
			cursor.move_goal_reached = true
	elif intent == CombatEnums.MovementIntent.APPROACH_TARGET:
		if new_pos.distance_to(goal_v) <= PUNCH_RANGE:
			cursor.move_goal_reached = true


func _try_move_with_slide(
	combatant_id: String,
	position: Vector2,
	desired_delta: Vector2,
	goal: Vector2,
	intent: CombatEnums.MovementIntent
) -> Vector2:
	var direct := position + desired_delta
	if not _would_overlap(combatant_id, direct):
		return direct

	## Perpendicular slide candidates (deterministic order: +90° then −90°).
	var step_len := desired_delta.length()
	if step_len <= _EPS:
		return position
	var dir := desired_delta / step_len
	var perp_a := Vector2(-dir.y, dir.x) * step_len
	var perp_b := Vector2(dir.y, -dir.x) * step_len

	var cand_a := position + perp_a
	var cand_b := position + perp_b
	var a_ok := not _would_overlap(combatant_id, cand_a)
	var b_ok := not _would_overlap(combatant_id, cand_b)

	if not a_ok and not b_ok:
		## Fully enclosed — wait (no penetration).
		return position
	if a_ok and not b_ok:
		return cand_a
	if b_ok and not a_ok:
		return cand_b

	## Both free: pick the one that better serves the intent.
	if intent == CombatEnums.MovementIntent.RETREAT_FROM_TARGET:
		var target_pos: Variant = _target_position(_cursors[combatant_id])
		if target_pos != null:
			var tp: Vector2 = target_pos as Vector2
			if cand_a.distance_to(tp) >= cand_b.distance_to(tp):
				return cand_a
			return cand_b
	## Default / GO_TO / APPROACH: closer to goal wins; ties → +90° (cand_a).
	if cand_a.distance_to(goal) <= cand_b.distance_to(goal):
		return cand_a
	return cand_b


func _would_overlap(combatant_id: String, candidate: Vector2) -> bool:
	for other_id in _ordered_ids:
		if other_id == combatant_id:
			continue
		var other_pos: Vector2 = _positions[other_id]
		if candidate.distance_to(other_pos) < MIN_SEPARATION - _EPS:
			return true
	return false


func _resolve_separation() -> void:
	## Deterministic pairwise push: ids sorted; equal split along connecting axis.
	var n := _ordered_ids.size()
	for i in range(n):
		var id_a := _ordered_ids[i]
		for j in range(i + 1, n):
			var id_b := _ordered_ids[j]
			var pos_a: Vector2 = _positions[id_a]
			var pos_b: Vector2 = _positions[id_b]
			var delta := pos_b - pos_a
			var dist := delta.length()
			if dist >= MIN_SEPARATION - _EPS:
				continue
			var push: Vector2
			if dist <= _EPS:
				## Coincident: separate along +X (deterministic).
				push = Vector2(MIN_SEPARATION * 0.5, 0.0)
			else:
				var overlap := MIN_SEPARATION - dist
				push = delta.normalized() * (overlap * 0.5)
			_positions[id_a] = pos_a - push
			_positions[id_b] = pos_b + push
