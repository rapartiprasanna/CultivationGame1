class_name SaveService
extends RefCounted

## Disk I/O for global meta + per-slot run saves under user://

const SAVE_VERSION := 1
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
	return {
		"player_chronicle": data.get("player_chronicle", {}),
	}


static func save_global_meta(chronicle: PlayerChronicle) -> bool:
	var payload := {
		"player_chronicle": chronicle.to_dict() if chronicle != null else {},
	}
	return _write_json(GLOBAL_META_PATH, payload)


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
	var data := _read_json(slot_path(slot_index))
	if data.is_empty():
		return {}
	return {
		"slot_index": slot_index,
		"saved_at_unix": int(data.get("saved_at_unix", 0)),
		"display_name": str(data.get("display_name", "Disciple")),
		"cultivation_level": int(data.get("cultivation_level", 1)),
		"karma": int(data.get("karma", 0)),
	}


static func write_slot(
	slot_index: int,
	profile: PlayerProfile,
	progression_flags: Dictionary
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
		"cultivation_level": profile.cultivation_level,
		"karma": profile.karma,
		"player_profile": _profile_to_dict(profile),
		"progression_flags": progression_flags.duplicate(true),
	}
	return _write_json(slot_path(slot_index), payload)


static func read_slot(slot_index: int) -> Dictionary:
	if not slot_exists(slot_index):
		return {}
	return migrate(_read_json(slot_path(slot_index)))


## Identity for v1; future payload fields migrate here.
static func migrate(data: Dictionary) -> Dictionary:
	if data.is_empty():
		return data
	var version: int = int(data.get("version", 1))
	if version < 1:
		data["version"] = 1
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


static func is_valid_slot(slot_index: int) -> bool:
	return slot_index >= 0 and slot_index < SLOT_COUNT


static func _default_global_meta() -> Dictionary:
	return {
		"player_chronicle": {},
	}


static func _profile_to_dict(profile: PlayerProfile) -> Dictionary:
	return {
		"display_name": profile.display_name,
		"player_name": profile.player_name,
		"cultivation_level": profile.cultivation_level,
		"qi_capacity": profile.qi_capacity,
		"current_qi": profile.current_qi,
		"karma": profile.karma,
		"escort_disciple_affection": profile.escort_disciple_affection,
	}


static func _profile_from_dict(data: Dictionary) -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.display_name = str(data.get("display_name", "Disciple"))
	profile.player_name = str(data.get("player_name", ""))
	profile.cultivation_level = int(data.get("cultivation_level", 1))
	profile.qi_capacity = int(data.get("qi_capacity", 100))
	profile.current_qi = int(data.get("current_qi", profile.qi_capacity))
	profile.karma = int(data.get("karma", 0))
	profile.escort_disciple_affection = int(data.get("escort_disciple_affection", 0))
	return profile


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
