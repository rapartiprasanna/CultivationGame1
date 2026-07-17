class_name QueuedCombatAction
extends Resource

## Runtime queue entry created during the planning phase.
## Separates immutable technique data from per-turn targeting choices.

@export var action: CombatAction
@export var target_grid_position: Vector2i = Vector2i(-1, -1)
@export var target_combatant_id: String = ""
@export var beam_direction: Vector2i = Vector2i.ZERO
@export var movement_intent: CombatEnums.MovementIntent = CombatEnums.MovementIntent.GO_TO_TILE
## Committed movement points. movement_path is only a provisional planning preview.
@export var movement_point_budget: int = 0
@export var movement_path: Array[Vector2i] = []


func get_point_cost() -> int:
	if action == null:
		return 0
	if action.is_movement():
		var tile_budget := movement_point_budget
		if tile_budget <= 0:
			tile_budget = movement_path.size()
		return tile_budget * action.get_total_point_cost()
	return action.get_total_point_cost()


func duplicate_shallow() -> QueuedCombatAction:
	var copy := QueuedCombatAction.new()
	copy.action = action
	copy.target_grid_position = target_grid_position
	copy.target_combatant_id = target_combatant_id
	copy.beam_direction = beam_direction
	copy.movement_intent = movement_intent
	copy.movement_point_budget = movement_point_budget
	copy.movement_path = movement_path.duplicate()
	return copy
