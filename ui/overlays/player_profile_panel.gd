extends PanelContainer

@onready var name_value: Label = %NameValue
@onready var health_value: Label = %HealthValue
@onready var qi_value: Label = %QiValue
@onready var swiftness_value: Label = %SwiftnessValue
@onready var might_value: Label = %MightValue
@onready var physique_value: Label = %PhysiqueValue
@onready var karma_value: Label = %KarmaValue
@onready var spirit_stones_value: Label = %SpiritStonesValue
@onready var inventory_list: VBoxContainer = %InventoryList
@onready var inventory_status_label: Label = %InventoryStatusLabel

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
	spirit_stones_value.text = str(profile.spirit_stones)
	_refresh_inventory(profile)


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


func _refresh_inventory(profile: PlayerProfile) -> void:
	for child in inventory_list.get_children():
		child.queue_free()

	var ids := profile.list_inventory_ids()
	if ids.is_empty():
		inventory_status_label.text = "Inventory is empty. Visit Market Path to buy goods."
		return

	inventory_status_label.text = "Use consumables and tonics below."
	for item_id in ids:
		var item := ShopCatalog.get_item(item_id)
		var count := profile.get_item_count(item_id)
		var display_name := item.display_name if item != null else item_id

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.text = "%s ×%d" % [display_name, count]
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(info)

		if item != null and item.has_use_effect():
			var use_button := Button.new()
			use_button.text = "Use"
			use_button.custom_minimum_size = Vector2(64, 0)
			use_button.disabled = not ShopService.can_use(item_id, profile)
			use_button.pressed.connect(_on_use_pressed.bind(item_id))
			row.add_child(use_button)

		inventory_list.add_child(row)


func _on_use_pressed(item_id: String) -> void:
	var error := ShopService.use_item(item_id)
	if error.is_empty():
		var item := ShopCatalog.get_item(item_id)
		var label := item.display_name if item != null else item_id
		inventory_status_label.text = "Used %s." % label
	else:
		inventory_status_label.text = error
