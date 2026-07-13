class_name TurnPacingCalculator
extends RefCounted

const DEMO_TURN_DURATION_SECONDS: float = 3.0
const MIN_TURN_DURATION_SECONDS: float = 2.0
const MAX_TURN_DURATION_SECONDS: float = 8.0


static func get_turn_duration(_combatants: Array[CombatantState], _total_action_count: int = 0) -> float:
	# Demo uses a fixed duration. Future versions can replace this with one of:
	# - action-density scaling
	# - slowest-budget anchor
	# - hybrid budget/action weight formula
	return DEMO_TURN_DURATION_SECONDS


static func get_time_per_point(max_points: int, turn_duration: float) -> float:
	if max_points <= 0:
		return 0.0
	return turn_duration / float(max_points)


static func points_to_seconds(point_count: int, max_points: int, turn_duration: float) -> float:
	return float(point_count) * get_time_per_point(max_points, turn_duration)
