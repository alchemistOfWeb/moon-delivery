@tool
class_name TerrainFeature
extends Resource
## One relief feature on the moon sphere: a crater, mountain, or plateau.
## Drives both the visible bump on the mesh and the gameplay zone it creates
## (obstacle and/or speed/risk modifier), so what you see is what rovers
## actually navigate.
##
## @tool because Moon.gd (also @tool) calls weight_at()/displacement_at() on
## these while rebuilding the mesh in the editor - without @tool here, the
## editor treats instances as placeholders and those method calls fail.

enum Kind { CRATER, MOUNTAIN, PLATEAU }

@export var kind: Kind = Kind.CRATER
@export var direction: Vector3 = Vector3.UP:
	set(value):
		direction = value.normalized() if value.length() > 0.0001 else Vector3.UP
@export_range(0.01, 1.5) var angular_radius: float = 0.2
@export var height: float = -1.0 ## displacement added to the base radius; negative = crater, positive = mountain/plateau
@export var impassable: bool = false ## blocks the nav graph inside angular_radius
@export_range(0.1, 3.0) var speed_multiplier: float = 1.0 ## zone driving speed effect (ignored if impassable)
@export_range(0.1, 3.0) var risk_multiplier: float = 1.0 ## zone risk-event/battery-drain effect (ignored if impassable)

## 0 at the edge, 1 at the center - smooth falloff so bumps blend into the base sphere.
func weight_at(dir: Vector3) -> float:
	var ang := direction.angle_to(dir)
	if ang >= angular_radius:
		return 0.0
	return smoothstep(0.0, 1.0, 1.0 - ang / angular_radius)

func displacement_at(dir: Vector3) -> float:
	return height * weight_at(dir)

func contains(dir: Vector3) -> bool:
	return direction.angle_to(dir) <= angular_radius
