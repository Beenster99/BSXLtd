class_name SoftBox
extends RefCounted
## A box with rounded edges, for anything built from plain boxes in code: a real edge is never
## sharp, and the rounding is what catches a line of light along it. The same 24 vertices as a
## BoxMesh. Meshes are shared by size, so the same box drawn twice costs one mesh.

## The rounding: this much of the thinnest side, at most EDGE_MAX (m).
const EDGE := 0.14
const EDGE_MAX := 0.05
## Set on the mesh: its size, for checks that ask a BoxMesh (the flicker check's solids).
const SIZE_META := &"gfx_box_size"

static var _made: Dictionary = {}


static func mesh(size: Vector3) -> ArrayMesh:
	var key := size.snapped(Vector3.ONE * 0.0001)
	if not _made.has(key):
		_made[key] = _make(size)
	return _made[key]


static func _make(size: Vector3) -> ArrayMesh:
	var h := size * 0.5
	var edge := minf(minf(size.x, minf(size.y, size.z)) * EDGE, EDGE_MAX)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()
	# A corner's three vertices, one on each face it touches: corner * 3 + axis.
	for c in 8:
		var s := Vector3(1.0 if c & 1 else -1.0, 1.0 if c & 2 else -1.0, 1.0 if c & 4 else -1.0)
		for axis in 3:
			var v := s * (h - Vector3.ONE * edge)
			v[axis] = s[axis] * h[axis]
			var n := Vector3.ZERO
			n[axis] = s[axis]
			verts.append(v)
			normals.append(n)
	for axis in 3:
		var u := 1 << ((axis + 1) % 3)
		var w := 1 << ((axis + 2) % 3)
		var p := (axis + 1) % 3
		var q := (axis + 2) % 3
		for side in 2:   # the faces
			var c := side << axis
			_quad(index, verts, normals, [c * 3 + axis, (c | u) * 3 + axis, (c | u | w) * 3 + axis, (c | w) * 3 + axis])
		for a in 2:   # the edges along this axis
			for b in 2:
				var c0 := (a << p) | (b << q)
				var c1 := c0 | (1 << axis)
				_quad(index, verts, normals, [c0 * 3 + p, c1 * 3 + p, c1 * 3 + q, c0 * 3 + q])
	for c in 8:
		_tri(index, verts, normals, c * 3, c * 3 + 1, c * 3 + 2)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = index
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.set_meta(SIZE_META, size)
	return out


static func _quad(index: PackedInt32Array, verts: PackedVector3Array, normals: PackedVector3Array, q: Array[int]) -> void:
	_tri(index, verts, normals, q[0], q[1], q[2])
	_tri(index, verts, normals, q[0], q[2], q[3])


## Wound to face the way its corners' normals do (Godot's front faces run clockwise).
static func _tri(index: PackedInt32Array, verts: PackedVector3Array, normals: PackedVector3Array, a: int, b: int, c: int) -> void:
	var flat := (verts[b] - verts[a]).cross(verts[c] - verts[a])
	if flat.dot(normals[a] + normals[b] + normals[c]) > 0.0:
		index.append_array([a, c, b])
	else:
		index.append_array([a, b, c])
