@tool
class_name Moon
extends Node3D
## The planet: a hex/pentagon tile sphere (see HexSphereBuilder/HexTile) built
## from a subdivided icosphere's dual graph. Rendered as two mesh layers per
## tile so hex borders are always visible without a separate line-mesh pass:
## a full-size "border" fan (light gray, shared corner vertices between
## neighbors) underneath, and a smaller inset "fill" fan (moon-dust textured,
## vertices NOT shared so each tile can be recolored independently) on top -
## the ring gap between them is what reads as the hex outline.
##
## A third, tiny "path overlay" mesh (only the currently hovered/committed
## path's tiles) is rebuilt every hover frame - cheap, since paths are short -
## so per-frame hover updates never touch the big two-layer sphere mesh.
##
## Winding: every generated triangle is checked against the same empirically
## verified rule used before (this project's rendering backend treats a
## triangle as correctly wound when (pb-pa)x(pc-pa) points *toward* the
## sphere center) and flipped if it doesn't already satisfy it. The overlay
## mesh sidesteps this entirely with a double-sided material since it's a
## thin unshaded decoration, not a lit surface.

const BORDER_COLOR := Color(0.82, 0.82, 0.85)
const IMPASSABLE_HIGHLIGHT_COLOR := Color(0.22, 0.22, 0.26)
const PATH_OVERLAY_COLOR := Color(1.0, 1.0, 1.0)

const FILL_INSET := 0.86
const BORDER_RADIUS_SCALE := 1.0
const FILL_RADIUS_SCALE := 1.006
const HOVER_RADIUS_SCALE := 1.010
const OVERLAY_RADIUS_SCALE := 1.014

## Textures live on the node so each planet scene can use its own set from
## the Inspector - no path is hardcoded in the script.
@export var texture_diffuse: Texture2D = preload("res://assets/textures/moon/moon_diffuse_1k.jpg"):
	set(value):
		texture_diffuse = value
		_rebuild_if_ready()
@export var texture_normal: Texture2D = preload("res://assets/textures/moon/moon_normal_1k.jpg"):
	set(value):
		texture_normal = value
		_rebuild_if_ready()
@export var texture_roughness: Texture2D = preload("res://assets/textures/moon/moon_roughness_1k.jpg"):
	set(value):
		texture_roughness = value
		_rebuild_if_ready()

@export var base_radius: float = 28.0:
	set(value):
		base_radius = maxf(value, 1.0)
		if auto_hex_density:
			_apply_auto_subdivisions()
		else:
			_rebuild_if_ready()

## When on, changing base_radius (or target_tile_size) automatically picks a
## subdivisions level that keeps tiles roughly this big - "resize the planet
## and the hex grid keeps up" instead of a fixed tile count. Turn off to set
## subdivisions by hand regardless of radius.
@export var auto_hex_density: bool = true:
	set(value):
		auto_hex_density = value
		if value:
			_apply_auto_subdivisions()
@export var target_tile_size: float = 2.6:
	set(value):
		target_tile_size = maxf(value, 0.2)
		if auto_hex_density:
			_apply_auto_subdivisions()

@export var subdivisions: int = 4:
	set(value):
		subdivisions = clampi(value, 1, 7)
		if is_inside_tree() or Engine.is_editor_hint():
			_regenerate_topology()

## Declared last so its own saved value (the actual hand-sculpted grid) is
## what a loaded scene ends up with, even though the setters above may
## transiently regenerate topology while the other properties deserialize.
@export var tiles: Array[HexTile] = []:
	set(value):
		tiles = value
		_connect_tile_signals()
		_rebuild_if_ready()

@onready var mesh_instance: MeshInstance3D = $MeshVisual
@onready var overlay_instance: MeshInstance3D = $PathOverlay
@onready var hover_instance: MeshInstance3D = $HoverOverlay

var _face_centroids: Array[Vector3] = []
var _tile_outer_corners: Array[PackedVector3Array] = []
var _tile_inner_corners: Array[PackedVector3Array] = []
var _risk_highlight_active: bool = false

func _ready() -> void:
	if tiles.is_empty():
		_regenerate_topology()
	else:
		_recompute_face_centroids()
	_connect_tile_signals()
	rebuild()

## Public so the tile-edit plugin (and hand-edits via the setters above) can
## force a fresh mesh after changing tiles.
func rebuild() -> void:
	if not is_inside_tree():
		return
	_build_visual_mesh()
	clear_path_overlay()

func _rebuild_if_ready() -> void:
	if is_inside_tree():
		rebuild()

func _connect_tile_signals() -> void:
	for tile in tiles:
		if tile and not tile.changed.is_connected(rebuild):
			tile.changed.connect(rebuild)

## Picks a subdivisions level so a tile's arc length is roughly
## target_tile_size at the current base_radius, then applies it (which
## regenerates the whole grid - an expected, visible consequence of
## resizing, not a bug).
func _apply_auto_subdivisions() -> void:
	var suggested := suggest_subdivisions(base_radius, target_tile_size)
	if suggested != subdivisions:
		subdivisions = suggested
	else:
		_rebuild_if_ready()

## Icosahedron edges span ~1.107 rad; each subdivision level roughly halves
## that. Solving target_tile_size = base_radius * 1.107 / 2^N for N.
static func suggest_subdivisions(radius: float, tile_size: float) -> int:
	var raw := log(maxf(radius, 0.1) * 1.107 / maxf(tile_size, 0.1)) / log(2.0)
	return clampi(int(round(raw)), 1, 7)

func _regenerate_topology() -> void:
	var result := HexSphereBuilder.build(subdivisions)
	_face_centroids = result["face_centroids"]
	tiles = result["tiles"]

func _recompute_face_centroids() -> void:
	var result := HexSphereBuilder.build(subdivisions)
	_face_centroids = result["face_centroids"]

## Flat placement point for entities (rovers/settlements/base) - always right
## on the sphere surface, matching the mesh's border-layer radius.
func get_surface_point(dir: Vector3) -> Vector3:
	return dir.normalized() * (base_radius * BORDER_RADIUS_SCALE)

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
	return idx >= 0 and tiles[idx].is_impassable()

## x = speed fraction (0..1), y = risk percent (0..100) of the nearest tile.
func get_tile_factors(dir: Vector3) -> Vector2:
	var idx := find_nearest_tile_index(dir)
	if idx < 0:
		return Vector2(1.0, 0.0)
	return Vector2(tiles[idx].passability / 100.0, tiles[idx].risk)

func random_passable_tile_index() -> int:
	var passable: Array[int] = []
	for i in tiles.size():
		if not tiles[i].is_impassable():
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
## picking and the tile-edit plugin; the actual tile is resolved afterwards
## via find_nearest_tile_index.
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

## --- Risk-bucket highlight (whole sphere, rebuilt only on select/deselect) ---

func set_risk_highlight(active: bool) -> void:
	_risk_highlight_active = active
	_build_visual_mesh()

static func risk_bucket_color(risk_percent: float) -> Color:
	if risk_percent <= 1.0:
		return Color(0.25, 0.82, 0.32)
	elif risk_percent <= 5.0:
		return Color(0.92, 0.85, 0.2)
	elif risk_percent <= 10.0:
		return Color(0.95, 0.55, 0.12)
	else:
		return Color(0.88, 0.16, 0.14)

func _fill_color_for_tile(tile: HexTile) -> Color:
	if not _risk_highlight_active:
		return Color(1, 1, 1)
	if tile.is_impassable():
		return IMPASSABLE_HIGHLIGHT_COLOR
	return risk_bucket_color(tile.risk)

func _border_color_for_tile(tile: HexTile) -> Color:
	if not _risk_highlight_active:
		return BORDER_COLOR
	return _fill_color_for_tile(tile)

## --- Editor hover tile highlight (single filled, translucent tile) ---

func clear_hover_tile() -> void:
	hover_instance.mesh = null

## Fills exactly one tile's footprint with a translucent color - used by the
## tile-edit plugin's hover preview so it reads as "this hex", not a floating
## marker. Depth-tested like everything else here, so it can never show
## through to the far side of the sphere.
func set_hover_tile(tile_idx: int, color: Color) -> void:
	if tile_idx < 0 or tile_idx >= _tile_inner_corners.size():
		clear_hover_tile()
		return
	var inner: PackedVector3Array = _tile_inner_corners[tile_idx]
	var n := inner.size()
	var r := base_radius * HOVER_RADIUS_SCALE
	var center_dir: Vector3 = tiles[tile_idx].direction.normalized()

	var positions := PackedVector3Array()
	positions.resize(n + 1)
	positions[0] = center_dir * r
	for k in n:
		positions[1 + k] = inner[k].normalized() * r

	var indices := PackedInt32Array()
	for k in n:
		indices.append(0)
		indices.append(1 + k)
		indices.append(1 + ((k + 1) % n))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_INDEX] = indices
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	array_mesh.surface_set_material(0, material)
	hover_instance.mesh = array_mesh

## --- Path overlay (small, rebuilt every hover frame) ---

func clear_path_overlay() -> void:
	overlay_instance.mesh = null

func set_path_overlay(tile_indices: PackedInt32Array) -> void:
	if tile_indices.is_empty() or _tile_outer_corners.is_empty():
		clear_path_overlay()
		return
	var positions := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for idx in tile_indices:
		if idx < 0 or idx >= _tile_outer_corners.size():
			continue
		_append_ring_quads(idx, positions, colors, indices)
	if positions.is_empty():
		clear_path_overlay()
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = false
	array_mesh.surface_set_material(0, material)
	overlay_instance.mesh = array_mesh

func _append_ring_quads(tile_idx: int, positions: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array) -> void:
	var outer: PackedVector3Array = _tile_outer_corners[tile_idx]
	var inner: PackedVector3Array = _tile_inner_corners[tile_idx]
	var n := outer.size()
	var r := base_radius * OVERLAY_RADIUS_SCALE
	for k in n:
		## _tile_outer_corners/_tile_inner_corners are cached at the base
		## (border) radius - re-project to the overlay's own radius here so
		## it actually sits above the border/fill layers instead of
		## coinciding with the border layer and z-fighting against it.
		var a_out: Vector3 = outer[k].normalized() * r
		var b_out: Vector3 = outer[(k + 1) % n].normalized() * r
		var a_in: Vector3 = inner[k].normalized() * r
		var b_in: Vector3 = inner[(k + 1) % n].normalized() * r
		var base := positions.size()
		positions.append(a_out)
		positions.append(b_out)
		positions.append(b_in)
		positions.append(a_in)
		for _i in 4:
			colors.append(PATH_OVERLAY_COLOR)
		indices.append(base)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base)
		indices.append(base + 2)
		indices.append(base + 3)

## --- Big two-layer mesh ---

func _build_visual_mesh() -> void:
	if tiles.is_empty() or _face_centroids.is_empty():
		return
	var center_count := tiles.size()
	var corner_count := _face_centroids.size()

	var border_positions := PackedVector3Array()
	border_positions.resize(center_count + corner_count)
	var border_colors := PackedColorArray()
	border_colors.resize(center_count + corner_count)

	for i in center_count:
		var tile: HexTile = tiles[i]
		border_positions[i] = tile.direction.normalized() * (base_radius * BORDER_RADIUS_SCALE)
		border_colors[i] = _border_color_for_tile(tile)
	for f in corner_count:
		var corner_dir: Vector3 = _face_centroids[f]
		border_positions[center_count + f] = corner_dir * (base_radius * BORDER_RADIUS_SCALE)
		border_colors[center_count + f] = _border_color_for_corner(corner_dir)

	var border_indices := PackedInt32Array()
	var fill_positions := PackedVector3Array()
	var fill_colors := PackedColorArray()
	var fill_uvs := PackedVector2Array()
	var fill_indices := PackedInt32Array()

	_tile_outer_corners.resize(center_count)
	_tile_inner_corners.resize(center_count)

	for i in center_count:
		var tile: HexTile = tiles[i]
		var n := tile.corner_face_indices.size()
		var pa: Vector3 = border_positions[i]
		var center_dir := tile.direction.normalized()

		var outer := PackedVector3Array()
		var inner := PackedVector3Array()
		outer.resize(n)
		inner.resize(n)
		for k in n:
			var corner_pos: Vector3 = border_positions[center_count + tile.corner_face_indices[k]]
			outer[k] = corner_pos
			inner[k] = pa.lerp(corner_pos, FILL_INSET)
		_tile_outer_corners[i] = outer
		_tile_inner_corners[i] = inner

		var fill_center := center_dir * (base_radius * FILL_RADIUS_SCALE)
		var fill_center_idx := fill_positions.size()
		fill_positions.append(fill_center)
		fill_colors.append(_fill_color_for_tile(tile))
		fill_uvs.append(_equirect_uv(center_dir))

		var fill_ring_start := fill_positions.size()
		for k in n:
			var inset_dir: Vector3 = inner[k].normalized()
			fill_positions.append(inset_dir * (base_radius * FILL_RADIUS_SCALE))
			fill_colors.append(_fill_color_for_tile(tile))
			fill_uvs.append(_equirect_uv(inset_dir))

		for k in n:
			var a := center_count + tile.corner_face_indices[k]
			var b := center_count + tile.corner_face_indices[(k + 1) % n]
			var pb: Vector3 = border_positions[a]
			var pc: Vector3 = border_positions[b]
			var flip: bool = (pb - pa).cross(pc - pa).dot(pa + pb + pc) >= 0.0
			var tri_b := a
			var tri_c := b
			if flip:
				tri_b = b
				tri_c = a
			border_indices.append(i)
			border_indices.append(tri_b)
			border_indices.append(tri_c)

			var fb := fill_ring_start + k
			var fc := fill_ring_start + ((k + 1) % n)
			var fill_b := fb
			var fill_c := fc
			if flip:
				fill_b = fc
				fill_c = fb
			fill_indices.append(fill_center_idx)
			fill_indices.append(fill_b)
			fill_indices.append(fill_c)

	var array_mesh := ArrayMesh.new()

	var border_arrays := []
	border_arrays.resize(Mesh.ARRAY_MAX)
	border_arrays[Mesh.ARRAY_VERTEX] = border_positions
	border_arrays[Mesh.ARRAY_COLOR] = border_colors
	border_arrays[Mesh.ARRAY_INDEX] = border_indices
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, border_arrays)

	var fill_arrays := []
	fill_arrays.resize(Mesh.ARRAY_MAX)
	fill_arrays[Mesh.ARRAY_VERTEX] = fill_positions
	fill_arrays[Mesh.ARRAY_COLOR] = fill_colors
	fill_arrays[Mesh.ARRAY_TEX_UV] = fill_uvs
	fill_arrays[Mesh.ARRAY_INDEX] = fill_indices
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fill_arrays)

	var st := SurfaceTool.new()
	st.create_from(array_mesh, 0)
	st.generate_normals()
	var border_arrays_final := st.commit_to_arrays()

	var st2 := SurfaceTool.new()
	st2.create_from(array_mesh, 1)
	st2.generate_normals()
	st2.generate_tangents()
	var fill_arrays_final := st2.commit_to_arrays()

	var combined := ArrayMesh.new()
	combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, border_arrays_final)
	combined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fill_arrays_final)

	var border_material := StandardMaterial3D.new()
	border_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	border_material.vertex_color_use_as_albedo = true
	combined.surface_set_material(0, border_material)

	var fill_material := StandardMaterial3D.new()
	fill_material.albedo_texture = texture_diffuse
	fill_material.roughness_texture = texture_roughness
	fill_material.normal_enabled = true
	fill_material.normal_texture = texture_normal
	fill_material.vertex_color_use_as_albedo = true
	fill_material.roughness = 1.0
	combined.surface_set_material(1, fill_material)

	mesh_instance.mesh = combined

func _border_color_for_corner(dir: Vector3) -> Color:
	var idx := find_nearest_tile_index(dir)
	if idx < 0:
		return BORDER_COLOR
	return _border_color_for_tile(tiles[idx])

func _equirect_uv(dir: Vector3) -> Vector2:
	var d := dir.normalized()
	return Vector2(0.5 + atan2(d.z, d.x) / TAU, 0.5 - asin(clampf(d.y, -1.0, 1.0)) / PI)
