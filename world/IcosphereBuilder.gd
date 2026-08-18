class_name IcosphereBuilder
extends RefCounted
## Builds icosphere topology (unit directions + triangle indices + unique edges).
## Shared by Moon (visual mesh, high subdivision) and NavGraph (pathfinding
## graph, low subdivision) so both sample the same kind of surface grid.

static func build(subdivisions: int) -> Dictionary:
	var verts: Array[Vector3] = _base_vertices()
	var faces: Array[Vector3i] = _base_faces()
	var midpoint_cache: Dictionary = {}

	for _s in subdivisions:
		var new_faces: Array[Vector3i] = []
		for f in faces:
			var a := _midpoint(verts, midpoint_cache, f.x, f.y)
			var b := _midpoint(verts, midpoint_cache, f.y, f.z)
			var c := _midpoint(verts, midpoint_cache, f.z, f.x)
			new_faces.append(Vector3i(f.x, a, c))
			new_faces.append(Vector3i(f.y, b, a))
			new_faces.append(Vector3i(f.z, c, b))
			new_faces.append(Vector3i(a, b, c))
		faces = new_faces

	var edge_set: Dictionary = {}
	for f in faces:
		_add_edge(edge_set, f.x, f.y)
		_add_edge(edge_set, f.y, f.z)
		_add_edge(edge_set, f.z, f.x)

	return {"vertices": verts, "faces": faces, "edges": edge_set.keys()}

static func _midpoint(verts: Array[Vector3], cache: Dictionary, a: int, b: int) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if cache.has(key):
		return cache[key]
	var mid: Vector3 = ((verts[a] + verts[b]) * 0.5).normalized()
	verts.append(mid)
	var idx := verts.size() - 1
	cache[key] = idx
	return idx

static func _add_edge(edge_set: Dictionary, a: int, b: int) -> void:
	edge_set[Vector2i(mini(a, b), maxi(a, b))] = true

static func _base_vertices() -> Array[Vector3]:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	for i in v.size():
		v[i] = v[i].normalized()
	return v

static func _base_faces() -> Array[Vector3i]:
	return [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]
