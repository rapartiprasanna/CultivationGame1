class_name CombatPlaybackStep
extends RefCounted

## One visual beat recorded during logic-instant resolution for C5 replay.

var kind: CombatEnums.PlaybackStepKind = CombatEnums.PlaybackStepKind.LOG
var combatant_id: String = ""
var target_combatant_id: String = ""
var action_id: String = ""
var origin_tile: Vector2i = Vector2i(-1, -1)
var tile: Vector2i = Vector2i(-1, -1)
var damage: int = 0
var damage_channel: CombatEnums.DamageStatChannel = CombatEnums.DamageStatChannel.PHYSICAL
var vfx_color: Color = Color.WHITE
var vfx_scale: float = 1.0
var log_message: String = ""
var timeline_timestamp_seconds: float = -1.0


static func make_log(message: String, timestamp_seconds: float = -1.0) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.LOG
	step.log_message = message
	step.timeline_timestamp_seconds = timestamp_seconds
	return step


static func make_move(
	combatant_id: String,
	tile: Vector2i,
	message: String,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.MOVE
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	step.timeline_timestamp_seconds = timestamp_seconds
	return step


static func make_blink(
	combatant_id: String,
	tile: Vector2i,
	message: String,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.BLINK
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	step.timeline_timestamp_seconds = timestamp_seconds
	return step


static func make_block_flash(
	combatant_id: String,
	tile: Vector2i,
	message: String,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.BLOCK_FLASH
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	step.timeline_timestamp_seconds = timestamp_seconds
	return step


static func make_interrupt_flash(
	combatant_id: String,
	tile: Vector2i,
	message: String,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.INTERRUPT_FLASH
	step.combatant_id = combatant_id
	step.tile = tile
	step.log_message = message
	step.timeline_timestamp_seconds = timestamp_seconds
	return step


static func make_attack_swing(
	attacker_id: String,
	target_id: String,
	from_tile: Vector2i,
	target_tile: Vector2i,
	action: CombatAction,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.ATTACK_SWING
	step.combatant_id = attacker_id
	step.target_combatant_id = target_id
	step.origin_tile = from_tile
	step.tile = target_tile
	step.timeline_timestamp_seconds = timestamp_seconds
	step._copy_action_vfx(action)
	return step


static func make_hit_impact(
	target_id: String,
	target_tile: Vector2i,
	hit_damage: int,
	channel: CombatEnums.DamageStatChannel,
	action: CombatAction,
	message: String,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.HIT_IMPACT
	step.combatant_id = target_id
	step.tile = target_tile
	step.damage = hit_damage
	step.damage_channel = channel
	step.log_message = message
	step.timeline_timestamp_seconds = timestamp_seconds
	step._copy_action_vfx(action)
	return step


static func make_beam_line(
	attacker_id: String,
	from_tile: Vector2i,
	end_tile: Vector2i,
	action: CombatAction,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.BEAM_LINE
	step.combatant_id = attacker_id
	step.origin_tile = from_tile
	step.tile = end_tile
	step.timeline_timestamp_seconds = timestamp_seconds
	step._copy_action_vfx(action)
	return step


static func make_miss_whiff(
	attacker_id: String,
	from_tile: Vector2i,
	target_tile: Vector2i,
	action: CombatAction,
	message: String,
	timestamp_seconds: float = -1.0
) -> CombatPlaybackStep:
	var step := CombatPlaybackStep.new()
	step.kind = CombatEnums.PlaybackStepKind.MISS_WHIFF
	step.combatant_id = attacker_id
	step.origin_tile = from_tile
	step.tile = target_tile
	step.log_message = message
	step.timeline_timestamp_seconds = timestamp_seconds
	step._copy_action_vfx(action)
	return step


func _copy_action_vfx(action: CombatAction) -> void:
	if action == null:
		return
	action_id = action.id
	vfx_color = action.vfx_color
	vfx_scale = action.vfx_scale
