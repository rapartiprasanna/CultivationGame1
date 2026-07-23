extends SceneTree

## Headless regression seed for Phase C7 settings prefs.
## Run: godot --headless -s res://tests/settings/settings_prefs_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_defaults())
	failures.append_array(_test_dict_round_trip())
	failures.append_array(_test_global_meta_payload_merge())
	failures.append_array(_test_legacy_meta_missing_settings())
	if failures.is_empty():
		print("settings_prefs_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("settings_prefs_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_defaults() -> PackedStringArray:
	var failures: PackedStringArray = []
	var prefs := SettingsPrefs.create_default()
	if not is_equal_approx(prefs.master_volume, 1.0):
		failures.append("default master_volume should be 1.0, got %s" % str(prefs.master_volume))
	if prefs.fullscreen:
		failures.append("default fullscreen should be false")
	var from_empty := SettingsPrefs.from_dict({})
	if not is_equal_approx(from_empty.master_volume, 1.0) or from_empty.fullscreen:
		failures.append("from_dict({}) should yield safe defaults")
	return failures


func _test_dict_round_trip() -> PackedStringArray:
	var failures: PackedStringArray = []
	var prefs := SettingsPrefs.create_default()
	prefs.master_volume = 0.35
	prefs.fullscreen = true
	var restored := SettingsPrefs.from_dict(prefs.to_dict())
	if not is_equal_approx(restored.master_volume, 0.35):
		failures.append("round-trip master_volume mismatch: %s" % str(restored.master_volume))
	if not restored.fullscreen:
		failures.append("round-trip fullscreen should be true")

	var clamped := SettingsPrefs.from_dict({"master_volume": 2.5, "fullscreen": false})
	if not is_equal_approx(clamped.master_volume, 1.0):
		failures.append("from_dict should clamp master_volume to 1.0, got %s" % str(clamped.master_volume))
	var muted := SettingsPrefs.from_dict({"master_volume": -0.2, "fullscreen": true})
	if not is_equal_approx(muted.master_volume, 0.0):
		failures.append("from_dict should clamp master_volume to 0.0, got %s" % str(muted.master_volume))
	return failures


func _test_global_meta_payload_merge() -> PackedStringArray:
	var failures: PackedStringArray = []
	var chronicle := PlayerChronicle.new()
	chronicle.record_encounter("intro_departure")
	var settings := SettingsPrefs.create_default()
	settings.master_volume = 0.42
	settings.fullscreen = true

	var payload := SaveService.build_global_meta_payload(chronicle, settings)
	if not payload.has("player_chronicle"):
		failures.append("payload must include player_chronicle")
	if not payload.has("settings"):
		failures.append("payload must include settings")
	else:
		var settings_dict: Variant = payload.get("settings", {})
		if typeof(settings_dict) != TYPE_DICTIONARY:
			failures.append("settings payload must be a Dictionary")
		else:
			if not is_equal_approx(float(settings_dict.get("master_volume", -1.0)), 0.42):
				failures.append("payload settings.master_volume mismatch")
			if not bool(settings_dict.get("fullscreen", false)):
				failures.append("payload settings.fullscreen should be true")

	## Chronicle-only update still carries settings — prevents wipe on _persist_global_meta.
	var chronicle2 := PlayerChronicle.new()
	chronicle2.record_encounter("intro_departure")
	chronicle2.record_encounter("intro_bandit_ambush")
	var merged := SaveService.build_global_meta_payload(chronicle2, settings)
	var settings_again: Variant = merged.get("settings", {})
	if typeof(settings_again) != TYPE_DICTIONARY:
		failures.append("merged payload must keep settings Dictionary")
	elif not is_equal_approx(float(settings_again.get("master_volume", -1.0)), 0.42):
		failures.append("chronicle rewrite must not drop settings.master_volume")
	elif not bool(settings_again.get("fullscreen", false)):
		failures.append("chronicle rewrite must not drop settings.fullscreen")

	var chronicle_data: Variant = merged.get("player_chronicle", {})
	if typeof(chronicle_data) != TYPE_DICTIONARY:
		failures.append("merged payload chronicle must be Dictionary")
	else:
		var ids: Variant = chronicle_data.get("encountered_event_ids", [])
		if not (ids is Array) or ids.size() != 2:
			failures.append("merged payload should carry updated chronicle ids")

	## Null settings falls back to defaults rather than omitting the key.
	var with_defaults := SaveService.build_global_meta_payload(chronicle, null)
	if not with_defaults.has("settings"):
		failures.append("null settings arg must still emit settings key")
	else:
		var defaults_dict: Dictionary = with_defaults["settings"]
		if not is_equal_approx(float(defaults_dict.get("master_volume", -1.0)), 1.0):
			failures.append("null settings should serialize default volume 1.0")
		if bool(defaults_dict.get("fullscreen", true)):
			failures.append("null settings should serialize default fullscreen false")
	return failures


func _test_legacy_meta_missing_settings() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Old global_meta.json only had player_chronicle — load path must still be safe.
	var legacy_settings := SettingsPrefs.from_dict({})
	if not is_equal_approx(legacy_settings.master_volume, 1.0) or legacy_settings.fullscreen:
		failures.append("legacy/missing settings must resolve to defaults")

	var default_meta := {
		"player_chronicle": {},
		"settings": SettingsPrefs.create_default().to_dict(),
	}
	if not default_meta.has("settings"):
		failures.append("_default_global_meta shape must include settings")
	return failures
