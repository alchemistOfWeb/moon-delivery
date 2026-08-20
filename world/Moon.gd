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

const FILL_INSET := 0.91
const BORDER_RADIUS_SCALE := 1.0
const FILL_RADIUS_SCALE := 1.006
const HOVER_RADIUS_SCALE := 1.010
const OVERLAY_RADIUS_SCALE := 1.014

## Purely cosmetic per-tile props the moon_sculpt brush can paint (see
## HexTile.visual_variant) - a placeholder GLB per variant reused from the
## existing Kenney space kit rather than new art. The BUGS_* variants are
## handled separately (see BUG_MESH_PATH/BUG_PALETTE_PATH and
## _instantiate_bug) - they're plain .obj Meshes, not PackedScenes.
const DECORATION_MODELS := {
	HexTile.VisualVariant.MOUNTAIN: "res://assets/kenney_space_kit/Models/GLTF format/rock_largeA.glb",
	HexTile.VisualVariant.TALL_MOUNTAINS: "res://assets/kenney_space_kit/Models/GLTF format/rock_crystalsLargeA.glb",
	HexTile.VisualVariant.CRATERS: "res://assets/kenney_space_kit/Models/GLTF format/crater.glb",
	HexTile.VisualVariant.BIG_CRATER: "res://assets/kenney_space_kit/Models/GLTF format/craterLarge.glb",
}
## One creature (Monster #53 from the CC0 monsters_pack), three color
## variants - not different species, just different colors of the same
## model. Picking one paints that color uniformly across the tile, never
## mixed with another. The source palette is a near-grayscale 3-color
## swatch (body/shading/eyes), so a plain albedo_color multiply recolors it
## cleanly - see _instantiate_bug.
const BUG_MESH_PATH := "res://assets/monsters_pack/3D Models/Monster #53.obj"
const BUG_PALETTE_PATH := "res://assets/monsters_pack/UV Textures/Normal Colors/Monster #53 Normal Color Palette.png"
const BUG_TINT := {
	HexTile.VisualVariant.BUGS_RED: Color(0.85, 0.16, 0.16),
	HexTile.VisualVariant.BUGS_YELLOW: Color(0.9, 0.78, 0.12),
	HexTile.VisualVariant.BUGS_PURPLE: Color(0.58, 0.2, 0.78),
}
## Every variant auto-fits to a target footprint (fraction of the tile's own
## inradius, see _tile_radius_estimate) instead of a fixed guessed scale -
## Kenney's models don't share one size convention, so a hardcoded number
## for one would be wrong for another, and wrong again on a differently
## subdivided planet. 1.0 (BIG_CRATER) means "about as wide as the tile
## itself"; the rest are deliberately smaller so several fit without
## overlapping too much.
const DECORATION_TARGET_FOOTPRINT_FRACTION := {
	HexTile.VisualVariant.MOUNTAIN: 0.55,
	HexTile.VisualVariant.TALL_MOUNTAINS: 0.5,
	HexTile.VisualVariant.CRATERS: 0.28,
	HexTile.VisualVariant.BIG_CRATER: 0.95,
	HexTile.VisualVariant.BUGS_RED: 0.12,
	HexTile.VisualVariant.BUGS_YELLOW: 0.12,
	HexTile.VisualVariant.BUGS_PURPLE: 0.12,
}
## How many copies of the model populate_decoration scatters across one
## tile - variants missing here get exactly one, dead-center.
const DECORATION_COUNTS := {
	HexTile.VisualVariant.CRATERS: 3,
	HexTile.VisualVariant.BUGS_RED: 4,
	HexTile.VisualVariant.BUGS_YELLOW: 4,
	HexTile.VisualVariant.BUGS_PURPLE: 4,
}
## How far (as a fraction of the tile's own inradius) scattered copies sit
## from tile-center - deliberately conservative, well short of the tile's
## edge, not just "as far as technically fits".
const DECORATION_SCATTER_FRACTION := 0.4
## How much of a crater's own height to lift it back up by after
## snap_to_base buries it rim-and-all (see populate_decoration) - as a
## fraction of the model's height, so it scales with whatever size the
## auto-fit landed on instead of a fixed distance.
const CRATER_LIFT_FRACTION := 0.5
## Same idea for the bug species - snap_to_base's "lowest point on the
## ground" reading leaves them mostly sunk in; lift by 60% of their own
## height so they read as standing on the surface.
const BUG_LIFT_FRACTION := 0.6
## Flat replacement albedo (no multiply - Kenney's rock textures have their
## own baked color, so tinting alone wouldn't get them to a clean gray) for
## the mountain variants, matching the moon dust's own tone (see
## Moon.BORDER_COLOR). Craters use the moon's own terrain textures instead
## (see populate_decoration) so they read as an actual chunk of ground
## rather than a flat-colored prop; bugs keep their own (pre-baked) color.
const MOON_GRAY := Color(0.76, 0.76, 0.79)
const DECORATION_TINT := {
	HexTile.VisualVariant.MOUNTAIN: MOON_GRAY,
	HexTile.VisualVariant.TALL_MOUNTAINS: MOON_GRAY,
}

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
var _passability_highlight_active: bool = false
var _visual_dirty: bool = false

func _ready() -> void:
	if tiles.is_empty():
		_regenerate_topology()
	else:
		_recompute_face_centroids()
	_connect_tile_signals()
	rebuild()

## The tile-edit plugin used to call rebuild() directly on every single
## slider tick / every tile touched by a paint stroke - a full mesh regen
## each time, which is what made editing risk/passability on a
## several-thousand-tile planet (Medium+) crawl. mark_dirty() schedules a
## rebuild for the *next frame* instead, so many rapid edits in the same
## frame (a dragged slider, a brush stroke touching dozens of tiles) collapse
## into a single rebuild - still visually instant, just no longer repeated
## hundreds of times for one drag gesture.
func _process(_delta: float) -> void:
	if _visual_dirty:
		_visual_dirty = false
		rebuild()

## Public: use this (not rebuild() directly) from anything that might touch
## several tiles in the same frame - the tile-edit plugin, a paint brush.
func mark_dirty() -> void:
	_visual_dirty = true

## Public so callers that need the mesh updated *this* frame (rare - most
## callers should prefer mark_dirty()) still can.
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
		if tile and not tile.changed.is_connected(mark_dirty):
			tile.changed.connect(mark_dirty)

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

## --- Tile decorations (see HexTile.visual_variant) ---
## Moon only knows how to build/name/find these; add_child/remove_child and
## undo/redo are the moon_sculpt plugin's job (like "Add settlement"), so a
## painted decoration stays a normal, undoable scene edit.

func decoration_name_for_tile(tile_idx: int) -> String:
	return "Decoration%d" % tile_idx

func get_decoration(tile_idx: int) -> Node3D:
	return get_node_or_null(decoration_name_for_tile(tile_idx)) as Node3D

## Builds (but does not attach, and doesn't populate with a model yet) an
## empty pivot for `tile_idx`'s decoration, positioned at the tile's surface
## point and oriented to its outward normal. Split from populate_decoration()
## because ModelUtil.snap_to_base needs a *resolved* global_transform to
## measure against, which only exists once the pivot is actually in the
## scene tree - the caller must add_child() this first.
##
## Deliberately does *not* use get_surface_point() (entities like rovers
## anchor there, at the border layer's radius) - the ground a decoration
## should sit on is the *visible* terrain, the fill layer drawn on top of
## the border at FILL_RADIUS_SCALE. That gap is only ~0.6% of base_radius,
## but craters/bugs auto-fit to a small footprint and end up genuinely short
## after scaling, so on a bigger planet (a bigger absolute gap) it was
## enough to read as sunk into the ground even though each decoration's own
## lift math was already correct relative to *its* anchor point.
func build_decoration_pivot(tile_idx: int) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = decoration_name_for_tile(tile_idx)
	var tile: HexTile = tiles[tile_idx]
	var pos := tile.direction.normalized() * (base_radius * FILL_RADIUS_SCALE)
	var normal := tile.direction.normalized()
	var arbitrary := Vector3.RIGHT if absf(normal.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var forward := normal.cross(arbitrary).normalized()
	pivot.transform = Transform3D(Basis.looking_at(forward, normal), pos)
	return pivot

## Fills an already-in-tree pivot (see build_decoration_pivot) with the
## actual model(s) for `variant`. Every copy gets its own "slot" sub-pivot
## placed at its final scatter position *first*; the model is then parented
## under that slot and snap_to_base'd relative to *it* - critically, this
## means rotating a copy for variety means rotating the slot (which the
## model is now correctly centered under), not the model itself. Kenney's
## crater/alien meshes carry a large built-in offset from their own node
## origin (an export artifact - see class doc), so rotating the model
## in place would swing that off-center geometry through a wide arc instead
## of spinning it in place, which is what was flinging props outside the
## tile and rendering them as distorted slivers.
##
## Scale is likewise never a guessed constant: every variant auto-fits to a
## target footprint that's a fixed fraction of the tile's own inradius (see
## DECORATION_TARGET_FOOTPRINT_FRACTION), so it looks right regardless of
## the source model's native size or how big this particular tile is.
func populate_decoration(pivot: Node3D, tile_idx: int, variant: HexTile.VisualVariant) -> void:
	if variant == HexTile.VisualVariant.NONE:
		return
	var is_bug := BUG_TINT.has(variant)
	if not is_bug and not DECORATION_MODELS.has(variant):
		return
	var count: int = DECORATION_COUNTS.get(variant, 1)
	var tile_inradius := _tile_radius_estimate(tile_idx) * 0.87
	var tint: Color = DECORATION_TINT.get(variant, Color.WHITE)
	var target_footprint: float = tile_inradius * float(DECORATION_TARGET_FOOTPRINT_FRACTION.get(variant, 0.5))

	for i in count:
		var slot := Node3D.new()
		slot.name = "Prop%d" % i
		pivot.add_child(slot)
		slot.owner = pivot.owner
		if count > 1:
			## Fixed, not random: the same tile always lays out its copies
			## the same way (no re-rolling on every rebuild/undo/redo).
			var angle := TAU * float(i) / float(count)
			var r := tile_inradius * DECORATION_SCATTER_FRACTION
			slot.position = Vector3(cos(angle) * r, 0.0, sin(angle) * r)
			slot.rotation.y = angle

		var model: Node3D
		if is_bug:
			model = _instantiate_bug(variant)
		else:
			## Not scene.instantiate() - that would keep model tied to the
			## source GLB's own instance metadata, which conflicts with a
			## saved material override on its children (see
			## ModelUtil.flatten_instance). Rock/crater decorations get a
			## plain, ownership-clean node tree instead, exactly like bugs
			## already did.
			model = ModelUtil.flatten_instance(DECORATION_MODELS[variant])
		slot.add_child(model)
		ModelUtil.own_recursive(model, pivot.owner)

		var native_footprint := ModelUtil.compute_footprint_radius(model, slot)
		if native_footprint > 0.001:
			model.scale = Vector3.ONE * (target_footprint / native_footprint)
		ModelUtil.snap_to_base(model, slot)

		if variant == HexTile.VisualVariant.CRATERS or variant == HexTile.VisualVariant.BIG_CRATER:
			## Craters aren't sat-on-top props like a rock or building - the
			## mesh *is* a impact bowl, modeled with its rim near the middle
			## of its own height and the deep part below that. snap_to_base's
			## "lowest point touches the ground" assumption buries almost the
			## whole thing; lift it back up so the rim actually reads as
			## sitting on the surface instead of a sliver poking out of a hole.
			var height: float = ModelUtil.compute_local_aabb(model, slot).size.y
			model.position.y += height * CRATER_LIFT_FRACTION
		elif is_bug:
			## Same "mostly sunk in" problem as craters, different fix amount.
			var height: float = ModelUtil.compute_local_aabb(model, slot).size.y
			model.position.y += height * BUG_LIFT_FRACTION

		if variant == HexTile.VisualVariant.CRATERS or variant == HexTile.VisualVariant.BIG_CRATER:
			ModelUtil.apply_terrain_texture(model, texture_diffuse, texture_roughness, texture_normal)
		elif tint != Color.WHITE:
			ModelUtil.set_flat_albedo(model, tint)

## BUG_MESH_PATH is a plain .obj Mesh from the monsters_pack CC0 set, not a
## glTF scene, so it needs manually wrapping in a MeshInstance3D - and
## manually materialing, since a bare .obj import has none. `variant` only
## picks the tint color (see BUG_TINT); every color uses the same mesh.
func _instantiate_bug(variant: HexTile.VisualVariant) -> Node3D:
	var instance := MeshInstance3D.new()
	instance.mesh = load(BUG_MESH_PATH)
	var material := StandardMaterial3D.new()
	material.albedo_texture = load(BUG_PALETTE_PATH)
	material.albedo_color = BUG_TINT.get(variant, Color.WHITE)
	instance.set_surface_override_material(0, material)
	return instance

## Average distance from a tile's center to its own corners - a rough
## "how big is this hex, in world units" figure, used to scatter multi-prop
## decorations across the tile and to auto-fit BIG_CRATER to it.
func _tile_radius_estimate(tile_idx: int) -> float:
	if tile_idx < 0 or tile_idx >= _tile_outer_corners.size():
		return base_radius * 0.05
	var corners: PackedVector3Array = _tile_outer_corners[tile_idx]
	if corners.is_empty():
		return base_radius * 0.05
	var center: Vector3 = tiles[tile_idx].direction.normalized() * base_radius
	var total := 0.0
	for c in corners:
		total += center.distance_to(c)
	return total / corners.size()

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

## --- Risk/passability bucket highlight (whole sphere, rebuilt only on
## select/deselect) --- risk is also used in-game (rover selected); the
## passability map is editor/dev-mode only (see moon_sculpt_plugin.gd). The
## two are mutually exclusive - each setter turns the other off.

func set_risk_highlight(active: bool) -> void:
	_risk_highlight_active = active
	if active:
		_passability_highlight_active = false
	_build_visual_mesh()

## Whether painting risk/passability values right now would actually change
## anything on screen - see moon_sculpt_plugin.gd, which uses these to skip
## mark_dirty() (and the full-sphere mesh rebuild it schedules) while neither
## highlight is being shown, since a plain passability/risk edit doesn't
## touch the mesh at all unless one of these is active (see
## _fill_color_for_tile/_border_color_for_tile below).
func is_risk_highlight_active() -> bool:
	return _risk_highlight_active

func is_passability_highlight_active() -> bool:
	return _passability_highlight_active

func set_passability_highlight(active: bool) -> void:
	_passability_highlight_active = active
	if active:
		_risk_highlight_active = false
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

static func passability_bucket_color(passability_percent: float) -> Color:
	if passability_percent <= 0.0:
		return IMPASSABLE_HIGHLIGHT_COLOR
	elif passability_percent < 50.0:
		return Color(0.88, 0.16, 0.14)
	elif passability_percent < 90.0:
		return Color(0.95, 0.55, 0.12)
	else:
		return Color(0.25, 0.82, 0.32)

func _fill_color_for_tile(tile: HexTile) -> Color:
	if _risk_highlight_active:
		if tile.is_impassable():
			return IMPASSABLE_HIGHLIGHT_COLOR
		return risk_bucket_color(tile.risk)
	if _passability_highlight_active:
		return passability_bucket_color(tile.passability)
	return Color(1, 1, 1)

func _border_color_for_tile(tile: HexTile) -> Color:
	if not _risk_highlight_active and not _passability_highlight_active:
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
