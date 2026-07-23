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

	if consequence.max_health_delta != 0:
		profile.max_health = maxi(1, profile.max_health + consequence.max_health_delta)
		profile.current_health = clampi(profile.current_health, 0, profile.max_health)

	if consequence.swiftness_delta != 0:
		profile.swiftness = maxi(1, profile.swiftness + consequence.swiftness_delta)

	if consequence.might_delta != 0:
		profile.might = maxi(1, profile.might + consequence.might_delta)

	if consequence.physique_delta != 0:
		profile.physique = maxi(1, profile.physique + consequence.physique_delta)

	if consequence.spirit_delta != 0:
		profile.spirit = maxi(1, profile.spirit + consequence.spirit_delta)

	if consequence.warding_delta != 0:
		profile.warding = maxi(1, profile.warding + consequence.warding_delta)

	if consequence.soul_force_delta != 0:
		profile.soul_force = maxi(1, profile.soul_force + consequence.soul_force_delta)

	if consequence.willpower_delta != 0:
		profile.willpower = maxi(1, profile.willpower + consequence.willpower_delta)

	if consequence.escort_disciple_affection_delta != 0:
		profile.escort_disciple_affection = maxi(
			0,
			profile.escort_disciple_affection + consequence.escort_disciple_affection_delta
		)

	if consequence.spirit_stones_delta != 0:
		profile.spirit_stones = maxi(0, profile.spirit_stones + consequence.spirit_stones_delta)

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
