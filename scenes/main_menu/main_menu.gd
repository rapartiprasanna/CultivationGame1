extends Control

@onready var continue_button: Button = %ContinueButton
@onready var settings_overlay: PanelContainer = %SettingsOverlay
@onready var shop_overlay: PanelContainer = %ShopOverlay


func _ready() -> void:
	continue_button.disabled = not GameStateManager.has_save_data()
	_hide_overlays()


func _hide_overlays() -> void:
	settings_overlay.hide_overlay()
	shop_overlay.hide_overlay()


func _on_new_game_button_pressed() -> void:
	GameStateManager.start_new_game()


func _on_continue_button_pressed() -> void:
	GameStateManager.continue_game()


func _on_settings_button_pressed() -> void:
	shop_overlay.hide_overlay()
	settings_overlay.show_overlay()


func _on_shop_button_pressed() -> void:
	settings_overlay.hide_overlay()
	shop_overlay.show_overlay()


func _on_quit_button_pressed() -> void:
	get_tree().quit()
