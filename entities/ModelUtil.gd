class_name ModelUtil
extends RefCounted
## Shared helper for recoloring an instanced glTF model (used for both the
## in-world rover and its UI icon render).

static func apply_tint(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mesh_inst := node as MeshInstance3D
		var surf_count: int = mesh_inst.mesh.get_surface_count() if mesh_inst.mesh else 0
		for i in surf_count:
			var mat := mesh_inst.get_active_material(i)
			if mat is StandardMaterial3D:
				var dup: StandardMaterial3D = mat.duplicate()
				dup.albedo_color = dup.albedo_color * tint
				mesh_inst.set_surface_override_material(i, dup)
	for child in node.get_children():
		apply_tint(child, tint)

## Unlike apply_tint (multiplies the existing albedo, so a colored texture
## stays colored, just darker), this *replaces* albedo with a flat color and
## drops any albedo_texture - for props that need to genuinely read as a
## uniform color (e.g. matching decoration rocks to the moon's own gray)
## regardless of whatever the source asset's texture looked like.
static func set_flat_albedo(node: Node, color: Color) -> void:
	if node is MeshInstance3D:
		var mesh_inst := node as MeshInstance3D
		var surf_count: int = mesh_inst.mesh.get_surface_count() if mesh_inst.mesh else 0
		for i in surf_count:
			var mat := mesh_inst.get_active_material(i)
			if mat is StandardMaterial3D:
				var dup: StandardMaterial3D = mat.duplicate()
				dup.albedo_texture = null
				dup.albedo_color = color
				mesh_inst.set_surface_override_material(i, dup)
	for child in node.get_children():
		set_flat_albedo(child, color)

## Same idea as set_flat_albedo, but for props that should read as an actual
## chunk of terrain (craters) rather than a flat color - maps the given
## diffuse/roughness/normal textures onto the model instead of a solid tint.
static func apply_terrain_texture(node: Node, diffuse: Texture2D, roughness: Texture2D, normal: Texture2D) -> void:
	if node is MeshInstance3D:
		var mesh_inst := node as MeshInstance3D
		var surf_count: int = mesh_inst.mesh.get_surface_count() if mesh_inst.mesh else 0
		for i in surf_count:
			var mat := mesh_inst.get_active_material(i)
			if mat is StandardMaterial3D:
				var dup: StandardMaterial3D = mat.duplicate()
				dup.albedo_texture = diffuse
				dup.albedo_color = Color.WHITE
				dup.roughness_texture = roughness
				dup.roughness = 1.0
				if normal:
					dup.normal_enabled = true
					dup.normal_texture = normal
				mesh_inst.set_surface_override_material(i, dup)
	for child in node.get_children():
		apply_terrain_texture(child, diffuse, roughness, normal)

## Recursively sets `owner` on `node` and every descendant - `add_child()`
## alone never does this, and an unowned node is invisible to scene saving
## regardless of how deep it sits. Safe on a plain, freshly-built tree (see
## flatten_instance) where every node was made with `.new()`; do *not* use
## this on the un-flattened result of `PackedScene.instantiate()` - see
## flatten_instance's doc for why that specifically breaks.
static func own_recursive(node: Node, owner: Node) -> void:
	node.owner = owner
	for child in node.get_children():
		own_recursive(child, owner)

## Instantiates `scene_path` (e.g. a GLB import) purely to read its mesh
## data and per-mesh transforms, then throws that instance away and rebuilds
## an equivalent plain node tree from scratch (MeshInstance3D.new() +
## copied mesh/transform) - the same construction _instantiate_bug already
## used for the one decoration type that never had this bug.
##
## The naive approach - just calling scene.instantiate() and later
## recursively promoting ownership of its children (own_recursive) so a
## material override on one of them survives a save - looks like it works,
## but Godot's scene saver treats a promoted-but-still-instanced child as
## *both* part of the original instance definition *and* a separate override
## for the same node path. The next load can't reconcile the two and renames
## whichever it decides is "less nested", surfacing as a "Имя входящего узла
## конфликует..." error dialog and a scene that silently drifts further out
## of sync every time it's resaved. A plain node built here has no instance
## metadata at all, so there's nothing for the saver to conflict with -
## own_recursive on the result is then simple and correct.
static func flatten_instance(scene_path: String) -> Node3D:
	var scene: PackedScene = load(scene_path)
	var source := scene.instantiate()
	var root := Node3D.new()
	root.name = scene_path.get_file().get_basename()
	for mesh_inst in _mesh_instances(source):
		var flat := MeshInstance3D.new()
		flat.name = mesh_inst.name
		flat.mesh = mesh_inst.mesh
		flat.transform = _relative_transform(mesh_inst, source)
		root.add_child(flat)
	source.free()
	return root

## `node`'s transform relative to `ancestor`, composed from local `transform`
## values walking up the parent chain - unlike global_transform, this works
## on a node tree that was never added to the SceneTree at all (is_inside_
## tree() false the whole way up), which is exactly flatten_instance's case:
## global_transform silently returns identity (plus a logged error) there
## instead of raising, so using it would have quietly dropped every mesh's
## real offset instead of failing loudly.
static func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## Kenney models don't share one pivot convention - some are centered on
## their own origin, but several (e.g. hangar_roundGlass, hangar_largeA) have
## their origin sitting at a corner of their footprint instead of the middle,
## which - left uncorrected - reads as the whole building being visibly
## offset to one side of its tile even though the pivot itself is dead-on
## the tile center. This measures the model's real bounding box relative to
## `pivot` (an already-in-tree ancestor placed on the surface) and nudges
## `model` so it's centered in X/Z and its lowest point touches the pivot's
## origin (the surface point) in Y. Call after `pivot.add_child(model)`.
static func snap_to_base(model: Node3D, pivot: Node3D) -> void:
	var combined := compute_local_aabb(model, pivot)
	if combined.size != Vector3.ZERO:
		var center := combined.position + combined.size * 0.5
		model.position.x -= center.x
		model.position.y -= combined.position.y
		model.position.z -= center.z

## `model`'s own combined mesh bounds, measured relative to `pivot` (an
## already-in-tree ancestor - same requirement as snap_to_base). Shared by
## snap_to_base/compute_footprint_radius and anything else that needs to
## reason about a model's real size instead of guessing.
static func compute_local_aabb(model: Node3D, pivot: Node3D) -> AABB:
	var combined := AABB()
	var has_bounds := false
	var pivot_inverse := pivot.global_transform.affine_inverse()
	for mesh_inst in _mesh_instances(model):
		if mesh_inst.mesh == null:
			continue
		var rel: Transform3D = pivot_inverse * mesh_inst.global_transform
		var world_aabb: AABB = rel * mesh_inst.mesh.get_aabb()
		combined = world_aabb if not has_bounds else combined.merge(world_aabb)
		has_bounds = true
	return combined

## Rough horizontal "radius" of `model`'s own footprint (half its largest
## X/Z extent). Lets a decoration auto-fit itself to a target size (e.g. a
## crater scaled to cover a whole hex tile) instead of using a guessed
## constant that only looks right at one particular scale.
static func compute_footprint_radius(model: Node3D, pivot: Node3D) -> float:
	var aabb := compute_local_aabb(model, pivot)
	return maxf(aabb.size.x, aabb.size.z) * 0.5

static func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
