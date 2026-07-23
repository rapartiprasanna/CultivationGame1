class_name CombatDialogueOverlay
extends CanvasLayer

## Dimmed overlay embedding DialogueTextboxView above the combat arena.

signal playback_finished(script_id: String)

@onready var root_control: Control = $Root
@onready var textbox_view: DialogueTextboxView = %DialogueTextboxView

var _controller: DialoguePlaybackController


func _ready() -> void:
	hide_overlay()
	textbox_view.set_backlog_enabled(false)
	textbox_view.set_show_save_button(false)


func show_script(script: DialogueScript) -> void:
	if script == null:
		playback_finished.emit("")
		return

	if _controller != null and _controller.playback_finished.is_connected(_on_playback_finished):
		_controller.playback_finished.disconnect(_on_playback_finished)

	_controller = DialoguePlaybackController.new()
	_controller.playback_finished.connect(_on_playback_finished)
	textbox_view.bind_controller(_controller)
	root_control.visible = true
	visible = true
	_controller.start(script)


func hide_overlay() -> void:
	visible = false
	if root_control != null:
		root_control.visible = false


func is_playing() -> bool:
	return visible and _controller != null and not _controller.is_finished()


func _on_playback_finished(script_id: String) -> void:
	hide_overlay()
	playback_finished.emit(script_id)
