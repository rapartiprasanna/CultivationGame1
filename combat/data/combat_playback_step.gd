class_name CombatPlaybackStep
extends RefCounted

## One visual beat recorded during logic-instant resolution for C5 replay.

var kind: CombatEnums.PlaybackStepKind = CombatEnums.PlaybackStepKind.LOG
var combatant_id: String = ""
var tile: Vector2i = Vector2i(-1, -1)
var log_message: String = ""


static func make_log(message: String) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.LOG
	step.log_message = message
	return step


static func make_move(combatant_id: String, tile: Vector2i, message: String) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.MOVE
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	return step


static func make_blink(combatant_id: String, tile: Vector2i, message: String) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.BLINK
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	return step


static func make_block_flash(
	combatant_id: String,
	tile: Vector2i,
	message: String
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.BLOCK_FLASH
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	return step


static func make_interrupt_flash(
	combatant_id: String,
	tile: Vector2i,
	message: String
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.INTERRUPT_FLASH
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	return step
