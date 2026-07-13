class_name DialogueLine
extends Resource

@export var line_id: String = ""
@export var speaker_name: String = ""
## Key used by the portrait controller for expression texture swaps.
@export var expression_key: String = "neutral"
@export_multiline var text: String = ""
## Used when the line has no choices. Empty ends the dialogue.
@export var next_line_id: String = ""
@export var choices: Array[DialogueChoice] = []
## Optional consequence applied when this line is first displayed.
@export var consequence: DialogueConsequence


func has_choices() -> bool:
	return not choices.is_empty()
