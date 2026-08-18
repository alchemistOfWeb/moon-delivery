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
