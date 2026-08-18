@tool
class_name Moon
extends Node3D
## The moon: a deformed sphere built from an exported list of TerrainFeature
## relief pieces. get_surface_point/is_blocked/get_zone_factors are the single
## source of truth used for mesh generation, entity placement, and NavGraph.
##
## @tool so the sphere is visible and sculptable in the editor, not just at
## runtime - see addons/moon_sculpt for the brush that paints terrain_features.
##
## Every generated triangle's winding is verified to face outward (see
## _build_visual_mesh) before normals are computed - an earlier version
## trusted a textbook icosahedron face list as-is, which produced inward-
## facing patches (backface culling hid the wrong side, i.e. "see-through").

const TEXTURE_DIFFUSE := preload("res://assets/textures/moon/moon_diffuse_1k.jpg")
const TEXTURE_NORMAL := preload("res://assets/textures/moon/moon_normal_1k.jpg")
const TEXTURE_ROUGHNESS := preload("res://assets/textures/moon/moon_roughness_1k.jpg")

@export var base_radius: float = 28.0:
	set(value):
		base_radius = value
		_rebuild_if_ready()
@export var visual_subdivisions: int = 4:
	set(value):
		visual_subdivisions = value
		_rebuild_if_ready()
@export var terrain_features: Array[TerrainFeature] = []:
	set(value):
		terrain_features = value
		_connect_feature_signals()
		_rebuild_if_ready()

## Direction of the always-unreachable pocket. Exported so it survives saving
## the scene once sculpted terrain replaces the generated default - the
## BuildingSpawner places the guaranteed-impossible order here.
@export var impossible_pocket_direction: Vector3 = Vector3.ZERO

@onready var mesh_instance: MeshInstance3D = $MeshVisual

func _ready() -> void:
	if terrain_features.is_empty():
		terrain_features = _build_default_terrain()
	_connect_feature_signals()
	rebuild()

## Public so the sculpt brush (and hand-edits picked up via the setters above)
## can force a fresh mesh after changing terrain_features.
func rebuild() -> void:
	if not is_inside_tree():
		return
	_build_visual_mesh()

func _rebuild_if_ready() -> void:
	if is_inside_tree():
		rebuild()

func _connect_feature_signals() -> void:
	for feature in terrain_features:
		if feature and not feature.changed.is_connected(rebuild):
			feature.changed.connect(rebuild)

func get_surface_point(dir: Vector3) -> Vector3:
	var d := dir.normalized()
	var elevation := base_radius
	for feature in terrain_features:
		elevation += feature.displacement_at(d)
	return d * elevation

func is_blocked(dir: Vector3) -> bool:
	var d := dir.normalized()
	for feature in terrain_features:
		if feature.impassable and feature.contains(d):
			return true
	return false

## x = speed multiplier, y = risk multiplier, blended across overlapping zones.
func get_zone_factors(dir: Vector3) -> Vector2:
	var d := dir.normalized()
	var speed := 1.0
	var risk := 1.0
	for feature in terrain_features:
		if feature.impassable:
			continue
		var w := feature.weight_at(d)
		if w <= 0.0:
			continue
		speed = lerp(speed, feature.speed_multiplier, w)
		risk = lerp(risk, feature.risk_multiplier, w)
	return Vector2(speed, risk)

func random_direction() -> Vector3:
	var v := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	while v.length() < 0.001:
		v = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
	return v.normalized()

## Analytic ray/sphere hit test (against the undeformed base_radius, same
## simplification the old physics collider used) - for mouse picking and the
## sculpt brush, so nothing needs a collider kept in sync with the mesh.
static func raycast_sphere(camera: Camera3D, screen_pos: Vector2, center: Vector3, radius: float) -> Vector3:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var oc := from - center
	var b := oc.dot(dir)
	var c := oc.dot(oc) - radius * radius
	var disc := b * b - c
	if disc < 0.0:
		return Vector3.ZERO
	var sqrt_disc := sqrt(disc)
	var t := -b - sqrt_disc
	if t < 0.0:
		t = -b + sqrt_disc
	if t < 0.0:
		return Vector3.ZERO
	return (from + dir * t - center).normalized()

func _build_visual_mesh() -> void:
	var topo := IcosphereBuilder.build(visual_subdivisions)
	var verts: Array = topo["vertices"]
	var faces: Array = topo["faces"]

	var positions := PackedVector3Array()
	positions.resize(verts.size())
	var colors := PackedColorArray()
	colors.resize(verts.size())
	var uvs := PackedVector2Array()
	uvs.resize(verts.size())
	for i in verts.size():
		var d: Vector3 = verts[i]
		positions[i] = get_surface_point(d)
		colors[i] = _color_for_direction(d)
		uvs[i] = Vector2(0.5 + atan2(d.z, d.x) / TAU, 0.5 - asin(clampf(d.y, -1.0, 1.0)) / PI)

	var indices := PackedInt32Array()
	indices.resize(faces.size() * 3)
	for i in faces.size():
		var f: Vector3i = faces[i]
		var a := f.x
		var b := f.y
		var c := f.z
		# Force outward winding regardless of the source face list's convention:
		# a triangle is correctly wound (for both culling and normals) when
		# (pb-pa) x (pc-pa) points away from the sphere center.
		var pa: Vector3 = positions[a]
		var pb: Vector3 = positions[b]
		var pc: Vector3 = positions[c]
		if (pb - pa).cross(pc - pa).dot(pa + pb + pc) < 0.0:
			var tmp := b
			b = c
			c = tmp
		indices[i * 3] = a
		indices[i * 3 + 1] = b
		indices[i * 3 + 2] = c

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var st := SurfaceTool.new()
	st.create_from(array_mesh, 0)
	st.generate_normals()
	st.generate_tangents()
	var final_mesh := st.commit()

	var material := StandardMaterial3D.new()
	material.albedo_texture = TEXTURE_DIFFUSE
	material.roughness_texture = TEXTURE_ROUGHNESS
	material.normal_enabled = true
	material.normal_texture = TEXTURE_NORMAL
	material.vertex_color_use_as_albedo = true
	final_mesh.surface_set_material(0, material)

	mesh_instance.mesh = final_mesh

func _color_for_direction(dir: Vector3) -> Color:
	var result := Color(1.0, 1.0, 1.0)
	for feature in terrain_features:
		var w := feature.weight_at(dir)
		if w <= 0.0:
			continue
		var tint: Color
		match feature.kind:
			TerrainFeature.Kind.CRATER:
				tint = Color(0.55, 0.54, 0.6)
			TerrainFeature.Kind.MOUNTAIN:
				tint = Color(0.85, 0.6, 0.5) if feature.impassable else Color(0.8, 0.78, 0.72)
			TerrainFeature.Kind.PLATEAU:
				tint = Color(0.85, 0.9, 0.8)
		result = result.lerp(tint, w * 0.6)
	return result

func _make_feature(kind: TerrainFeature.Kind, direction: Vector3, angular_radius: float, height: float, impassable: bool, speed_multiplier: float, risk_multiplier: float) -> TerrainFeature:
	var f := TerrainFeature.new()
	f.kind = kind
	f.direction = direction
	f.angular_radius = angular_radius
	f.height = height
	f.impassable = impassable
	f.speed_multiplier = speed_multiplier
	f.risk_multiplier = risk_multiplier
	return f

func _ring_directions(center: Vector3, angular_dist: float, count: int) -> Array[Vector3]:
	var c := center.normalized()
	var arbitrary := Vector3.UP if absf(c.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var u := c.cross(arbitrary).normalized()
	var v := c.cross(u).normalized()
	var result: Array[Vector3] = []
	for i in count:
		var theta := TAU * float(i) / float(count)
		var d := (c * cos(angular_dist) + (u * cos(theta) + v * sin(theta)) * sin(angular_dist)).normalized()
		result.append(d)
	return result

func _build_default_terrain() -> Array[TerrainFeature]:
	var list: Array[TerrainFeature] = []

	# Fast/safe open plateaus
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(0.6, 0.2, -0.5), 0.3, 0.4, false, 1.3, 0.6))
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(-0.7, -0.1, -0.3), 0.28, 0.35, false, 1.25, 0.65))
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(-0.2, 0.6, 0.6), 0.25, 0.3, false, 1.2, 0.7))
	list.append(_make_feature(TerrainFeature.Kind.PLATEAU, Vector3(0.1, -0.75, -0.4), 0.3, 0.35, false, 1.3, 0.6))

	# Slow/risky but passable rugged mountain slopes
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(0.75, -0.4, 0.3), 0.32, 1.1, false, 0.65, 1.6))
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(-0.5, 0.5, -0.6), 0.3, 1.0, false, 0.7, 1.5))
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(0.2, 0.3, -0.85), 0.28, 1.0, false, 0.7, 1.55))

	# Hard obstacles: impassable peaks and craters
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(-0.85, -0.45, 0.1), 0.22, 1.8, true, 1.0, 1.0))
	list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, Vector3(0.15, 0.85, -0.35), 0.2, 1.8, true, 1.0, 1.0))
	list.append(_make_feature(TerrainFeature.Kind.CRATER, Vector3(0.55, 0.55, 0.4), 0.24, -1.4, true, 1.0, 1.0))
	list.append(_make_feature(TerrainFeature.Kind.CRATER, Vector3(-0.3, -0.7, 0.55), 0.2, -1.2, true, 1.0, 1.0))

	# Guaranteed-impossible pocket: fully ringed by overlapping impassable mountains,
	# so the delivery point placed at its center can never be reached.
	var pocket_center := Vector3(0.35, -0.25, 0.9).normalized()
	impossible_pocket_direction = pocket_center
	var ring_count := 10
	var ring_angular_dist := 0.38
	var separation := 2.0 * asin(sin(ring_angular_dist) * sin(PI / ring_count))
	var ring_radius := separation * 0.75
	for d in _ring_directions(pocket_center, ring_angular_dist, ring_count):
		list.append(_make_feature(TerrainFeature.Kind.MOUNTAIN, d, ring_radius, 1.6, true, 1.0, 1.0))

	return list
