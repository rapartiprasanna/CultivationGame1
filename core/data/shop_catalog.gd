class_name ShopCatalog
extends RefCounted

## Demo shop stock keyed by shop id (hub Market Path / main-menu stub).


static func get_item(item_id: String) -> ItemData:
	for item in get_all_items():
		if item.id == item_id:
			return item
	return null


static func get_stock(shop_id: String = "market_visit") -> Array[ItemData]:
	## Demo uses one shared traveling-merchant list for all shop keys.
	match shop_id:
		"market_visit", "main_menu", "":
			return get_demo_market_stock()
		_:
			return get_demo_market_stock()


static func get_all_items() -> Array[ItemData]:
	return get_demo_market_stock()


static func get_demo_market_stock() -> Array[ItemData]:
	return [
		_healing_pill(),
		_qi_pill(),
		_iron_body_tonic(),
		_spirit_ink(),
	]


static func _healing_pill() -> ItemData:
	var item := ItemData.new()
	item.id = "healing_pill"
	item.display_name = "Healing Pill"
	item.description = "A bitter red pill. Restores 30 HP when used."
	item.price = 15
	item.heal_hp = 30
	return item


static func _qi_pill() -> ItemData:
	var item := ItemData.new()
	item.id = "qi_pill"
	item.display_name = "Qi Pill"
	item.description = "Condensed spiritual medicine. Restores 20 qi when used."
	item.price = 12
	item.restore_qi = 20
	return item


static func _iron_body_tonic() -> ItemData:
	var item := ItemData.new()
	item.id = "iron_body_tonic"
	item.display_name = "Iron Body Tonic"
	item.description = "Tempers the flesh. Permanently +1 Physique when used."
	item.price = 40
	item.max_stack = 5
	item.physique_delta = 1
	return item


static func _spirit_ink() -> ItemData:
	var item := ItemData.new()
	item.id = "spirit_ink"
	item.display_name = "Spirit Ink"
	item.description = "Talisman ink for quiet study. Permanently +1 Spirit when used."
	item.price = 25
	item.max_stack = 5
	item.spirit_delta = 1
	return item
