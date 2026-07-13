class_name PlayerProfile
extends Resource

@export var display_name: String = "Disciple"
@export var cultivation_level: int = 1
@export var qi_capacity: int = 100
@export var karma: int = 0
@export var current_qi: int = 100


static func create_default() -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.display_name = "Disciple"
	profile.cultivation_level = 1
	profile.qi_capacity = 100
	profile.current_qi = 100
	profile.karma = 0
	return profile
