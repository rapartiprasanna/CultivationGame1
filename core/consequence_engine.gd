class_name ConsequenceEngine
extends RefCounted

## Applies dialogue/combat consequence DTOs to global state.
## Keeps mutation logic out of view scripts (service-layer equivalent).


static func apply(consequence: DialogueConsequence) -> void:
	if consequence == null or consequence.is_empty():
		return

	var profile: PlayerProfile = GameStateManager.get_player_profile()
	if profile == null:
		push_error("ConsequenceEngine: player profile is null.")
		return

	if consequence.karma_delta != 0:
		profile.karma += consequence.karma_delta

	if consequence.qi_delta != 0:
		profile.current_qi = clampi(
			profile.current_qi + consequence.qi_delta,
			0,
			profile.qi_capacity
		)

	if consequence.cultivation_level_delta != 0:
		profile.cultivation_level = maxi(
			1,
			profile.cultivation_level + consequence.cultivation_level_delta
		)

	if consequence.escort_disciple_affection_delta != 0:
		profile.escort_disciple_affection = maxi(
			0,
			profile.escort_disciple_affection + consequence.escort_disciple_affection_delta
		)

	for flag_name in consequence.set_flags:
		GameStateManager.set_progression_flag(flag_name, true)

	for flag_name in consequence.clear_flags:
		GameStateManager.set_progression_flag(flag_name, false)

	GameStateManager.notify_player_profile_changed()

	if not consequence.start_combat_encounter_id.is_empty():
		GameStateManager.queue_combat_after_dialogue(consequence.start_combat_encounter_id)

	if not consequence.next_dialogue_script_id.is_empty():
		GameStateManager.queue_dialogue(consequence.next_dialogue_script_id)

	if consequence.return_to_main_menu:
		GameStateManager.queue_return_to_main_menu()
