class_name DialogueTextboxView
extends Control

## Reusable dialogue textbox. Binds to a DialoguePlaybackController instance.

@export var backlog_enabled: bool = true

@onready var portrait_texture: TextureRect = %PortraitTexture
@onready var portrait_color: ColorRect = %PortraitColor
@onready var expression_label: Label = %ExpressionLabel
@onready var speaker_label: Label = %SpeakerLabel
@onready var dialogue_body: RichTextLabel = %DialogueBody
@onready var continue_hint: Label = %ContinueHint
@onready var choice_container: VBoxContainer = %ChoiceContainer
@onready var name_input_row: HBoxContainer = %NameInputRow
@onready var name_line_edit: LineEdit = %NameLineEdit
@onready var name_confirm_button: Button = %NameConfirmButton
@onready var backlog_panel: PanelContainer = %BacklogPanel
@onready var backlog_list: RichTextLabel = %BacklogList
@onready var textbox_panel: PanelContainer = $TextboxPanel
@onready var portrait_area: Control = $PortraitArea

var _controller: DialoguePlaybackController


func _ready() -> void:
	backlog_panel.visible = false
	_clear_choices()
	_hide_name_input()
	textbox_panel.gui_input.connect(_on_advance_surface_gui_input)
	portrait_area.gui_input.connect(_on_advance_surface_gui_input)
	portrait_area.mouse_filter = Control.MOUSE_FILTER_STOP
	name_confirm_button.pressed.connect(_on_name_confirm_pressed)
	name_line_edit.text_submitted.connect(_on_name_text_submitted)


func _process(delta: float) -> void:
	if _controller == null or _controller.is_finished():
		return
	_controller.tick(delta)
	if _controller.is_typing() or dialogue_body.visible_characters < _controller.get_full_text().length():
		dialogue_body.visible_characters = _controller.get_visible_character_count()


func bind_controller(controller: DialoguePlaybackController) -> void:
	if _controller != null:
		_disconnect_controller(_controller)
	_controller = controller
	if _controller == null:
		return
	_controller.line_shown.connect(_on_line_shown)
	_controller.choices_shown.connect(_on_choices_shown)
	_controller.typing_finished.connect(_on_typing_finished)
	_controller.name_input_requested.connect(_on_name_input_requested)


func set_backlog_enabled(enabled: bool) -> void:
	backlog_enabled = enabled
	if not enabled:
		backlog_panel.visible = false


func toggle_backlog() -> void:
	if not backlog_enabled:
		return
	backlog_panel.visible = not backlog_panel.visible
	if backlog_panel.visible and _controller != null:
		_refresh_backlog()


func is_backlog_visible() -> bool:
	return backlog_panel.visible


func show_error_state(title_text: String, body_text: String, hint_text: String) -> void:
	speaker_label.text = title_text
	dialogue_body.text = body_text
	dialogue_body.visible_characters = -1
	continue_hint.text = hint_text
	_clear_choices()
	_hide_name_input()
	expression_label.text = ""
	portrait_texture.texture = null
	portrait_texture.visible = false
	portrait_color.visible = true
	portrait_color.color = Color(0.25, 0.25, 0.30, 1.0)


func _disconnect_controller(controller: DialoguePlaybackController) -> void:
	if controller.line_shown.is_connected(_on_line_shown):
		controller.line_shown.disconnect(_on_line_shown)
	if controller.choices_shown.is_connected(_on_choices_shown):
		controller.choices_shown.disconnect(_on_choices_shown)
	if controller.typing_finished.is_connected(_on_typing_finished):
		controller.typing_finished.disconnect(_on_typing_finished)
	if controller.name_input_requested.is_connected(_on_name_input_requested):
		controller.name_input_requested.disconnect(_on_name_input_requested)


func _on_line_shown(line: DialogueLine) -> void:
	_clear_choices()
	_hide_name_input()
	speaker_label.text = line.speaker_name
	_apply_portrait(line.speaker_name, line.expression_key)
	dialogue_body.text = _controller.get_full_text() if _controller != null else line.text
	dialogue_body.visible_characters = 0
	continue_hint.text = ""
	_refresh_backlog()


func _on_typing_finished() -> void:
	dialogue_body.visible_characters = _controller.get_full_text().length()
	if _controller.is_awaiting_name_input():
		continue_hint.text = "Type your name and press Confirm."
	elif _controller.get_current_line() != null and _controller.get_current_line().has_choices():
		continue_hint.text = "Choose a response."
	else:
		continue_hint.text = "Click or press Enter to continue."


func _on_name_input_requested() -> void:
	name_input_row.visible = true
	name_line_edit.text = ""
	name_line_edit.grab_focus()
	continue_hint.text = "Type your name and press Confirm."


func _on_choices_shown(choices: Array[DialogueChoice]) -> void:
	_clear_choices()
	for choice in choices:
		var button := Button.new()
		button.text = choice.text
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_choice_pressed.bind(choice))
		choice_container.add_child(button)


func _on_choice_pressed(choice: DialogueChoice) -> void:
	_clear_choices()
	if _controller != null:
		_controller.select_choice(choice)
		_refresh_backlog()


func _on_name_confirm_pressed() -> void:
	_submit_name()


func _on_name_text_submitted(_text: String) -> void:
	_submit_name()


func _submit_name() -> void:
	if _controller == null:
		return
	if _controller.submit_player_name(name_line_edit.text):
		_hide_name_input()
		_refresh_backlog()
	else:
		continue_hint.text = "Enter a non-empty name."


func _hide_name_input() -> void:
	if name_input_row != null:
		name_input_row.visible = false


func _clear_choices() -> void:
	for child in choice_container.get_children():
		child.queue_free()


func _on_advance_surface_gui_input(event: InputEvent) -> void:
	if backlog_panel.visible:
		return
	if name_input_row.visible:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if _controller == null:
		return
	var line: DialogueLine = _controller.get_current_line()
	if line != null and line.has_choices() and not _controller.is_typing():
		return
	_controller.request_advance()


func _unhandled_input(event: InputEvent) -> void:
	if backlog_panel.visible:
		return
	if name_input_row.visible:
		return
	if _controller == null or _controller.is_finished():
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		_controller.request_advance()
		get_viewport().set_input_as_handled()


func _apply_portrait(speaker_name: String, expression_key: String) -> void:
	expression_label.text = expression_key.capitalize()
	var texture: Texture2D = PortraitCatalog.get_portrait(speaker_name, expression_key)
	if texture != null:
		portrait_texture.texture = texture
		portrait_texture.visible = true
		portrait_color.visible = false
		return

	portrait_texture.texture = null
	portrait_texture.visible = false
	portrait_color.visible = true
	match speaker_name:
		"Instructor":
			portrait_color.color = Color(0.22, 0.36, 0.42, 1.0)
		"Sect Elder":
			portrait_color.color = Color(0.36, 0.28, 0.18, 1.0)
		"Senior Escort":
			portrait_color.color = Color(0.32, 0.24, 0.20, 1.0)
		"Junior Disciple":
			portrait_color.color = Color(0.28, 0.34, 0.40, 1.0)
		_:
			portrait_color.color = Color(0.25, 0.25, 0.30, 1.0)

	match expression_key:
		"stern":
			portrait_color.color = portrait_color.color.darkened(0.15)
		"wise":
			portrait_color.color = portrait_color.color.lightened(0.12)
		_:
			pass


func _refresh_backlog() -> void:
	if _controller == null:
		backlog_list.text = ""
		return
	backlog_list.text = "\n\n".join(_controller.get_backlog())


func _on_close_backlog_button_pressed() -> void:
	backlog_panel.visible = false
