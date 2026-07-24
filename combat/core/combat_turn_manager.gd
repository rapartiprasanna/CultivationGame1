class_name CombatTurnManager
extends Node

signal phase_changed(new_phase: CombatEnums.CombatPhase)
signal queue_updated(combatant_id: String)
signal combat_log_message(message: String)
signal combat_finished(player_won: bool)
signal planning_started(turn_number: int)
## Deprecated tile-step playback (C5). Prefer continuous_resolution_playback_requested.
signal resolution_playback_requested(
	steps: Array[CombatPlaybackStep],
	start_positions: Dictionary
)
## Direction 2 continuous resolve → arena `CombatContinuousPlayback`.
signal continuous_resolution_playback_requested(
	samples: Array,
	combat_events: Array,
	start_positions: Dictionary
)
signal resolution_finished(turn_number: int)
signal combatant_defeated(combatant_id: String)
signal player_action_queued(action_id: String)

const DEFAULT_GRID_SIZE := Vector2i(8, 8)

var grid_size: Vector2i = DEFAULT_GRID_SIZE
var phase: CombatEnums.CombatPhase = CombatEnums.CombatPhase.PLANNING
var turn_number: int = 1
var turn_duration_seconds: float = TurnPacingCalculator.DEMO_TURN_DURATION_SECONDS

var combatants: Array[CombatantState] = []
var player_combatant_id: String = ""
## Deprecated (§4.9 step 6): retained unused; continuous sim replaced timeline resolve.
var timeline: CombatTimeline = CombatTimeline.new()
var action_catalog: Dictionary = {}
## Deprecated (§4.9 step 6): retained for archived seed tests; TurnManager uses continuous.
var resolution_engine: CombatResolutionEngine = CombatResolutionEngine.new()
var continuous_sim_engine: CombatContinuousSimEngine = CombatContinuousSimEngine.new()

## When true, resolution completed but win/loss / next planning is deferred for interludes.
var _awaiting_resolution_continue: bool = false
var _awaiting_playback: bool = false
var _suppress_resolution_logs: bool = false
var _alive_snapshot: Dictionary = {}


func _ready() -> void:
	_register_starter_actions()
	resolution_engine.log_message.connect(_on_resolution_log)


func setup_demo_encounter(player: CombatantState, enemies: Array[CombatantState]) -> void:
	combatants.clear()
	player_combatant_id = player.combatant_id
	combatants.append(player)
	combatants.append_array(enemies)
	turn_number = 1
	_awaiting_resolution_continue = false
	_awaiting_playback = false
	_snapshot_alive()
	_reset_all_turn_state()
	_set_phase(CombatEnums.CombatPhase.PLANNING)
	combat_log_message.emit("Planning phase started.")
	planning_started.emit(turn_number)


func get_player() -> CombatantState:
	return _get_combatant(player_combatant_id)


func get_enemies() -> Array[CombatantState]:
	var enemies: Array[CombatantState] = []
	for combatant in combatants:
		if not combatant.is_player:
			enemies.append(combatant)
	return enemies


func get_action(action_id: String) -> CombatAction:
	return action_catalog.get(action_id) as CombatAction


func get_starter_action_ids() -> Array[String]:
	return [
		ActionLibrary.WALK_ID,
		ActionLibrary.PUNCH_ID,
		ActionLibrary.BLOCK_ID,
		ActionLibrary.BEAM_ID,
		ActionLibrary.BLINK_ID,
	]


## Predicted player tile after already-queued movement / teleports (planning preview).
func get_player_planned_position() -> Vector2i:
	var player := get_player()
	if player == null:
		return Vector2i.ZERO
	var planned := player.grid_position
	for queued_action in player.queued_actions:
		if queued_action.action == null:
			continue
		if queued_action.action.is_teleport():
			planned = queued_action.target_grid_position
		elif queued_action.action.is_movement() and not queued_action.movement_path.is_empty():
			planned = queued_action.movement_path.back()
	return planned


func get_primary_enemy_id() -> String:
	var player := get_player()
	if player != null and not player.last_target_id.is_empty():
		var last_target := _get_combatant(player.last_target_id)
		if last_target != null and last_target.is_alive():
			return last_target.combatant_id
	for combatant in combatants:
		if not combatant.is_player and combatant.is_alive():
			return combatant.combatant_id
	return ""


func get_enemy_at_tile(tile: Vector2i) -> CombatantState:
	for enemy in get_enemies():
		if enemy.is_alive() and enemy.grid_position == tile:
			return enemy
	return null


func queue_action_for_player(queued_action: QueuedCombatAction) -> bool:
	var player := get_player()
	if player == null or phase != CombatEnums.CombatPhase.PLANNING:
		return false
	if queued_action.action == null:
		return false

	var cost := queued_action.get_point_cost()
	if cost > player.get_remaining_points():
		combat_log_message.emit("Not enough points to queue %s." % queued_action.action.display_name)
		return false

	if not _validate_targeting(player, queued_action):
		return false

	player.queued_actions.append(queued_action)
	player.allocated_points += cost
	queue_updated.emit(player.combatant_id)
	player_action_queued.emit(queued_action.action.id)
	combat_log_message.emit("Queued %s (%d points)." % [queued_action.action.display_name, cost])
	return true


func undo_last_player_action() -> bool:
	var player := get_player()
	if player == null or player.queued_actions.is_empty():
		return false

	var removed: QueuedCombatAction = player.queued_actions.pop_back()
	player.allocated_points = maxi(0, player.allocated_points - removed.get_point_cost())
	queue_updated.emit(player.combatant_id)
	if removed.action != null:
		combat_log_message.emit("Removed %s from queue." % removed.action.display_name)
	return true


func clear_player_queue() -> void:
	var player := get_player()
	if player == null:
		return
	player.reset_turn_state()
	queue_updated.emit(player.combatant_id)
	combat_log_message.emit("Cleared player action queue.")


func set_player_default_mode(default_mode: CombatEnums.DefaultMode) -> void:
	var player := get_player()
	if player == null:
		return
	player.default_mode = default_mode


func lock_in_turn() -> void:
	if phase != CombatEnums.CombatPhase.PLANNING:
		return
	if _awaiting_resolution_continue or _awaiting_playback:
		return

	_generate_npc_queues()
	_apply_default_leftover_fill()
	_set_phase(CombatEnums.CombatPhase.RESOLVING)
	turn_duration_seconds = TurnPacingCalculator.get_turn_duration(
		combatants,
		_count_total_actions()
	)

	## Snapshot start positions in float tile units for continuous playback.
	var start_positions: Dictionary = {}
	for combatant in combatants:
		start_positions[combatant.combatant_id] = Vector2(combatant.grid_position)

	continuous_sim_engine.simulate(combatants, turn_duration_seconds, grid_size)

	_awaiting_playback = true
	var samples: Array = continuous_sim_engine.samples.duplicate()
	var combat_events: Array = continuous_sim_engine.combat_events.duplicate()
	_record_last_turn_planning_hints_continuous(start_positions, samples, combat_events)
	continuous_resolution_playback_requested.emit(samples, combat_events, start_positions)


## Arena calls this after C5 visual replay completes (or immediately if skipped).
func notify_playback_finished() -> void:
	if not _awaiting_playback:
		return
	_awaiting_playback = false
	## Defeat checkpoints fire after playback so interludes can pause between beats later.
	_emit_defeated_combatants()
	_awaiting_resolution_continue = true
	resolution_finished.emit(turn_number)


## Called by the arena / interlude controller after AFTER_RESOLVE (and similar) interludes.
func continue_after_resolution() -> void:
	if not _awaiting_resolution_continue:
		return
	_awaiting_resolution_continue = false
	_finalize_turn()


## Force a completed outcome (e.g. escort intervention). Skips further planning.
func force_combat_finished(player_won: bool) -> void:
	_awaiting_resolution_continue = false
	_awaiting_playback = false
	_set_phase(CombatEnums.CombatPhase.COMPLETE)
	combat_finished.emit(player_won)


func _on_resolution_log(message: String) -> void:
	if _suppress_resolution_logs:
		return
	combat_log_message.emit(message)


func _register_starter_actions() -> void:
	for action in ActionLibrary.get_starter_kit():
		action_catalog[action.id] = action


func _reset_all_turn_state() -> void:
	for combatant in combatants:
		combatant.reset_turn_state()


func _set_phase(new_phase: CombatEnums.CombatPhase) -> void:
	phase = new_phase
	phase_changed.emit(new_phase)


func _validate_targeting(player: CombatantState, queued_action: QueuedCombatAction) -> bool:
	var action := queued_action.action
	if action.is_teleport():
		if not GridUtils.is_within_chebyshev_range(
			player.grid_position,
			queued_action.target_grid_position,
			action.range_tiles
		):
			combat_log_message.emit("Blink target is out of range.")
			return false
		if not GridUtils.is_within_bounds(queued_action.target_grid_position, grid_size):
			combat_log_message.emit("Blink target is outside the arena.")
			return false
	elif action.is_movement():
		if queued_action.movement_point_budget <= 0:
			combat_log_message.emit("Walk requires at least one committed movement point.")
			return false
		if (
			queued_action.movement_intent == CombatEnums.MovementIntent.GO_TO_TILE
			and not GridUtils.is_within_bounds(queued_action.target_grid_position, grid_size)
		):
			combat_log_message.emit("Walk target is outside the arena.")
			return false
		if (
			queued_action.movement_intent != CombatEnums.MovementIntent.GO_TO_TILE
			and queued_action.target_combatant_id.is_empty()
		):
			combat_log_message.emit("Target-relative movement requires a combatant target.")
			return false
	elif action.technique_type == CombatEnums.TechniqueType.RANGED_LINE:
		if queued_action.beam_direction == Vector2i.ZERO:
			combat_log_message.emit("Beam requires a direction.")
			return false
	return true


func _generate_npc_queues() -> void:
	for combatant in combatants:
		if combatant.is_player or not combatant.is_alive():
			continue
		_generate_basic_npc_queue(combatant)


func _generate_basic_npc_queue(npc: CombatantState) -> void:
	var player := get_player()
	if player == null:
		return

	var punch := get_action(ActionLibrary.PUNCH_ID)
	if punch == null:
		return

	if GridUtils.is_melee_adjacent(npc.grid_position, player.grid_position):
		var queued_punch := QueuedCombatAction.new()
		queued_punch.action = punch
		queued_punch.target_combatant_id = player.combatant_id
		npc.queued_actions.append(queued_punch)
		npc.allocated_points += queued_punch.get_point_cost()
		npc.last_target_id = player.combatant_id
		return

	var walk := get_action(ActionLibrary.WALK_ID)
	if walk == null:
		return

	var path := _get_melee_approach_path(npc.grid_position, player.grid_position)
	var tiles_to_walk: int = mini(path.size(), npc.get_remaining_points())
	if tiles_to_walk <= 0:
		return

	var trimmed_path: Array[Vector2i] = []
	for index in tiles_to_walk:
		trimmed_path.append(path[index])

	var queued_walk := QueuedCombatAction.new()
	queued_walk.action = walk
	queued_walk.movement_intent = CombatEnums.MovementIntent.APPROACH_TARGET
	queued_walk.movement_point_budget = trimmed_path.size()
	queued_walk.movement_path = trimmed_path
	queued_walk.target_grid_position = player.grid_position
	queued_walk.target_combatant_id = player.combatant_id
	npc.queued_actions.append(queued_walk)
	npc.allocated_points += queued_walk.get_point_cost()
	npc.last_target_id = player.combatant_id


## Fill unspent point budget with chase Walk (aggressive) or Block (defensive).
func _apply_default_leftover_fill() -> void:
	for combatant in combatants:
		if not combatant.is_alive():
			continue
		var remaining := combatant.get_remaining_points()
		if remaining <= 0:
			continue

		if combatant.default_mode == CombatEnums.DefaultMode.AGGRESSIVE:
			_fill_aggressive_leftover(combatant, remaining)
		else:
			_fill_defensive_leftover(combatant, remaining)


func _fill_aggressive_leftover(combatant: CombatantState, remaining: int) -> void:
	var target := _get_combatant(combatant.last_target_id)
	if target == null or not target.is_alive():
		target = get_player() if not combatant.is_player else null
		if combatant.is_player:
			for enemy in get_enemies():
				if enemy.is_alive():
					target = enemy
					break
	if target == null or not target.is_alive():
		return

	var planned := _planned_position(combatant)
	if planned == target.grid_position or GridUtils.is_melee_adjacent(
		planned,
		target.grid_position
	):
		_fill_aggressive_punches(combatant, target, remaining)
		return

	var walk := get_action(ActionLibrary.WALK_ID)
	if walk == null:
		return

	var path := _get_melee_approach_path(planned, target.grid_position)
	var tiles_to_walk: int = mini(path.size(), remaining)
	if tiles_to_walk <= 0:
		return

	var trimmed_path: Array[Vector2i] = []
	for index in tiles_to_walk:
		trimmed_path.append(path[index])

	var queued_walk := QueuedCombatAction.new()
	queued_walk.action = walk
	queued_walk.movement_intent = CombatEnums.MovementIntent.APPROACH_TARGET
	queued_walk.movement_point_budget = trimmed_path.size()
	queued_walk.movement_path = trimmed_path
	queued_walk.target_grid_position = target.grid_position
	queued_walk.target_combatant_id = target.combatant_id
	combatant.queued_actions.append(queued_walk)
	combatant.allocated_points += queued_walk.get_point_cost()
	combat_log_message.emit(
		"%s fills leftover with Walk (%d tiles)."
		% [combatant.display_name, trimmed_path.size()]
	)

	var leftover_after_walk := combatant.get_remaining_points()
	if leftover_after_walk > 0 and GridUtils.is_melee_adjacent(
		_planned_position(combatant), target.grid_position
	):
		_fill_aggressive_punches(combatant, target, leftover_after_walk)


func _fill_aggressive_punches(
	combatant: CombatantState,
	target: CombatantState,
	remaining: int
) -> void:
	var punch := get_action(ActionLibrary.PUNCH_ID)
	if punch == null:
		return

	var punches := 0
	while combatant.get_remaining_points() >= punch.get_total_point_cost() and punches < remaining:
		var queued_punch := QueuedCombatAction.new()
		queued_punch.action = punch
		queued_punch.target_combatant_id = target.combatant_id
		combatant.queued_actions.append(queued_punch)
		combatant.allocated_points += queued_punch.get_point_cost()
		punches += 1

	if punches > 0:
		combat_log_message.emit(
			"%s fills leftover with Punch ×%d." % [combatant.display_name, punches]
		)


func _fill_defensive_leftover(combatant: CombatantState, remaining: int) -> void:
	var block := get_action(ActionLibrary.BLOCK_ID)
	if block == null:
		return

	for _i in remaining:
		var queued_block := QueuedCombatAction.new()
		queued_block.action = block
		combatant.queued_actions.append(queued_block)
		combatant.allocated_points += queued_block.get_point_cost()

	combat_log_message.emit(
		"%s fills leftover with Block (%d points)." % [combatant.display_name, remaining]
	)


func _planned_position(combatant: CombatantState) -> Vector2i:
	var planned := combatant.grid_position
	for queued_action in combatant.queued_actions:
		if queued_action.action == null:
			continue
		if queued_action.action.is_teleport():
			planned = queued_action.target_grid_position
		elif queued_action.action.is_movement() and not queued_action.movement_path.is_empty():
			planned = queued_action.movement_path.back()
	return planned


func _get_melee_approach_path(
	from: Vector2i,
	target_position: Vector2i
) -> Array[Vector2i]:
	var path := GridUtils.get_manhattan_path(from, target_position)
	if not path.is_empty():
		## The target's occupied tile is never a legal Walk destination. Stopping
		## one cardinal tile short is also valid 8-way melee adjacency.
		path.pop_back()
	return path


## Deprecated (§4.9 step 6): timeline no longer used by lock_in_turn.
func _build_global_timeline() -> void:
	timeline.clear()
	turn_duration_seconds = TurnPacingCalculator.get_turn_duration(combatants, _count_total_actions())
	for combatant in combatants:
		if combatant.is_alive():
			timeline.build_for_combatant(combatant, turn_duration_seconds)
	timeline.sort_events()


## After continuous resolve: store last-turn start + trail so planning can show enemy ghosts.
func _record_last_turn_planning_hints_continuous(
	start_positions: Dictionary,
	samples: Array,
	combat_events: Array
) -> void:
	for combatant in combatants:
		if not start_positions.has(combatant.combatant_id):
			combatant.has_last_turn_ghost = false
			combatant.last_turn_movement_trail.clear()
			continue
		var start_tile := _start_position_as_tile(start_positions[combatant.combatant_id])
		combatant.record_last_turn_motion(
			start_tile,
			extract_continuous_movement_trail(combatant.combatant_id, samples, combat_events)
		)


static func _start_position_as_tile(value: Variant) -> Vector2i:
	if value is Vector2:
		var pos: Vector2 = value
		return Vector2i(roundi(pos.x), roundi(pos.y))
	return value as Vector2i


## Deprecated tile-step trail helper (archived tests / old playback steps).
static func extract_movement_trail(
	combatant_id: String,
	steps: Array[CombatPlaybackStep]
) -> Array[Vector2i]:
	var trail: Array[Vector2i] = []
	for step in steps:
		if step == null or step.combatant_id != combatant_id:
			continue
		if (
			step.kind == CombatEnums.PlaybackStepKind.MOVE
			or step.kind == CombatEnums.PlaybackStepKind.BLINK
		):
			trail.append(step.tile)
	return trail


## Continuous trail: rounded tiles visited across samples, plus blink landings.
static func extract_continuous_movement_trail(
	combatant_id: String,
	samples: Array,
	combat_events: Array = []
) -> Array[Vector2i]:
	var trail: Array[Vector2i] = []
	var last_tile := Vector2i(-9999, -9999)
	for sample_variant in samples:
		var sample: CombatContinuousSimEngine.Sample = sample_variant
		if sample == null or not sample.positions.has(combatant_id):
			continue
		var pos: Vector2 = sample.positions[combatant_id]
		var tile := Vector2i(roundi(pos.x), roundi(pos.y))
		if tile == last_tile:
			continue
		if last_tile != Vector2i(-9999, -9999):
			trail.append(tile)
		last_tile = tile
	for event_variant in combat_events:
		var event: CombatContinuousSimEngine.CombatEvent = event_variant
		if event == null:
			continue
		if event.kind != "blink" and event.kind != "teleport":
			continue
		if event.attacker_id != combatant_id:
			continue
		var blink_tile := Vector2i(roundi(event.to_position.x), roundi(event.to_position.y))
		if not trail.has(blink_tile):
			trail.append(blink_tile)
	return trail


func _finalize_turn() -> void:
	for combatant in combatants:
		combatant.floating_points = 0

	if _player_won():
		_set_phase(CombatEnums.CombatPhase.COMPLETE)
		combat_finished.emit(true)
		combat_log_message.emit("Victory.")
		return

	if not get_player().is_alive():
		_set_phase(CombatEnums.CombatPhase.COMPLETE)
		combat_finished.emit(false)
		combat_log_message.emit("Defeat.")
		return

	turn_number += 1
	_snapshot_alive()
	_reset_all_turn_state()
	_set_phase(CombatEnums.CombatPhase.PLANNING)
	combat_log_message.emit("Planning phase started.")
	planning_started.emit(turn_number)


func _snapshot_alive() -> void:
	_alive_snapshot.clear()
	for combatant in combatants:
		_alive_snapshot[combatant.combatant_id] = combatant.is_alive()


func _emit_defeated_combatants() -> void:
	for combatant in combatants:
		var was_alive: bool = bool(_alive_snapshot.get(combatant.combatant_id, true))
		if was_alive and not combatant.is_alive():
			combatant_defeated.emit(combatant.combatant_id)
	_snapshot_alive()


func _player_won() -> bool:
	for combatant in combatants:
		if combatant.is_player:
			continue
		if combatant.is_alive():
			return false
	return true


func _count_total_actions() -> int:
	var total := 0
	for combatant in combatants:
		total += combatant.queued_actions.size()
	return total


func _get_combatant(combatant_id: String) -> CombatantState:
	for combatant in combatants:
		if combatant.combatant_id == combatant_id:
			return combatant
	return null
