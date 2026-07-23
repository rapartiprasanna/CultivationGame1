class_name SettingsPrefs
extends Resource

## Cross-slot audio / display prefs stored in user://global_meta.json (Phase C7).

@export var master_volume: float = 1.0
@export var fullscreen: bool = false


func to_dict() -> Dictionary:
	return {
		"master_volume": master_volume,
		"fullscreen": fullscreen,
	}


static func from_dict(data: Dictionary) -> SettingsPrefs:
	var prefs := create_default()
	if data.is_empty():
		return prefs
	prefs.master_volume = clampf(float(data.get("master_volume", prefs.master_volume)), 0.0, 1.0)
	prefs.fullscreen = bool(data.get("fullscreen", prefs.fullscreen))
	return prefs


static func create_default() -> SettingsPrefs:
	var prefs := SettingsPrefs.new()
	prefs.master_volume = 1.0
	prefs.fullscreen = false
	return prefs
