extends PanelContainer

signal closed

@onready var volume_slider: HSlider = %VolumeSlider
@onready var volume_value_label: Label = %VolumeValueLabel
@onready var fullscreen_check: CheckButton = %FullscreenCheck

var _syncing: bool = false


func _ready() -> void:
	visible = false


func show_overlay() -> void:
	_sync_from_prefs()
	visible = true


func hide_overlay() -> void:
	visible = false
	closed.emit()


func _sync_from_prefs() -> void:
	_syncing = true
	var prefs: SettingsPrefs = GameStateManager.get_settings_prefs()
	if prefs == null:
		prefs = SettingsPrefs.create_default()
	volume_slider.value = prefs.master_volume
	_update_volume_label(prefs.master_volume)
	fullscreen_check.button_pressed = prefs.fullscreen
	_syncing = false


func _commit_settings() -> void:
	if _syncing:
		return
	GameStateManager.apply_and_save_settings(volume_slider.value, fullscreen_check.button_pressed)


func _update_volume_label(volume: float) -> void:
	volume_value_label.text = "%d%%" % int(round(clampf(volume, 0.0, 1.0) * 100.0))


func _on_volume_slider_value_changed(value: float) -> void:
	_update_volume_label(value)
	_commit_settings()


func _on_fullscreen_check_toggled(_pressed: bool) -> void:
	_commit_settings()


func _on_close_button_pressed() -> void:
	hide_overlay()
