class_name DialogueLine
extends Resource

@export var line_id: String = ""
@export var speaker_name: String = ""
## Key used by the portrait controller for expression texture swaps.
@export var expression_key: String = "neutral"
@export_multiline var text: String = ""
## Used when the line has no choices. Empty ends the dialogue.
@export var next_line_id: String = ""
## When this line fails its flag gate, jump here instead of next_line_id.
@export var unavailable_next_line_id: String = ""
@export var choices: Array[DialogueChoice] = []
## Optional consequence applied when this line is first displayed.
@export var consequence: DialogueConsequence
## Line is skipped unless this progression flag is set (empty = no requirement).
@export var required_flag: String = ""
## Line is skipped when this progression flag is set (empty = never blocked).
@export var blocked_by_flag: String = ""
## When true, the textbox shows a name LineEdit; advance waits for confirm.
@export var is_name_input: bool = false


func has_choices() -> bool:
	return not choices.is_empty()


func is_available() -> bool:
	if not required_flag.is_empty() and not GameStateManager.has_progression_flag(required_flag):
		return false
	if not blocked_by_flag.is_empty() and GameStateManager.has_progression_flag(blocked_by_flag):
		return false
	return true


func get_fallback_line_id() -> String:
	if not unavailable_next_line_id.is_empty():
		return unavailable_next_line_id
	return next_line_id
