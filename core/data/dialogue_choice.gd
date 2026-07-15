class_name DialogueChoice
extends Resource

@export var choice_id: String = ""
@export var text: String = ""
## Empty next_line_id ends the dialogue after this choice.
@export var next_line_id: String = ""
@export var consequence: DialogueConsequence
## Choice hidden unless this progression flag is set (empty = no requirement).
@export var required_flag: String = ""
## Choice hidden when this progression flag is set (empty = never blocked).
@export var blocked_by_flag: String = ""


func is_available() -> bool:
	if not required_flag.is_empty() and not GameStateManager.has_progression_flag(required_flag):
		return false
	if not blocked_by_flag.is_empty() and GameStateManager.has_progression_flag(blocked_by_flag):
		return false
	return true
