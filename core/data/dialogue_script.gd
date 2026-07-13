class_name DialogueScript
extends Resource

@export var id: String = ""
@export var display_title: String = ""
@export var start_line_id: String = ""
@export var lines: Array[DialogueLine] = []


func get_line(line_id: String) -> DialogueLine:
	for line in lines:
		if line.line_id == line_id:
			return line
	return null


func get_start_line() -> DialogueLine:
	return get_line(start_line_id)
