class_name NavGraph
extends RefCounted
## Pathfinding graph over the planet's hex tile grid: one AStar3D point per
## passable tile, edges straight from each tile's precomputed neighbors (see
## HexSphereBuilder). Point weight_scale comes from each tile's
## passability/risk, so AStar naturally prefers fast/safe tiles while still
## allowing risky shortcuts if that's the only way through. Impassable tiles
## (passability <= 0) are left out of the graph entirely - a fully-enclosed
## pocket becomes its own disconnected component, unreachable rather than
## just "expensive".

var _astar := AStar3D.new()
var _moon: Moon

func build(moon: Moon) -> void:
	_moon = moon
	_astar.clear()

	for i in moon.tiles.size():
		var tile: HexTile = moon.tiles[i]
		if tile.is_impassable():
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
	var tile_path := find_tile_path(from_dir, to_dir)
	var positions := PackedVector3Array()
	for idx in tile_path:
		positions.append(_moon.get_surface_point(_moon.tiles[idx].direction))
	return positions

## Same as find_path but returns tile indices, needed for risk-preview math
## and path highlighting (which both operate per-tile, not per-position).
func find_tile_path(from_dir: Vector3, to_dir: Vector3) -> PackedInt32Array:
	if _astar.get_point_count() == 0:
		return PackedInt32Array()
	var from_id := _moon.find_nearest_tile_index(from_dir)
	var to_id := _moon.find_nearest_tile_index(to_dir)
	if from_id < 0 or to_id < 0 or not _astar.has_point(from_id) or not _astar.has_point(to_id):
		return PackedInt32Array()
	## AStar3D ids are 64-bit; tile indices fit comfortably in 32-bit.
	var id_path := _astar.get_id_path(from_id, to_id)
	var result := PackedInt32Array()
	result.resize(id_path.size())
	for i in id_path.size():
		result[i] = int(id_path[i])
	return result

func is_reachable(from_dir: Vector3, to_dir: Vector3) -> bool:
	return not find_tile_path(from_dir, to_dir).is_empty()

static func arc_distance(moon: Moon, a: Vector3, b: Vector3) -> float:
	return moon.base_radius * a.normalized().angle_to(b.normalized())

## Aggregate loss probability across a tile path, excluding the start tile
## (risk applies when *entering* a tile - see HexTile.risk).
static func aggregate_risk(moon: Moon, tile_path: PackedInt32Array) -> float:
	var survival := 1.0
	for i in range(1, tile_path.size()):
		var risk_percent: float = moon.tiles[tile_path[i]].risk
		survival *= (1.0 - clampf(risk_percent, 0.0, 100.0) / 100.0)
	return 1.0 - survival

func _weight_scale_for(tile: HexTile) -> float:
	var speed_cost: float = 1.0 / maxf(tile.passability / 100.0, 0.05)
	var risk_cost: float = 1.0 + tile.risk / 100.0 * 3.0
	return maxf(speed_cost * risk_cost, 0.05)
