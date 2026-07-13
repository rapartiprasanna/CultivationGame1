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
	var path: Array[Vector2i] = []
	var cursor := from

	while cursor != to:
		var delta := to - cursor
		if absi(delta.x) >= absi(delta.y) and delta.x != 0:
			cursor += Vector2i(signi(delta.x), 0)
		elif delta.y != 0:
			cursor += Vector2i(0, signi(delta.y))
		else:
			break
		path.append(cursor)

	return path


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
