class_name DialoguePlaybackController
extends RefCounted

## Owns dialogue script cursor, typewriter, choices, and consequences.
## Emits signals only — never navigates via GameStateManager.

signal line_shown(line: DialogueLine)
signal choices_shown(choices: Array[DialogueChoice])
signal typing_finished
signal name_input_requested
signal playback_finished(script_id: String)

const TYPEWRITER_CHARS_PER_SECOND: float = 48.0
const MAX_BACKLOG_ENTRIES: int = 40
const PLAYER_NAME_TOKEN := "[playerName]"

var _script: DialogueScript
var _current_line: DialogueLine
var _full_text: String = ""
var _visible_chars: float = 0.0
var _is_typing: bool = false
var _awaiting_advance: bool = false
var _awaiting_name_input: bool = false
var _backlog: PackedStringArray = []
var _finished: bool = false


func start(script: DialogueScript) -> void:
	_script = script
	_finished = false
	_current_line = null
	_full_text = ""
	_visible_chars = 0.0
	_is_typing = false
	_awaiting_advance = false
	_awaiting_name_input = false
	_backlog.clear()

	if script == null:
		_finish_playback("")
		return

	var start_line: DialogueLine = script.get_start_line()
	if start_line == null:
		push_error("DialoguePlaybackController: start line missing for '%s'." % script.id)
		_finish_playback(script.id)
		return
	_show_line(start_line)


func tick(delta: float) -> void:
	if _finished or not _is_typing:
		return
	_visible_chars += TYPEWRITER_CHARS_PER_SECOND * delta
	if get_visible_character_count() >= _full_text.length():
		_finish_typing()


func request_advance() -> void:
	if _finished:
		return
	if _script == null:
		_finish_playback("")
		return
	if _awaiting_name_input:
		return
	if _is_typing:
		_finish_typing()
		return
	if not _awaiting_advance:
		return
	if _current_line != null and _current_line.has_choices():
		return
	_advance_from_current_line()


func select_choice(choice: DialogueChoice) -> void:
	if _finished or choice == null:
		return
	_append_backlog("You: %s" % choice.text)
	if choice.consequence != null:
		ConsequenceEngine.apply(choice.consequence)
	_go_to_line_or_finish(choice.next_line_id)


func submit_player_name(raw_name: String) -> bool:
	if _finished or not _awaiting_name_input:
		return false
	var cleaned := raw_name.strip_edges()
	if cleaned.is_empty():
		return false
	GameStateManager.set_player_name(cleaned)
	_awaiting_name_input = false
	_append_backlog("You: %s" % cleaned)
	_advance_from_current_line()
	return true


func abort() -> void:
	if _finished:
		return
	var script_id: String = _script.id if _script != null else ""
	_finish_playback(script_id)


func get_script_id() -> String:
	if _script == null:
		return ""
	return _script.id


func get_display_title() -> String:
	if _script == null:
		return ""
	return _script.display_title


func get_current_line() -> DialogueLine:
	return _current_line


func get_full_text() -> String:
	return _full_text


func get_visible_character_count() -> int:
	return mini(int(_visible_chars), _full_text.length())


func is_typing() -> bool:
	return _is_typing


func is_awaiting_advance() -> bool:
	return _awaiting_advance


func is_awaiting_name_input() -> bool:
	return _awaiting_name_input


func is_finished() -> bool:
	return _finished


func get_backlog() -> PackedStringArray:
	return _backlog


func _show_line(line: DialogueLine) -> void:
	_current_line = line
	_awaiting_advance = false
	_awaiting_name_input = false
	_full_text = _substitute_player_name(line.text)
	_visible_chars = 0.0
	_is_typing = true

	if line.consequence != null:
		ConsequenceEngine.apply(line.consequence)

	_append_backlog("%s: %s" % [line.speaker_name, _full_text])
	line_shown.emit(line)


func _finish_typing() -> void:
	_is_typing = false
	_visible_chars = float(_full_text.length())
	typing_finished.emit()

	if _current_line != null and _current_line.is_name_input:
		_awaiting_name_input = true
		_awaiting_advance = false
		name_input_requested.emit()
		return

	if _current_line != null and _current_line.has_choices():
		var available: Array[DialogueChoice] = []
		for choice in _current_line.choices:
			if choice.is_available():
				available.append(choice)
		_awaiting_advance = false
		choices_shown.emit(available)
	else:
		_awaiting_advance = true


func _advance_from_current_line() -> void:
	if _current_line == null:
		_finish_playback(get_script_id())
		return
	_go_to_line_or_finish(_current_line.next_line_id)


func _go_to_line_or_finish(next_line_id: String) -> void:
	if next_line_id.is_empty():
		_finish_playback(get_script_id())
		return
	var next_line: DialogueLine = _script.resolve_line(next_line_id)
	if next_line == null:
		push_error(
			"DialoguePlaybackController: missing or gated-out line '%s' in script '%s'."
			% [next_line_id, _script.id]
		)
		_finish_playback(get_script_id())
		return
	_show_line(next_line)


func _substitute_player_name(text: String) -> String:
	var profile: PlayerProfile = GameStateManager.get_player_profile()
	var name_value := "Disciple"
	if profile != null:
		if not profile.player_name.is_empty():
			name_value = profile.player_name
		elif not profile.display_name.is_empty():
			name_value = profile.display_name
	return text.replace(PLAYER_NAME_TOKEN, name_value)


func _append_backlog(entry: String) -> void:
	_backlog.append(entry)
	while _backlog.size() > MAX_BACKLOG_ENTRIES:
		_backlog.remove_at(0)


func _finish_playback(script_id: String) -> void:
	if _finished:
		return
	_finished = true
	_is_typing = false
	_awaiting_advance = false
	_awaiting_name_input = false
	playback_finished.emit(script_id)
