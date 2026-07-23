class_name CombatAction
extends Resource

## Data-driven definition for a single combat technique.
## Analogous to a Java skill definition loaded from configuration.

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""

@export var windup_points: int = 0
@export var duration_points: int = 0

@export var qi_cost: int = 0
@export var technique_type: CombatEnums.TechniqueType = CombatEnums.TechniqueType.MELEE
@export var default_behavior: CombatEnums.DefaultBehavior = CombatEnums.DefaultBehavior.NONE

@export var technique_power: float = 1.0
@export var stability: int = 0
@export var interrupt_value: int = 0
@export_range(0.0, 1.0, 0.01) var penetration: float = 0.0
## Block stance mitigation multiplier (0 = non-block / use engine default for basic Block).
@export_range(0.0, 1.0, 0.01) var block_skill_factor: float = 0.0

@export var range_tiles: int = 1
@export var beam_length_tiles: int = 0
@export var cooldown_turns: int = 0

@export var friendly_fire_policy: CombatEnums.FriendlyFirePolicy = CombatEnums.FriendlyFirePolicy.MINIMIZE
## Presentation-only parameters consumed by the procedural combat VFX layer.
@export var vfx_color: Color = Color.WHITE
@export_range(0.25, 3.0, 0.05) var vfx_scale: float = 1.0


func get_total_point_cost() -> int:
	return windup_points + duration_points


func is_melee() -> bool:
	return technique_type == CombatEnums.TechniqueType.MELEE


func is_block() -> bool:
	return technique_type == CombatEnums.TechniqueType.BLOCK


func is_movement() -> bool:
	return technique_type == CombatEnums.TechniqueType.MOVE


func is_teleport() -> bool:
	return technique_type == CombatEnums.TechniqueType.TELEPORT
