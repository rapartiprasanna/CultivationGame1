extends PanelContainer

@onready var calendar_body: Label = %CalendarBody

signal closed


func _ready() -> void:
	_refresh_placeholder()
	visible = false


func show_overlay() -> void:
	_refresh_placeholder()
	visible = true


func hide_overlay() -> void:
	visible = false
	closed.emit()


func _on_close_button_pressed() -> void:
	hide_overlay()


func _refresh_placeholder() -> void:
	calendar_body.text = (
		"Chronicle Calendar\n\n"
		+ "Current cycle: Spring, Year 1\n"
		+ "Historical timelines unlock after your first completed run.\n\n"
		+ "No past playthrough records yet."
	)
