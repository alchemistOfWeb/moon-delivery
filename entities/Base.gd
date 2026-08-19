@tool
class_name Base
extends Node3D
## The home base building. A statically placed scene (like Settlement) so
## its model is swappable directly in the editor - just replace the child
## under ModelPivot with a different scene. Always sits at Vector3.UP by
## convention (see GameState.base_direction).
##
## @tool + positioning via get_parent() (not GameState.moon) so it sits
## correctly on the sphere both in the editor and during actual play -
## GameState.moon is only ever set once Main.gd runs, which never happens
## while just editing a scene.

@export var direction: Vector3 = Vector3.UP:
	set(value):
		direction = value
		_update_transform()

@onready var model_pivot: Node3D = $ModelPivot
@onready var night_light: OmniLight3D = $NightLight

func _ready() -> void:
	_update_transform()
	if model_pivot.get_child_count() > 0:
		ModelUtil.snap_to_base(model_pivot.get_child(0), model_pivot)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	night_light.visible = global_transform.basis.y.dot(GameState.sun_direction) < 0.05

func _update_transform() -> void:
	if not is_inside_tree():
		return
	var moon := get_parent() as Moon
	if moon == null:
		return
	var pos := moon.get_surface_point(direction)
	var normal := direction.normalized()
	var arbitrary := Vector3.RIGHT if absf(normal.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var forward := normal.cross(arbitrary).normalized()
	## Local, not global: this node lives under Moon, which itself now spins
	## (see Main.gd) - a local transform rides along with the parent for free.
	transform = Transform3D(Basis.looking_at(forward, normal), pos)
