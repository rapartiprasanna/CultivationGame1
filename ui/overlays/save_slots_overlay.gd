extends VBoxContainer

## Main-menu File Select: empty slot = new run, occupied = load that file.

signal file_chosen(slot_index: int)

@onready var status_label: Label = %StatusLabel
@onready var slot_list: VBoxContainer = %SlotList


func _ready() -> void:
	refresh_slots()


func refresh_slots() -> void:
	for child in slot_list.get_children():
		child.queue_free()

	status_label.text = "Choose a file. Empty starts a new run."

	for summary in GameStateManager.get_slot_summaries():
		var slot_index: int = int(summary.get("slot_index", 0))
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, 40)
		button.text = _format_slot_label(summary)
		button.pressed.connect(_on_slot_pressed.bind(slot_index))
		slot_list.add_child(button)


func _format_slot_label(summary: Dictionary) -> String:
	var slot_index: int = int(summary.get("slot_index", 0))
	var human_slot := slot_index + 1
	var occupied: bool = bool(summary.get("occupied", false))

	if not occupied:
		return "File %d — Empty (New Game)" % human_slot

	var stamp: int = int(summary.get("saved_at_unix", 0))
	var when := Time.get_datetime_string_from_unix_time(stamp, true) if stamp > 0 else "?"
	return "File %d — %s  Lv%d  Karma %d  (%s)" % [
		human_slot,
		str(summary.get("display_name", "Disciple")),
		int(summary.get("cultivation_level", 1)),
		int(summary.get("karma", 0)),
		when,
	]


func _on_slot_pressed(slot_index: int) -> void:
	file_chosen.emit(slot_index)
	GameStateManager.select_file(slot_index)
