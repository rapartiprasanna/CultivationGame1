extends PanelContainer

signal closed


func show_overlay() -> void:
	visible = true


func hide_overlay() -> void:
	visible = false
	closed.emit()


func _on_close_button_pressed() -> void:
	hide_overlay()
