extends Control

const HOTSPOT_BUTTON_SCENE: PackedScene = preload("res://scenes/home_hub/hub_hotspot_button.tscn")

@onready var hotspot_layer: Control = %HotspotLayer
@onready var location_info_label: Label = %LocationInfoLabel
@onready var profile_panel: PanelContainer = %PlayerProfilePanel
@onready var calendar_panel: PanelContainer = %ChronicleCalendarPanel
@onready var settings_overlay: PanelContainer = %SettingsOverlay
@onready var shop_overlay: PanelContainer = %ShopOverlay


func _ready() -> void:
	if not GameStateManager.has_progression_flag(GameStateManager.ARRIVED_AT_SECT_FLAG):
		GameStateManager.start_dialogue(GameStateManager.INTRO_SCRIPT_ID)
		return
	_populate_hotspots()
	_hide_panels()
	_refresh_info_after_return()
	GameStateManager.autosave()


func _hide_panels() -> void:
	profile_panel.hide_overlay()
	calendar_panel.hide_overlay()
	settings_overlay.hide_overlay()
	shop_overlay.hide_overlay()


func _refresh_info_after_return() -> void:
	var receipt: CombatReceipt = GameStateManager.last_combat_receipt
	if receipt != null:
		var outcome: String = "Victory" if receipt.player_won else "Defeat"
		location_info_label.text = (
			"Returned from %s — %s (HP %d/%d)."
			% [receipt.encounter_id, outcome, receipt.player_hp_remaining, receipt.player_hp_max]
		)
		GameStateManager.last_combat_receipt = null
		return
	location_info_label.text = "Select a location on the mountain."


func _populate_hotspots() -> void:
	for child in hotspot_layer.get_children():
		child.queue_free()

	for location in HubLocationCatalog.get_demo_locations():
		if not location.is_unlocked:
			continue
		var hotspot: HubHotspotButton = HOTSPOT_BUTTON_SCENE.instantiate() as HubHotspotButton
		hotspot_layer.add_child(hotspot)
		hotspot.setup(location)
		hotspot.pressed.connect(_on_hotspot_pressed.bind(location))


func _on_hotspot_pressed(location: HubLocationData) -> void:
	location_info_label.text = "%s — %s" % [location.display_name, location.description]
	match location.content_type:
		GameEnums.HubContentType.DIALOGUE:
			## Activity resolution (§6.6) can collapse into a MasterChronicle event
			## instead of the location's usual dialogue trigger.
			var triggered_event := GameStateManager.commit_activity(location)
			if triggered_event != null and not triggered_event.dialogue_script_id.is_empty():
				GameStateManager.start_dialogue(triggered_event.dialogue_script_id)
			else:
				GameStateManager.start_dialogue(location.narrative_trigger_id)
		GameEnums.HubContentType.COMBAT:
			GameStateManager.start_combat(location.narrative_trigger_id)
		GameEnums.HubContentType.SHOP:
			_hide_panels()
			var shop_id := location.narrative_trigger_id
			if shop_id.is_empty():
				shop_id = "market_visit"
			shop_overlay.show_overlay(shop_id)
		GameEnums.HubContentType.SECLUSION:
			GameStateManager.commit_seclusion(location)
			GameStateManager.start_dialogue(location.narrative_trigger_id)
		_:
			push_warning("Unhandled hub content type for location '%s'." % location.id)


func _on_settings_button_pressed() -> void:
	_hide_panels()
	settings_overlay.show_overlay()


func _on_profile_button_pressed() -> void:
	_hide_panels()
	profile_panel.show_overlay()


func _on_calendar_button_pressed() -> void:
	_hide_panels()
	calendar_panel.show_overlay()


func _on_main_menu_button_pressed() -> void:
	GameStateManager.return_to_main_menu()
