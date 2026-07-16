class_name CombatInterludeController
extends Node

## Pauses combat at checkpoint signals, plays dialogue overlays, resumes.
## Does not mutate CombatResolutionEngine.

signal input_blocked_changed(blocked: bool)
signal gating_changed
signal combat_end_interlude_finished(player_won: bool)

var turn_manager: CombatTurnManager
var overlay: CombatDialogueOverlay
var encounter_id: String = ""

var _triggers: Array[CombatInterludeTrigger] = []
var _input_blocked: bool = false
var _playing: bool = false
var _queue: Array[CombatInterludeTrigger] = []
var _pending_resolution_continue: bool = false
var _pending_combat_end: bool = false
var _pending_combat_end_won: bool = false
var _force_win_on_end: bool = false

var _required_action_ids: PackedStringArray = []
var _allowed_palette_action_ids: PackedStringArray = []
var _gating_active: bool = false


func setup(
	manager: CombatTurnManager,
	dialogue_overlay: CombatDialogueOverlay,
	active_encounter_id: String
) -> void:
	turn_manager = manager
	overlay = dialogue_overlay
	encounter_id = active_encounter_id
	_triggers = EncounterCatalog.get_interludes(encounter_id)
	_required_action_ids = PackedStringArray()
	_allowed_palette_action_ids = PackedStringArray()
	_gating_active = false
	_force_win_on_end = false

	if overlay != null and not overlay.playback_finished.is_connected(_on_overlay_finished):
		overlay.playback_finished.connect(_on_overlay_finished)

	if turn_manager != null:
		if not turn_manager.planning_started.is_connected(_on_planning_started):
			turn_manager.planning_started.connect(_on_planning_started)
		if not turn_manager.resolution_finished.is_connected(_on_resolution_finished):
			turn_manager.resolution_finished.connect(_on_resolution_finished)
		if not turn_manager.combatant_defeated.is_connected(_on_combatant_defeated):
			turn_manager.combatant_defeated.connect(_on_combatant_defeated)
		if not turn_manager.player_action_queued.is_connected(_on_player_action_queued):
			turn_manager.player_action_queued.connect(_on_player_action_queued)
		if not turn_manager.combat_finished.is_connected(_on_combat_finished):
			turn_manager.combat_finished.connect(_on_combat_finished)

	gating_changed.emit()


func begin_combat_start() -> void:
	for trigger in _triggers:
		if trigger.matches_combat_start():
			_enqueue(trigger)
	_pump_queue()


func is_input_blocked() -> bool:
	return _input_blocked or _playing


func get_allowed_palette_action_ids() -> PackedStringArray:
	return _allowed_palette_action_ids


func get_required_action_ids() -> PackedStringArray:
	return _required_action_ids


func is_gating_active() -> bool:
	return _gating_active


func can_lock_in(player: CombatantState) -> bool:
	if not _gating_active or _required_action_ids.is_empty():
		return true
	if player == null:
		return false
	var queued_ids: Array[String] = []
	for queued in player.queued_actions:
		if queued.action != null:
			queued_ids.append(queued.action.id)
	for required_id in _required_action_ids:
		if not queued_ids.has(required_id):
			return false
	return true


func get_lock_in_hint() -> String:
	if not _gating_active or _required_action_ids.is_empty():
		return ""
	var labels: PackedStringArray = []
	for action_id in _required_action_ids:
		labels.append(action_id.capitalize())
	return "Queue %s, then Lock In." % ", ".join(labels)


func try_handle_combat_end(player_won: bool) -> bool:
	## Returns true if a COMBAT_END interlude is handling the finish.
	if _pending_combat_end:
		return true
	var end_triggers: Array[CombatInterludeTrigger] = []
	for trigger in _triggers:
		if trigger.matches_combat_end():
			end_triggers.append(trigger)
	if end_triggers.is_empty():
		return false
	_pending_combat_end = true
	_pending_combat_end_won = player_won or _force_win_on_end
	for trigger in end_triggers:
		_enqueue(trigger)
	_pump_queue()
	return true


func _on_planning_started(current_turn: int) -> void:
	if current_turn <= 1:
		## Turn 1 planning gating comes from COMBAT_START.
		return
	for trigger in _triggers:
		if trigger.matches_planning_start(current_turn):
			_enqueue(trigger)
	_pump_queue()


func _on_resolution_finished(current_turn: int) -> void:
	_pending_resolution_continue = true

	## Non-lethal rescue before defeat can finalize.
	var player := turn_manager.get_player() if turn_manager != null else null
	if player != null:
		var ratio: float = 0.0
		if player.max_health > 0:
			ratio = float(player.current_health) / float(player.max_health)
		for trigger in _triggers:
			if trigger.matches_hp_below(player.combatant_id, ratio):
				if player.current_health <= 0:
					player.current_health = 1
				_force_win_on_end = true
				_enqueue(trigger)

	for trigger in _triggers:
		if trigger.matches_after_resolve(current_turn):
			_enqueue(trigger)

	if _queue.is_empty() and not _playing:
		_continue_resolution()
	else:
		_pump_queue()


func _on_combatant_defeated(combatant_id: String) -> void:
	for trigger in _triggers:
		if trigger.matches_combatant_defeated(combatant_id):
			_enqueue(trigger)
	_pump_queue()


func _on_player_action_queued(action_id: String) -> void:
	for trigger in _triggers:
		if trigger.matches_player_action_queued(action_id):
			_enqueue(trigger)
	_pump_queue()
	gating_changed.emit()


func _on_combat_finished(_player_won: bool) -> void:
	## Arena owns receipt return; this listen is only for bookkeeping if needed.
	pass


func _enqueue(trigger: CombatInterludeTrigger) -> void:
	if trigger == null or trigger.dialogue_script_id.is_empty():
		return
	if _queue.has(trigger):
		return
	_queue.append(trigger)


func _pump_queue() -> void:
	if _playing:
		return
	if _queue.is_empty():
		_set_input_blocked(false)
		if _pending_resolution_continue:
			_continue_resolution()
		elif _pending_combat_end:
			var won := _pending_combat_end_won
			_pending_combat_end = false
			combat_end_interlude_finished.emit(won)
		return

	var trigger: CombatInterludeTrigger = _queue.pop_front()
	_apply_gating_from_trigger(trigger)
	trigger.mark_consumed()

	var script: DialogueScript = DialogueCatalog.get_script_by_trigger(trigger.dialogue_script_id)
	if script == null:
		push_warning(
			"CombatInterludeController: missing dialogue '%s'." % trigger.dialogue_script_id
		)
		_pump_queue()
		return

	_playing = true
	_set_input_blocked(true)
	if overlay != null:
		overlay.show_script(script)
	else:
		_on_overlay_finished(trigger.dialogue_script_id)


func _on_overlay_finished(_script_id: String) -> void:
	_playing = false
	if _force_win_on_end and _pending_resolution_continue and turn_manager != null:
		## Rescue path: skip further turns and finish as a win.
		_pending_resolution_continue = false
		_queue.clear()
		_set_input_blocked(false)
		turn_manager.force_combat_finished(true)
		return
	_pump_queue()


func _continue_resolution() -> void:
	if not _pending_resolution_continue or turn_manager == null:
		return
	_pending_resolution_continue = false
	turn_manager.continue_after_resolution()


func _apply_gating_from_trigger(trigger: CombatInterludeTrigger) -> void:
	match trigger.trigger_type:
		CombatEnums.InterludeTriggerType.COMBAT_START, CombatEnums.InterludeTriggerType.PLANNING_START:
			_gating_active = true
			_required_action_ids = trigger.required_action_ids.duplicate()
			_allowed_palette_action_ids = trigger.allowed_palette_action_ids.duplicate()
		CombatEnums.InterludeTriggerType.AFTER_RESOLVE:
			## Gating lifts after the tutorial scripted turns.
			_gating_active = false
			_required_action_ids = PackedStringArray()
			_allowed_palette_action_ids = PackedStringArray()
		_:
			pass
	gating_changed.emit()


func _set_input_blocked(blocked: bool) -> void:
	if _input_blocked == blocked:
		return
	_input_blocked = blocked
	input_blocked_changed.emit(blocked)
