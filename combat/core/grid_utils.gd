class_name GridUtils
extends RefCounted

const CARDINAL_DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
]

const ALL_DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i(-1, -1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(1, 1),
]


static func manhattan_distance(from: Vector2i, to: Vector2i) -> int:
	return absi(from.x - to.x) + absi(from.y - to.y)


static func chebyshev_distance(from: Vector2i, to: Vector2i) -> int:
	return maxi(absi(from.x - to.x), absi(from.y - to.y))


static func is_within_bounds(position: Vector2i, grid_size: Vector2i) -> bool:
	return position.x >= 0 and position.y >= 0 and position.x < grid_size.x and position.y < grid_size.y


static func is_melee_adjacent(from: Vector2i, to: Vector2i) -> bool:
	return chebyshev_distance(from, to) <= 1 and from != to


static func is_within_chebyshev_range(from: Vector2i, to: Vector2i, range_tiles: int) -> bool:
	return chebyshev_distance(from, to) <= range_tiles


static func get_manhattan_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	## Chebyshev / 8-way provisional path (name kept for call-site stability).
	## Prefers true diagonal steps when both axes still have remaining delta.
	var path: Array[Vector2i] = []
	var cursor := from

	while cursor != to:
		var delta := to - cursor
		var step_x := 0 if delta.x == 0 else signi(delta.x)
		var step_y := 0 if delta.y == 0 else signi(delta.y)
		if step_x == 0 and step_y == 0:
			break
		cursor += Vector2i(step_x, step_y)
		path.append(cursor)

	return path


static func get_shortest_path_avoiding(
	from: Vector2i,
	to: Vector2i,
	grid_size: Vector2i,
	blocked_tiles: Dictionary,
	allow_occupied_goal: bool = false
) -> Array[Vector2i]:
	var goals: Dictionary = {to: true}
	return get_shortest_path_to_any(
		from,
		goals,
		grid_size,
		blocked_tiles,
		allow_occupied_goal
	)


static func get_shortest_path_to_any(
	from: Vector2i,
	goal_tiles: Dictionary,
	grid_size: Vector2i,
	blocked_tiles: Dictionary,
	allow_occupied_goal: bool = false
) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if goal_tiles.has(from):
		return empty

	var frontier: Array[Vector2i] = [from]
	var frontier_cursor := 0
	var visited: Dictionary = {from: true}
	var parents: Dictionary = {}

	while frontier_cursor < frontier.size():
		var current: Vector2i = frontier[frontier_cursor]
		frontier_cursor += 1
		for direction in ALL_DIRECTIONS:
			var neighbor := current + direction
			if not is_within_bounds(neighbor, grid_size) or visited.has(neighbor):
				continue
			if not _can_step(current, direction, blocked_tiles, grid_size):
				continue
			var is_goal := goal_tiles.has(neighbor)
			if blocked_tiles.has(neighbor) and not (allow_occupied_goal and is_goal):
				continue
			visited[neighbor] = true
			parents[neighbor] = current
			if is_goal:
				return _reconstruct_path(from, neighbor, parents)
			frontier.append(neighbor)

	return empty


## Diagonal steps cannot cut through a blocked cardinal corner.
static func _can_step(
	from: Vector2i,
	direction: Vector2i,
	blocked_tiles: Dictionary,
	grid_size: Vector2i
) -> bool:
	if direction.x == 0 or direction.y == 0:
		return true
	var side_a := from + Vector2i(direction.x, 0)
	var side_b := from + Vector2i(0, direction.y)
	if not is_within_bounds(side_a, grid_size) or blocked_tiles.has(side_a):
		return false
	if not is_within_bounds(side_b, grid_size) or blocked_tiles.has(side_b):
		return false
	return true


static func _reconstruct_path(
	from: Vector2i,
	destination: Vector2i,
	parents: Dictionary
) -> Array[Vector2i]:
	var reversed_path: Array[Vector2i] = []
	var cursor := destination
	while cursor != from:
		reversed_path.append(cursor)
		cursor = parents[cursor]
	reversed_path.reverse()
	return reversed_path


static func get_retreat_path(
	from: Vector2i,
	threat_position: Vector2i,
	grid_size: Vector2i,
	blocked_tiles: Dictionary,
	max_steps: int
) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if max_steps <= 0:
		return empty

	var frontier: Array[Vector2i] = [from]
	var frontier_cursor := 0
	var visited: Dictionary = {from: true}
	var parents: Dictionary = {}
	var depths: Dictionary = {from: 0}
	var best_tile := from
	var best_distance := chebyshev_distance(from, threat_position)
	var best_depth := 0

	while frontier_cursor < frontier.size():
		var current: Vector2i = frontier[frontier_cursor]
		frontier_cursor += 1
		var current_depth: int = int(depths[current])
		if current_depth >= max_steps:
			continue
		for direction in ALL_DIRECTIONS:
			var neighbor := current + direction
			if (
				not is_within_bounds(neighbor, grid_size)
				or visited.has(neighbor)
				or blocked_tiles.has(neighbor)
			):
				continue
			if not _can_step(current, direction, blocked_tiles, grid_size):
				continue
			var neighbor_depth := current_depth + 1
			visited[neighbor] = true
			parents[neighbor] = current
			depths[neighbor] = neighbor_depth
			frontier.append(neighbor)

			var distance := chebyshev_distance(neighbor, threat_position)
			if (
				distance > best_distance
				or (
					distance == best_distance
					and best_tile != from
					and neighbor_depth < best_depth
				)
			):
				best_tile = neighbor
				best_distance = distance
				best_depth = neighbor_depth

	if best_tile == from:
		return empty
	return _reconstruct_path(from, best_tile, parents)


static func get_line_tiles(origin: Vector2i, direction: Vector2i, length: int) -> Array[Vector2i]:
	var normalized_direction := direction.sign()
	if normalized_direction == Vector2i.ZERO:
		return []

	var tiles: Array[Vector2i] = []
	var cursor := origin
	for _step in length:
		cursor += normalized_direction
		tiles.append(cursor)
	return tiles
