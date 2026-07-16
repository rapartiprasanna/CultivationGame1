class_name PlaceCatalog
extends RefCounted

## Nested place hierarchy for event matching (system-prompt.md §6.4).
## An event placed on a parent fires at any descendant place; siblings never match.

const PARENTS: Dictionary = {
	"training_grounds": "sect_mountain",
	"elders_pavilion": "sect_mountain",
	"mountain_gate": "sect_mountain",
	"outer_slope": "sect_mountain",
	"market_path": "sect_mountain",
	"meditation_chamber": "sect_mountain",
}


static func matches(event_place_id: String, activity_place_id: String) -> bool:
	if event_place_id.is_empty() or activity_place_id.is_empty():
		return false
	if event_place_id == activity_place_id:
		return true

	var current: String = activity_place_id
	var guard: int = 0
	while PARENTS.has(current) and guard < 8:
		current = PARENTS[current]
		if current == event_place_id:
			return true
		guard += 1
	return false
