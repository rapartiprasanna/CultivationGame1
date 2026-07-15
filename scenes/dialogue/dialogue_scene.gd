extends Control

## Full-screen dialogue host. Instantiates playback + textbox view;
## routes playback_finished to GameStateManager.finish_dialogue().

@onready var title_label: Label = %TitleLabel
@onready var textbox_view: DialogueTextboxView = %DialogueTextboxView

var _controller: DialoguePlaybackController
var _load_failed: bool = false


func _ready() -> void:
	_controller = DialoguePlaybackController.new()
	textbox_view.bind_controller(_controller)
	_controller.playback_finished.connect(_on_playback_finished)

	var script: DialogueScript = GameStateManager.get_active_dialogue_script()
	if script == null:
		push_error("DialogueScene: no active dialogue script.")
		_load_failed = true
		title_label.text = "Dialogue Error"
		textbox_view.show_error_state(
			"Dialogue Error",
			"No dialogue script was loaded. Returning to the hub.",
			"Click to return"
		)
		return

	title_label.text = script.display_title
	_controller.start(script)


func _on_playback_finished(_script_id: String) -> void:
	if _load_failed:
		GameStateManager.return_to_hub()
		return
	GameStateManager.finish_dialogue()


func _on_backlog_button_pressed() -> void:
	textbox_view.toggle_backlog()


func _on_leave_button_pressed() -> void:
	if _controller != null and not _controller.is_finished():
		_controller.abort()
	else:
		GameStateManager.finish_dialogue()
