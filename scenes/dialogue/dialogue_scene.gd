extends Control

## Visual-novel dialogue view. Reads DialogueScript from GameStateManager;
## never hardcodes narrative text. ConsequenceEngine handles mutations.

const TYPEWRITER_CHARS_PER_SECOND: float = 48.0
const MAX_BACKLOG_ENTRIES: int = 40

@onready var title_label: Label = %TitleLabel
@onready var portrait_texture: TextureRect = %PortraitTexture
@onready var portrait_color: ColorRect = %PortraitColor
@onready var expression_label: Label = %ExpressionLabel
@onready var speaker_label: Label = %SpeakerLabel
@onready var dialogue_body: RichTextLabel = %DialogueBody
@onready var continue_hint: Label = %ContinueHint
@onready var choice_container: VBoxContainer = %ChoiceContainer
@onready var backlog_panel: PanelContainer = %BacklogPanel
@onready var backlog_list: RichTextLabel = %BacklogList
@onready var textbox_panel: PanelContainer = $TextboxPanel
@onready var portrait_area: Control = $PortraitArea

var _script: DialogueScript
var _current_line: DialogueLine
var _full_text: String = ""
var _visible_chars: float = 0.0
var _is_typing: bool = false
var _awaiting_advance: bool = false
var _backlog: PackedStringArray = []


func _ready() -> void:
	backlog_panel.visible = false
	_clear_choices()
	textbox_panel.gui_input.connect(_on_advance_surface_gui_input)
	portrait_area.gui_input.connect(_on_advance_surface_gui_input)
	portrait_area.mouse_filter = Control.MOUSE_FILTER_STOP

	_script = GameStateManager.get_active_dialogue_script()
	if _script == null:
		push_error("DialogueScene: no active dialogue script.")
		title_label.text = "Dialogue Error"
		dialogue_body.text = "No dialogue script was loaded. Returning to the hub."
		continue_hint.text = "Click to return"
		_awaiting_advance = true
		return

	title_label.text = _script.display_title
	var start_line: DialogueLine = _script.get_start_line()
	if start_line == null:
		push_error("DialogueScene: start line missing for '%s'." % _script.id)
		GameStateManager.finish_dialogue()
		return
	_show_line(start_line)


func _process(delta: float) -> void:
	if not _is_typing:
		return
	_visible_chars += TYPEWRITER_CHARS_PER_SECOND * delta
	var shown: int = mini(int(_visible_chars), _full_text.length())
	dialogue_body.visible_characters = shown
	if shown >= _full_text.length():
		_finish_typing()


func _on_advance_surface_gui_input(event: InputEvent) -> void:
	if backlog_panel.visible:
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	# Ignore clicks that land on choice buttons (they handle themselves).
	if _current_line != null and _current_line.has_choices() and not _is_typing:
		return
	_handle_advance_request()


func _unhandled_input(event: InputEvent) -> void:
	if backlog_panel.visible:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_select"):
		_handle_advance_request()
		get_viewport().set_input_as_handled()


func _handle_advance_request() -> void:
	if _script == null:
		GameStateManager.return_to_hub()
		return
	if _is_typing:
		_finish_typing()
		return
	if not _awaiting_advance:
		return
	if _current_line != null and _current_line.has_choices():
		return
	_advance_from_current_line()


func _show_line(line: DialogueLine) -> void:
	_current_line = line
	_clear_choices()
	_awaiting_advance = false

	speaker_label.text = line.speaker_name
	_apply_portrait(line.speaker_name, line.expression_key)
	_full_text = line.text
	dialogue_body.text = _full_text
	dialogue_body.visible_characters = 0
	_visible_chars = 0.0
	_is_typing = true
	continue_hint.text = ""

	if line.consequence != null:
		ConsequenceEngine.apply(line.consequence)

	_append_backlog("%s: %s" % [line.speaker_name, line.text])


func _finish_typing() -> void:
	_is_typing = false
	_visible_chars = float(_full_text.length())
	dialogue_body.visible_characters = _full_text.length()

	if _current_line != null and _current_line.has_choices():
		_show_choices(_current_line.choices)
		continue_hint.text = "Choose a response."
		_awaiting_advance = false
	else:
		continue_hint.text = "Click or press Enter to continue."
		_awaiting_advance = true


func _show_choices(choices: Array[DialogueChoice]) -> void:
	_clear_choices()
	for choice in choices:
		var button := Button.new()
		button.text = choice.text
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_choice_pressed.bind(choice))
		choice_container.add_child(button)


func _clear_choices() -> void:
	for child in choice_container.get_children():
		child.queue_free()


func _on_choice_pressed(choice: DialogueChoice) -> void:
	_clear_choices()
	_append_backlog("You: %s" % choice.text)
	if choice.consequence != null:
		ConsequenceEngine.apply(choice.consequence)
	_go_to_line_or_finish(choice.next_line_id)


func _advance_from_current_line() -> void:
	if _current_line == null:
		GameStateManager.finish_dialogue()
		return
	_go_to_line_or_finish(_current_line.next_line_id)


func _go_to_line_or_finish(next_line_id: String) -> void:
	if next_line_id.is_empty():
		GameStateManager.finish_dialogue()
		return
	var next_line: DialogueLine = _script.get_line(next_line_id)
	if next_line == null:
		push_error("DialogueScene: missing line '%s' in script '%s'." % [next_line_id, _script.id])
		GameStateManager.finish_dialogue()
		return
	_show_line(next_line)


func _apply_portrait(speaker_name: String, expression_key: String) -> void:
	expression_label.text = expression_key.capitalize()
	var texture: Texture2D = PortraitCatalog.get_portrait(speaker_name, expression_key)
	if texture != null:
		portrait_texture.texture = texture
		portrait_texture.visible = true
		portrait_color.visible = false
		return

	## Fallback color stub for speakers without art yet.
	portrait_texture.texture = null
	portrait_texture.visible = false
	portrait_color.visible = true
	match speaker_name:
		"Instructor":
			portrait_color.color = Color(0.22, 0.36, 0.42, 1.0)
		"Sect Elder":
			portrait_color.color = Color(0.36, 0.28, 0.18, 1.0)
		_:
			portrait_color.color = Color(0.25, 0.25, 0.30, 1.0)

	match expression_key:
		"stern":
			portrait_color.color = portrait_color.color.darkened(0.15)
		"wise":
			portrait_color.color = portrait_color.color.lightened(0.12)
		_:
			pass


func _append_backlog(entry: String) -> void:
	_backlog.append(entry)
	while _backlog.size() > MAX_BACKLOG_ENTRIES:
		_backlog.remove_at(0)
	backlog_list.text = "\n\n".join(_backlog)


func _on_backlog_button_pressed() -> void:
	backlog_panel.visible = not backlog_panel.visible


func _on_close_backlog_button_pressed() -> void:
	backlog_panel.visible = false


func _on_leave_button_pressed() -> void:
	GameStateManager.finish_dialogue()
