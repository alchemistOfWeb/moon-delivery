class_name NavGraph
extends RefCounted
## Pathfinding graph over the moon surface: a lower-resolution icosphere where
## nodes inside impassable TerrainFeatures are left out entirely (so an
## isolated pocket becomes its own disconnected component - unreachable).
## Point weight_scale is derived from each zone's speed/risk, so AStar
## naturally prefers fast/safe terrain while still allowing risky shortcuts.

var _astar := AStar3D.new()
var _directions: Array[Vector3] = []
var _moon: Moon

func build(moon: Moon, subdivisions: int = 3) -> void:
	_moon = moon
	_astar.clear()
	var topo := IcosphereBuilder.build(subdivisions)
	_directions = topo["vertices"]
	var edges: Array = topo["edges"]

	for i in _directions.size():
		var dir: Vector3 = _directions[i]
		if moon.is_blocked(dir):
			continue
		_astar.add_point(i, moon.get_surface_point(dir), _weight_scale_for(dir))

	for e in edges:
		var a: int = e.x
		var b: int = e.y
		if _astar.has_point(a) and _astar.has_point(b):
			_astar.connect_points(a, b)

## Empty array means unreachable (different connected component, or no graph built yet).
func find_path(from_dir: Vector3, to_dir: Vector3) -> PackedVector3Array:
	if _astar.get_point_count() == 0:
		return PackedVector3Array()
	var from_id := _astar.get_closest_point(_moon.get_surface_point(from_dir))
	var to_id := _astar.get_closest_point(_moon.get_surface_point(to_dir))
	if from_id < 0 or to_id < 0:
		return PackedVector3Array()
	return _astar.get_point_path(from_id, to_id)

func is_reachable(from_dir: Vector3, to_dir: Vector3) -> bool:
	return not find_path(from_dir, to_dir).is_empty()

static func arc_distance(moon: Moon, a: Vector3, b: Vector3) -> float:
	return moon.base_radius * a.normalized().angle_to(b.normalized())

func _weight_scale_for(dir: Vector3) -> float:
	var zone := _moon.get_zone_factors(dir)
	var speed_cost: float = 1.0 / maxf(zone.x, 0.1)
	return maxf(speed_cost * zone.y, 0.05)
