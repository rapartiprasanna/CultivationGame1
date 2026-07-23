class_name CombatReceipt
extends RefCounted

## Structured result returned from combat to GameStateManager.
## Like a Java value object / DTO handed back across a module boundary.

var encounter_id: String = ""
var player_won: bool = false
var player_hp_remaining: int = 0
var player_hp_max: int = 0
var karma_reward: int = 0
var spirit_stones_reward: int = 0


static func create(
	encounter_id: String,
	player_won: bool,
	player_hp_remaining: int,
	player_hp_max: int,
	karma_reward: int = 0,
	spirit_stones_reward: int = 0
) -> CombatReceipt:
	var receipt := CombatReceipt.new()
	receipt.encounter_id = encounter_id
	receipt.player_won = player_won
	receipt.player_hp_remaining = player_hp_remaining
	receipt.player_hp_max = player_hp_max
	receipt.karma_reward = karma_reward
	receipt.spirit_stones_reward = spirit_stones_reward
	return receipt