class_name CombatPlanningSidebar
extends PanelContainer

## Planning-phase controls: points, skill palette, queue, mode, lock-in.

signal action_button_pressed(action_id: String)
signal undo_pressed
signal clear_pressed
signal lock_in_pressed
signal retreat_pressed
signal default_mode_changed(mode: CombatEnums.DefaultMode)
signal threat_rings_toggled(enabled: bool)


@onready var phase_label: Label = %PhaseLabel
@onready var points_label: Label = %PointsLabel
@onready var floating_label: Label = %FloatingLabel
@onready var hp_label: Label = %HpLabel
@onready var detail_label: Label = %DetailLabel
@onready var queue_list: ItemList = %QueueList
@onready var palette_box: VBoxContainer = %PaletteBox
@onready var mode_option: OptionButton = %ModeOption
@onready var threat_ring_toggle: CheckButton = %ThreatRingToggle
@onready var undo_button: Button = %UndoButton
@onready var clear_button: Button = %ClearButton
@onready var lock_in_button: Button = %LockInButton
@onready var retreat_button: Button = %RetreatButton

var _action_buttons: Dictionary = {}
var _planning_enabled: bool = true
var _input_blocked: bool = false
var _lock_in_allowed: bool = true
var _lock_in_hint: String = ""


func _ready() -> void:
	mode_option.clear()
	mode_option.add_item("Defensive", CombatEnums.DefaultMode.DEFENSIVE)
	mode_option.add_item("Aggressive", CombatEnums.DefaultMode.AGGRESSIVE)
	mode_option.select(0)
	mode_option.item_selected.connect(_on_mode_option_selected)
	threat_ring_toggle.toggled.connect(_on_threat_ring_toggled)
	undo_button.pressed.connect(func() -> void: undo_pressed.emit())
	clear_button.pressed.connect(func() -> void: clear_pressed.emit())
	lock_in_button.pressed.connect(func() -> void: lock_in_pressed.emit())
	retreat_button.pressed.connect(func() -> void: retreat_pressed.emit())


func are_threat_rings_enabled() -> bool:
	return threat_ring_toggle.button_pressed


func setup_palette(actions: Array[CombatAction]) -> void:
	for child in palette_box.get_children():
		child.queue_free()
	_action_buttons.clear()

	for action in actions:
		var button := Button.new()
		if action.is_movement():
			button.text = "%s (%d/tile)" % [action.display_name, action.get_total_point_cost()]
		else:
			button.text = "%s (%d)" % [action.display_name, action.get_total_point_cost()]
		button.tooltip_text = action.description
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_on_action_pressed.bind(action.id))
		palette_box.add_child(button)
		_action_buttons[action.id] = button


func set_phase(phase: CombatEnums.CombatPhase) -> void:
	match phase:
		CombatEnums.CombatPhase.PLANNING:
			phase_label.text = "Phase: Planning"
			_planning_enabled = true
		CombatEnums.CombatPhase.RESOLVING:
			phase_label.text = "Phase: Resolving"
			_planning_enabled = false
		CombatEnums.CombatPhase.COMPLETE:
			phase_label.text = "Phase: Complete"
			_planning_enabled = false
	_apply_planning_enabled()


func refresh_from_player(player: CombatantState, selected_action: CombatAction = null) -> void:
	if player == null:
		points_label.text = "Points: —"
		floating_label.text = "Floating: —"
		hp_label.text = "HP: —"
		queue_list.clear()
		return

	points_label.text = "Points: %d / %d" % [player.allocated_points, player.swiftness]
	floating_label.text = "Floating: %d  |  Remaining: %d" % [
		player.floating_points,
		player.get_remaining_points(),
	]
	hp_label.text = "HP: %d / %d" % [player.current_health, player.max_health]

	if selected_action != null:
		detail_label.text = "%s — %s (windup %d, duration %d)" % [
			selected_action.display_name,
			selected_action.description,
			selected_action.windup_points,
			selected_action.duration_points,
		]
	else:
		detail_label.text = "Select a skill, then confirm targeting on the grid if needed."

	queue_list.clear()
	for index in player.queued_actions.size():
		var queued: QueuedCombatAction = player.queued_actions[index]
		var label := "—"
		if queued.action != null:
			label = "%d. %s (%d pts)" % [index + 1, queued.action.display_name, queued.get_point_cost()]
			if queued.action.is_movement() and not queued.movement_path.is_empty():
				if queued.movement_intent == CombatEnums.MovementIntent.APPROACH_TARGET:
					label += " ~ approach %s" % queued.target_combatant_id
				elif queued.movement_intent == CombatEnums.MovementIntent.RETREAT_FROM_TARGET:
					label += " ~ retreat from %s" % queued.target_combatant_id
				else:
					label += " ~→ %s" % str(queued.target_grid_position)
			elif queued.action.is_teleport():
				label += " → %s" % str(queued.target_grid_position)
			elif queued.action.technique_type == CombatEnums.TechniqueType.RANGED_LINE:
				label += " dir %s" % str(queued.beam_direction)
		queue_list.add_item(label)

	var mode_index := mode_option.get_item_index(player.default_mode)
	if mode_index >= 0 and mode_option.selected != mode_index:
		mode_option.select(mode_index)

	_apply_planning_enabled()


func set_targeting_hint(hint: String) -> void:
	if hint.is_empty():
		return
	detail_label.text = hint


func set_input_blocked(blocked: bool) -> void:
	_input_blocked = blocked
	_apply_planning_enabled()


func set_lock_in_gate(allowed: bool, hint: String = "") -> void:
	_lock_in_allowed = allowed
	_lock_in_hint = hint
	_apply_planning_enabled()
	if not allowed and not hint.is_empty():
		detail_label.text = hint


func _apply_planning_enabled() -> void:
	var enabled: bool = _planning_enabled and not _input_blocked
	for button in _action_buttons.values():
		(button as Button).disabled = not enabled
	undo_button.disabled = not enabled
	clear_button.disabled = not enabled
	lock_in_button.disabled = not enabled or not _lock_in_allowed
	mode_option.disabled = not enabled
	## Threat overlay is informational — keep toggle usable even while resolving.
	threat_ring_toggle.disabled = false
	retreat_button.disabled = _input_blocked


func _on_action_pressed(action_id: String) -> void:
	action_button_pressed.emit(action_id)


func _on_mode_option_selected(index: int) -> void:
	var mode := mode_option.get_item_id(index) as CombatEnums.DefaultMode
	default_mode_changed.emit(mode)


func _on_threat_ring_toggled(enabled: bool) -> void:
	threat_rings_toggled.emit(enabled)
