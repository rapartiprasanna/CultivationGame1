extends PanelContainer

@onready var name_value: Label = %NameValue
@onready var cultivation_value: Label = %CultivationValue
@onready var qi_value: Label = %QiValue
@onready var karma_value: Label = %KarmaValue

signal closed


func _ready() -> void:
	refresh(GameStateManager.get_player_profile())
	GameStateManager.player_profile_changed.connect(_on_player_profile_changed)
	visible = false


func refresh(profile: PlayerProfile) -> void:
	if profile == null:
		return
	name_value.text = profile.display_name
	cultivation_value.text = str(profile.cultivation_level)
	qi_value.text = "%d / %d" % [profile.current_qi, profile.qi_capacity]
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
