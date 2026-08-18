class_name HexSphereBuilder
extends RefCounted
## Builds a hex/pentagon tile grid from a subdivided icosphere: every
## icosphere VERTEX becomes one tile (this is the "dual mesh" / Goldberg
## polyhedron construction - the 12 original icosahedron vertices end up
## with 5 neighbors each, i.e. pentagons; every other vertex has 6, i.e.
## hexagons). Every icosphere FACE becomes one corner point shared by
## exactly the 3 tiles around it, so tiles built from this topology tile the
## sphere with no cracks or overlaps.

static func build(subdivisions: int) -> Dictionary:
	var topo := IcosphereBuilder.build(subdivisions)
	var vertices: Array = topo["vertices"]
	var faces: Array = topo["faces"]

	var neighbor_sets: Array = []
	var faces_per_vertex: Array = []
	neighbor_sets.resize(vertices.size())
	faces_per_vertex.resize(vertices.size())
	for i in vertices.size():
		neighbor_sets[i] = {}
		faces_per_vertex[i] = []

	for face_idx in faces.size():
		var f: Vector3i = faces[face_idx]
		var idxs := [f.x, f.y, f.z]
		for k in 3:
			var a: int = idxs[k]
			var b: int = idxs[(k + 1) % 3]
			neighbor_sets[a][b] = true
			neighbor_sets[b][a] = true
			faces_per_vertex[a].append(face_idx)

	var face_centroids: Array[Vector3] = []
	face_centroids.resize(faces.size())
	for face_idx in faces.size():
		var f: Vector3i = faces[face_idx]
		face_centroids[face_idx] = ((vertices[f.x] + vertices[f.y] + vertices[f.z]) / 3.0).normalized()

	var tiles: Array[HexTile] = []
	for i in vertices.size():
		var tile := HexTile.new()
		tile.direction = vertices[i]
		tile.neighbor_indices = PackedInt32Array(neighbor_sets[i].keys())
		tile.corner_face_indices = _ordered_corner_faces(vertices[i], faces_per_vertex[i], face_centroids)
		tiles.append(tile)

	return {"tiles": tiles, "face_centroids": face_centroids}

## Sorts the faces touching this vertex by angle around it, so connecting
## their centroids in order traces a proper (non-self-intersecting) polygon.
static func _ordered_corner_faces(center: Vector3, touching_face_indices: Array, face_centroids: Array[Vector3]) -> PackedInt32Array:
	var normal := center.normalized()
	var arbitrary := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var tangent := normal.cross(arbitrary).normalized()
	var bitangent := normal.cross(tangent).normalized()

	var entries: Array = []
	for face_idx in touching_face_indices:
		var centroid: Vector3 = face_centroids[face_idx]
		var angle: float = atan2(centroid.dot(bitangent), centroid.dot(tangent))
		entries.append([angle, face_idx])
	entries.sort_custom(func(a, b): return a[0] < b[0])

	var result := PackedInt32Array()
	for e in entries:
		result.append(e[1])
	return result
