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
