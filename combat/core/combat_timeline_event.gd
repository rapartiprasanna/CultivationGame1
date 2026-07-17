class_name CombatTimelineEvent
extends RefCounted

var timestamp_seconds: float = 0.0
var event_type: CombatEnums.TimelineEventType = CombatEnums.TimelineEventType.EXECUTION
var combatant_id: String = ""
var queued_action: QueuedCombatAction
var point_cursor: int = 0
## For MOVE DURATION_TICK events: which committed movement-budget tick is resolving.
var path_step_index: int = -1


func _init(
	p_timestamp_seconds: float,
	p_event_type: CombatEnums.TimelineEventType,
	p_combatant_id: String,
	p_queued_action: QueuedCombatAction,
	p_point_cursor: int = 0,
	p_path_step_index: int = -1
) -> void:
	timestamp_seconds = p_timestamp_seconds
	event_type = p_event_type
	combatant_id = p_combatant_id
	queued_action = p_queued_action
	point_cursor = p_point_cursor
	path_step_index = p_path_step_index
