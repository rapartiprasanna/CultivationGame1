class_name DialogueChoice
extends Resource

@export var choice_id: String = ""
@export var text: String = ""
## Empty next_line_id ends the dialogue after this choice.
@export var next_line_id: String = ""
@export var consequence: DialogueConsequence
