class_name DamageCalculator
extends RefCounted

## Multi-layered mitigation model (see cultivation_progression_system.md §3):
## 1. Passive Defense Ratio — a diminishing-returns ratio of attacker power vs.
##    defender's mitigation stat. Always active, win or lose, blocking or not.
## 2. Active Block — a supplementary layer only present while the defender is
##    in an active block window; attacker penetration counters this layer only.
## The two layers are summed, then capped, so passive defense is never "0 if
## not blocking" and matchups with comparable stats let most damage through.

const MIN_DAMAGE_MULTIPLIER: float = 0.85
const MAX_DAMAGE_MULTIPLIER: float = 1.15

## Weight applied to the defender's mitigation stat inside the passive ratio.
## At weight 1.0, equal attacker/defender stats would mitigate 50%; the demo
## halves that pull so equal stats land closer to ~33% passive mitigation.
const PASSIVE_DEFENSE_WEIGHT: float = 0.5

## Combined passive + active mitigation is capped below 100% so a hit always
## deals at least a sliver of damage (final_damage floors at 1, never 0).
const MAX_MITIGATION_CAP: float = 0.95


static func roll_damage_multiplier(_mastery: float = 0.0) -> float:
	# Demo: small flat RNG. Future mastery will narrow or shift this distribution.
	return randf_range(MIN_DAMAGE_MULTIPLIER, MAX_DAMAGE_MULTIPLIER)


static func channel_for_technique(technique_type: CombatEnums.TechniqueType) -> CombatEnums.DamageStatChannel:
	match technique_type:
		CombatEnums.TechniqueType.RANGED_LINE:
			return CombatEnums.DamageStatChannel.QI
		_:
			return CombatEnums.DamageStatChannel.PHYSICAL


static func calculate_base_damage(
	attack_points: int,
	technique_power: float,
	attacker_stat: int
) -> float:
	var attack_factor := 1.0 + float(attacker_stat) * 0.05
	return float(attack_points) * technique_power * attack_factor


## Diminishing-returns ratio: close matchups (attacker_stat ≈ defender_mitigation)
## let most damage through; lopsided matchups shrink damage toward (but never to)
## zero. Unlike active blocking, this layer is always evaluated — passive armor
## protects a combatant even when they aren't spending an action to block.
static func calculate_passive_mitigation(attacker_stat: int, defender_mitigation: int) -> float:
	var weighted_defense := float(defender_mitigation) * PASSIVE_DEFENSE_WEIGHT
	var denominator := float(attacker_stat) + weighted_defense
	if denominator <= 0.0:
		return 0.0
	return 1.0 - (float(attacker_stat) / denominator)


## Supplementary layer only while a block window is active. Attacker
## penetration reduces this layer specifically, leaving passive defense
## (armor/willpower/warding) untouched — "tactical synergy" bypass, not a
## flat damage-reduction counter.
static func calculate_active_block_mitigation(block_skill_factor: float, penetration: float) -> float:
	if block_skill_factor <= 0.0:
		return 0.0
	return block_skill_factor * (1.0 - clampf(penetration, 0.0, 1.0))


static func calculate_final_mitigation(passive_mitigation: float, active_block_mitigation: float) -> float:
	return clampf(passive_mitigation + active_block_mitigation, 0.0, MAX_MITIGATION_CAP)


static func calculate_final_damage(
	attack_points: int,
	technique_power: float,
	attacker: CombatantState,
	defender: CombatantState,
	block_skill_factor: float,
	penetration: float,
	channel: CombatEnums.DamageStatChannel,
	mastery: float = 0.0
) -> int:
	var attacker_stat := attacker.get_attack_stat(channel)
	var defender_mitigation := defender.get_mitigation_stat(channel)

	var base_damage := calculate_base_damage(attack_points, technique_power, attacker_stat)
	var rng_multiplier := roll_damage_multiplier(mastery)
	var raw_damage := base_damage * rng_multiplier

	var passive_mitigation := calculate_passive_mitigation(attacker_stat, defender_mitigation)
	var active_block_mitigation := calculate_active_block_mitigation(block_skill_factor, penetration)
	var final_mitigation := calculate_final_mitigation(passive_mitigation, active_block_mitigation)

	# Floors at 1, never 0 — a hit always lands for something, even against a
	# vastly tougher defender, however negligible at the low end of the scale.
	return maxi(1, int(round(raw_damage * (1.0 - final_mitigation))))
