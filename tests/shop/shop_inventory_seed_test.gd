extends SceneTree

## Headless regression seed for Phase C6 shop + inventory.
## Run: godot --headless -s res://tests/shop/shop_inventory_seed_test.gd


func _initialize() -> void:
	var failures: PackedStringArray = []
	failures.append_array(_test_catalog_stock())
	failures.append_array(_test_profile_inventory_helpers())
	failures.append_array(_test_save_migration_v3_to_v4())
	failures.append_array(_test_buy_and_use_flow())
	if failures.is_empty():
		print("shop_inventory_seed_test: PASS")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("shop_inventory_seed_test: FAIL (%d)" % failures.size())
		quit(1)


func _test_catalog_stock() -> PackedStringArray:
	var failures: PackedStringArray = []
	var stock := ShopCatalog.get_stock("market_visit")
	if stock.size() < 4:
		failures.append("market stock should include at least 4 demo items, got %d" % stock.size())
	var healing := ShopCatalog.get_item("healing_pill")
	if healing == null or healing.price != 15 or healing.heal_hp != 30:
		failures.append("healing_pill definition mismatch")
	var tonic := ShopCatalog.get_item("iron_body_tonic")
	if tonic == null or tonic.physique_delta != 1 or tonic.price != 40:
		failures.append("iron_body_tonic definition mismatch")
	return failures


func _test_profile_inventory_helpers() -> PackedStringArray:
	var failures: PackedStringArray = []
	var profile := PlayerProfile.create_default()
	if profile.spirit_stones != 50:
		failures.append("default spirit_stones should be 50, got %d" % profile.spirit_stones)
	profile.add_item("healing_pill", 2)
	if profile.get_item_count("healing_pill") != 2:
		failures.append("add_item failed to stack healing_pill")
	if not profile.remove_item("healing_pill", 1):
		failures.append("remove_item should succeed when owned")
	if profile.get_item_count("healing_pill") != 1:
		failures.append("remove_item should leave 1 healing_pill")
	if profile.remove_item("healing_pill", 5):
		failures.append("remove_item should fail when understocked")
	profile.remove_item("healing_pill", 1)
	if profile.inventory.has("healing_pill"):
		failures.append("inventory should erase empty item keys")
	return failures


func _test_save_migration_v3_to_v4() -> PackedStringArray:
	var failures: PackedStringArray = []
	var legacy := {
		"version": 3,
		"slot_index": 0,
		"saved_at_unix": 0,
		"display_name": "Disciple",
		"karma": 3,
		"player_profile": {
			"display_name": "Disciple",
			"might": 15,
			"karma": 3,
		},
		"progression_flags": {},
		"run_calendar": {
			"current_day": 4,
			"activity_log": [],
			"consumed_event_ids": [],
		},
	}
	var migrated := SaveService.migrate(legacy.duplicate(true))
	if int(migrated.get("version", 0)) != 4:
		failures.append("migrate should bump version to 4, got %s" % str(migrated.get("version")))
	var profile := SaveService.build_profile_from_slot(migrated)
	if profile.spirit_stones != 50:
		failures.append("v3→v4 should default spirit_stones to 50, got %d" % profile.spirit_stones)
	if not profile.inventory.is_empty():
		failures.append("v3→v4 should default inventory to empty")
	if profile.karma != 3:
		failures.append("migration must preserve karma")
	return failures


func _test_buy_and_use_flow() -> PackedStringArray:
	var failures: PackedStringArray = []
	## Pass an explicit profile so buy/use do not depend on Autoload globals at compile time.
	var profile := PlayerProfile.create_default()
	profile.current_health = 40
	profile.spirit_stones = 50

	if not ShopService.can_buy("healing_pill", profile):
		failures.append("should afford healing_pill with 50 stones")
	var buy_error: String = ShopService.buy("healing_pill", profile)
	if not buy_error.is_empty():
		failures.append("buy healing_pill failed: %s" % buy_error)
	if profile.spirit_stones != 35:
		failures.append("buy should spend 15 stones, remaining=%d" % profile.spirit_stones)
	if profile.get_item_count("healing_pill") != 1:
		failures.append("buy should add healing_pill to inventory")

	var use_error: String = ShopService.use_item("healing_pill", profile)
	if not use_error.is_empty():
		failures.append("use healing_pill failed: %s" % use_error)
	if profile.current_health != 70:
		failures.append("healing_pill should restore to 70 HP, got %d" % profile.current_health)
	if profile.get_item_count("healing_pill") != 0:
		failures.append("used healing_pill should leave inventory")

	profile.spirit_stones = 40
	buy_error = ShopService.buy("iron_body_tonic", profile)
	if not buy_error.is_empty():
		failures.append("buy iron_body_tonic failed: %s" % buy_error)
	var before_physique := profile.physique
	use_error = ShopService.use_item("iron_body_tonic", profile)
	if not use_error.is_empty():
		failures.append("use iron_body_tonic failed: %s" % use_error)
	if profile.physique != before_physique + 1:
		failures.append("iron_body_tonic should raise physique by 1")

	profile.spirit_stones = 10
	if ShopService.can_buy("healing_pill", profile):
		failures.append("should not afford healing_pill with 10 stones")
	buy_error = ShopService.buy("healing_pill", profile)
	if buy_error.is_empty():
		failures.append("underfunded buy should return an error")

	return failures
