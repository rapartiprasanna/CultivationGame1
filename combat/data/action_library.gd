class_name ActionLibrary
extends RefCounted

const WALK_ID: String = "walk"
const PUNCH_ID: String = "punch"
const BLOCK_ID: String = "block"
const BEAM_ID: String = "beam"
const BLINK_ID: String = "blink"


static func create_walk() -> CombatAction:
	var action := CombatAction.new()
	action.id = WALK_ID
	action.display_name = "Walk"
	action.description = "Commit movement points toward a tile or target; live-repaths each tick."
	action.windup_points = 0
	action.duration_points = 1
	action.technique_type = CombatEnums.TechniqueType.MOVE
	action.default_behavior = CombatEnums.DefaultBehavior.CHASE
	action.technique_power = 0.0
	action.stability = 1
	action.vfx_color = Color(0.35, 0.75, 0.95, 1.0)
	action.vfx_scale = 0.8
	return action


static func create_punch() -> CombatAction:
	var action := CombatAction.new()
	action.id = PUNCH_ID
	action.display_name = "Punch"
	action.description = "Basic melee strike against an adjacent target."
	action.windup_points = 3
	action.duration_points = 0
	action.technique_type = CombatEnums.TechniqueType.MELEE
	action.technique_power = 1.0
	action.stability = 1
	action.interrupt_value = 0
	action.range_tiles = 1
	action.vfx_color = Color(1.0, 0.52, 0.22, 1.0)
	action.vfx_scale = 0.95
	return action


static func create_block() -> CombatAction:
	var action := CombatAction.new()
	action.id = BLOCK_ID
	action.display_name = "Block"
	action.description = "Mitigate incoming damage for the duration of the block."
	action.windup_points = 0
	action.duration_points = 1
	action.technique_type = CombatEnums.TechniqueType.BLOCK
	action.default_behavior = CombatEnums.DefaultBehavior.BLOCK
	action.technique_power = 0.0
	action.stability = 3
	action.block_skill_factor = 0.45
	action.vfx_color = Color(0.35, 0.62, 1.0, 1.0)
	action.vfx_scale = 1.0
	return action


static func create_beam() -> CombatAction:
	var action := CombatAction.new()
	action.id = BEAM_ID
	action.display_name = "Qi Beam"
	action.description = "Sustained line attack; damages each duration tick. Partial block penetration."
	action.windup_points = 3
	action.duration_points = 3
	action.technique_type = CombatEnums.TechniqueType.RANGED_LINE
	action.technique_power = 2.8
	action.stability = 4
	action.interrupt_value = 1
	action.penetration = 0.35
	action.range_tiles = 4
	action.beam_length_tiles = 4
	action.vfx_color = Color(0.35, 0.9, 1.0, 1.0)
	action.vfx_scale = 1.2
	return action


static func create_blink() -> CombatAction:
	var action := CombatAction.new()
	action.id = BLINK_ID
	action.display_name = "Blink"
	action.description = "Teleport to a tile within Chebyshev range."
	action.windup_points = 4
	action.duration_points = 0
	action.technique_type = CombatEnums.TechniqueType.TELEPORT
	action.technique_power = 0.0
	action.stability = 2
	action.interrupt_value = 2
	action.range_tiles = 5
	action.vfx_color = Color(0.65, 0.82, 1.0, 1.0)
	action.vfx_scale = 1.1
	return action


static func get_starter_kit() -> Array[CombatAction]:
	return [
		create_walk(),
		create_punch(),
		create_block(),
		create_beam(),
		create_blink(),
	]
