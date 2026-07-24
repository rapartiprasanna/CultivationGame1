class_name CombatGridView
extends Control

## Renders the 8×8 arena and forwards tile clicks for Walk / Blink / Beam targeting.

signal tile_clicked(tile: Vector2i)

const TILE_SIZE := 48
const GAP := 2
const COLOR_TILE_A := Color(0.42, 0.38, 0.32, 1.0)
const COLOR_TILE_B := Color(0.28, 0.25, 0.22, 1.0)
const COLOR_GRID_BORDER := Color(0.65, 0.58, 0.45, 1.0)
const COLOR_GRID_BORDER_DIM := Color(0.65, 0.58, 0.45, 0.28)
const COLOR_TRAIL := Color(0.72, 0.38, 0.28, 1.0)
const COLOR_THREAT := Color(0.78, 0.22, 0.28, 1.0)
const COLOR_GHOST_BADGE := Color(0.65, 0.2, 0.18, 0.35)

var grid_size: Vector2i = Vector2i(8, 8)
var _tile_panels: Dictionary = {}
var _tile_buttons: Dictionary = {}
var _highlights: Dictionary = {}
var _provisional_path_tiles: Dictionary = {}
var _trail_tiles: Dictionary = {}
var _threat_tiles: Dictionary = {}
var _unit_markers: Dictionary = {}
var _ghost_markers: Dictionary = {}
## Dim outer border during resolution playback so motion reads over the planning grid.
var _resolution_phase: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(
		grid_size.x * (TILE_SIZE + GAP) - GAP + 4,
		grid_size.y * (TILE_SIZE + GAP) - GAP + 4
	)
	_build_tiles()
	queue_redraw()


func _draw() -> void:
	var board_size := Vector2(
		grid_size.x * (TILE_SIZE + GAP) - GAP,
		grid_size.y * (TILE_SIZE + GAP) - GAP
	)
	var border := COLOR_GRID_BORDER_DIM if _resolution_phase else COLOR_GRID_BORDER
	draw_rect(Rect2(Vector2(-2, -2), board_size + Vector2(4, 4)), border, false, 2.0)


func set_resolution_phase(active: bool) -> void:
	if _resolution_phase == active:
		return
	_resolution_phase = active
	queue_redraw()


func _build_tiles() -> void:
	for child in get_children():
		child.queue_free()
	_tile_panels.clear()
	_tile_buttons.clear()
	_unit_markers.clear()
	_ghost_markers.clear()

	for y in grid_size.y:
		for x in grid_size.x:
			var tile := Vector2i(x, y)
			var panel := Panel.new()
			panel.position = Vector2(x * (TILE_SIZE + GAP), y * (TILE_SIZE + GAP))
			panel.size = Vector2(TILE_SIZE, TILE_SIZE)
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(panel)
			_tile_panels[tile] = panel

			var button := Button.new()
			button.focus_mode = Control.FOCUS_NONE
			button.flat = true
			button.position = panel.position
			button.size = panel.size
			button.tooltip_text = "(%d, %d)" % [x, y]
			button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			button.pressed.connect(_on_tile_pressed.bind(tile))
			# Transparent click layer; Panel underneath provides the visible tile.
			button.modulate = Color(1, 1, 1, 0)
			add_child(button)
			_tile_buttons[tile] = button

			_paint_tile(tile, _base_color_for(tile))


func clear_highlights() -> void:
	_highlights.clear()
	_refresh_tile_colors()


func set_highlight(tile: Vector2i, color: Color) -> void:
	_highlights[tile] = color
	_refresh_tile_colors()


func set_highlights(tiles: Dictionary) -> void:
	_highlights = tiles.duplicate()
	_refresh_tile_colors()


func set_provisional_path(tiles: Array[Vector2i]) -> void:
	_provisional_path_tiles.clear()
	for tile in tiles:
		_provisional_path_tiles[tile] = true
	_refresh_tile_colors()


func set_movement_trails(tiles: Array[Vector2i]) -> void:
	_trail_tiles.clear()
	for tile in tiles:
		_trail_tiles[tile] = true
	_refresh_tile_colors()


func set_threat_tiles(tiles: Array[Vector2i]) -> void:
	_threat_tiles.clear()
	for tile in tiles:
		_threat_tiles[tile] = true
	_refresh_tile_colors()


func clear_planning_overlays() -> void:
	_trail_tiles.clear()
	_threat_tiles.clear()
	_clear_ghost_markers()
	_refresh_tile_colors()


## Ghosts show where enemies began the previous resolution (faded marker).
## `ghosts` entries: { "combatant_id": String, "tile": Vector2i, "label": String }
func refresh_enemy_ghosts(ghosts: Array[Dictionary]) -> void:
	_clear_ghost_markers()
	for ghost in ghosts:
		var combatant_id := str(ghost.get("combatant_id", ""))
		var tile: Vector2i = ghost.get("tile", Vector2i(-1, -1)) as Vector2i
		var label := str(ghost.get("label", "E"))
		if combatant_id.is_empty() or not _tile_panels.has(tile):
			continue

		var marker_root := Control.new()
		marker_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker_root.size = Vector2(TILE_SIZE, TILE_SIZE)
		marker_root.position = _tile_to_pixel(tile)
		marker_root.modulate = Color(1.0, 1.0, 1.0, 0.55)
		marker_root.z_index = 1

		var badge := ColorRect.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2(10, 10)
		badge.size = Vector2(TILE_SIZE - 20, TILE_SIZE - 20)
		badge.color = COLOR_GHOST_BADGE
		marker_root.add_child(badge)

		var marker := Label.new()
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.position = Vector2.ZERO
		marker.size = Vector2(TILE_SIZE, TILE_SIZE)
		marker.text = label
		marker.add_theme_color_override("font_color", Color(1.0, 0.85, 0.8, 0.85))
		marker.add_theme_font_size_override("font_size", 14)
		marker_root.add_child(marker)

		add_child(marker_root)
		_ghost_markers[combatant_id] = marker_root


func refresh_units(combatants: Array[CombatantState]) -> void:
	for marker in _unit_markers.values():
		if is_instance_valid(marker):
			marker.queue_free()
	_unit_markers.clear()

	for combatant in combatants:
		if not combatant.is_alive():
			continue

		var marker_root := Control.new()
		marker_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker_root.size = Vector2(TILE_SIZE, TILE_SIZE)
		marker_root.position = _tile_to_pixel(combatant.grid_position)

		var badge := ColorRect.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.position = Vector2(8, 8)
		badge.size = Vector2(TILE_SIZE - 16, TILE_SIZE - 16)
		if combatant.is_player:
			badge.color = Color(0.15, 0.4, 0.65, 0.95)
		else:
			badge.color = Color(0.65, 0.2, 0.18, 0.95)
		marker_root.add_child(badge)

		var marker := Label.new()
		marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		marker.position = Vector2.ZERO
		marker.size = Vector2(TILE_SIZE, TILE_SIZE)
		marker.text = "P" if combatant.is_player else _enemy_marker_label(combatant)
		marker.add_theme_color_override("font_color", Color.WHITE)
		marker.add_theme_font_size_override("font_size", 18 if combatant.is_player else 16)
		marker_root.add_child(marker)

		add_child(marker_root)
		_unit_markers[combatant.combatant_id] = marker_root
		## Keep living markers above ghosts / trail tints.
		marker_root.z_index = 2


## Snap a living marker to a tile without rebuilding (used by C5 playback).
func set_unit_tile(combatant_id: String, tile: Vector2i) -> void:
	var marker: Control = _unit_markers.get(combatant_id) as Control
	if marker == null or not is_instance_valid(marker):
		return
	marker.position = _tile_to_pixel(tile)


## Place a living marker at float tile-space coords (Direction 2 continuous playback).
## Uses the same stride math as `_tile_to_pixel` so integer tiles match `set_unit_tile`.
func set_unit_world_position(combatant_id: String, tile_position: Vector2) -> void:
	var marker: Control = _unit_markers.get(combatant_id) as Control
	if marker == null or not is_instance_valid(marker):
		return
	marker.position = _tile_float_to_pixel(tile_position)


func tween_unit_to_tile(combatant_id: String, tile: Vector2i, duration: float) -> Signal:
	var marker: Control = _unit_markers.get(combatant_id) as Control
	if marker == null or not is_instance_valid(marker):
		return get_tree().create_timer(0.0).timeout
	var tween := create_tween()
	tween.set_ease(Tween.EASE_OUT)
	tween.set_trans(Tween.TRANS_QUAD)
	tween.tween_property(marker, "position", _tile_to_pixel(tile), duration)
	return tween.finished


func tween_unit_along_path(
	combatant_id: String,
	path: Array[Vector2i],
	seconds_per_tile: float,
	step_callbacks: Array[Callable] = [],
	start_delay_seconds: float = 0.0
) -> Signal:
	var marker: Control = _unit_markers.get(combatant_id) as Control
	if marker == null or not is_instance_valid(marker) or path.is_empty():
		return get_tree().create_timer(0.0).timeout
	var tween := create_tween()
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.set_trans(Tween.TRANS_LINEAR)
	if start_delay_seconds > 0.0:
		tween.tween_interval(start_delay_seconds)
	for index in path.size():
		if index < step_callbacks.size() and step_callbacks[index].is_valid():
			tween.tween_callback(step_callbacks[index])
		tween.tween_property(
			marker,
			"position",
			_tile_to_pixel(path[index]),
			seconds_per_tile
		)
	return tween.finished


func flash_tile(tile: Vector2i, color: Color, duration: float) -> Signal:
	if not _tile_panels.has(tile):
		return get_tree().create_timer(0.0).timeout
	_highlights[tile] = color
	_paint_tile(tile, color)
	var timer := get_tree().create_timer(duration)
	timer.timeout.connect(func() -> void:
		if _highlights.get(tile) == color:
			_highlights.erase(tile)
		_refresh_tile_colors()
	, CONNECT_ONE_SHOT)
	return timer.timeout


func flash_unit(combatant_id: String, color: Color, duration: float) -> Signal:
	var marker: Control = _unit_markers.get(combatant_id) as Control
	if marker == null or not is_instance_valid(marker):
		return get_tree().create_timer(0.0).timeout
	var original := marker.modulate
	marker.modulate = color
	var timer := get_tree().create_timer(duration)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(marker):
			marker.modulate = original
	, CONNECT_ONE_SHOT)
	return timer.timeout


func _tile_to_pixel(tile: Vector2i) -> Vector2:
	return _tile_float_to_pixel(Vector2(tile))


func _tile_float_to_pixel(tile: Vector2) -> Vector2:
	return Vector2(tile.x * (TILE_SIZE + GAP), tile.y * (TILE_SIZE + GAP))


func _enemy_marker_label(combatant: CombatantState) -> String:
	## enemy_1 → E1, enemy_2 → E2, fallback E
	var digits := ""
	for character in combatant.combatant_id:
		if character >= "0" and character <= "9":
			digits += character
	if digits.is_empty():
		return "E"
	return "E" + digits


func _refresh_tile_colors() -> void:
	for tile in _tile_panels.keys():
		var color := _base_color_for(tile)
		if _threat_tiles.has(tile):
			color = color.lerp(COLOR_THREAT, 0.28)
		if _trail_tiles.has(tile):
			color = color.lerp(COLOR_TRAIL, 0.32)
		if _highlights.has(tile):
			color = _highlights[tile]
		elif _provisional_path_tiles.has(tile):
			color = color.lerp(Color(0.2, 0.55, 0.68, 1.0), 0.35)
		_paint_tile(tile, color)


func _base_color_for(tile: Vector2i) -> Color:
	if (tile.x + tile.y) % 2 == 1:
		return COLOR_TILE_B
	return COLOR_TILE_A


func _clear_ghost_markers() -> void:
	for marker in _ghost_markers.values():
		if is_instance_valid(marker):
			marker.queue_free()
	_ghost_markers.clear()


func _paint_tile(tile: Vector2i, color: Color) -> void:
	var panel: Panel = _tile_panels.get(tile) as Panel
	if panel == null:
		return
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(4)
	style.border_color = Color(0.08, 0.07, 0.06, 1.0)
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)


func _on_tile_pressed(tile: Vector2i) -> void:
	tile_clicked.emit(tile)
