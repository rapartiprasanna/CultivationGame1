class_name EncounterCatalog
extends RefCounted

## Builds demo combatant layouts from encounter IDs.


static func build_player() -> CombatantState:
	var player := CombatantState.new()
	player.combatant_id = "player"
	player.display_name = "Player"
	player.is_player = true
	player.max_points = 10
	player.strength = 12
	player.defense = 10
	player.max_hp = 100
	player.current_hp = 100
	player.grid_position = Vector2i(1, 3)
	player.default_mode = CombatEnums.DefaultMode.DEFENSIVE
	return player


static func build_enemies(encounter_id: String) -> Array[CombatantState]:
	match encounter_id:
		"mountain_gate_1v2", "gate_ambush_1v2":
			return [_rival_disciple(), _outer_sentinel()]
		_:
			return [_rival_disciple()]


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
