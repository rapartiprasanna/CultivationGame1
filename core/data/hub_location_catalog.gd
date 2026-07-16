class_name HubLocationCatalog
extends RefCounted


static func get_demo_locations() -> Array[HubLocationData]:
	## Anchors tuned to landmarks in assets/art/hub/sect_mountain.png
	var locations: Array[HubLocationData] = [
		_create(
			"training_grounds",
			"Training Grounds",
			"Practice forms and basic cultivation drills.",
			Vector2(0.58, 0.76),
			GameEnums.HubContentType.DIALOGUE,
			"training_grounds_intro",
			"",
			1
		),
		_create(
			"elders_pavilion",
			"Elder's Pavilion",
			"Seek guidance from the sect elder.",
			Vector2(0.44, 0.42),
			GameEnums.HubContentType.DIALOGUE,
			"elder_audience"
		),
		_create(
			"meditation_chamber",
			"Meditation Chamber",
			"Seal the door and cultivate in seclusion, heedless of the days outside.",
			Vector2(0.50, 0.20),
			GameEnums.HubContentType.SECLUSION,
			"seclusion_meditation",
			"",
			3
		),
		_create(
			"mountain_gate",
			"Mountain Gate",
			"A guarded path where rivals sometimes challenge disciples.",
			Vector2(0.28, 0.58),
			GameEnums.HubContentType.COMBAT,
			"mountain_gate_1v1"
		),
		_create(
			"outer_slope",
			"Outer Slope",
			"Two watchers guard the trail. Expect a harder skirmish.",
			Vector2(0.84, 0.40),
			GameEnums.HubContentType.COMBAT,
			"mountain_gate_1v2",
			"trained_morning_drills"
		),
		_create(
			"market_path",
			"Market Path",
			"A trail leading toward traveling merchants.",
			Vector2(0.72, 0.84),
			GameEnums.HubContentType.SHOP,
			"market_visit"
		),
	]
	for location in locations:
		location.refresh_unlock_from_flags()
	return locations


static func _create(
	location_id: String,
	display_name: String,
	description: String,
	anchor_position: Vector2,
	content_type: GameEnums.HubContentType,
	trigger_id: String,
	required_unlock_flag: String = "",
	time_cost_days: int = 0
) -> HubLocationData:
	var location := HubLocationData.new()
	location.id = location_id
	location.display_name = display_name
	location.description = description
	location.anchor_position = anchor_position
	location.content_type = content_type
	location.narrative_trigger_id = trigger_id
	location.required_unlock_flag = required_unlock_flag
	location.is_unlocked = required_unlock_flag.is_empty()
	location.time_cost_days = time_cost_days
	return location
