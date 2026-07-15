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
	return resolve_line(start_line_id)


## Follows unavailable_next_line_id / next_line_id until an available line is found.
func resolve_line(line_id: String) -> DialogueLine:
	if line_id.is_empty():
		return null
	var line: DialogueLine = get_line(line_id)
	var seen: Dictionary = {}
	while line != null:
		if seen.has(line.line_id):
			push_error("DialogueScript: flag-gate cycle at '%s' in '%s'." % [line.line_id, id])
			return null
		seen[line.line_id] = true
		if line.is_available():
			return line
		var fallback_id: String = line.get_fallback_line_id()
		if fallback_id.is_empty():
			return null
		line = get_line(fallback_id)
	return null
