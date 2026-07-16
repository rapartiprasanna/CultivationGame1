extends PanelContainer

## Single player-facing calendar view (system-prompt.md §6.7): this-run past from
## RunCalendarState + faded future markers from the global PlayerChronicle.

@onready var calendar_body: RichTextLabel = %CalendarBody

signal closed


func _ready() -> void:
	visible = false


func show_overlay() -> void:
	_refresh()
	visible = true


func hide_overlay() -> void:
	visible = false
	closed.emit()


func _on_close_button_pressed() -> void:
	hide_overlay()


func _refresh() -> void:
	var run_calendar: RunCalendarState = GameStateManager.run_calendar
	if run_calendar == null:
		calendar_body.text = "Chronicle Calendar\n\nNo run calendar loaded."
		return

	var lines: PackedStringArray = []
	lines.append("[b]Day %d[/b]" % run_calendar.current_day)
	lines.append("")
	lines.append("[b]This Run[/b]")

	if run_calendar.activity_log.is_empty():
		lines.append("[i]Nothing recorded yet.[/i]")
	else:
		for entry in run_calendar.activity_log:
			var day: int = int(entry.get("day", 1))
			var text: String = str(entry.get("text", ""))
			var event_type: int = int(entry.get("event_type", GameEnums.ChronicleEventType.MINOR))
			lines.append("[color=%s]Day %d — %s[/color]" % [_color_for_type(event_type), day, text])

	var future_markers := _future_markers(run_calendar)
	if not future_markers.is_empty():
		lines.append("")
		lines.append("[b]Foreseen (from a prior run)[/b]")
		for marker in future_markers:
			lines.append(marker)

	calendar_body.text = "\n".join(lines)


func _future_markers(run_calendar: RunCalendarState) -> PackedStringArray:
	var markers: PackedStringArray = []
	var chronicle: PlayerChronicle = GameStateManager.player_chronicle
	if chronicle == null:
		return markers

	for event in MasterChronicle.get_events():
		if run_calendar.has_consumed(event.id):
			continue
		if not chronicle.encountered_event_ids.has(event.id):
			continue
		## Faded future marker: date + place + color + short spoiler title only (§6.7).
		markers.append(
			"[color=%s][i]Around Day %d — %s[/i][/color]"
				% [_color_for_type(event.event_type), event.trigger_start_day, event.spoiler_title]
		)

	return markers


func _color_for_type(event_type: int) -> String:
	match event_type:
		GameEnums.ChronicleEventType.MAIN:
			return "orange"
		GameEnums.ChronicleEventType.SIDE_STORY:
			return "aqua"
		GameEnums.ChronicleEventType.NPC_DATE:
			return "pink"
		_:
			return "white"
