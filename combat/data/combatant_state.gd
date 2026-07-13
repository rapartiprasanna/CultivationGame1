class_name CombatantState
extends Resource

## Mutable combat participant state kept separate from view nodes.

@export var combatant_id: String = ""
@export var display_name: String = ""
@export var is_player: bool = false

@export var max_points: int = 10
@export var strength: int = 10
@export var defense: int = 10
@export var max_hp: int = 100
@export var current_hp: int = 100

@export var grid_position: Vector2i = Vector2i.ZERO
@export var default_mode: CombatEnums.DefaultMode = CombatEnums.DefaultMode.DEFENSIVE
@export var friendly_fire_policy: CombatEnums.FriendlyFirePolicy = CombatEnums.FriendlyFirePolicy.MINIMIZE

var floating_points: int = 0
var last_target_id: String = ""
var queued_actions: Array[QueuedCombatAction] = []
var allocated_points: int = 0


func reset_turn_state() -> void:
	floating_points = 0
	queued_actions.clear()
	allocated_points = 0


func get_remaining_points() -> int:
	return maxi(0, max_points - allocated_points + floating_points)


func is_alive() -> bool:
	return current_hp > 0


func apply_damage(amount: int) -> void:
	current_hp = maxi(0, current_hp - amount)
