class_name DialogueConsequence
extends Resource

## Deltas and flags applied when a line is shown or a choice is selected.
## Analogous to a Java command DTO executed by ConsequenceEngine.

@export var karma_delta: int = 0
@export var qi_delta: int = 0
@export var cultivation_level_delta: int = 0
@export var set_flags: PackedStringArray = []
@export var clear_flags: PackedStringArray = []
## If non-empty, combat starts after the current dialogue finishes.
@export var start_combat_encounter_id: String = ""


func is_empty() -> bool:
	return (
		karma_delta == 0
		and qi_delta == 0
		and cultivation_level_delta == 0
		and set_flags.is_empty()
		and clear_flags.is_empty()
		and start_combat_encounter_id.is_empty()
	)
