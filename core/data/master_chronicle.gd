class_name MasterChronicle
extends RefCounted

## Read-only catalog of timed story events (system-prompt.md §6.7).
## ActivityResolver scans this; PlayerChronicle records which ids a player has seen.


static func get_events() -> Array[MasterChronicleEvent]:
	return [
		_night_training_visit(),
	]


static func get_event(event_id: String) -> MasterChronicleEvent:
	for event in get_events():
		if event.id == event_id:
			return event
	return null


static func _night_training_visit() -> MasterChronicleEvent:
	var event := MasterChronicleEvent.new()
	event.id = "instructor_night_visit"
	event.display_title = "A Lantern on the Training Grounds"
	event.spoiler_title = "Someone waits at the training grounds after dark..."
	event.place_id = "training_grounds"
	event.trigger_start_day = 2
	event.trigger_end_day = 6
	event.duration_days = 1
	event.event_type = GameEnums.ChronicleEventType.SIDE_STORY
	event.dialogue_script_id = "training_grounds_night_visit"
	return event
