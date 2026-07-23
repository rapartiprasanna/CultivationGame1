extends PanelContainer

signal closed

@onready var title_label: Label = %TitleLabel
@onready var currency_label: Label = %CurrencyLabel
@onready var status_label: Label = %StatusLabel
@onready var stock_list: VBoxContainer = %StockList

var _shop_id: String = "market_visit"
var _stock_buttons: Array[Button] = []


func _ready() -> void:
	visible = false
	GameStateManager.player_profile_changed.connect(_on_player_profile_changed)


func show_overlay(shop_id: String = "market_visit") -> void:
	_shop_id = shop_id if not shop_id.is_empty() else "market_visit"
	title_label.text = "Traveling Merchant" if _shop_id == "market_visit" else "Shop"
	_refresh()
	visible = true


func hide_overlay() -> void:
	visible = false
	closed.emit()


func _on_close_button_pressed() -> void:
	hide_overlay()


func _on_player_profile_changed(_profile: PlayerProfile) -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	var profile: PlayerProfile = GameStateManager.get_player_profile()
	var stones := profile.spirit_stones if profile != null else 0
	currency_label.text = "Spirit Stones: %d" % stones

	if not GameStateManager.is_run_active():
		status_label.text = "Open a save file to purchase goods."
	else:
		status_label.text = "Tap Buy to add an item to your inventory. Use items from Profile."

	for child in stock_list.get_children():
		child.queue_free()
	_stock_buttons.clear()

	for item in ShopCatalog.get_stock(_shop_id):
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_label := Label.new()
		name_label.text = "%s — %d stones" % [item.display_name, item.price]
		var desc_label := Label.new()
		desc_label.text = item.description
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(name_label)
		info.add_child(desc_label)
		row.add_child(info)

		var buy_button := Button.new()
		buy_button.text = "Buy"
		buy_button.custom_minimum_size = Vector2(72, 0)
		var can_purchase := (
			GameStateManager.is_run_active() and ShopService.can_buy(item.id, profile)
		)
		buy_button.disabled = not can_purchase
		buy_button.pressed.connect(_on_buy_pressed.bind(item.id))
		row.add_child(buy_button)
		_stock_buttons.append(buy_button)

		stock_list.add_child(row)


func _on_buy_pressed(item_id: String) -> void:
	if not GameStateManager.is_run_active():
		status_label.text = "Open a save file to purchase goods."
		return
	var error := ShopService.buy(item_id)
	if error.is_empty():
		var item := ShopCatalog.get_item(item_id)
		var label := item.display_name if item != null else item_id
		status_label.text = "Purchased %s." % label
	else:
		status_label.text = error
	_refresh()
