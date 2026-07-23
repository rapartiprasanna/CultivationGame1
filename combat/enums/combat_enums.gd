class_name CombatEnums
extends RefCounted


enum TechniqueType {
	MELEE,
	RANGED_LINE,
	AOE,
	MOVE,
	TELEPORT,
	BLOCK,
}


enum DefaultBehavior {
	NONE,
	CHASE,
	BLOCK,
}


enum DefaultMode {
	AGGRESSIVE,
	DEFENSIVE,
}


enum MovementIntent {
	GO_TO_TILE,
	APPROACH_TARGET,
	RETREAT_FROM_TARGET,
}


enum FriendlyFirePolicy {
	MINIMIZE,
	IGNORE,
}


enum CombatPhase {
	PLANNING,
	RESOLVING,
	COMPLETE,
}


enum TimelineEventType {
	WINDUP_START,
	WINDUP_END,
	DURATION_START,
	DURATION_TICK,
	DURATION_END,
	EXECUTION,
}


enum InterludeTriggerType {
	COMBAT_START,
	PLANNING_START,
	AFTER_RESOLVE,
	HP_BELOW,
	COMBATANT_DEFEATED,
	PLAYER_ACTION_QUEUED,
	COMBAT_END,
}


## Which combatant stat pair resolves damage for a technique.
enum DamageStatChannel {
	PHYSICAL,
	QI,
	SOUL,
}


## Visual replay steps recorded during instant resolution (C5).
enum PlaybackStepKind {
	LOG,
	MOVE,
	BLINK,
	BLOCK_FLASH,
	INTERRUPT_FLASH,
	ATTACK_SWING,
	HIT_IMPACT,
	BEAM_LINE,
	MISS_WHIFF,
}
