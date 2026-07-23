class_name ItemData
extends Resource

## Modular shop / inventory item definition (Phase C6).
## Effects apply when the item is used from inventory (consumable or permanent tonic).

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
## Cost in spirit stones.
@export var price: int = 0
@export var max_stack: int = 99
## Applied on use: restore current HP (capped at max_health).
@export var heal_hp: int = 0
## Applied on use: restore current qi (capped at qi_capacity).
@export var restore_qi: int = 0
## Permanent attribute deltas applied on use.
@export var might_delta: int = 0
@export var physique_delta: int = 0
@export var spirit_delta: int = 0
@export var warding_delta: int = 0


func is_consumable() -> bool:
	return heal_hp > 0 or restore_qi > 0


func is_permanent_boost() -> bool:
	return (
		might_delta != 0
		or physique_delta != 0
		or spirit_delta != 0
		or warding_delta != 0
	)


func has_use_effect() -> bool:
	return is_consumable() or is_permanent_boost()
