class_name EncounterCatalog
extends RefCounted

## Builds demo combatant layouts from encounter IDs.


static func build_player() -> CombatantState:
	## Fallback for callers without a profile (legacy / tests).
	return build_player_from_profile(null)


static func build_player_from_profile(profile: PlayerProfile) -> CombatantState:
	var level: int = 1
	var display: String = "Player"
	if profile != null:
		level = maxi(profile.cultivation_level, 1)
		if not profile.player_name.is_empty():
			display = profile.player_name
		elif not profile.display_name.is_empty():
			display = profile.display_name

	var player := CombatantState.new()
	player.combatant_id = "player"
	player.display_name = display
	player.is_player = true
	## Simple profile → combat mapping. Karma is unused here.
	player.max_points = 9 + level
	player.strength = 10 + level
	player.defense = 10
	player.max_hp = 100
	player.current_hp = 100
	player.grid_position = Vector2i(1, 3)
	player.default_mode = CombatEnums.DefaultMode.DEFENSIVE
	return player


static func build_enemies(encounter_id: String) -> Array[CombatantState]:
	match encounter_id:
		"intro_bandit_tutorial":
			return [_wounded_bandit()]
		"mountain_gate_1v2", "gate_ambush_1v2":
			return [_rival_disciple(), _outer_sentinel()]
		_:
			return [_rival_disciple()]


static func get_player_action_ids(encounter_id: String) -> Array[String]:
	match encounter_id:
		"intro_bandit_tutorial":
			return [
				ActionLibrary.WALK_ID,
				ActionLibrary.PUNCH_ID,
				ActionLibrary.BLOCK_ID,
			]
		_:
			return [
				ActionLibrary.WALK_ID,
				ActionLibrary.PUNCH_ID,
				ActionLibrary.BLOCK_ID,
				ActionLibrary.BEAM_ID,
				ActionLibrary.BLINK_ID,
			]


static func get_interludes(encounter_id: String) -> Array[CombatInterludeTrigger]:
	match encounter_id:
		"intro_bandit_tutorial":
			return _build_intro_bandit_interludes()
		_:
			var empty: Array[CombatInterludeTrigger] = []
			return empty


static func _build_intro_bandit_interludes() -> Array[CombatInterludeTrigger]:
	var interludes: Array[CombatInterludeTrigger] = []
	interludes.append(
		_interlude(
			CombatEnums.InterludeTriggerType.COMBAT_START,
			"intro_bandit_tut_start",
			0,
			[ActionLibrary.WALK_ID],
			[ActionLibrary.WALK_ID]
		)
	)
	interludes.append(
		_interlude(
			CombatEnums.InterludeTriggerType.PLANNING_START,
			"intro_bandit_tut_punch",
			2,
			[ActionLibrary.PUNCH_ID],
			[ActionLibrary.WALK_ID, ActionLibrary.PUNCH_ID]
		)
	)
	interludes.append(
		_interlude(
			CombatEnums.InterludeTriggerType.PLANNING_START,
			"intro_bandit_tut_block",
			3,
			[ActionLibrary.BLOCK_ID],
			[ActionLibrary.WALK_ID, ActionLibrary.PUNCH_ID, ActionLibrary.BLOCK_ID]
		)
	)
	interludes.append(
		_interlude(
			CombatEnums.InterludeTriggerType.AFTER_RESOLVE,
			"intro_bandit_tut_free",
			3,
			[],
			[]
		)
	)
	interludes.append(
		_hp_below_interlude("intro_bandit_tut_rescue", "player", 0.25)
	)
	interludes.append(
		_interlude(
			CombatEnums.InterludeTriggerType.COMBAT_END,
			"intro_bandit_tut_end",
			0,
			[],
			[]
		)
	)
	return interludes


static func _interlude(
	trigger_type: CombatEnums.InterludeTriggerType,
	dialogue_script_id: String,
	turn_number: int,
	required_action_ids: Array[String],
	allowed_palette_action_ids: Array[String]
) -> CombatInterludeTrigger:
	var trigger := CombatInterludeTrigger.new()
	trigger.trigger_type = trigger_type
	trigger.dialogue_script_id = dialogue_script_id
	trigger.turn_number = turn_number
	trigger.required_action_ids = PackedStringArray(required_action_ids)
	trigger.allowed_palette_action_ids = PackedStringArray(allowed_palette_action_ids)
	trigger.once = true
	return trigger


static func _hp_below_interlude(
	dialogue_script_id: String,
	combatant_id: String,
	hp_ratio_threshold: float
) -> CombatInterludeTrigger:
	var trigger := CombatInterludeTrigger.new()
	trigger.trigger_type = CombatEnums.InterludeTriggerType.HP_BELOW
	trigger.dialogue_script_id = dialogue_script_id
	trigger.combatant_id = combatant_id
	trigger.hp_ratio_threshold = hp_ratio_threshold
	trigger.once = true
	return trigger


static func _wounded_bandit() -> CombatantState:
	var enemy := CombatantState.new()
	enemy.combatant_id = "bandit_1"
	enemy.display_name = "Wounded Bandit"
	enemy.max_points = 6
	enemy.strength = 6
	enemy.defense = 6
	enemy.max_hp = 18
	enemy.current_hp = 18
	enemy.grid_position = Vector2i(5, 3)
	enemy.default_mode = CombatEnums.DefaultMode.AGGRESSIVE
	enemy.friendly_fire_policy = CombatEnums.FriendlyFirePolicy.MINIMIZE
	return enemy


static func _rival_disciple() -> CombatantState:
	var enemy := CombatantState.new()
	enemy.combatant_id = "enemy_1"
	enemy.display_name = "Rival Disciple"
	enemy.max_points = 8
	enemy.strength = 10
	enemy.defense = 8
	enemy.max_hp = 50
	enemy.current_hp = 50
	enemy.grid_position = Vector2i(6, 3)
	enemy.default_mode = CombatEnums.DefaultMode.AGGRESSIVE
	enemy.friendly_fire_policy = CombatEnums.FriendlyFirePolicy.MINIMIZE
	return enemy


static func _outer_sentinel() -> CombatantState:
	var enemy := CombatantState.new()
	enemy.combatant_id = "enemy_2"
	enemy.display_name = "Outer Sentinel"
	enemy.max_points = 7
	enemy.strength = 9
	enemy.defense = 9
	enemy.max_hp = 20
	enemy.current_hp = 20
	enemy.grid_position = Vector2i(6, 5)
	enemy.default_mode = CombatEnums.DefaultMode.DEFENSIVE
	enemy.friendly_fire_policy = CombatEnums.FriendlyFirePolicy.MINIMIZE
	return enemy
