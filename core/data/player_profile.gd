class_name PlayerProfile
extends Resource

@export var display_name: String = "Disciple"
## Given name set during the intro; used for [playerName] substitution.
@export var player_name: String = ""

# --- Core Resource Pools ---
@export var max_health: int = 100
@export var current_health: int = 100
@export var qi_capacity: int = 50
@export var current_qi: int = 50

# --- Initiative / Speed ---
@export var swiftness: int = 10

# --- Tier 1: Physical Attributes ---
@export var might: int = 15
@export var physique: int = 12

# --- Tier 2: Qi / Spiritual Attributes ---
@export var spirit: int = 20
@export var warding: int = 10

# --- Tier 3: Soul / Mind Attributes ---
@export var soul_force: int = 5
@export var willpower: int = 8

# --- Narrative (non-combat formula) ---
@export var karma: int = 0
## Stub affection metric for the junior disciple (relationship system is Phase D).
@export var escort_disciple_affection: int = 0

# --- Economy / inventory (Phase C6) ---
## Soft currency spent at Market Path / shop overlays.
@export var spirit_stones: int = 50
## item_id -> owned count. Definitions live in ShopCatalog / ItemData.
@export var inventory: Dictionary = {}


func get_item_count(item_id: String) -> int:
	if item_id.is_empty() or not inventory.has(item_id):
		return 0
	return maxi(0, int(inventory[item_id]))


func add_item(item_id: String, amount: int = 1) -> void:
	if item_id.is_empty() or amount <= 0:
		return
	inventory[item_id] = get_item_count(item_id) + amount


func remove_item(item_id: String, amount: int = 1) -> bool:
	if item_id.is_empty() or amount <= 0:
		return false
	var owned := get_item_count(item_id)
	if owned < amount:
		return false
	var remaining := owned - amount
	if remaining <= 0:
		inventory.erase(item_id)
	else:
		inventory[item_id] = remaining
	return true


func list_inventory_ids() -> Array[String]:
	var ids: Array[String] = []
	for key in inventory.keys():
		var item_id := str(key)
		if get_item_count(item_id) > 0:
			ids.append(item_id)
	ids.sort()
	return ids


static func create_default() -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.display_name = "Disciple"
	profile.player_name = ""
	profile.max_health = 100
	profile.current_health = 100
	profile.qi_capacity = 50
	profile.current_qi = 50
	profile.swiftness = 10
	profile.might = 15
	profile.physique = 12
	profile.spirit = 20
	profile.warding = 10
	profile.soul_force = 5
	profile.willpower = 8
	profile.karma = 0
	profile.escort_disciple_affection = 0
	profile.spirit_stones = 50
	profile.inventory = {}
	return profile
