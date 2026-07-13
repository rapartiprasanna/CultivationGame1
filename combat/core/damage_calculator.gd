class_name DamageCalculator
extends RefCounted

const MIN_DAMAGE_MULTIPLIER: float = 0.85
const MAX_DAMAGE_MULTIPLIER: float = 1.15
const EXTREME_MITIGATION_CAP: float = 0.92


static func roll_damage_multiplier(_mastery: float = 0.0) -> float:
	# Demo: small flat RNG. Future mastery will narrow or shift this distribution.
	return randf_range(MIN_DAMAGE_MULTIPLIER, MAX_DAMAGE_MULTIPLIER)


static func calculate_base_damage(
	attack_points: int,
	technique_power: float,
	attacker_strength: int
) -> float:
	var strength_factor := 1.0 + float(attacker_strength) * 0.05
	return float(attack_points) * technique_power * strength_factor


static func calculate_mitigation_ratio(
	defender_defense: int,
	attacker_strength: int,
	block_skill_factor: float,
	penetration: float
) -> float:
	if block_skill_factor <= 0.0:
		return 0.0

	var defense_ratio := float(defender_defense) / maxf(1.0, float(attacker_strength))
	var raw_mitigation := defense_ratio * block_skill_factor
	raw_mitigation *= 1.0 - clampf(penetration, 0.0, 1.0)
	return clampf(raw_mitigation, 0.0, EXTREME_MITIGATION_CAP)


static func calculate_final_damage(
	attack_points: int,
	technique_power: float,
	attacker_strength: int,
	defender_defense: int,
	block_skill_factor: float,
	penetration: float,
	mastery: float = 0.0
) -> int:
	var base_damage := calculate_base_damage(attack_points, technique_power, attacker_strength)
	var rng_multiplier := roll_damage_multiplier(mastery)
	var raw_damage := base_damage * rng_multiplier
	var mitigation := calculate_mitigation_ratio(
		defender_defense,
		attacker_strength,
		block_skill_factor,
		penetration
	)
	return maxi(0, int(round(raw_damage * (1.0 - mitigation))))
