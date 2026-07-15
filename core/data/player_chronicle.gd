class_name PlayerChronicle
extends Resource

## Global meta across runs/slots: events the player has ever encountered.
## Used later by Calendar UI for faded future markers (system-prompt §6.7).

@export var encountered_event_ids: Array[String] = []


func duplicate_data() -> PlayerChronicle:
	var copy := PlayerChronicle.new()
	copy.encountered_event_ids = encountered_event_ids.duplicate()
	return copy


func record_encounter(event_id: String) -> void:
	if event_id.is_empty():
		return
	if encountered_event_ids.has(event_id):
		return
	encountered_event_ids.append(event_id)


func to_dict() -> Dictionary:
	return {
		"encountered_event_ids": encountered_event_ids.duplicate(),
	}


static func from_dict(data: Dictionary) -> PlayerChronicle:
	var chronicle := PlayerChronicle.new()
	var ids: Variant = data.get("encountered_event_ids", [])
	if ids is Array:
		for entry in ids:
			chronicle.encountered_event_ids.append(str(entry))
	return chronicle
