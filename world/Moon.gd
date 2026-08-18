@tool
class_name Moon
extends Node3D
## The moon: a hex/pentagon tile sphere (see HexSphereBuilder/HexTile) - a
## Goldberg-polyhedron style grid built from a subdivided icosphere. Each
## tile is a discrete unit of gameplay data (kind/height/impassable/speed/
## risk) and mesh geometry at once, so there's no separate "visual" vs
## "logical" representation to keep in sync.
##
## Winding: every generated triangle is checked against the same empirically
## verified rule used for the (working) previous sphere mesh - this project's
## rendering backend treats a triangle as correctly wound when
## (pb-pa)x(pc-pa) points *toward* the sphere center, not away from it (the
## opposite of the classic OpenGL-tutorial assumption; Godot 4's default
## backends don't share that convention). Any triangle that doesn't already
## satisfy this is flipped before being added.

const TEXTURE_DIFFUSE := preload("res://assets/textures/moon/moon_diffuse_1k.jpg")
const TEXTURE_NORMAL := preload("res://assets/textures/moon/moon_normal_1k.jpg")
const TEXTURE_ROUGHNESS := preload("res://assets/textures/moon/moon_roughness_1k.jpg")

const TILE_COLORS := {
	HexTile.Kind.PLAIN: Color(0.72, 0.7, 0.66),
	HexTile.Kind.CRATER: Color(0.38, 0.38, 0.46),
	HexTile.Kind.MOUNTAIN: Color(0.56, 0.44, 0.36),
	HexTile.Kind.PLATEAU: Color(0.62, 0.68, 0.5),
}
const IMPASSABLE_TINT := Color(0.75, 0.15, 0.12)

@export var base_radius: float = 28.0:
	set(value):
		base_radius = value
		_rebuild_if_ready()
@export var subdivisions: int = 3:
	set(value):
		subdivisions = value
		if is_inside_tree() or Engine.is_editor_hint():
			_regenerate_topology()
@export var tiles: Array[HexTile] = []:
	set(value):
		tiles = value
		_connect_tile_signals()
		_rebuild_if_ready()

## Index into `tiles` for the always-unreachable pocket's center. Exported so
## it survives saving. BuildingSpawner places the guaranteed-impossible order
## there.
@export var impossible_pocket_tile: int = -1

@onready var mesh_instance: MeshInstance3D = $MeshVisual

var _face_centroids: Array[Vector3] = []

func _ready() -> void:
	if tiles.is_empty():
		_regenerate_topology()
		_paint_default_terrain()
	else:
		_recompute_face_centroids()
	_connect_tile_signals()
	rebuild()

## Public so the sculpt brush (and hand-edits picked up via the setters
## above) can force a fresh mesh after changing tiles.
func rebuild() -> void:
	if not is_inside_tree():
		return
	_build_visual_mesh()

func _rebuild_if_ready() -> void:
	if is_inside_tree():
		rebuild()

func _connect_tile_signals() -> void:
	for tile in tiles:
		if tile and not tile.changed.is_connected(rebuild):
			tile.changed.connect(rebuild)

func _regenerate_topology() -> void:
	var result := HexSphereBuilder.build(subdivisions)
	_face_centroids = result["face_centroids"]
	tiles = result["tiles"]

func _recompute_face_centroids() -> void:
	var result := HexSphereBuilder.build(subdivisions)
	_face_centroids = result["face_centroids"]

## Flat placement point for entities (rovers/buildings) - deliberately
## ignores tile height so units don't visually snap/jump as they cross tile
## boundaries. Only the mesh itself shows real elevation.
func get_surface_point(dir: Vector3) -> Vector3:
	return dir.normalized() * base_radius

func find_nearest_tile_index(dir: Vector3) -> int:
	var d := dir.normalized()
	var best_idx := -1
	var best_dot := -2.0
	for i in tiles.size():
		var dot := tiles[i].direction.dot(d)
		if dot > best_dot:
			best_dot = dot
			best_idx = i
	return best_idx

func is_blocked(dir: Vector3) -> bool:
	var idx := find_nearest_tile_index(dir)
	return idx >= 0 and tiles[idx].impassable

## x = speed multiplier, y = risk multiplier of the nearest tile.
func get_zone_factors(dir: Vector3) -> Vector2:
	var idx := find_nearest_tile_index(dir)
	if idx < 0:
		return Vector2(1.0, 1.0)
	return Vector2(tiles[idx].speed_multiplier, tiles[idx].risk_multiplier)

func random_passable_tile_index() -> int:
	var passable: Array[int] = []
	for i in tiles.size():
		if not tiles[i].impassable:
			passable.append(i)
	if passable.is_empty():
		return -1
	return passable[randi() % passable.size()]

## BFS hop-distance from `start_idx` to every tile, -1 if unreached (can't
## happen on a connected grid, but kept for safety).
func hex_distances_from(start_idx: int) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(tiles.size())
	dist.fill(-1)
	if start_idx < 0 or start_idx >= tiles.size():
		return dist
	dist[start_idx] = 0
	var queue: Array[int] = [start_idx]
	var head := 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		for n in tiles[cur].neighbor_indices:
			if dist[n] == -1:
				dist[n] = dist[cur] + 1
				queue.append(n)
	return dist

## Analytic ray/sphere hit test (against the flat base_radius) - for mouse
## picking and the sculpt brush; the actual tile is resolved afterwards via
## find_nearest_tile_index.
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
	if tiles.is_empty() or _face_centroids.is_empty():
		return
	var center_count := tiles.size()
	var corner_count := _face_centroids.size()

	var positions := PackedVector3Array()
	positions.resize(center_count + corner_count)
	var colors := PackedColorArray()
	colors.resize(center_count + corner_count)
	var uvs := PackedVector2Array()
	uvs.resize(center_count + corner_count)

	for i in center_count:
		var tile: HexTile = tiles[i]
		var d := tile.direction.normalized()
		positions[i] = d * (base_radius + tile.height)
		colors[i] = _color_for_tile(tile)
		uvs[i] = _equirect_uv(d)

	for f in corner_count:
		var corner_dir: Vector3 = _face_centroids[f]
		positions[center_count + f] = corner_dir * base_radius
		colors[center_count + f] = _color_for_direction(corner_dir)
		uvs[center_count + f] = _equirect_uv(corner_dir)

	var indices := PackedInt32Array()
	for i in center_count:
		var tile: HexTile = tiles[i]
		var n := tile.corner_face_indices.size()
		var pa: Vector3 = positions[i]
		for k in n:
			var a := center_count + tile.corner_face_indices[k]
			var b := center_count + tile.corner_face_indices[(k + 1) % n]
			var pb: Vector3 = positions[a]
			var pc: Vector3 = positions[b]
			var tri_b := a
			var tri_c := b
			# See file-level note: correct winding here is the OPPOSITE of
			# the naive "points away from center" assumption.
			if (pb - pa).cross(pc - pa).dot(pa + pb + pc) >= 0.0:
				tri_b = b
				tri_c = a
			indices.append(i)
			indices.append(tri_b)
			indices.append(tri_c)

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
	# Vertex color multiplies the texture (Godot's standard behaviour when
	# both are set), so tile-type tinting still reads clearly over the dust.
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	final_mesh.surface_set_material(0, material)

	mesh_instance.mesh = final_mesh

func _color_for_tile(tile: HexTile) -> Color:
	var c: Color = TILE_COLORS.get(tile.kind, Color(0.72, 0.7, 0.66))
	if tile.impassable:
		c = c.lerp(IMPASSABLE_TINT, 0.55)
	return c

func _color_for_direction(dir: Vector3) -> Color:
	var idx := find_nearest_tile_index(dir)
	if idx < 0:
		return Color(0.72, 0.7, 0.66)
	return _color_for_tile(tiles[idx])

func _equirect_uv(dir: Vector3) -> Vector2:
	var d := dir.normalized()
	return Vector2(0.5 + atan2(d.z, d.x) / TAU, 0.5 - asin(clampf(d.y, -1.0, 1.0)) / PI)

func _make_tile_kind(idx: int, kind: HexTile.Kind, height: float, impassable: bool, speed_multiplier: float, risk_multiplier: float) -> void:
	if idx < 0:
		return
	var t: HexTile = tiles[idx]
	t.kind = kind
	t.height = height
	t.impassable = impassable
	t.speed_multiplier = speed_multiplier
	t.risk_multiplier = risk_multiplier

func _paint_blob(center_idx: int, radius_hops: int, kind: HexTile.Kind, height: float, impassable: bool, speed_multiplier: float, risk_multiplier: float) -> void:
	var dist := hex_distances_from(center_idx)
	for i in tiles.size():
		if dist[i] >= 0 and dist[i] <= radius_hops:
			_make_tile_kind(i, kind, height, impassable, speed_multiplier, risk_multiplier)

const POCKET_CENTER_DIR := Vector3(0.35, -0.25, 0.9)
const POCKET_RING_DISTANCE := 2

func _paint_default_terrain() -> void:
	# Fast/safe open plateaus
	_paint_blob(find_nearest_tile_index(Vector3(0.6, 0.2, -0.5)), 1, HexTile.Kind.PLATEAU, 0.4, false, 1.3, 0.6)
	_paint_blob(find_nearest_tile_index(Vector3(-0.7, -0.1, -0.3)), 1, HexTile.Kind.PLATEAU, 0.35, false, 1.25, 0.65)
	_paint_blob(find_nearest_tile_index(Vector3(-0.2, 0.6, 0.6)), 1, HexTile.Kind.PLATEAU, 0.3, false, 1.2, 0.7)
	_paint_blob(find_nearest_tile_index(Vector3(0.1, -0.75, -0.4)), 1, HexTile.Kind.PLATEAU, 0.35, false, 1.3, 0.6)

	# Slow/risky but passable rugged mountain slopes
	_paint_blob(find_nearest_tile_index(Vector3(0.75, -0.4, 0.3)), 1, HexTile.Kind.MOUNTAIN, 1.1, false, 0.65, 1.6)
	_paint_blob(find_nearest_tile_index(Vector3(-0.5, 0.5, -0.6)), 1, HexTile.Kind.MOUNTAIN, 1.0, false, 0.7, 1.5)

	# Hard obstacles: impassable peaks and craters
	_make_tile_kind(find_nearest_tile_index(Vector3(-0.85, -0.45, 0.1)), HexTile.Kind.MOUNTAIN, 1.8, true, 1.0, 1.0)
	_make_tile_kind(find_nearest_tile_index(Vector3(0.15, 0.85, -0.35)), HexTile.Kind.MOUNTAIN, 1.8, true, 1.0, 1.0)
	_make_tile_kind(find_nearest_tile_index(Vector3(0.55, 0.55, 0.4)), HexTile.Kind.CRATER, -1.4, true, 1.0, 1.0)
	_make_tile_kind(find_nearest_tile_index(Vector3(-0.3, -0.7, 0.55)), HexTile.Kind.CRATER, -1.2, true, 1.0, 1.0)

	# Guaranteed-impossible pocket: a ring of impassable tiles at an exact
	# hex-distance from a fixed center fully encloses it (a BFS-distance ring
	# has no gaps by construction, unlike the old continuous-angle version).
	var pocket_idx := find_nearest_tile_index(POCKET_CENTER_DIR)
	impossible_pocket_tile = pocket_idx
	var dist := hex_distances_from(pocket_idx)
	for i in tiles.size():
		if dist[i] == POCKET_RING_DISTANCE:
			_make_tile_kind(i, HexTile.Kind.MOUNTAIN, 1.6, true, 1.0, 1.0)
