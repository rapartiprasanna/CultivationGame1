extends Control

@onready var settings_overlay: PanelContainer = %SettingsOverlay
@onready var shop_overlay: PanelContainer = %ShopOverlay
@onready var file_select_panel: VBoxContainer = %FileSelectPanel


func _ready() -> void:
	_hide_overlays()
	if file_select_panel.has_method("refresh_slots"):
		file_select_panel.refresh_slots()


func _hide_overlays() -> void:
	settings_overlay.hide_overlay()
	shop_overlay.hide_overlay()


func _on_settings_button_pressed() -> void:
	shop_overlay.hide_overlay()
	settings_overlay.show_overlay()


func _on_shop_button_pressed() -> void:
	settings_overlay.hide_overlay()
	shop_overlay.show_overlay("main_menu")


func _on_quit_button_pressed() -> void:
	get_tree().quit()
