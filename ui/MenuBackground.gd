extends Node3D
## Decorative space backdrop for the main menu: reuses the planets' procedural
## star/sun sky shader, aims the sun toward the upper-left of frame, and spins
## a plain moon sphere on the right for a bit of life - purely visual, no
## gameplay ties.

const ROTATION_PERIOD_SEC := 40.0 ## faster than the in-game planet - it's just decor

@onready var sun: DirectionalLight3D = $Sun
@onready var moon_sphere: MeshInstance3D = $MoonSphere

func _ready() -> void:
	var sun_dir := Vector3(-0.55, 0.6, -0.55).normalized()
	sun.look_at(sun.global_position - sun_dir, Vector3.UP)

func _process(delta: float) -> void:
	moon_sphere.rotate_y(TAU / ROTATION_PERIOD_SEC * delta)
