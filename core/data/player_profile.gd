class_name PlayerProfile
extends Resource

@export var display_name: String = "Disciple"
## Given name set during the intro; used for [playerName] substitution.
@export var player_name: String = ""
@export var cultivation_level: int = 1
@export var qi_capacity: int = 100
@export var karma: int = 0
@export var current_qi: int = 100
## Stub affection metric for the junior disciple (relationship system is Phase D).
@export var escort_disciple_affection: int = 0


static func create_default() -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.display_name = "Disciple"
	profile.player_name = ""
	profile.cultivation_level = 1
	profile.qi_capacity = 100
	profile.current_qi = 100
	profile.karma = 0
	profile.escort_disciple_affection = 0
	return profile
