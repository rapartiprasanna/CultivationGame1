class_name HubLocationData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export_multiline var flavor_text: String = ""
@export var anchor_position: Vector2 = Vector2(0.5, 0.5)
@export var is_unlocked: bool = true
## When non-empty, location unlocks only if GameStateManager has this progression flag.
@export var required_unlock_flag: String = ""
@export var content_type: GameEnums.HubContentType = GameEnums.HubContentType.DIALOGUE
## Dialogue trigger ID, combat encounter ID, or shop key depending on content_type.
@export var narrative_trigger_id: String = ""
## Calendar days this activity costs (0 = instant, no calendar advance / event scan).
## For SECLUSION locations this also doubles as the seclusion duration.
@export var time_cost_days: int = 0


func refresh_unlock_from_flags() -> void:
	if required_unlock_flag.is_empty():
		is_unlocked = true
	else:
		is_unlocked = GameStateManager.has_progression_flag(required_unlock_flag)