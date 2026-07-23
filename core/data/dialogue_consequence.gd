class_name DialogueConsequence
extends Resource

## Deltas and flags applied when a line is shown or a choice is selected.
## Analogous to a Java command DTO executed by ConsequenceEngine.

@export var karma_delta: int = 0
@export var qi_delta: int = 0
@export var max_health_delta: int = 0
@export var swiftness_delta: int = 0
@export var might_delta: int = 0
@export var physique_delta: int = 0
@export var spirit_delta: int = 0
@export var warding_delta: int = 0
@export var soul_force_delta: int = 0
@export var willpower_delta: int = 0
@export var escort_disciple_affection_delta: int = 0
@export var spirit_stones_delta: int = 0
@export var set_flags: PackedStringArray = []
@export var clear_flags: PackedStringArray = []
## If non-empty, combat starts after the current dialogue finishes.
@export var start_combat_encounter_id: String = ""
## If non-empty, chain into this dialogue (after combat if combat is also queued).
@export var next_dialogue_script_id: String = ""
## If true, return to the main menu when dialogue finishes (bad-end paths).
@export var return_to_main_menu: bool = false


func is_empty() -> bool:
	return (
		karma_delta == 0
		and qi_delta == 0
		and max_health_delta == 0
		and swiftness_delta == 0
		and might_delta == 0
		and physique_delta == 0
		and spirit_delta == 0
		and warding_delta == 0
		and soul_force_delta == 0
		and willpower_delta == 0
		and escort_disciple_affection_delta == 0
		and spirit_stones_delta == 0
		and set_flags.is_empty()
		and clear_flags.is_empty()
		and start_combat_encounter_id.is_empty()
		and next_dialogue_script_id.is_empty()
		and not return_to_main_menu
	)
