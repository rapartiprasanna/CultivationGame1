class_name HubLocationData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export_multiline var flavor_text: String = ""
@export var anchor_position: Vector2 = Vector2(0.5, 0.5)
@export var is_unlocked: bool = true
@export var content_type: GameEnums.HubContentType = GameEnums.HubContentType.DIALOGUE
## Dialogue trigger ID, combat encounter ID, or shop key depending on content_type.
@export var narrative_trigger_id: String = ""
