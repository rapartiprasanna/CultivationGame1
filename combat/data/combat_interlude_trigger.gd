class_name CombatInterludeTrigger
extends Resource

## Data-driven mid-combat dialogue trigger. Consumed at runtime when matched.

@export var trigger_type: CombatEnums.InterludeTriggerType = CombatEnums.InterludeTriggerType.COMBAT_START
@export var turn_number: int = 0
@export var combatant_id: String = ""
@export var hp_ratio_threshold: float = 0.0
@export var action_id: String = ""
@export var dialogue_script_id: String = ""
@export var once: bool = true
## Runtime: set true after a successful once-trigger fires.
var consumed: bool = false

## Tutorial gating (optional). Lock-in disabled until these action ids are queued this turn.
@export var required_action_ids: PackedStringArray = []
## Tutorial gating (optional). Sidebar palette shows only these action ids when non-empty.
@export var allowed_palette_action_ids: PackedStringArray = []


func matches_combat_start() -> bool:
	return trigger_type == CombatEnums.InterludeTriggerType.COMBAT_START and not _is_spent()


func matches_planning_start(current_turn: int) -> bool:
	if trigger_type != CombatEnums.InterludeTriggerType.PLANNING_START or _is_spent():
		return false
	return turn_number <= 0 or turn_number == current_turn


func matches_after_resolve(current_turn: int) -> bool:
	if trigger_type != CombatEnums.InterludeTriggerType.AFTER_RESOLVE or _is_spent():
		return false
	return turn_number <= 0 or turn_number == current_turn


func matches_hp_below(target_combatant_id: String, hp_ratio: float) -> bool:
	if trigger_type != CombatEnums.InterludeTriggerType.HP_BELOW or _is_spent():
		return false
	if not combatant_id.is_empty() and combatant_id != target_combatant_id:
		return false
	return hp_ratio <= hp_ratio_threshold


func matches_combatant_defeated(defeated_id: String) -> bool:
	if trigger_type != CombatEnums.InterludeTriggerType.COMBATANT_DEFEATED or _is_spent():
		return false
	return combatant_id.is_empty() or combatant_id == defeated_id


func matches_player_action_queued(queued_action_id: String) -> bool:
	if trigger_type != CombatEnums.InterludeTriggerType.PLAYER_ACTION_QUEUED or _is_spent():
		return false
	return action_id.is_empty() or action_id == queued_action_id


func matches_combat_end() -> bool:
	return trigger_type == CombatEnums.InterludeTriggerType.COMBAT_END and not _is_spent()


func mark_consumed() -> void:
	if once:
		consumed = true


func _is_spent() -> bool:
	return once and consumed
