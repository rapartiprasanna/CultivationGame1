class_name HubHotspotButton
extends Button

var location_data: HubLocationData


func setup(location: HubLocationData) -> void:
	location_data = location
	text = location.display_name
	tooltip_text = location.description
	size = Vector2(168, 40)
	call_deferred("_update_position")


func _update_position() -> void:
	if location_data == null:
		return
	position = _anchor_to_position(location_data.anchor_position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PARENTED:
		var parent_node := get_parent()
		if parent_node != null and not parent_node.resized.is_connected(_update_position):
			parent_node.resized.connect(_update_position)


func _anchor_to_position(anchor: Vector2) -> Vector2:
	var parent_size: Vector2 = get_parent().size
	if parent_size == Vector2.ZERO:
		parent_size = Vector2(1280, 720)
	return Vector2(
		anchor.x * parent_size.x - size.x * 0.5,
		anchor.y * parent_size.y - size.y * 0.5
	)
