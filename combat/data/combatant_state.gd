class_name CombatantState
extends Resource

## Mutable combat participant state kept separate from view nodes.
## Stat names mirror PlayerProfile; swiftness is the per-turn action point budget.

@export var combatant_id: String = ""
@export var display_name: String = ""
@export var is_player: bool = false

@export var max_health: int = 100
@export var current_health: int = 100
@export var swiftness: int = 10

@export var might: int = 15
@export var physique: int = 12
@export var spirit: int = 20
@export var warding: int = 10
@export var soul_force: int = 5
@export var willpower: int = 8

@export var grid_position: Vector2i = Vector2i.ZERO
## Optional float tile-space position (Direction 2 continuous resolve). Not persisted;
## planning / saves use `grid_position`. Synced from sim after each resolve.
var world_position: Vector2 = Vector2.ZERO
@export var default_mode: CombatEnums.DefaultMode = CombatEnums.DefaultMode.DEFENSIVE
@export var friendly_fire_policy: CombatEnums.FriendlyFirePolicy = CombatEnums.FriendlyFirePolicy.MINIMIZE

var floating_points: int = 0
var last_target_id: String = ""
var queued_actions: Array[QueuedCombatAction] = []
var allocated_points: int = 0

## Planning readability (C5b.6): where this unit began the previous resolution,
## plus tiles entered while moving/blinking. Cleared until the first resolve.
var last_turn_start_position: Vector2i = Vector2i(-1, -1)
var last_turn_movement_trail: Array[Vector2i] = []
var has_last_turn_ghost: bool = false


func reset_turn_state() -> void:
	floating_points = 0
	queued_actions.clear()
	allocated_points = 0


## Snapshots start position + movement trail after a resolve for the next planning phase.
func record_last_turn_motion(
	start_position: Vector2i,
	trail_tiles: Array[Vector2i]
) -> void:
	last_turn_start_position = start_position
	last_turn_movement_trail = trail_tiles.duplicate()
	has_last_turn_ghost = (
		not trail_tiles.is_empty()
		or start_position != grid_position
	)


func get_remaining_points() -> int:
	return maxi(0, swiftness - allocated_points + floating_points)


func is_alive() -> bool:
	return current_health > 0


func apply_damage(amount: int) -> void:
	current_health = maxi(0, current_health - amount)


func get_attack_stat(channel: CombatEnums.DamageStatChannel) -> int:
	match channel:
		CombatEnums.DamageStatChannel.QI:
			return spirit
		CombatEnums.DamageStatChannel.SOUL:
			return soul_force
		_:
			return might


func get_mitigation_stat(channel: CombatEnums.DamageStatChannel) -> int:
	match channel:
		CombatEnums.DamageStatChannel.QI:
			return warding
		CombatEnums.DamageStatChannel.SOUL:
			return willpower
		_:
			return physique


static func from_player_profile(profile: PlayerProfile) -> CombatantState:
	var defaults := PlayerProfile.create_default()
	var source: PlayerProfile = profile if profile != null else defaults

	var combatant := CombatantState.new()
	combatant.combatant_id = "player"
	combatant.is_player = true
	if not source.player_name.is_empty():
		combatant.display_name = source.player_name
	elif not source.display_name.is_empty():
		combatant.display_name = source.display_name
	else:
		combatant.display_name = "Player"

	combatant.max_health = maxi(1, source.max_health)
	combatant.current_health = clampi(source.current_health, 0, combatant.max_health)
	combatant.swiftness = maxi(1, source.swiftness)
	combatant.might = maxi(1, source.might)
	combatant.physique = maxi(1, source.physique)
	combatant.spirit = maxi(1, source.spirit)
	combatant.warding = maxi(1, source.warding)
	combatant.soul_force = maxi(1, source.soul_force)
	combatant.willpower = maxi(1, source.willpower)
	combatant.grid_position = Vector2i(1, 3)
	combatant.default_mode = CombatEnums.DefaultMode.DEFENSIVE
	return combatant
