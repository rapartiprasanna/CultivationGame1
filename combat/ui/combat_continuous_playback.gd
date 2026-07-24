class_name CombatContinuousPlayback
extends Node

## Direction 2 §4.9 continuous playback: interpolating sampler over sim keyframes.
## Production path via CombatTurnManager.continuous_resolution_playback_requested.
##
## Pause / resume / step_boundary map to sim tick indices (C3 interlude-compatible).
## Wall-clock scrub rate = sim `time_seconds` / `playback_speed`.
## Blink/teleport: hold pre-blink position during the segment, snap on event.

signal sample_applied(sample: CombatContinuousSimEngine.Sample)
signal event_fired(event: CombatContinuousSimEngine.CombatEvent)
signal step_boundary
signal playback_finished
signal log_line_requested(message: String)

const CombatVfxLayerScript = preload("res://combat/vfx/combat_vfx_layer.gd")

const COLOR_BLOCK_FLASH := Color(0.35, 0.55, 0.95, 0.9)
const COLOR_INTERRUPT_FLASH := Color(0.95, 0.75, 0.2, 0.95)
const COLOR_INTERRUPT_UNIT := Color(1.0, 0.85, 0.35, 1.0)
const COLOR_BLINK_FLASH := Color(0.7, 0.9, 1.0, 1.0)
const FLASH_SECONDS := 0.12

var grid_view: CombatGridView
var vfx_layer: CombatVfxLayerScript
## 1.0 = wall clock matches sim `time_seconds` (default 3 s turn).
var playback_speed: float = 1.0

var _playing: bool = false
var _paused: bool = false
var _cancel_requested: bool = false
## Last sample tick whose positions + events were fully applied.
var _current_tick: int = -1


func setup(view: CombatGridView, effects: CombatVfxLayerScript = null) -> void:
	grid_view = view
	vfx_layer = effects


func is_playing() -> bool:
	return _playing


func get_current_tick() -> int:
	return _current_tick


func pause() -> void:
	_paused = true


func resume() -> void:
	_paused = false


func cancel() -> void:
	_cancel_requested = true
	_paused = false


## Replay continuous-sim samples + discrete combat_events.
## `start_positions` optional override (combatant_id → Vector2 tile units);
## defaults to `samples[0].positions` when empty.
func play(
	samples: Array,
	combat_events: Array = [],
	start_positions: Dictionary = {}
) -> void:
	if _playing:
		return
	_playing = true
	_cancel_requested = false
	_paused = false
	_current_tick = -1

	if samples.is_empty():
		_finish_playback()
		return

	if grid_view != null:
		grid_view.set_resolution_phase(true)

	var initial: Dictionary = start_positions
	if initial.is_empty():
		initial = (samples[0] as CombatContinuousSimEngine.Sample).positions
	_apply_positions(initial)

	## Tick 0 boundary: sample positions first, then any tick-0 events.
	_commit_tick_boundary(samples, combat_events, 0)
	if _cancel_requested:
		_finish_playback()
		return

	for sample_index in range(1, samples.size()):
		await _wait_while_paused()
		if _cancel_requested:
			break

		var from_sample: CombatContinuousSimEngine.Sample = samples[sample_index - 1]
		var to_sample: CombatContinuousSimEngine.Sample = samples[sample_index]
		var sim_delta := to_sample.time_seconds - from_sample.time_seconds
		var wall_duration := sim_delta / maxf(playback_speed, 0.0001)
		await _interpolate_segment(from_sample, to_sample, wall_duration, combat_events)
		if _cancel_requested:
			break

		_commit_tick_boundary(samples, combat_events, to_sample.tick_index)

	_finish_playback()


## --- Pure helpers (headless-testable) -----------------------------------------


## Lerp every shared combatant key between two position dictionaries.
## `hold_ids` keeps those combatants at `a` (blink/teleport until snap).
static func lerp_position_dicts(
	a: Dictionary,
	b: Dictionary,
	alpha: float,
	hold_ids: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	var t := clampf(alpha, 0.0, 1.0)
	var keys: Dictionary = {}
	for key in a.keys():
		keys[key] = true
	for key in b.keys():
		keys[key] = true
	for key in keys.keys():
		if hold_ids.has(key):
			out[key] = a.get(key, b.get(key, Vector2.ZERO)) as Vector2
			continue
		var from_pos: Vector2 = a.get(key, b.get(key, Vector2.ZERO)) as Vector2
		var to_pos: Vector2 = b.get(key, a.get(key, Vector2.ZERO)) as Vector2
		out[key] = from_pos.lerp(to_pos, t)
	return out


## combatant_id → true for fighters that blink/teleport on this tick.
static func blink_hold_ids_at_tick(combat_events: Array, tick_index: int) -> Dictionary:
	var holds: Dictionary = {}
	for event_variant in combat_events:
		var event: CombatContinuousSimEngine.CombatEvent = event_variant
		if event == null:
			continue
		if event.tick_index != tick_index:
			continue
		if event.kind != "blink" and event.kind != "teleport":
			continue
		if not event.attacker_id.is_empty():
			holds[event.attacker_id] = true
	return holds


## Interpolate unit positions at a sim-time within the sample stream.
static func interpolate_positions_at_time(samples: Array, sim_time: float) -> Dictionary:
	if samples.is_empty():
		return {}
	var first: CombatContinuousSimEngine.Sample = samples[0]
	if sim_time <= first.time_seconds:
		return first.positions.duplicate()
	var last: CombatContinuousSimEngine.Sample = samples[samples.size() - 1]
	if sim_time >= last.time_seconds:
		return last.positions.duplicate()

	for index in range(1, samples.size()):
		var a: CombatContinuousSimEngine.Sample = samples[index - 1]
		var b: CombatContinuousSimEngine.Sample = samples[index]
		if sim_time <= b.time_seconds or index == samples.size() - 1:
			var span := b.time_seconds - a.time_seconds
			var alpha := 0.0 if span <= 0.0000001 else (sim_time - a.time_seconds) / span
			return lerp_position_dicts(a.positions, b.positions, alpha)
	return last.positions.duplicate()


## Events whose tick_index matches, in engine append order.
static func events_for_tick(combat_events: Array, tick_index: int) -> Array:
	var matched: Array = []
	for event in combat_events:
		if event != null and event.tick_index == tick_index:
			matched.append(event)
	return matched


## Ordered actions at a tick boundary: sample positions, then discrete events.
## Used by tests to assert event-after-sample ordering without a scene tree.
static func tick_boundary_actions(
	samples: Array,
	combat_events: Array,
	tick_index: int
) -> Array:
	var actions: Array = []
	var sample := _find_sample(samples, tick_index)
	if sample != null:
		actions.append({"type": "sample", "tick_index": tick_index, "sample": sample})
	for event in events_for_tick(combat_events, tick_index):
		actions.append({"type": "event", "tick_index": tick_index, "event": event})
	return actions


static func _find_sample(samples: Array, tick_index: int) -> CombatContinuousSimEngine.Sample:
	for sample in samples:
		if sample != null and sample.tick_index == tick_index:
			return sample
	return null


## --- Internals ---------------------------------------------------------------


func _finish_playback() -> void:
	if grid_view != null:
		grid_view.set_resolution_phase(false)
	_playing = false
	playback_finished.emit()


func _wait_while_paused() -> void:
	while _paused and not _cancel_requested:
		await get_tree().process_frame


func _interpolate_segment(
	from_sample: CombatContinuousSimEngine.Sample,
	to_sample: CombatContinuousSimEngine.Sample,
	wall_duration: float,
	combat_events: Array = []
) -> void:
	var hold_ids := blink_hold_ids_at_tick(combat_events, to_sample.tick_index)
	## End-of-segment positions: hold blinkers at origin until the blink event snaps.
	var end_positions := lerp_position_dicts(
		from_sample.positions,
		to_sample.positions,
		1.0,
		hold_ids
	)

	if wall_duration <= 0.000001:
		_apply_positions(end_positions)
		return

	var elapsed := 0.0
	while elapsed < wall_duration:
		await _wait_while_paused()
		if _cancel_requested:
			return
		var frame_dt := get_process_delta_time()
		elapsed += frame_dt
		var alpha := clampf(elapsed / wall_duration, 0.0, 1.0)
		_apply_positions(
			lerp_position_dicts(
				from_sample.positions,
				to_sample.positions,
				alpha,
				hold_ids
			)
		)
		await get_tree().process_frame

	_apply_positions(end_positions)


func _commit_tick_boundary(samples: Array, combat_events: Array, tick_index: int) -> void:
	var actions := tick_boundary_actions(samples, combat_events, tick_index)
	for action in actions:
		if action["type"] == "sample":
			var sample: CombatContinuousSimEngine.Sample = action["sample"]
			## Don't snap blinkers yet — event handler applies to_position.
			var hold_ids := blink_hold_ids_at_tick(combat_events, tick_index)
			if hold_ids.is_empty():
				_apply_positions(sample.positions)
			else:
				var held := sample.positions.duplicate()
				var prev := _find_sample(samples, tick_index - 1)
				if prev != null:
					for combatant_id in hold_ids.keys():
						if prev.positions.has(combatant_id):
							held[combatant_id] = prev.positions[combatant_id]
				_apply_positions(held)
			sample_applied.emit(sample)
		elif action["type"] == "event":
			var event: CombatContinuousSimEngine.CombatEvent = action["event"]
			_handle_event(event, samples)
			event_fired.emit(event)
	_current_tick = tick_index
	step_boundary.emit()


func _apply_positions(positions: Dictionary) -> void:
	if grid_view == null:
		return
	for combatant_id in positions.keys():
		grid_view.set_unit_world_position(str(combatant_id), positions[combatant_id] as Vector2)


func _handle_event(event: CombatContinuousSimEngine.CombatEvent, samples: Array) -> void:
	if event == null:
		return

	match event.kind:
		"hit", "beam_hit":
			_play_hit_vfx(event, samples)
		"miss", "beam_empty":
			_play_miss_vfx(event, samples)
		"block_start":
			_flash_block(event, samples)
		"interrupt":
			_flash_interrupt(event, samples)
		"blink", "teleport":
			_play_blink(event)
		_:
			pass


func _play_blink(event: CombatContinuousSimEngine.CombatEvent) -> void:
	if event.attacker_id.is_empty():
		return
	if grid_view != null:
		grid_view.flash_unit(event.attacker_id, COLOR_BLINK_FLASH, FLASH_SECONDS * 0.5)
		grid_view.set_unit_world_position(event.attacker_id, event.to_position)
	log_line_requested.emit("%s blinks." % event.attacker_id)


func _position_at_tick(samples: Array, tick_index: int, combatant_id: String) -> Vector2:
	var sample := _find_sample(samples, tick_index)
	if sample == null or not sample.positions.has(combatant_id):
		return Vector2.ZERO
	return sample.positions[combatant_id] as Vector2


func _tile_at_tick(samples: Array, tick_index: int, combatant_id: String) -> Vector2i:
	var pos := _position_at_tick(samples, tick_index, combatant_id)
	return Vector2i(roundi(pos.x), roundi(pos.y))


func _play_hit_vfx(event: CombatContinuousSimEngine.CombatEvent, samples: Array) -> void:
	var target_id := event.defender_id
	if target_id.is_empty():
		target_id = event.attacker_id
	var tile := _tile_at_tick(samples, event.tick_index, target_id)
	var step := CombatPlaybackStep.make_hit_impact(
		target_id,
		tile,
		event.damage,
		CombatEnums.DamageStatChannel.PHYSICAL,
		null,
		"",
		-1.0
	)
	if vfx_layer != null:
		vfx_layer.play_hit_impact(step)
	if event.interrupted and grid_view != null and not target_id.is_empty():
		grid_view.flash_unit(target_id, COLOR_INTERRUPT_UNIT, FLASH_SECONDS)


func _play_miss_vfx(event: CombatContinuousSimEngine.CombatEvent, samples: Array) -> void:
	var attacker_id := event.attacker_id
	var from_tile := _tile_at_tick(samples, event.tick_index, attacker_id)
	var target_tile := from_tile
	if not event.defender_id.is_empty():
		target_tile = _tile_at_tick(samples, event.tick_index, event.defender_id)
	var step := CombatPlaybackStep.make_miss_whiff(
		attacker_id,
		from_tile,
		target_tile,
		null,
		"",
		-1.0
	)
	if vfx_layer != null:
		vfx_layer.play_miss_whiff(step)


func _flash_block(event: CombatContinuousSimEngine.CombatEvent, samples: Array) -> void:
	if grid_view == null:
		return
	var unit_id := event.defender_id if not event.defender_id.is_empty() else event.attacker_id
	var tile := _tile_at_tick(samples, event.tick_index, unit_id)
	if tile.x >= 0:
		grid_view.flash_tile(tile, COLOR_BLOCK_FLASH, FLASH_SECONDS)
	if not unit_id.is_empty():
		grid_view.flash_unit(unit_id, COLOR_BLOCK_FLASH, FLASH_SECONDS)


func _flash_interrupt(event: CombatContinuousSimEngine.CombatEvent, samples: Array) -> void:
	if grid_view == null:
		return
	var unit_id := event.defender_id if not event.defender_id.is_empty() else event.attacker_id
	var tile := _tile_at_tick(samples, event.tick_index, unit_id)
	if tile.x >= 0:
		grid_view.flash_tile(tile, COLOR_INTERRUPT_FLASH, FLASH_SECONDS)
	if not unit_id.is_empty():
		grid_view.flash_unit(unit_id, COLOR_INTERRUPT_UNIT, FLASH_SECONDS)
