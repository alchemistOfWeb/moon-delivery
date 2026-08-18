class_name NavGraph
extends RefCounted
## Pathfinding graph over the moon's hex tile grid: one AStar3D point per
## passable tile, edges straight from each tile's precomputed neighbors (see
## HexSphereBuilder). Point weight_scale comes from each tile's speed/risk,
## so AStar naturally prefers fast/safe tiles while still allowing risky
## shortcuts if that's the only way through. Impassable tiles are left out
## of the graph entirely, so a fully-ringed pocket becomes its own
## disconnected component - unreachable, not just "expensive".

var _astar := AStar3D.new()
var _moon: Moon

func build(moon: Moon) -> void:
	_moon = moon
	_astar.clear()

	for i in moon.tiles.size():
		var tile: HexTile = moon.tiles[i]
		if tile.impassable:
			continue
		_astar.add_point(i, moon.get_surface_point(tile.direction), _weight_scale_for(tile))

	for i in moon.tiles.size():
		if not _astar.has_point(i):
			continue
		for n in moon.tiles[i].neighbor_indices:
			if n > i and _astar.has_point(n):
				_astar.connect_points(i, n)

## Empty array means unreachable (different connected component, an
## impassable endpoint, or no graph built yet).
func find_path(from_dir: Vector3, to_dir: Vector3) -> PackedVector3Array:
	if _astar.get_point_count() == 0:
		return PackedVector3Array()
	var from_id := _moon.find_nearest_tile_index(from_dir)
	var to_id := _moon.find_nearest_tile_index(to_dir)
	if from_id < 0 or to_id < 0 or not _astar.has_point(from_id) or not _astar.has_point(to_id):
		return PackedVector3Array()
	return _astar.get_point_path(from_id, to_id)

func is_reachable(from_dir: Vector3, to_dir: Vector3) -> bool:
	return not find_path(from_dir, to_dir).is_empty()

static func arc_distance(moon: Moon, a: Vector3, b: Vector3) -> float:
	return moon.base_radius * a.normalized().angle_to(b.normalized())

func _weight_scale_for(tile: HexTile) -> float:
	var speed_cost: float = 1.0 / maxf(tile.speed_multiplier, 0.1)
	return maxf(speed_cost * tile.risk_multiplier, 0.05)
