extends Node2D

enum TargetingMode {
	NONE,
	WALK,
	BLINK,
	BEAM,
}

const DIALOGUE_OVERLAY_SCENE: PackedScene = preload("res://combat/ui/combat_dialogue_overlay.tscn")
const COMBAT_VFX_LAYER_SCENE: PackedScene = preload("res://combat/vfx/combat_vfx_layer.tscn")
const CombatVfxLayerScript = preload("res://combat/vfx/combat_vfx_layer.gd")

@onready var turn_manager: CombatTurnManager = $TurnManager
@onready var hud: Control = $CanvasLayer/HUD
@onready var grid_view: CombatGridView = %CombatGridView
@onready var sidebar: CombatPlanningSidebar = %CombatPlanningSidebar
@onready var log_list: ItemList = %CombatLogList
@onready var status_label: Label = %StatusLabel
@onready var encounter_label: Label = %EncounterLabel

var _has_returned: bool = false
var _targeting_mode: TargetingMode = TargetingMode.NONE
var _selected_action: CombatAction = null
var _last_log_count: int = 0
var _interlude_controller: CombatInterludeController
var _dialogue_overlay: CombatDialogueOverlay
var _continuous_playback: CombatContinuousPlayback
var _vfx_layer: CombatVfxLayerScript
var _encounter_id: String = ""
var _highlighted_log_index: int = -1
var _shake_tween: Tween


func _ready() -> void:
	_setup_encounter()
	_setup_playback()
	_setup_interludes()
	_connect_signals()
	_setup_palette()
	encounter_label.text = "Encounter: %s" % _encounter_id
	status_label.text = "Plan your turn, then Lock In."
	_refresh_all_views()
	_interlude_controller.begin_combat_start()


func _setup_encounter() -> void:
	_encounter_id = GameStateManager.active_encounter_id
	if _encounter_id.is_empty():
		_encounter_id = "mountain_gate_1v1"
	var player := EncounterCatalog.build_player_from_profile(GameStateManager.get_player_profile())
	var enemies := EncounterCatalog.build_enemies(_encounter_id)
	turn_manager.setup_demo_encounter(player, enemies)


func _setup_playback() -> void:
	_vfx_layer = COMBAT_VFX_LAYER_SCENE.instantiate() as CombatVfxLayerScript
	grid_view.add_child(_vfx_layer)
	_vfx_layer.shake_requested.connect(_on_vfx_shake_requested)
	_continuous_playback = CombatContinuousPlayback.new()
	_continuous_playback.name = "ContinuousPlayback"
	add_child(_continuous_playback)
	_continuous_playback.setup(grid_view, _vfx_layer)
	_continuous_playback.log_line_requested.connect(_on_playback_log_line)
	_continuous_playback.playback_finished.connect(_on_playback_finished)


func _on_vfx_shake_requested(duration_seconds: float, magnitude_pixels: float) -> void:
	if _shake_tween != null and _shake_tween.is_valid():
		_shake_tween.kill()
	hud.position = Vector2.ZERO
	_shake_tween = create_tween()
	var beat := duration_seconds / 4.0
	for offset in [
		Vector2(magnitude_pixels, -magnitude_pixels),
		Vector2(-magnitude_pixels, magnitude_pixels * 0.5),
		Vector2(magnitude_pixels * 0.5, magnitude_pixels),
	]:
		_shake_tween.tween_property(hud, "position", offset, beat)
	_shake_tween.tween_property(hud, "position", Vector2.ZERO, beat)


func _setup_interludes() -> void:
	_dialogue_overlay = DIALOGUE_OVERLAY_SCENE.instantiate() as CombatDialogueOverlay
	add_child(_dialogue_overlay)
	_interlude_controller = CombatInterludeController.new()
	add_child(_interlude_controller)
	_interlude_controller.setup(turn_manager, _dialogue_overlay, _encounter_id)
	_interlude_controller.input_blocked_changed.connect(_on_interlude_input_blocked)
	_interlude_controller.gating_changed.connect(_on_interlude_gating_changed)
	_interlude_controller.combat_end_interlude_finished.connect(_on_combat_end_interlude_finished)


func _setup_palette() -> void:
	_rebuild_palette_from_gating()


func _rebuild_palette_from_gating() -> void:
	var base_ids: Array[String] = EncounterCatalog.get_player_action_ids(_encounter_id)
	var allowed: PackedStringArray = PackedStringArray()
	if _interlude_controller != null and _interlude_controller.is_gating_active():
		allowed = _interlude_controller.get_allowed_palette_action_ids()

	var actions: Array[CombatAction] = []
	for action_id in base_ids:
		if not allowed.is_empty() and not allowed.has(action_id):
			continue
		var action := turn_manager.get_action(action_id)
		if action != null:
			actions.append(action)
	sidebar.setup_palette(actions)


func _connect_signals() -> void:
	turn_manager.combat_log_message.connect(_on_combat_log_message)
	turn_manager.combat_finished.connect(_on_combat_finished)
	turn_manager.queue_updated.connect(_on_queue_updated)
	turn_manager.phase_changed.connect(_on_phase_changed)
	turn_manager.continuous_resolution_playback_requested.connect(
		_on_continuous_resolution_playback_requested
	)

	grid_view.tile_clicked.connect(_on_tile_clicked)

	sidebar.action_button_pressed.connect(_on_action_button_pressed)
	sidebar.undo_pressed.connect(_on_undo_pressed)
	sidebar.clear_pressed.connect(_on_clear_pressed)
	sidebar.lock_in_pressed.connect(_on_lock_in_pressed)
	sidebar.retreat_pressed.connect(_on_retreat_pressed)
	sidebar.default_mode_changed.connect(_on_default_mode_changed)
	sidebar.threat_rings_toggled.connect(_on_threat_rings_toggled)


func _refresh_all_views() -> void:
	sidebar.set_phase(turn_manager.phase)
	sidebar.refresh_from_player(turn_manager.get_player(), _selected_action)
	_apply_gating_to_sidebar()
	if _continuous_playback == null or not _continuous_playback.is_playing():
		grid_view.refresh_units(turn_manager.combatants)
	_refresh_planning_readability()
	_refresh_targeting_highlights()
	_refresh_movement_preview()


func _apply_gating_to_sidebar() -> void:
	if _interlude_controller == null:
		sidebar.set_lock_in_gate(true, "")
		return
	var allowed: bool = _interlude_controller.can_lock_in(turn_manager.get_player())
	sidebar.set_lock_in_gate(allowed, _interlude_controller.get_lock_in_hint())
	sidebar.set_input_blocked(
		_interlude_controller.is_input_blocked()
		or (_continuous_playback != null and _continuous_playback.is_playing())
	)


func _on_interlude_input_blocked(blocked: bool) -> void:
	## If an interlude lands mid-playback (future mid-step checkpoints), pause replay.
	if blocked and _continuous_playback != null and _continuous_playback.is_playing():
		_continuous_playback.pause()
	elif not blocked and _continuous_playback != null and _continuous_playback.is_playing():
		_continuous_playback.resume()
	sidebar.set_input_blocked(
		blocked or (_continuous_playback != null and _continuous_playback.is_playing())
	)
	if blocked:
		_clear_targeting()
	_refresh_all_views()


func _on_interlude_gating_changed() -> void:
	_rebuild_palette_from_gating()
	_refresh_all_views()


func _on_queue_updated(_combatant_id: String) -> void:
	_refresh_all_views()


func _on_phase_changed(new_phase: CombatEnums.CombatPhase) -> void:
	if new_phase == CombatEnums.CombatPhase.PLANNING:
		_clear_targeting()
	_refresh_all_views()


func _on_combat_log_message(message: String) -> void:
	status_label.text = message
	log_list.add_item(message)
	_last_log_count += 1
	if _last_log_count > 80:
		log_list.remove_item(0)
		_last_log_count -= 1
		if _highlighted_log_index > 0:
			_highlighted_log_index -= 1
	log_list.select(log_list.item_count - 1)
	log_list.ensure_current_is_visible()


func _on_playback_log_line(message: String) -> void:
	_on_combat_log_message(message)
	_highlight_latest_log_line()


func _highlight_latest_log_line() -> void:
	if log_list.item_count <= 0:
		return
	if _highlighted_log_index >= 0 and _highlighted_log_index < log_list.item_count:
		log_list.set_item_custom_fg_color(_highlighted_log_index, Color(0.82, 0.8, 0.74, 1.0))
	_highlighted_log_index = log_list.item_count - 1
	log_list.set_item_custom_fg_color(_highlighted_log_index, Color(1.0, 0.92, 0.55, 1.0))
	log_list.select(_highlighted_log_index)
	log_list.ensure_current_is_visible()


func _on_continuous_resolution_playback_requested(
	samples: Array,
	combat_events: Array,
	start_positions: Dictionary
) -> void:
	sidebar.set_input_blocked(true)
	status_label.text = "Resolving turn…"
	## Markers stay at pre-resolve float positions for continuous replay.
	_continuous_playback.play(samples, combat_events, start_positions)


func _on_playback_finished() -> void:
	if _has_returned:
		return
	grid_view.clear_highlights()
	grid_view.refresh_units(turn_manager.combatants)
	_refresh_planning_readability()
	sidebar.refresh_from_player(turn_manager.get_player(), _selected_action)
	_apply_gating_to_sidebar()
	turn_manager.notify_playback_finished()


func _on_combat_finished(player_won: bool) -> void:
	status_label.text = "Combat finished — %s." % ("Victory" if player_won else "Defeat")
	if _interlude_controller != null and _interlude_controller.try_handle_combat_end(player_won):
		return
	_return_with_receipt(player_won)


func _on_combat_end_interlude_finished(player_won: bool) -> void:
	_return_with_receipt(player_won)


func _on_action_button_pressed(action_id: String) -> void:
	if turn_manager.phase != CombatEnums.CombatPhase.PLANNING:
		return
	if _interlude_controller != null and _interlude_controller.is_input_blocked():
		return
	if _continuous_playback != null and _continuous_playback.is_playing():
		return

	var action := turn_manager.get_action(action_id)
	if action == null:
		return

	_selected_action = action
	sidebar.refresh_from_player(turn_manager.get_player(), _selected_action)

	match action.technique_type:
		CombatEnums.TechniqueType.MELEE:
			_queue_punch(action)
		CombatEnums.TechniqueType.BLOCK:
			_queue_simple(action)
		CombatEnums.TechniqueType.MOVE:
			_begin_targeting(TargetingMode.WALK, "Click a tile to Walk toward (Manhattan path).")
		CombatEnums.TechniqueType.TELEPORT:
			_begin_targeting(TargetingMode.BLINK, "Click a tile within Blink range (Chebyshev 4).")
		CombatEnums.TechniqueType.RANGED_LINE:
			_begin_targeting(TargetingMode.BEAM, "Click a tile to aim Qi Beam direction.")
		_:
			_clear_targeting()


func _queue_punch(action: CombatAction) -> void:
	var queued := QueuedCombatAction.new()
	queued.action = action
	queued.target_combatant_id = turn_manager.get_primary_enemy_id()
	if turn_manager.queue_action_for_player(queued):
		var player := turn_manager.get_player()
		if player != null and not queued.target_combatant_id.is_empty():
			player.last_target_id = queued.target_combatant_id
	_clear_targeting()
	_refresh_all_views()


func _queue_simple(action: CombatAction) -> void:
	var queued := QueuedCombatAction.new()
	queued.action = action
	turn_manager.queue_action_for_player(queued)
	_clear_targeting()
	_refresh_all_views()


func _begin_targeting(mode: TargetingMode, hint: String) -> void:
	_targeting_mode = mode
	sidebar.set_targeting_hint(hint)
	_refresh_targeting_highlights()


func _clear_targeting() -> void:
	_targeting_mode = TargetingMode.NONE
	grid_view.clear_highlights()


func _on_tile_clicked(tile: Vector2i) -> void:
	if turn_manager.phase != CombatEnums.CombatPhase.PLANNING:
		return
	if _interlude_controller != null and _interlude_controller.is_input_blocked():
		return
	if _continuous_playback != null and _continuous_playback.is_playing():
		return
	if _targeting_mode == TargetingMode.NONE or _selected_action == null:
		return

	match _targeting_mode:
		TargetingMode.WALK:
			_queue_walk(tile)
		TargetingMode.BLINK:
			_queue_blink(tile)
		TargetingMode.BEAM:
			_queue_beam(tile)


func _queue_walk(destination: Vector2i) -> void:
	var origin := turn_manager.get_player_planned_position()
	if destination == origin:
		status_label.text = "Already on that tile."
		return

	var target_enemy := turn_manager.get_enemy_at_tile(destination)
	var movement_intent := CombatEnums.MovementIntent.GO_TO_TILE
	var target_combatant_id := ""
	var full_path := GridUtils.get_manhattan_path(origin, destination)
	if target_enemy != null:
		movement_intent = CombatEnums.MovementIntent.APPROACH_TARGET
		target_combatant_id = target_enemy.combatant_id
		if not full_path.is_empty():
			full_path.pop_back()
	if full_path.is_empty():
		status_label.text = (
			"Already in melee range."
			if target_enemy != null
			else "No Walk path is available."
		)
		return

	var player := turn_manager.get_player()
	if player == null:
		return

	var points_per_tile := maxi(1, _selected_action.get_total_point_cost())
	var affordable_tiles := floori(
		float(player.get_remaining_points()) / float(points_per_tile)
	)
	var tiles_to_walk: int = mini(full_path.size(), affordable_tiles)
	if tiles_to_walk <= 0:
		status_label.text = "Not enough points to Walk."
		return

	var trimmed: Array[Vector2i] = []
	for index in tiles_to_walk:
		trimmed.append(full_path[index])

	var queued := QueuedCombatAction.new()
	queued.action = _selected_action
	queued.movement_intent = movement_intent
	queued.movement_point_budget = tiles_to_walk
	queued.movement_path = trimmed
	queued.target_grid_position = (
		destination
		if movement_intent == CombatEnums.MovementIntent.APPROACH_TARGET
		else trimmed.back()
	)
	queued.target_combatant_id = target_combatant_id
	turn_manager.queue_action_for_player(queued)
	_clear_targeting()
	_refresh_all_views()


func _queue_blink(destination: Vector2i) -> void:
	var queued := QueuedCombatAction.new()
	queued.action = _selected_action
	queued.target_grid_position = destination
	turn_manager.queue_action_for_player(queued)
	_clear_targeting()
	_refresh_all_views()


func _queue_beam(aim_tile: Vector2i) -> void:
	var origin := turn_manager.get_player_planned_position()
	var delta := aim_tile - origin
	if delta == Vector2i.ZERO:
		status_label.text = "Aim Beam at a different tile."
		return

	var direction := Vector2i(signi(delta.x), signi(delta.y))
	# Prefer cardinal when both axes differ (click bias toward larger axis).
	if direction.x != 0 and direction.y != 0:
		if absi(delta.x) >= absi(delta.y):
			direction = Vector2i(signi(delta.x), 0)
		else:
			direction = Vector2i(0, signi(delta.y))

	var queued := QueuedCombatAction.new()
	queued.action = _selected_action
	queued.beam_direction = direction
	turn_manager.queue_action_for_player(queued)
	_clear_targeting()
	_refresh_all_views()


func _refresh_targeting_highlights() -> void:
	grid_view.clear_highlights()
	if _targeting_mode == TargetingMode.NONE or _selected_action == null:
		return

	var origin := turn_manager.get_player_planned_position()
	var highlights: Dictionary = {}

	match _targeting_mode:
		TargetingMode.WALK:
			highlights[origin] = Color(0.35, 0.55, 0.85, 0.85)
			for y in turn_manager.grid_size.y:
				for x in turn_manager.grid_size.x:
					var tile := Vector2i(x, y)
					if tile == origin:
						continue
					highlights[tile] = Color(0.25, 0.45, 0.3, 0.7)
		TargetingMode.BLINK:
			highlights[origin] = Color(0.35, 0.55, 0.85, 0.85)
			for y in turn_manager.grid_size.y:
				for x in turn_manager.grid_size.x:
					var tile := Vector2i(x, y)
					if tile == origin:
						continue
					if GridUtils.is_within_chebyshev_range(origin, tile, _selected_action.range_tiles):
						highlights[tile] = Color(0.2, 0.65, 0.35, 0.75)
					else:
						highlights[tile] = Color(0.55, 0.2, 0.2, 0.55)
		TargetingMode.BEAM:
			highlights[origin] = Color(0.35, 0.55, 0.85, 0.85)
			for direction in GridUtils.CARDINAL_DIRECTIONS:
				var line := GridUtils.get_line_tiles(origin, direction, _selected_action.beam_length_tiles)
				for tile in line:
					if GridUtils.is_within_bounds(tile, turn_manager.grid_size):
						highlights[tile] = Color(0.75, 0.55, 0.2, 0.75)

	grid_view.set_highlights(highlights)


func _refresh_planning_readability() -> void:
	if (
		turn_manager.phase != CombatEnums.CombatPhase.PLANNING
		or (_continuous_playback != null and _continuous_playback.is_playing())
	):
		grid_view.clear_planning_overlays()
		return

	var trail_tiles: Array[Vector2i] = []
	var ghosts: Array[Dictionary] = []
	for enemy in turn_manager.get_enemies():
		if not enemy.is_alive():
			continue
		for tile in enemy.last_turn_movement_trail:
			if not trail_tiles.has(tile):
				trail_tiles.append(tile)
		if not enemy.has_last_turn_ghost:
			continue
		if enemy.last_turn_start_position == enemy.grid_position:
			continue
		ghosts.append({
			"combatant_id": enemy.combatant_id,
			"tile": enemy.last_turn_start_position,
			"label": _enemy_ghost_label(enemy),
		})

	grid_view.set_movement_trails(trail_tiles)
	grid_view.refresh_enemy_ghosts(ghosts)

	var threat_tiles: Array[Vector2i] = []
	if sidebar.are_threat_rings_enabled():
		threat_tiles = _collect_enemy_threat_tiles()
	grid_view.set_threat_tiles(threat_tiles)


func _collect_enemy_threat_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for enemy in turn_manager.get_enemies():
		if not enemy.is_alive():
			continue
		for offset in GridUtils.ALL_DIRECTIONS:
			var tile: Vector2i = enemy.grid_position + offset
			if not GridUtils.is_within_bounds(tile, turn_manager.grid_size):
				continue
			if not tiles.has(tile):
				tiles.append(tile)
	return tiles


func _enemy_ghost_label(enemy: CombatantState) -> String:
	var digits := ""
	for character in enemy.combatant_id:
		if character >= "0" and character <= "9":
			digits += character
	if digits.is_empty():
		return "e"
	return "e" + digits


func _refresh_movement_preview() -> void:
	var preview_tiles: Array[Vector2i] = []
	if turn_manager.phase != CombatEnums.CombatPhase.PLANNING:
		grid_view.set_provisional_path(preview_tiles)
		return
	var player := turn_manager.get_player()
	if player != null:
		for queued_action in player.queued_actions:
			if queued_action.action == null or not queued_action.action.is_movement():
				continue
			for tile in queued_action.movement_path:
				preview_tiles.append(tile)
	grid_view.set_provisional_path(preview_tiles)


func _on_undo_pressed() -> void:
	if _interlude_controller != null and _interlude_controller.is_input_blocked():
		return
	if _continuous_playback != null and _continuous_playback.is_playing():
		return
	turn_manager.undo_last_player_action()
	_clear_targeting()
	_refresh_all_views()


func _on_clear_pressed() -> void:
	if _interlude_controller != null and _interlude_controller.is_input_blocked():
		return
	if _continuous_playback != null and _continuous_playback.is_playing():
		return
	turn_manager.clear_player_queue()
	_clear_targeting()
	_refresh_all_views()


func _on_lock_in_pressed() -> void:
	if _interlude_controller != null and _interlude_controller.is_input_blocked():
		return
	if _continuous_playback != null and _continuous_playback.is_playing():
		return
	if _interlude_controller != null and not _interlude_controller.can_lock_in(turn_manager.get_player()):
		status_label.text = _interlude_controller.get_lock_in_hint()
		return
	_clear_targeting()
	status_label.text = "Resolving turn…"
	turn_manager.lock_in_turn()
	## Do not snap markers to final positions — C5 playback owns the transition.
	sidebar.set_phase(turn_manager.phase)
	sidebar.refresh_from_player(turn_manager.get_player(), _selected_action)
	sidebar.set_input_blocked(true)


func _on_default_mode_changed(mode: CombatEnums.DefaultMode) -> void:
	turn_manager.set_player_default_mode(mode)


func _on_threat_rings_toggled(_enabled: bool) -> void:
	_refresh_planning_readability()
	## Targeting highlights sit above threat tints; re-apply if mid-target.
	_refresh_targeting_highlights()
	_refresh_movement_preview()


func _on_retreat_pressed() -> void:
	if _interlude_controller != null and _interlude_controller.is_input_blocked():
		return
	if _continuous_playback != null and _continuous_playback.is_playing():
		_continuous_playback.cancel()
	_return_with_receipt(false)


func _return_with_receipt(player_won: bool) -> void:
	if _has_returned:
		return
	_has_returned = true

	var player: CombatantState = turn_manager.get_player()
	var hp_remaining: int = player.current_health if player != null else 0
	var hp_max: int = player.max_health if player != null else 0
	var karma_reward: int = 5 if player_won else 0
	var spirit_stones_reward: int = 8 if player_won else 0

	var receipt: CombatReceipt = CombatReceipt.create(
		_encounter_id if not _encounter_id.is_empty() else GameStateManager.active_encounter_id,
		player_won,
		hp_remaining,
		hp_max,
		karma_reward,
		spirit_stones_reward
	)
	GameStateManager.finish_combat(receipt)
