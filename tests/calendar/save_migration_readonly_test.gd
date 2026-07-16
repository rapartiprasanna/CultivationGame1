extends SceneTree

## Read-only sanity check: verifies SaveService.migrate/build_calendar_from_slot
## handle real pre-existing v2 save slots without writing anything back to disk.
## Run: godot --headless -s res://tests/calendar/save_migration_readonly_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	for slot_index in SaveService.SLOT_COUNT:
		if SaveService.slot_exists(slot_index):
			failures.append_array(_test_slot_migration_is_read_safe(slot_index))
	if failures.is_empty():
		print("save_migration_readonly_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("save_migration_readonly_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_slot_migration_is_read_safe(slot_index: int) -> PackedStringArray:
	var failures: PackedStringArray = []
	var data := SaveService.read_slot(slot_index)
	if data.is_empty():
		failures.append("slot %d: read_slot returned empty data" % slot_index)
		return failures

	if int(data.get("version", 0)) != SaveService.SAVE_VERSION:
		failures.append(
			"slot %d: migrated version should be %d, got %s"
				% [slot_index, SaveService.SAVE_VERSION, str(data.get("version"))]
		)

	var calendar := SaveService.build_calendar_from_slot(data)
	if calendar == null:
		failures.append("slot %d: build_calendar_from_slot returned null" % slot_index)
		return failures
	if calendar.current_day != 1:
		failures.append(
			"slot %d: pre-calendar save should default to day 1, got %d"
				% [slot_index, calendar.current_day]
		)
	if not calendar.activity_log.is_empty():
		failures.append("slot %d: pre-calendar save should have an empty activity log" % slot_index)

	var profile := SaveService.build_profile_from_slot(data)
	if profile == null:
		failures.append("slot %d: build_profile_from_slot returned null" % slot_index)

	print("slot %d OK — display_name=%s day=%d" % [slot_index, profile.display_name, calendar.current_day])
	return failures
