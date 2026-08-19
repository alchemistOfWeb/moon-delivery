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
	if has_bounds:
		var center := combined.position + combined.size * 0.5
		model.position.x -= center.x
		model.position.y -= combined.position.y
		model.position.z -= center.z

static func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
