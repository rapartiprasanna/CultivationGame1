class_name CombatResolutionPlayback
extends Node

## Replays structured resolution beats visually. Logic remains instant in
## CombatResolutionEngine; this only animates markers / flashes / log lines.
## Pause API lets C3 interludes halt between steps in a later pass.

signal step_played(step: CombatPlaybackStep)
signal step_boundary
signal playback_finished
signal log_line_requested(message: String)

const MOVE_STEP_SECONDS := 0.12
const BLINK_STEP_SECONDS := 0.18
const FLASH_SECONDS := 0.16
const LOG_BEAT_SECONDS := 0.05

const COLOR_BLOCK_FLASH := Color(0.35, 0.55, 0.95, 0.9)
const COLOR_INTERRUPT_FLASH := Color(0.95, 0.75, 0.2, 0.95)
const COLOR_INTERRUPT_UNIT := Color(1.0, 0.85, 0.35, 1.0)

var grid_view: CombatGridView

var _playing: bool = false
var _paused: bool = false
var _cancel_requested: bool = false


func setup(view: CombatGridView) -> void:
	grid_view = view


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

	for step in steps:
		if _cancel_requested:
			break
		await _wait_while_paused()
		if _cancel_requested:
			break
		await _play_step(step)
		step_played.emit(step)
		step_boundary.emit()

	_playing = false
	playback_finished.emit()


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
					MOVE_STEP_SECONDS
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
