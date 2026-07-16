class_name ActivityResolver
extends RefCounted

## Applies the activity resolution algorithm from system-prompt.md §6.6 to a single
## hub commitment. Mutates the run's RunCalendarState (log + consumed ids + current_day)
## and returns the MasterChronicleEvent that fired, or null if none did.
##
## Seclusion is intentionally NOT resolved here — it never scans for events by design
## (§6.6 step 1); GameStateManager.commit_seclusion advances the calendar directly.

const DEFAULT_FLAVOR := "The day passes with quiet effort."
const FLAVOR_LINES: Dictionary = {
	"training_grounds": "You drill forms until your muscles ache and your breath steadies.",
}


## location_place_id doubles as the HubLocationData.id (demo hubs are places themselves).
static func resolve(
	location_place_id: String,
	location_display_name: String,
	duration_days: int,
	run_calendar: RunCalendarState
) -> MasterChronicleEvent:
	var duration: int = maxi(0, duration_days)
	if duration <= 0:
		## Instant activities (e.g. Elder's Pavilion) never advance the calendar or
		## scan for events — §6.4 "elders_pavilion — instant (no calendar advance)".
		return null

	var start_day: int = run_calendar.current_day
	var matched_event: MasterChronicleEvent = null
	var matched_offset: int = 0

	for offset in range(duration):
		var day: int = start_day + offset
		var candidate := _find_matching_event(location_place_id, day, run_calendar)
		if candidate != null:
			matched_event = candidate
			matched_offset = offset
			break

	if matched_event == null:
		run_calendar.log_entry(
			start_day,
			"%s: %s" % [location_display_name, _flavor_for(location_place_id)],
			GameEnums.ChronicleEventType.MINOR
		)
		run_calendar.current_day = start_day + duration
		return null

	## Look-ahead collapse (§6.6 step 2): lead-in days play as the chosen activity,
	## no generic empty beat, then the event itself occupies its own duration.
	if matched_offset > 0:
		run_calendar.log_entry(
			start_day,
			"%s: %s (%d day%s)" % [
				location_display_name,
				_flavor_for(location_place_id),
				matched_offset,
				"" if matched_offset == 1 else "s",
			],
			GameEnums.ChronicleEventType.MINOR
		)

	var event_day: int = start_day + matched_offset
	run_calendar.log_entry(event_day, matched_event.display_title, matched_event.event_type)
	run_calendar.mark_consumed(matched_event.id)
	run_calendar.current_day = event_day + matched_event.duration_days
	return matched_event


static func _find_matching_event(
	activity_place_id: String,
	day: int,
	run_calendar: RunCalendarState
) -> MasterChronicleEvent:
	for event in MasterChronicle.get_events():
		if run_calendar.has_consumed(event.id):
			continue
		if not event.is_in_trigger_window(day):
			continue
		if not PlaceCatalog.matches(event.place_id, activity_place_id):
			continue
		return event
	return null


static func _flavor_for(location_place_id: String) -> String:
	return FLAVOR_LINES.get(location_place_id, DEFAULT_FLAVOR)
