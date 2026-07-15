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

var current_scene: GameEnums.GameScene = GameEnums.GameScene.MAIN_MENU
var player_profile: PlayerProfile
var player_chronicle: PlayerChronicle = PlayerChronicle.new()
var active_save_slot: int = 0

## Active content IDs for the current scene transition.
var active_dialogue_trigger_id: String = ""
var active_encounter_id: String = ""
## If set during dialogue, combat launches when dialogue finishes.
var pending_combat_encounter_id: String = ""

var last_combat_receipt: CombatReceipt
## String flag name -> bool. Used by narrative branching and future calendar unlocks.
var progression_flags: Dictionary = {}

var _session_started: bool = false


func _ready() -> void:
	player_profile = PlayerProfile.create_default()
	_load_global_meta()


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
	navigate_to(GameEnums.GameScene.HOME_HUB)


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
	active_save_slot = slot_index
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	pending_combat_encounter_id = ""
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

	var ok := SaveService.write_slot(target, player_profile, progression_flags)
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
	navigate_to(GameEnums.GameScene.DIALOGUE)


func finish_dialogue() -> void:
	if not active_dialogue_trigger_id.is_empty():
		player_chronicle.record_encounter(active_dialogue_trigger_id)
		_persist_global_meta()

	active_dialogue_trigger_id = ""
	var queued_encounter: String = pending_combat_encounter_id
	pending_combat_encounter_id = ""
	if not queued_encounter.is_empty():
		start_combat(queued_encounter)
		return
	return_to_hub()


func queue_combat_after_dialogue(encounter_id: String) -> void:
	pending_combat_encounter_id = encounter_id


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

	if receipt != null and receipt.player_won and receipt.karma_reward != 0:
		var reward := DialogueConsequence.new()
		reward.karma_delta = receipt.karma_reward
		ConsequenceEngine.apply(reward)
	elif receipt != null:
		notify_player_profile_changed()

	return_to_hub()


func navigate_to(scene: GameEnums.GameScene) -> void:
	var scene_path: String = SCENE_PATHS.get(scene, "")
	if scene_path.is_empty():
		push_error("No scene path registered for: %s" % str(scene))
		return

	current_scene = scene
	scene_changed.emit(scene)
	get_tree().change_scene_to_file(scene_path)


func get_player_profile() -> PlayerProfile:
	return player_profile


func notify_player_profile_changed() -> void:
	player_profile_changed.emit(player_profile)


func set_progression_flag(flag_name: String, value: bool = true) -> void:
	if flag_name.is_empty():
		return
	progression_flags[flag_name] = value
	progression_flags_changed.emit()


func has_progression_flag(flag_name: String) -> bool:
	return bool(progression_flags.get(flag_name, false))


func get_active_dialogue_script() -> DialogueScript:
	if active_dialogue_trigger_id.is_empty():
		return null
	return DialogueCatalog.get_script_by_trigger(active_dialogue_trigger_id)


func _begin_new_run(slot_index: int) -> void:
	player_profile = PlayerProfile.create_default()
	progression_flags.clear()
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	pending_combat_encounter_id = ""
	last_combat_receipt = null
	active_save_slot = slot_index
	player_profile_changed.emit(player_profile)
	progression_flags_changed.emit()
	## Persist immediately so the file exists if the player quits early.
	SaveService.write_slot(slot_index, player_profile, progression_flags)
	_persist_global_meta()


func _load_global_meta() -> void:
	var meta := SaveService.load_global_meta()
	var chronicle_data: Variant = meta.get("player_chronicle", {})
	if typeof(chronicle_data) == TYPE_DICTIONARY:
		player_chronicle = PlayerChronicle.from_dict(chronicle_data)
	else:
		player_chronicle = PlayerChronicle.new()


func _persist_global_meta() -> void:
	SaveService.save_global_meta(player_chronicle)
