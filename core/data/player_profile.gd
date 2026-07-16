class_name PlayerProfile
extends Resource

@export var display_name: String = "Disciple"
## Given name set during the intro; used for [playerName] substitution.
@export var player_name: String = ""

# --- Core Resource Pools ---
@export var max_health: int = 100
@export var current_health: int = 100
@export var qi_capacity: int = 50
@export var current_qi: int = 50

# --- Initiative / Speed ---
@export var swiftness: int = 10

# --- Tier 1: Physical Attributes ---
@export var might: int = 15
@export var physique: int = 12

# --- Tier 2: Qi / Spiritual Attributes ---
@export var spirit: int = 20
@export var warding: int = 10

# --- Tier 3: Soul / Mind Attributes ---
@export var soul_force: int = 5
@export var willpower: int = 8

# --- Narrative (non-combat formula) ---
@export var karma: int = 0
## Stub affection metric for the junior disciple (relationship system is Phase D).
@export var escort_disciple_affection: int = 0


static func create_default() -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.display_name = "Disciple"
	profile.player_name = ""
	profile.max_health = 100
	profile.current_health = 100
	profile.qi_capacity = 50
	profile.current_qi = 50
	profile.swiftness = 10
	profile.might = 15
	profile.physique = 12
	profile.spirit = 20
	profile.warding = 10
	profile.soul_force = 5
	profile.willpower = 8
	profile.karma = 0
	profile.escort_disciple_affection = 0
	return profile
