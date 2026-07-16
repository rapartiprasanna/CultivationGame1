extends PanelContainer

@onready var name_value: Label = %NameValue
@onready var health_value: Label = %HealthValue
@onready var qi_value: Label = %QiValue
@onready var swiftness_value: Label = %SwiftnessValue
@onready var might_value: Label = %MightValue
@onready var physique_value: Label = %PhysiqueValue
@onready var karma_value: Label = %KarmaValue

signal closed


func _ready() -> void:
	refresh(GameStateManager.get_player_profile())
	GameStateManager.player_profile_changed.connect(_on_player_profile_changed)
	visible = false


func refresh(profile: PlayerProfile) -> void:
	if profile == null:
		return
	var shown_name := profile.player_name if not profile.player_name.is_empty() else profile.display_name
	name_value.text = shown_name
	health_value.text = "%d / %d" % [profile.current_health, profile.max_health]
	qi_value.text = "%d / %d" % [profile.current_qi, profile.qi_capacity]
	swiftness_value.text = str(profile.swiftness)
	might_value.text = str(profile.might)
	physique_value.text = str(profile.physique)
	karma_value.text = str(profile.karma)


func show_overlay() -> void:
	refresh(GameStateManager.get_player_profile())
	visible = true


func hide_overlay() -> void:
	visible = false
	closed.emit()


func _on_close_button_pressed() -> void:
	hide_overlay()


func _on_player_profile_changed(profile: PlayerProfile) -> void:
	refresh(profile)
