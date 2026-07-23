class_name ShopService
extends RefCounted

## Buy / use mutations for shop + inventory. Views call this; never mutate stock rules inline.
## Resolves GameStateManager via the scene tree so headless -s seeds can compile without
## the Autoload global identifier.


static func can_afford(item_id: String, profile: PlayerProfile = null) -> bool:
	var item := ShopCatalog.get_item(item_id)
	var target := _resolve_profile(profile)
	if item == null or target == null:
		return false
	return target.spirit_stones >= item.price


static func can_buy(item_id: String, profile: PlayerProfile = null) -> bool:
	var item := ShopCatalog.get_item(item_id)
	var target := _resolve_profile(profile)
	if item == null or target == null:
		return false
	if target.spirit_stones < item.price:
		return false
	var owned := target.get_item_count(item_id)
	return owned < item.max_stack


static func buy(item_id: String, profile: PlayerProfile = null) -> String:
	## Returns empty string on success, otherwise a player-facing error.
	var target := _resolve_profile(profile)
	if target == null:
		return "No disciple profile loaded."
	var item := ShopCatalog.get_item(item_id)
	if item == null:
		return "That item is not sold here."
	if target.spirit_stones < item.price:
		return "Not enough spirit stones."
	if target.get_item_count(item_id) >= item.max_stack:
		return "You cannot carry more of that."

	target.spirit_stones -= item.price
	target.add_item(item_id, 1)
	_notify_profile_changed()
	_autosave()
	return ""


static func can_use(item_id: String, profile: PlayerProfile = null) -> bool:
	var item := ShopCatalog.get_item(item_id)
	var target := _resolve_profile(profile)
	if item == null or target == null:
		return false
	if not item.has_use_effect():
		return false
	return target.get_item_count(item_id) > 0


static func use_item(item_id: String, profile: PlayerProfile = null) -> String:
	## Returns empty string on success, otherwise a player-facing error.
	var target := _resolve_profile(profile)
	if target == null:
		return "No disciple profile loaded."
	var item := ShopCatalog.get_item(item_id)
	if item == null:
		return "Unknown item."
	if not item.has_use_effect():
		return "That item cannot be used."
	if not target.remove_item(item_id, 1):
		return "You do not have that item."

	if item.heal_hp != 0:
		target.current_health = clampi(
			target.current_health + item.heal_hp,
			0,
			target.max_health
		)
	if item.restore_qi != 0:
		target.current_qi = clampi(
			target.current_qi + item.restore_qi,
			0,
			target.qi_capacity
		)
	if item.might_delta != 0:
		target.might = maxi(1, target.might + item.might_delta)
	if item.physique_delta != 0:
		target.physique = maxi(1, target.physique + item.physique_delta)
	if item.spirit_delta != 0:
		target.spirit = maxi(1, target.spirit + item.spirit_delta)
	if item.warding_delta != 0:
		target.warding = maxi(1, target.warding + item.warding_delta)

	_notify_profile_changed()
	_autosave()
	return ""


static func _resolve_profile(profile: PlayerProfile) -> PlayerProfile:
	if profile != null:
		return profile
	var gsm := _game_state()
	if gsm == null:
		return null
	return gsm.get_player_profile()


static func _notify_profile_changed() -> void:
	var gsm := _game_state()
	if gsm != null:
		gsm.notify_player_profile_changed()


static func _autosave() -> void:
	var gsm := _game_state()
	if gsm != null:
		gsm.autosave()


static func _game_state() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameStateManager")
