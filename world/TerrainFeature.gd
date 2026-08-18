class_name TerrainFeature
extends Resource
## One relief zone on the moon: a crater, mountain, or plateau. The moon's
## visual sphere is a plain, undeformed Godot SphereMesh (see Moon.gd) - this
## resource is a purely gameplay-level layer, invisible on the mesh, that
## drives pathfinding obstacles and per-zone speed/risk for rovers.

enum Kind { CRATER, MOUNTAIN, PLATEAU }

@export var kind: Kind = Kind.CRATER
@export var direction: Vector3 = Vector3.UP:
	set(value):
		direction = value.normalized() if value.length() > 0.0001 else Vector3.UP
@export_range(0.01, 1.5) var angular_radius: float = 0.2
@export var impassable: bool = false ## blocks the nav graph inside angular_radius
@export_range(0.1, 3.0) var speed_multiplier: float = 1.0 ## zone driving speed effect (ignored if impassable)
@export_range(0.1, 3.0) var risk_multiplier: float = 1.0 ## zone risk-event/battery-drain effect (ignored if impassable)

## 0 at the edge, 1 at the center, smoothed so zone effects blend at the boundary.
func weight_at(dir: Vector3) -> float:
	var ang := direction.angle_to(dir)
	if ang >= angular_radius:
		return 0.0
	return smoothstep(0.0, 1.0, 1.0 - ang / angular_radius)

func contains(dir: Vector3) -> bool:
	return direction.angle_to(dir) <= angular_radius
