class_name SaveService
extends RefCounted

## Disk I/O for global meta + per-slot run saves under user://

const SAVE_VERSION := 4
const SLOT_COUNT := 3
const GLOBAL_META_PATH := "user://global_meta.json"
const SAVES_DIR := "user://saves"


static func slot_path(slot_index: int) -> String:
	return "%s/slot_%d.json" % [SAVES_DIR, slot_index]


static func ensure_saves_dir() -> void:
	var absolute := ProjectSettings.globalize_path(SAVES_DIR)
	if not DirAccess.dir_exists_absolute(absolute):
		DirAccess.make_dir_recursive_absolute(absolute)


static func load_global_meta() -> Dictionary:
	if not FileAccess.file_exists(GLOBAL_META_PATH):
		return _default_global_meta()
	var file := FileAccess.open(GLOBAL_META_PATH, FileAccess.READ)
	if file == null:
		push_warning("SaveService: could not read global meta.")
		return _default_global_meta()
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return _default_global_meta()
	var data: Dictionary = parsed
	var chronicle_raw: Variant = data.get("player_chronicle", {})
	var settings_raw: Variant = data.get("settings", {})
	return {
		"player_chronicle": chronicle_raw if typeof(chronicle_raw) == TYPE_DICTIONARY else {},
		"settings": settings_raw if typeof(settings_raw) == TYPE_DICTIONARY else {},
	}


## Builds the global meta JSON payload. Always includes both chronicle and settings
## so chronicle-only writes cannot wipe prefs.
static func build_global_meta_payload(
	chronicle: PlayerChronicle,
	settings: SettingsPrefs
) -> Dictionary:
	var prefs := settings if settings != null else SettingsPrefs.create_default()
	return {
		"player_chronicle": chronicle.to_dict() if chronicle != null else {},
		"settings": prefs.to_dict(),
	}


static func save_global_meta(chronicle: PlayerChronicle, settings: SettingsPrefs) -> bool:
	return _write_json(GLOBAL_META_PATH, build_global_meta_payload(chronicle, settings))


static func slot_exists(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return false
	return FileAccess.file_exists(slot_path(slot_index))


static func list_occupied_slots() -> Array[int]:
	var occupied: Array[int] = []
	for index in SLOT_COUNT:
		if slot_exists(index):
			occupied.append(index)
	return occupied


static func has_any_save() -> bool:
	return not list_occupied_slots().is_empty()


static func peek_slot(slot_index: int) -> Dictionary:
	if not slot_exists(slot_index):
		return {}
	var data := migrate(_read_json(slot_path(slot_index)))
	if data.is_empty():
		return {}
	var profile_data: Variant = data.get("player_profile", {})
	var might := 15
	if typeof(profile_data) == TYPE_DICTIONARY:
		might = int(profile_data.get("might", 15))
	return {
		"slot_index": slot_index,
		"saved_at_unix": int(data.get("saved_at_unix", 0)),
		"display_name": str(data.get("display_name", "Disciple")),
		"might": might,
		"karma": int(data.get("karma", 0)),
	}


static func write_slot(
	slot_index: int,
	profile: PlayerProfile,
	progression_flags: Dictionary,
	run_calendar: RunCalendarState = null
) -> bool:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return false
	if profile == null:
		return false

	ensure_saves_dir()
	var payload := {
		"version": SAVE_VERSION,
		"slot_index": slot_index,
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"display_name": profile.display_name,
		"karma": profile.karma,
		"player_profile": _profile_to_dict(profile),
		"progression_flags": progression_flags.duplicate(true),
		"run_calendar": run_calendar.to_dict() if run_calendar != null else _default_run_calendar(),
	}
	return _write_json(slot_path(slot_index), payload)


static func read_slot(slot_index: int) -> Dictionary:
	if not slot_exists(slot_index):
		return {}
	return migrate(_read_json(slot_path(slot_index)))


static func migrate(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return data
	var version: int = int(data.get("version", 1))
	if version < 2:
		data = _migrate_v1_to_v2(data)
		version = 2
	if version < 3:
		data = _migrate_v2_to_v3(data)
		version = 3
	if version < 4:
		data = _migrate_v3_to_v4(data)
		version = 4
	data["version"] = version
	return data


static func build_profile_from_slot(data: Dictionary) -> PlayerProfile:
	var migrated := migrate(data)
	var profile_data: Variant = migrated.get("player_profile", {})
	if typeof(profile_data) != TYPE_DICTIONARY:
		return PlayerProfile.create_default()
	return _profile_from_dict(profile_data)


static func build_flags_from_slot(data: Dictionary) -> Dictionary:
	var flags: Variant = data.get("progression_flags", {})
	if typeof(flags) != TYPE_DICTIONARY:
		return {}
	var result: Dictionary = {}
	for key in flags.keys():
		result[str(key)] = bool(flags[key])
	return result


static func build_calendar_from_slot(data: Dictionary) -> RunCalendarState:
	var migrated := migrate(data)
	var calendar_data: Variant = migrated.get("run_calendar", {})
	if typeof(calendar_data) != TYPE_DICTIONARY:
		return RunCalendarState.new()
	return RunCalendarState.from_dict(calendar_data)


static func is_valid_slot(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < SLOT_COUNT


static func _default_global_meta() -> Dictionary:
	return {
		"player_chronicle": {},
		"settings": SettingsPrefs.create_default().to_dict(),
	}


static func _default_run_calendar() -> Dictionary:
	return {
		"current_day": 1,
		"activity_log": [],
		"consumed_event_ids": [],
	}


static func _profile_to_dict(profile: PlayerProfile) -> Dictionary:
	return {
		"display_name": profile.display_name,
		"player_name": profile.player_name,
		"max_health": profile.max_health,
		"current_health": profile.current_health,
		"qi_capacity": profile.qi_capacity,
		"current_qi": profile.current_qi,
		"swiftness": profile.swiftness,
		"might": profile.might,
		"physique": profile.physique,
		"spirit": profile.spirit,
		"warding": profile.warding,
		"soul_force": profile.soul_force,
		"willpower": profile.willpower,
		"karma": profile.karma,
		"escort_disciple_affection": profile.escort_disciple_affection,
		"spirit_stones": profile.spirit_stones,
		"inventory": profile.inventory.duplicate(true),
	}


static func _profile_from_dict(data: Dictionary) -> PlayerProfile:
	var defaults := PlayerProfile.create_default()
	var profile := PlayerProfile.new()
	profile.display_name = str(data.get("display_name", defaults.display_name))
	profile.player_name = str(data.get("player_name", defaults.player_name))
	profile.max_health = int(data.get("max_health", defaults.max_health))
	profile.current_health = int(data.get("current_health", profile.max_health))
	profile.qi_capacity = int(data.get("qi_capacity", defaults.qi_capacity))
	profile.current_qi = int(data.get("current_qi", profile.qi_capacity))
	profile.swiftness = int(data.get("swiftness", defaults.swiftness))
	profile.might = int(data.get("might", defaults.might))
	profile.physique = int(data.get("physique", defaults.physique))
	profile.spirit = int(data.get("spirit", defaults.spirit))
	profile.warding = int(data.get("warding", defaults.warding))
	profile.soul_force = int(data.get("soul_force", defaults.soul_force))
	profile.willpower = int(data.get("willpower", defaults.willpower))
	profile.karma = int(data.get("karma", defaults.karma))
	profile.escort_disciple_affection = int(
		data.get("escort_disciple_affection", defaults.escort_disciple_affection)
	)
	profile.spirit_stones = maxi(0, int(data.get("spirit_stones", defaults.spirit_stones)))
	profile.inventory = _inventory_from_dict(data.get("inventory", {}))
	profile.current_health = clampi(profile.current_health, 0, profile.max_health)
	profile.current_qi = clampi(profile.current_qi, 0, profile.qi_capacity)
	return profile


static func _inventory_from_dict(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return result
	for key in raw.keys():
		var item_id := str(key)
		if item_id.is_empty():
			continue
		var count := maxi(0, int(raw[key]))
		if count > 0:
			result[item_id] = count
	return result


static func _migrate_v3_to_v4(data: Dictionary) -> Dictionary:
	## Shop + inventory (C6): older saves get starting spirit stones and empty bags.
	var profile_data: Variant = data.get("player_profile", {})
	if typeof(profile_data) != TYPE_DICTIONARY:
		profile_data = {}
	if not profile_data.has("spirit_stones"):
		profile_data["spirit_stones"] = 50
	if not profile_data.has("inventory"):
		profile_data["inventory"] = {}
	data["player_profile"] = profile_data
	return data


static func _migrate_v2_to_v3(data: Dictionary) -> Dictionary:
	## Calendar / Chronicle demo slice (C4): older saves get a fresh run calendar
	## starting at day 1 — no retroactive log, matching a game that had no clock yet.
	if not data.has("run_calendar"):
		data["run_calendar"] = _default_run_calendar()
	return data


static func _migrate_v1_to_v2(data: Dictionary) -> Dictionary:
	var profile_data: Variant = data.get("player_profile", {})
	if typeof(profile_data) != TYPE_DICTIONARY:
		profile_data = {}
	var migrated := _profile_from_dict(profile_data)
	var old_level: int = int(profile_data.get("cultivation_level", data.get("cultivation_level", 1)))
	if not profile_data.has("might"):
		migrated.might = maxi(1, 14 + old_level)
	if not profile_data.has("swiftness"):
		migrated.swiftness = maxi(1, 9 + old_level)
	if not profile_data.has("max_health"):
		migrated.max_health = 100
		migrated.current_health = 100
	if not profile_data.has("qi_capacity"):
		var old_qi: int = int(profile_data.get("qi_capacity", 100))
		migrated.qi_capacity = mini(old_qi, 50) if old_qi > 50 else old_qi
		migrated.current_qi = clampi(int(profile_data.get("current_qi", migrated.qi_capacity)), 0, migrated.qi_capacity)
	data["player_profile"] = _profile_to_dict(migrated)
	data.erase("cultivation_level")
	return data


static func _write_json(path: String, payload: Dictionary) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SaveService: failed to write %s (error %d)." % [path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	return true


static func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed
