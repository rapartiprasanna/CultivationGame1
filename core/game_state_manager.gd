extends Node

signal scene_changed(new_scene: GameEnums.GameScene)
signal player_profile_changed(profile: PlayerProfile)
signal progression_flags_changed

const SCENE_PATHS: Dictionary = {
	GameEnums.GameScene.MAIN_MENU: "res://scenes/main_menu/main_menu.tscn",
	GameEnums.GameScene.HOME_HUB: "res://scenes/home_hub/home_hub.tscn",
	GameEnums.GameScene.DIALOGUE: "res://scenes/dialogue/dialogue_scene.tscn",
	GameEnums.GameScene.COMBAT: "res://combat/scenes/combat_arena.tscn",
}

var current_scene: GameEnums.GameScene = GameEnums.GameScene.MAIN_MENU
var player_profile: PlayerProfile
var has_completed_first_run: bool = false

## Active content IDs for the current scene transition.
var active_dialogue_trigger_id: String = ""
var active_encounter_id: String = ""
## If set during dialogue, combat launches when dialogue finishes.
var pending_combat_encounter_id: String = ""

var last_combat_receipt: CombatReceipt
## String flag name -> bool. Used by narrative branching and future calendar unlocks.
var progression_flags: Dictionary = {}


func _ready() -> void:
	player_profile = PlayerProfile.create_default()


func has_save_data() -> bool:
	# Save slots are locked until the first run is complete. Stub for now.
	return false


func start_new_game() -> void:
	player_profile = PlayerProfile.create_default()
	progression_flags.clear()
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	pending_combat_encounter_id = ""
	last_combat_receipt = null
	player_profile_changed.emit(player_profile)
	progression_flags_changed.emit()
	navigate_to(GameEnums.GameScene.HOME_HUB)


func continue_game() -> void:
	if not has_save_data():
		return
	navigate_to(GameEnums.GameScene.HOME_HUB)


func return_to_main_menu() -> void:
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
	pending_combat_encounter_id = ""
	navigate_to(GameEnums.GameScene.MAIN_MENU)


func return_to_hub() -> void:
	active_dialogue_trigger_id = ""
	active_encounter_id = ""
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
	active_dialogue_trigger_id = ""
	var queued_encounter: String = pending_combat_encounter_id
	pending_combat_encounter_id = ""
	if not queued_encounter.is_empty():
		start_combat(queued_encounter)
		return
	navigate_to(GameEnums.GameScene.HOME_HUB)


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
	active_encounter_id = ""

	if receipt != null and receipt.player_won and receipt.karma_reward != 0:
		var reward := DialogueConsequence.new()
		reward.karma_delta = receipt.karma_reward
		ConsequenceEngine.apply(reward)
	elif receipt != null:
		notify_player_profile_changed()

	navigate_to(GameEnums.GameScene.HOME_HUB)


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
