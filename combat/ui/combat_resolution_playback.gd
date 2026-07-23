class_name CombatResolutionPlayback
extends Node

## Replays structured resolution beats visually. Logic remains instant in
## CombatResolutionEngine; this only animates markers / flashes / log lines.
## Pause API lets C3 interludes halt between steps in a later pass.

signal step_played(step: CombatPlaybackStep)
signal step_boundary
signal playback_finished
signal log_line_requested(message: String)

const CombatVfxLayerScript = preload("res://combat/vfx/combat_vfx_layer.gd")
const MOVE_TILE_SECONDS := 0.12
const BLINK_STEP_SECONDS := 0.18
const FLASH_SECONDS := 0.16
const LOG_BEAT_SECONDS := 0.05
const HIT_STOP_SECONDS := 0.07

const COLOR_BLOCK_FLASH := Color(0.35, 0.55, 0.95, 0.9)
const COLOR_INTERRUPT_FLASH := Color(0.95, 0.75, 0.2, 0.95)
const COLOR_INTERRUPT_UNIT := Color(1.0, 0.85, 0.35, 1.0)

var grid_view: CombatGridView
var vfx_layer: CombatVfxLayerScript

var _playing: bool = false
var _paused: bool = false
var _cancel_requested: bool = false


func setup(view: CombatGridView, effects: CombatVfxLayerScript = null) -> void:
	grid_view = view
	vfx_layer = effects


func is_playing() -> bool:
	return _playing


func pause() -> void:
	_paused = true


func resume() -> void:
	_paused = false


func cancel() -> void:
	_cancel_requested = true
	_paused = false


## Snap markers to pre-resolve tiles, then play steps. Callers must refresh
## units from final combatant state after `playback_finished`.
func play(
	steps: Array[CombatPlaybackStep],
	start_positions: Dictionary
) -> void:
	if _playing:
		return
	_playing = true
	_cancel_requested = false
	_paused = false

	for combatant_id in start_positions.keys():
		if grid_view != null:
			grid_view.set_unit_tile(str(combatant_id), start_positions[combatant_id] as Vector2i)

	if grid_view != null:
		grid_view.set_resolution_phase(true)

	var step_index := 0
	while step_index < steps.size():
		if _cancel_requested:
			break
		await _wait_while_paused()
		if _cancel_requested:
			break

		var step: CombatPlaybackStep = steps[step_index]
		if step != null and step.kind == CombatEnums.PlaybackStepKind.MOVE:
			var move_run: Array[CombatPlaybackStep] = []
			while (
				step_index < steps.size()
				and steps[step_index] != null
				and steps[step_index].kind == CombatEnums.PlaybackStepKind.MOVE
			):
				move_run.append(steps[step_index])
				step_index += 1
			await _play_move_run(move_run)
			continue

		await _play_step(step)
		step_played.emit(step)
		step_boundary.emit()
		step_index += 1

	if grid_view != null:
		grid_view.set_resolution_phase(false)
	_playing = false
	playback_finished.emit()


static func group_move_steps_by_combatant(
	steps: Array[CombatPlaybackStep]
) -> Dictionary:
	var grouped: Dictionary = {}
	for step in steps:
		if step == null or step.kind != CombatEnums.PlaybackStepKind.MOVE:
			continue
		if not grouped.has(step.combatant_id):
			var combatant_steps: Array[CombatPlaybackStep] = []
			grouped[step.combatant_id] = combatant_steps
		(grouped[step.combatant_id] as Array).append(step)
	return grouped


func _play_move_run(steps: Array[CombatPlaybackStep]) -> void:
	if steps.is_empty():
		return
	var grouped := group_move_steps_by_combatant(steps)
	var timestamp_order: Array[float] = []
	for step in steps:
		if (
			timestamp_order.is_empty()
			or not is_equal_approx(
				timestamp_order.back(),
				step.timeline_timestamp_seconds
			)
		):
			timestamp_order.append(step.timeline_timestamp_seconds)
	var playback_duration := 0.0

	if grid_view == null:
		for step in steps:
			_emit_move_step_started(step)
		await get_tree().create_timer(
			float(steps.size()) * MOVE_TILE_SECONDS
		).timeout
		return

	for combatant_id in grouped.keys():
		var combatant_steps: Array[CombatPlaybackStep] = []
		for grouped_step in grouped[combatant_id]:
			combatant_steps.append(grouped_step as CombatPlaybackStep)
		var path: Array[Vector2i] = []
		var callbacks: Array[Callable] = []
		for move_step in combatant_steps:
			path.append(move_step.tile)
			callbacks.append(_emit_move_step_started.bind(move_step))
		var start_rank := _timestamp_rank(
			timestamp_order,
			combatant_steps[0].timeline_timestamp_seconds
		)
		var start_delay := float(start_rank) * MOVE_TILE_SECONDS
		playback_duration = maxf(
			playback_duration,
			start_delay + float(path.size()) * MOVE_TILE_SECONDS
		)
		grid_view.tween_unit_along_path(
			str(combatant_id),
			path,
			MOVE_TILE_SECONDS,
			callbacks,
			start_delay
		)

	await get_tree().create_timer(
		playback_duration + 0.01
	).timeout


func _timestamp_rank(timestamp_order: Array[float], timestamp: float) -> int:
	for index in timestamp_order.size():
		if is_equal_approx(timestamp_order[index], timestamp):
			return index
	return 0


func _emit_move_step_started(step: CombatPlaybackStep) -> void:
	if not step.log_message.is_empty():
		log_line_requested.emit(step.log_message)
	step_played.emit(step)
	step_boundary.emit()


func _wait_while_paused() -> void:
	while _paused and not _cancel_requested:
		await get_tree().process_frame


func _play_step(step: CombatPlaybackStep) -> void:
	if step == null:
		return

	if not step.log_message.is_empty():
		log_line_requested.emit(step.log_message)

	match step.kind:
		CombatEnums.PlaybackStepKind.MOVE:
			if grid_view != null and not step.combatant_id.is_empty():
				await grid_view.tween_unit_to_tile(
					step.combatant_id,
					step.tile,
					MOVE_TILE_SECONDS
				)
			else:
				await get_tree().create_timer(LOG_BEAT_SECONDS).timeout
		CombatEnums.PlaybackStepKind.BLINK:
			if grid_view != null and not step.combatant_id.is_empty():
				await grid_view.flash_unit(
					step.combatant_id,
					Color(0.7, 0.9, 1.0, 1.0),
					FLASH_SECONDS * 0.5
				)
				await grid_view.tween_unit_to_tile(
					step.combatant_id,
					step.tile,
					BLINK_STEP_SECONDS
				)
			else:
				await get_tree().create_timer(BLINK_STEP_SECONDS).timeout
		CombatEnums.PlaybackStepKind.BLOCK_FLASH:
			await _flash_block(step)
		CombatEnums.PlaybackStepKind.INTERRUPT_FLASH:
			await _flash_interrupt(step)
		CombatEnums.PlaybackStepKind.ATTACK_SWING:
			if vfx_layer != null:
				await vfx_layer.play_attack_swing(step)
			else:
				await get_tree().create_timer(LOG_BEAT_SECONDS).timeout
		CombatEnums.PlaybackStepKind.HIT_IMPACT:
			if vfx_layer != null:
				await vfx_layer.play_hit_impact(step)
			await get_tree().create_timer(HIT_STOP_SECONDS).timeout
		CombatEnums.PlaybackStepKind.BEAM_LINE:
			if vfx_layer != null:
				await vfx_layer.play_beam_line(step)
			else:
				await get_tree().create_timer(LOG_BEAT_SECONDS).timeout
		CombatEnums.PlaybackStepKind.MISS_WHIFF:
			if vfx_layer != null:
				await vfx_layer.play_miss_whiff(step)
			else:
				await get_tree().create_timer(LOG_BEAT_SECONDS).timeout
		_:
			await get_tree().create_timer(LOG_BEAT_SECONDS).timeout


func _flash_block(step: CombatPlaybackStep) -> void:
	if grid_view == null:
		await get_tree().create_timer(FLASH_SECONDS).timeout
		return
	if step.tile.x >= 0:
		grid_view.flash_tile(step.tile, COLOR_BLOCK_FLASH, FLASH_SECONDS)
	if not step.combatant_id.is_empty():
		await grid_view.flash_unit(step.combatant_id, COLOR_BLOCK_FLASH, FLASH_SECONDS)
	else:
		await get_tree().create_timer(FLASH_SECONDS).timeout


func _flash_interrupt(step: CombatPlaybackStep) -> void:
	if grid_view == null:
		await get_tree().create_timer(FLASH_SECONDS).timeout
		return
	if step.tile.x >= 0:
		grid_view.flash_tile(step.tile, COLOR_INTERRUPT_FLASH, FLASH_SECONDS)
	if not step.combatant_id.is_empty():
		await grid_view.flash_unit(step.combatant_id, COLOR_INTERRUPT_UNIT, FLASH_SECONDS)
	else:
		await get_tree().create_timer(FLASH_SECONDS).timeout
