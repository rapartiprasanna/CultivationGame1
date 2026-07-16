extends SceneTree

## Headless regression seed for the Calendar / Chronicle demo slice (C4).
## Run: godot --headless -s res://tests/calendar/activity_resolver_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_instant_activity_no_advance())
	failures.append_array(_test_no_event_flavor_advance())
	failures.append_array(_test_event_collapse_and_consumption())
	failures.append_array(_test_place_catalog_nesting())
	if failures.is_empty():
		print("activity_resolver_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("activity_resolver_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_instant_activity_no_advance() -> PackedStringArray:
	var failures: PackedStringArray = []
	var calendar := RunCalendarState.new()
	var event := ActivityResolver.resolve("elders_pavilion", "Elder's Pavilion", 0, calendar)
	if event != null:
		failures.append("instant activity should never trigger an event")
	if calendar.current_day != 1:
		failures.append("instant activity must not advance the calendar")
	if not calendar.activity_log.is_empty():
		failures.append("instant activity must not write a log entry")
	return failures


func _test_no_event_flavor_advance() -> PackedStringArray:
	var failures: PackedStringArray = []
	var calendar := RunCalendarState.new()
	## Day 1 training grounds visit is before the night-visit trigger window (day 2-6).
	var event := ActivityResolver.resolve("training_grounds", "Training Grounds", 1, calendar)
	if event != null:
		failures.append("day 1 training grounds should not yet match the night-visit event")
	if calendar.current_day != 2:
		failures.append("1-day activity should advance current_day by 1, got %d" % calendar.current_day)
	if calendar.activity_log.size() != 1:
		failures.append("expected exactly 1 flavor log entry, got %d" % calendar.activity_log.size())
	return failures


func _test_event_collapse_and_consumption() -> PackedStringArray:
	var failures: PackedStringArray = []
	var calendar := RunCalendarState.new()
	calendar.current_day = 2
	var event := ActivityResolver.resolve("training_grounds", "Training Grounds", 1, calendar)
	if event == null or event.id != "instructor_night_visit":
		failures.append("day 2 training grounds visit should trigger instructor_night_visit")
		return failures
	if not calendar.has_consumed("instructor_night_visit"):
		failures.append("triggered event must be marked consumed")
	if calendar.current_day != 3:
		failures.append("day 2 + 1-day event duration should land on day 3, got %d" % calendar.current_day)

	## Re-committing at a later day must not fire the same event twice.
	var second := ActivityResolver.resolve("training_grounds", "Training Grounds", 5, calendar)
	if second != null:
		failures.append("consumed event must not fire a second time this run")
	return failures


func _test_place_catalog_nesting() -> PackedStringArray:
	var failures: PackedStringArray = []
	if not PlaceCatalog.matches("sect_mountain", "training_grounds"):
		failures.append("event on parent place should match a child activity place")
	if PlaceCatalog.matches("training_grounds", "elders_pavilion"):
		failures.append("sibling places must not match each other")
	if not PlaceCatalog.matches("training_grounds", "training_grounds"):
		failures.append("identical place ids should match")
	return failures
