extends ModuleTest
## A rounded box is the size asked, faces outward all round, and is shared between boxes alike.

func run_tests() -> void:
	var size := Vector3(1.2, 0.4, 0.8)
	var mesh := SoftBox.mesh(size)
	check(mesh.get_aabb().size.is_equal_approx(size), "it fills the box it stands for (%s)" % mesh.get_aabb().size)
	check(SoftBox.mesh(size) == mesh, "the same size is the same mesh")
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var inward := 0
	for i in range(0, index.size(), 3):
		var a := verts[index[i]]
		var b := verts[index[i + 1]]
		var c := verts[index[i + 2]]
		if (c - a).cross(b - a).dot(a + b + c) <= 0.0:   # (front faces wind clockwise)
			inward += 1
	check(index.size() / 3 == 44 and inward == 0, "44 triangles, none facing in (%d of %d)" % [inward, index.size() / 3])
