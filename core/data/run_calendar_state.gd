class_name RunCalendarState
extends Resource

## Per-save-slot calendar state (system-prompt.md §6.7 "Run calendar state").
## Current date, this-run activity log, and which MasterChronicle events are spent.

@export var current_day: int = 1
## Ordered entries: {"day": int, "text": String, "event_type": int (GameEnums.ChronicleEventType)}
@export var activity_log: Array[Dictionary] = []
@export var consumed_event_ids: Array[String] = []


func log_entry(
	day: int,
	text: String,
	event_type: GameEnums.ChronicleEventType = GameEnums.ChronicleEventType.MINOR
) -> void:
	activity_log.append({"day": day, "text": text, "event_type": event_type})


func mark_consumed(event_id: String) -> void:
	if not event_id.is_empty() and not consumed_event_ids.has(event_id):
		consumed_event_ids.append(event_id)


func has_consumed(event_id: String) -> bool:
	return consumed_event_ids.has(event_id)


func to_dict() -> Dictionary:
	return {
		"current_day": current_day,
		"activity_log": activity_log.duplicate(true),
		"consumed_event_ids": consumed_event_ids.duplicate(),
	}


static func from_dict(data: Dictionary) -> RunCalendarState:
	var state := RunCalendarState.new()
	state.current_day = maxi(1, int(data.get("current_day", 1)))

	var log: Variant = data.get("activity_log", [])
	if log is Array:
		for entry in log:
			if entry is Dictionary:
				state.activity_log.append({
					"day": int(entry.get("day", 1)),
					"text": str(entry.get("text", "")),
					"event_type": int(entry.get("event_type", GameEnums.ChronicleEventType.MINOR)),
				})

	var consumed: Variant = data.get("consumed_event_ids", [])
	if consumed is Array:
		for entry in consumed:
			state.consumed_event_ids.append(str(entry))

	return state
