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

## Kenney models don't share one pivot convention (some sit on their base,
## some are centered) - this measures the model's real bounding box relative
## to `pivot` (an already-in-tree ancestor placed on the surface) and nudges
## `model` up/down so its lowest point touches the pivot's origin, i.e. the
## surface point. Call after `pivot.add_child(model)`.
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
		model.position.y -= combined.position.y

static func _mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		result.append(node)
	for child in node.get_children():
		result.append_array(_mesh_instances(child))
	return result
