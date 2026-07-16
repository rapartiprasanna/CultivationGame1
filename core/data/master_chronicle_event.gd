class_name MasterChronicleEvent
extends Resource

## Authoring truth for a single timed story event (system-prompt.md §6.5, §6.7).
## Not player-editable; MasterChronicle is the read-only catalog of these.

@export var id: String = ""
@export var display_title: String = ""
## Partial-reveal text shown for faded future markers (date + place + color + this line).
@export var spoiler_title: String = ""
## Place id this event is anchored to; matches via PlaceCatalog (parent → any child).
@export var place_id: String = ""
## Inclusive day window during which arriving at a matching place can start the event.
@export var trigger_start_day: int = 1
@export var trigger_end_day: int = 1
## Calendar days consumed once triggered, regardless of where in the window it hit.
@export var duration_days: int = 1
@export var event_type: GameEnums.ChronicleEventType = GameEnums.ChronicleEventType.MINOR
## Dialogue script started when the event fires (content hook for the demo slice).
@export var dialogue_script_id: String = ""


func is_in_trigger_window(day: int) -> bool:
	return day >= trigger_start_day and day <= trigger_end_day
