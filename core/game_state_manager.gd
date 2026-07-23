extends Node

signal scene_changed(new_scene: GameEnums.GameScene)
signal player_profile_changed(profile: PlayerProfile)
signal progression_flags_changed
signal save_completed(slot_index: int, success: bool)

const SCENE_PATHS: Dictionary = {
	GameEnums.GameScene.MAIN_MENU: "res://scenes/main_menu/main_menu.tscn",
	GameEnums.GameScene.HOME_HUB: "res://scenes/home_hub/home_hub.tscn",
	GameEnums.GameScene.DIALOGUE: "res://scenes/dialogue/dialogue_scene.tscn",
	GameEnums.GameScene.COMBAT: "res://combat/scenes/combat_arena.tscn",
}

const INTRO_SCRIPT_ID := "intro_departure"
const ARRIVED_AT_SECT_FLAG := "arrived_at_sect"

var current_scene: GameEnums.GameScene = GameEnums.GameScene.MAIN_MENU
var player_profile: PlayerProfile
var player_chronicle: PlayerChronicle = PlayerChronicle.new()
## Cross-slot audio / display prefs (user://global_meta.json — Phase C7).
var settings_prefs: SettingsPrefs = SettingsPrefs.create_default()
## Per-slot calendar clock (system-prompt.md §6.7 "Run calendar state").
var run_calendar: RunCalendarState = RunCalendarState.new()
var active_save_slot: int = 0

## Active content IDs for the current scene transition.
var active_dialogue_trigger_id: String = ""
var active_encounter_id: String = ""
## If set during dialogue, combat launches when dialogue finishes.
var pending_combat_encounter_id: String = ""
## Dialogue to start after current dialogue (and after combat if combat is pending).
var pending_dialogue_script_id: String = ""
var pending_return_to_main_menu: bool = false

var last_combat_receipt: CombatReceipt
## String flag name -> bool. Used by narrative branching and future calendar unlocks.
var progression_flags: Dictionary = {}

var _session_started: bool = false
## Coalesced deferred scene swap — avoids tearing down mid-signal (blank game window).
var _scene_change_queued: bool = false
var _queued_scene_path: String = ""


func _ready() -> void:
	player_profile = PlayerProfile.create_default()
	_load_global_meta()
	_apply_settings_prefs()


func has_save_data() -> bool:
	return SaveService.has_any_save()


func get_slot_summaries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for index in SaveService.SLOT_COUNT:
		var summary := SaveService.peek_slot(index)
		summary["slot_index"] = index
		summary["occupied"] = SaveService.slot_exists(index)
		summaries.append(summary)
	return summaries


## File Select entry: empty slot starts a new run; occupied loads that file.
func select_file(slot_index: int) -> void:
	if not SaveService.is_valid_slot(slot_index):
		push_warning("GameStateManager.select_file: invalid slot %d." % slot_index)
		return

	if SaveService.slot_exists(slot_index):
		if not load_game(slot_index):
			return
	else:
		_begin_new_run(slot_index)

	_session_started = true
	_route_after_file_select()


func start_new_game(slot_index: int = 0) -> void:
	## Convenience; prefer select_file from File Select UI.
	if SaveService.slot_exists(slot_index):
		push_warning("GameStateManager.start_new_game: slot %d already occupied." % slot_index)
		return
	select_file(slot_index)


func load_game(slot_index: int) -> bool:
	var data := SaveService.read_slot(slot_index)
	if data.is_empty():
		push_warning("GameStateManager.load_game: slot %d empty." % slot_index)
		return false

	player_profile = SaveService.build_profile_from_slot(data)
	progression_flags = SaveService.build_flags_from_slot(data)
	run_calendar = SaveService.build_calendar_from_slot(data)
	active_save_slot = slot_index
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	pending_combat_encounter_id = ""
	pending_dialogue_script_id = ""
	pending_return_to_main_menu = false
	last_combat_receipt = null
	player_profile_changed.emit(player_profile)
	progression_flags_changed.emit()
	return true


func save_game(slot_index: int = -1) -> bool:
	var target := active_save_slot if slot_index < 0 else slot_index
	if not SaveService.is_valid_slot(target):
		save_completed.emit(target, false)
		push_warning("GameStateManager.save_game: invalid slot %d." % target)
		return false
	if not _session_started and slot_index < 0:
		save_completed.emit(target, false)
		return false

	var ok := SaveService.write_slot(target, player_profile, progression_flags, run_calendar)
	if ok:
		active_save_slot = target
		_persist_global_meta()
	save_completed.emit(target, ok)
	return ok


func autosave() -> bool:
	## Mid-run writes always overwrite the file chosen at File Select.
	if not _session_started:
		return false
	return save_game(active_save_slot)


func return_to_main_menu() -> void:
	if _session_started:
		autosave()
	_session_started = false
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	pending_combat_encounter_id = ""
	pending_dialogue_script_id = ""
	pending_return_to_main_menu = false
	navigate_to(GameEnums.GameScene.MAIN_MENU)


func return_to_hub() -> void:
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	autosave()
	navigate_to(GameEnums.GameScene.HOME_HUB)


func start_dialogue(trigger_id: String) -> void:
	if trigger_id.is_empty():
		push_error("GameStateManager.start_dialogue: trigger_id is empty.")
		return
	if DialogueCatalog.get_script_by_trigger(trigger_id) == null:
		push_error("GameStateManager.start_dialogue: unknown trigger '%s'." % trigger_id)
		return

	active_dialogue_trigger_id = trigger_id
	pending_combat_encounter_id = ""
	pending_return_to_main_menu = false
	autosave()
	navigate_to(GameEnums.GameScene.DIALOGUE)


func finish_dialogue() -> void:
	if not active_dialogue_trigger_id.is_empty():
		player_chronicle.record_encounter(active_dialogue_trigger_id)
		_persist_global_meta()

	active_dialogue_trigger_id = ""
	var queued_encounter: String = pending_combat_encounter_id
	pending_combat_encounter_id = ""
	var queued_dialogue: String = pending_dialogue_script_id
	var go_main_menu: bool = pending_return_to_main_menu
	pending_return_to_main_menu = false

	if not queued_encounter.is_empty():
		## Post-combat dialogue stays queued via pending_dialogue_script_id.
		pending_dialogue_script_id = queued_dialogue
		start_combat(queued_encounter)
		return

	pending_dialogue_script_id = ""
	if go_main_menu:
		_reset_slot_for_intro_retry()
		_session_started = false
		navigate_to(GameEnums.GameScene.MAIN_MENU)
		return

	if not queued_dialogue.is_empty():
		start_dialogue(queued_dialogue)
		return

	if has_progression_flag(ARRIVED_AT_SECT_FLAG):
		return_to_hub()
	else:
		## Mid-intro without a next script — keep player in the intro spine.
		start_dialogue(INTRO_SCRIPT_ID)


func queue_combat_after_dialogue(encounter_id: String) -> void:
	pending_combat_encounter_id = encounter_id


func queue_dialogue(script_id: String) -> void:
	pending_dialogue_script_id = script_id


func queue_return_to_main_menu() -> void:
	pending_return_to_main_menu = true


func start_combat(encounter_id: String) -> void:
	if encounter_id.is_empty():
		push_error("GameStateManager.start_combat: encounter_id is empty.")
		return
	active_encounter_id = encounter_id
	navigate_to(GameEnums.GameScene.COMBAT)


func finish_combat(receipt: CombatReceipt) -> void:
	last_combat_receipt = receipt
	if receipt != null and not receipt.encounter_id.is_empty():
		player_chronicle.record_encounter(receipt.encounter_id)
		_persist_global_meta()

	active_encounter_id = ""

	if receipt != null and receipt.player_won and (
		receipt.karma_reward != 0 or receipt.spirit_stones_reward != 0
	):
		var reward := DialogueConsequence.new()
		reward.karma_delta = receipt.karma_reward
		reward.spirit_stones_delta = receipt.spirit_stones_reward
		ConsequenceEngine.apply(reward)
	elif receipt != null:
		notify_player_profile_changed()

	var queued_dialogue: String = pending_dialogue_script_id
	pending_dialogue_script_id = ""

	## Retreat / unexpected loss from the intro fight should not play the victory scene.
	if (
		receipt != null
		and not receipt.player_won
		and receipt.encounter_id == "intro_bandit_tutorial"
	):
		start_dialogue("intro_bandit_ambush")
		return

	if not queued_dialogue.is_empty() and (receipt == null or receipt.player_won):
		start_dialogue(queued_dialogue)
		return

	if has_progression_flag(ARRIVED_AT_SECT_FLAG):
		return_to_hub()
	else:
		start_dialogue(INTRO_SCRIPT_ID)


func navigate_to(scene: GameEnums.GameScene) -> void:
	var scene_path: String = SCENE_PATHS.get(scene, "")
	if scene_path.is_empty():
		push_error("No scene path registered for: %s" % str(scene))
		return

	current_scene = scene
	scene_changed.emit(scene)
	## Never change_scene synchronously from dialogue/combat finish signals — that blanks
	## the embedded game window and can trip the debugger so only Pause restores it.
	_queued_scene_path = scene_path
	if _scene_change_queued:
		return
	_scene_change_queued = true
	call_deferred("_apply_queued_scene_change")


func _apply_queued_scene_change() -> void:
	_scene_change_queued = false
	var scene_path := _queued_scene_path
	_queued_scene_path = ""
	if scene_path.is_empty() or not is_inside_tree():
		return
	get_tree().change_scene_to_file(scene_path)


func get_player_profile() -> PlayerProfile:
	return player_profile


func get_settings_prefs() -> SettingsPrefs:
	return settings_prefs


## Updates prefs, applies to AudioServer / DisplayServer, and writes global meta.
## Safe with no save slot selected (main menu).
func apply_and_save_settings(master_volume: float, fullscreen: bool) -> void:
	if settings_prefs == null:
		settings_prefs = SettingsPrefs.create_default()
	settings_prefs.master_volume = clampf(master_volume, 0.0, 1.0)
	settings_prefs.fullscreen = fullscreen
	_apply_settings_prefs()
	_persist_global_meta()


func is_run_active() -> bool:
	return _session_started


func notify_player_profile_changed() -> void:
	player_profile_changed.emit(player_profile)


func set_player_name(new_name: String) -> void:
	if player_profile == null:
		return
	var cleaned := new_name.strip_edges()
	if cleaned.is_empty():
		return
	if cleaned.length() > 24:
		cleaned = cleaned.substr(0, 24)
	player_profile.player_name = cleaned
	player_profile.display_name = cleaned
	notify_player_profile_changed()


func set_progression_flag(flag_name: String, value: bool = true) -> void:
	if flag_name.is_empty():
		return
	progression_flags[flag_name] = value
	progression_flags_changed.emit()


func has_progression_flag(flag_name: String) -> bool:
	return bool(progression_flags.get(flag_name, false))


## Runs the activity resolution algorithm (§6.6) for a hub location before its normal
## content plays. Returns the MasterChronicleEvent that fired (if any) so the caller
## can play its dialogue_script_id instead of the location's usual trigger.
func commit_activity(location: HubLocationData) -> MasterChronicleEvent:
	if location == null:
		return null
	var triggered_event := ActivityResolver.resolve(
		location.id,
		location.display_name,
		location.time_cost_days,
		run_calendar
	)
	if triggered_event != null:
		player_chronicle.record_encounter(triggered_event.id)
		_persist_global_meta()
	return triggered_event


## Seclusion never scans for events (§6.6 step 1 — it misses ordinary story beats by
## design); it just advances the calendar directly before its cutscene dialogue plays.
func commit_seclusion(location: HubLocationData) -> void:
	if location == null:
		return
	var duration: int = maxi(1, location.time_cost_days)
	var start_day: int = run_calendar.current_day
	run_calendar.log_entry(
		start_day,
		"%s: sealed the chamber door for %d day%s of closed-door cultivation."
			% [location.display_name, duration, "" if duration == 1 else "s"],
		GameEnums.ChronicleEventType.MINOR
	)
	run_calendar.current_day = start_day + duration


func get_active_dialogue_script() -> DialogueScript:
	if active_dialogue_trigger_id.is_empty():
		return null
	return DialogueCatalog.get_script_by_trigger(active_dialogue_trigger_id)


func _route_after_file_select() -> void:
	if has_progression_flag(ARRIVED_AT_SECT_FLAG):
		navigate_to(GameEnums.GameScene.HOME_HUB)
	else:
		start_dialogue(INTRO_SCRIPT_ID)


func _begin_new_run(slot_index: int) -> void:
	player_profile = PlayerProfile.create_default()
	progression_flags.clear()
	run_calendar = RunCalendarState.new()
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	pending_combat_encounter_id = ""
	pending_dialogue_script_id = ""
	pending_return_to_main_menu = false
	last_combat_receipt = null
	active_save_slot = slot_index
	player_profile_changed.emit(player_profile)
	progression_flags_changed.emit()
	## Persist immediately so the file exists if the player quits early.
	SaveService.write_slot(slot_index, player_profile, progression_flags, run_calendar)
	_persist_global_meta()


func _reset_slot_for_intro_retry() -> void:
	## Hide ending: keep the file retryable at intro start without a dead-end.
	player_profile = PlayerProfile.create_default()
	progression_flags.clear()
	run_calendar = RunCalendarState.new()
	pending_combat_encounter_id = ""
	pending_dialogue_script_id = ""
	pending_return_to_main_menu = false
	last_combat_receipt = null
	player_profile_changed.emit(player_profile)
	progression_flags_changed.emit()
	SaveService.write_slot(active_save_slot, player_profile, progression_flags, run_calendar)
	_persist_global_meta()


func _load_global_meta() -> void:
	var meta := SaveService.load_global_meta()
	var chronicle_data: Variant = meta.get("player_chronicle", {})
	if typeof(chronicle_data) == TYPE_DICTIONARY:
		player_chronicle = PlayerChronicle.from_dict(chronicle_data)
	else:
		player_chronicle = PlayerChronicle.new()

	var settings_data: Variant = meta.get("settings", {})
	if typeof(settings_data) == TYPE_DICTIONARY:
		settings_prefs = SettingsPrefs.from_dict(settings_data)
	else:
		settings_prefs = SettingsPrefs.create_default()


func _persist_global_meta() -> void:
	SaveService.save_global_meta(player_chronicle, settings_prefs)


func _apply_settings_prefs() -> void:
	if settings_prefs == null:
		settings_prefs = SettingsPrefs.create_default()

	var volume := clampf(settings_prefs.master_volume, 0.0, 1.0)
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		if volume <= 0.0001:
			AudioServer.set_bus_mute(master_bus, true)
			AudioServer.set_bus_volume_db(master_bus, linear_to_db(0.0001))
		else:
			AudioServer.set_bus_mute(master_bus, false)
			AudioServer.set_bus_volume_db(master_bus, linear_to_db(volume))

	if settings_prefs.fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
