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
	textbox_view.set_show_stub_playback_buttons(false)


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
	_set_nested_dialogue_overlay_visible(true)
	_controller.start(script)


func hide_overlay() -> void:
	visible = false
	if root_control != null:
		root_control.visible = false
	## Nested DialogueOverlay is its own CanvasLayer and does not hide with this one.
	_set_nested_dialogue_overlay_visible(false)


func _set_nested_dialogue_overlay_visible(should_show: bool) -> void:
	var nested := find_child("DialogueOverlay", true, false) as CanvasLayer
	if nested != null:
		nested.visible = should_show
	if textbox_view != null and textbox_view.has_method("set_overlay_layer_visible"):
		textbox_view.set_overlay_layer_visible(should_show)


func is_playing() -> bool:
	return visible and _controller != null and not _controller.is_finished()


func _on_playback_finished(script_id: String) -> void:
	hide_overlay()
	playback_finished.emit(script_id)
