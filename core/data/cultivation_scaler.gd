class_name CultivationScaler
extends RefCounted

## Character-sheet stat scaling for the cultivation realm system
## (see cultivation_progression_system.md §1–2).
##
## Progression is stored as two integers rather than one float/string:
## `major_level` (the realm) and `minor_level` (1–10 sub-tier within it).
## This class is the single source of truth for turning that pair into a
## base attribute value or a display title — character sheets (PlayerProfile,
## CombatantState, future NPC templates) should call into here rather than
## re-deriving the curve locally.

enum MajorRealm {
	MORTAL = 0,
	QI_GATHERING = 1,
	FOUNDATION_ESTABLISHMENT = 2,
	CORE_FORMATION = 3,
	NASCENT_SOUL = 4,
	SPIRIT_TRANSFORMATION = 5,
	VOID_REFINEMENT = 6,
	BODY_INTEGRATION = 7,
	MAHAYANA = 8,
	TRUE_IMMORTAL = 9,
}

const MINOR_LEVEL_MIN: int = 1
const MINOR_LEVEL_MAX: int = 10


## Base attribute value a fresh minor_level == 1 disciple starts a realm with.
static func get_realm_base_start(major: int) -> int:
	match major:
		0: return 5
		1: return 10
		2: return 30
		3: return 80
		4: return 200
		_: return 500


## Flat attribute gain applied per minor_level step within a realm.
static func get_realm_minor_growth(major: int) -> int:
	match major:
		0: return 0
		1: return 1
		2: return 2
		3: return 4
		4: return 8
		_: return 16


## Controlled geometric step: base_start + (minor - 1) * growth_rate.
## Deliberately linear *within* a realm and only geometric *across* realms,
## so a peak-tier disciple of a lower realm can plausibly out-scale a
## low-tier disciple of the realm directly above.
static func calculate_base_stat(major: int, minor: int) -> int:
	if major == 0:
		return get_realm_base_start(0)
	var base_start: int = get_realm_base_start(major)
	var growth_rate: int = get_realm_minor_growth(major)
	var minor_bonus: int = (clampi(minor, MINOR_LEVEL_MIN, MINOR_LEVEL_MAX) - 1) * growth_rate
	return base_start + minor_bonus


## UI display wrapper, e.g. "Qi Gathering - Peak Stage", "Foundation
## Establishment - Low Stage". Mortal has no sub-tier.
static func get_cultivation_title(major: int, minor: int) -> String:
	if major == MajorRealm.MORTAL:
		return "Mortal"

	var realm_name: String = MajorRealm.keys()[major].capitalize()
	var sub_tier: String = ""

	match minor:
		1, 2, 3:
			sub_tier = "Low"
		4, 5, 6:
			sub_tier = "Mid"
		7, 8, 9:
			sub_tier = "High"
		10:
			sub_tier = "Peak"
		_:
			sub_tier = "Low"

	return "%s - %s Stage" % [realm_name, sub_tier]
