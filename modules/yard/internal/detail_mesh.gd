extends RefCounted
## Small fittings drawn as a few merged meshes (the room detail pass, beenster 20 Nov: "bring
## them up to Void Salvage standards"). Thousands of seams, bolts, brackets and grilles would
## be thousands of nodes as Kit boxes; here they gather by material and by 8 m cell, then
## `commit` makes one MeshInstance3D per material and cell (or `build_mesh` one mesh with a
## surface per material, for a prop drawn many times). Presentation only: no collision.
##
## Boxes have rounded edges (23 Dec: "maximise the engine"): a real edge is never sharp, and the
## rounding is what catches a line of light along it. A rounded box has the same 24 vertices as
## a plain one. Anything thinner than BEVEL_FROM stays plain.

const CELL := 8.0
## Boxes at least this thick (m) get rounded edges: BEVEL of their thinnest side, up to BEVEL_MAX.
const BEVEL_FROM := 0.03
const BEVEL := 0.14
const BEVEL_MAX := 0.05

## The cell this mesher gathers by (m): CELL indoors; the dock's open frames take bigger.
var cell := CELL
## Off: every box plain (seams laid flush, tiles that must meet without a groove).
var rounded := true

var _parts: Dictionary = {}   # "mat_id/cx/cz" -> Batch
var _mats: Dictionary = {}    # material -> id
var count := 0                # shapes added
var boxes: Array[AABB] = []   # every shape's bounds (station space), for the tests


class Batch:
	var mat: Material
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = verts
		a[Mesh.ARRAY_NORMAL] = normals
		a[Mesh.ARRAY_INDEX] = index
		return a


# A box's vertices are corner * 3 + axis (each corner once per face it is on); these index them.
static var _box_index: PackedInt32Array   # the six faces
static var _bevel_index: PackedInt32Array # the faces, the twelve edges and the eight corners


## A box `size` at `centre`, turned by `basis` (station space).
func box(mat: Material, size: Vector3, centre: Vector3, basis := Basis.IDENTITY) -> void:
	var b := _batch(mat, centre)
	var h := size * 0.5
	boxes.append(Transform3D(basis, centre) * AABB(-h, size))
	var thin := minf(size.x, minf(size.y, size.z))
	var bevel := minf(thin * BEVEL, BEVEL_MAX) if rounded and thin >= BEVEL_FROM else 0.0
	if _box_index.is_empty():
		_make_indices()
	var from := b.verts.size()
	var axes: Array[Vector3] = [basis.x.normalized(), basis.y.normalized(), basis.z.normalized()]
	for c in 8:
		var s := Vector3(1.0 if c & 1 else -1.0, 1.0 if c & 2 else -1.0, 1.0 if c & 4 else -1.0)
		var full := s * h
		var inset := s * (h - Vector3.ONE * bevel)
		b.verts.append(centre + basis * Vector3(full.x, inset.y, inset.z))
		b.verts.append(centre + basis * Vector3(inset.x, full.y, inset.z))
		b.verts.append(centre + basis * Vector3(inset.x, inset.y, full.z))
		b.normals.append(axes[0] * s.x)
		b.normals.append(axes[1] * s.y)
		b.normals.append(axes[2] * s.z)
	for i: int in (_bevel_index if bevel > 0.0 else _box_index):
		b.index.append(from + i)
	count += 1


## A box between corners `a` and `b` (station space, axis-aligned).
func span(mat: Material, a: Vector3, b: Vector3) -> void:
	box(mat, (b - a).abs(), (a + b) * 0.5)


## A square bar `size` across (x, y) from `a` to `b`.
func bar(mat: Material, a: Vector3, b: Vector3, size: Vector2, up := Vector3.UP) -> void:
	var d := b - a
	if d.length() < 0.001:
		return
	var dir := d.normalized()
	var u := up if absf(dir.dot(up)) < 0.98 else (Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.BACK)
	box(mat, Vector3(size.x, size.y, d.length()), (a + b) * 0.5, Basis.looking_at(dir, u))


## A round bar or pipe from `a` to `b`, `radius` m, `sides` faces round; `caps` closes its ends.
func rod(mat: Material, a: Vector3, b: Vector3, radius: float, sides := 8, caps := false) -> void:
	cone(mat, a, b, radius, radius, sides, caps)


## A round bar tapering from radius `ra` at `a` to `rb` at `b`.
func cone(mat: Material, a: Vector3, b: Vector3, ra: float, rb: float, sides := 12, caps := true) -> void:
	var axis := b - a
	if axis.length() < 0.001:
		return
	var p := _batch(mat, (a + b) * 0.5)
	boxes.append(AABB(a, Vector3.ZERO).expand(b).grow(maxf(ra, rb)))
	var w := axis.normalized()
	var f := _frame(w)
	_tube(p, [a, b], [f, f], [ra, rb], sides, (ra - rb) / axis.length())
	if caps:
		_cap(p, a, -w, f, ra, sides)
		_cap(p, b, w, f, rb, sides)
	count += 1


## A flat round plate or drum at `at`, its axis along `normal`, with rounded rims.
func drum(mat: Material, at: Vector3, normal: Vector3, radius: float, depth: float, sides := 20) -> void:
	var n := normal.normalized()
	var r := minf(minf(depth * 0.25, radius * 0.2), 0.03)
	lathe(mat, at - n * depth * 0.5, n, [Vector2(0, 0), Vector2(radius - r, 0), Vector2(radius, r), Vector2(radius, depth - r), Vector2(radius - r, depth), Vector2(0, depth)], sides)


## A shape turned about the axis `normal` from `at`: `shape` is (radius, distance along) points,
## in order along the axis. Each stretch is shaded flat along the profile and smooth round it.
func lathe(mat: Material, at: Vector3, normal: Vector3, shape: Array, sides := 16) -> void:
	var profile: Array[Vector2] = []
	profile.assign(shape)
	var w := normal.normalized()
	var p := _batch(mat, at)
	var f := _frame(w)
	var far := 0.0
	var wide := 0.0
	for q in profile:
		far = maxf(far, absf(q.y))
		wide = maxf(wide, q.x)
	boxes.append(AABB(at, Vector3.ZERO).expand(at + w * far).grow(wide))
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		if a.is_equal_approx(b):
			continue
		var n2 := Vector2(b.y - a.y, a.x - b.x).normalized()   # (out, along)
		var from := p.verts.size()
		for s in sides + 1:
			var ang := TAU * s / sides
			var out := f.x * cos(ang) + f.y * sin(ang)
			p.verts.append(at + out * a.x + w * a.y)
			p.verts.append(at + out * b.x + w * b.y)
			var n := (out * n2.x + w * n2.y).normalized()
			p.normals.append(n)
			p.normals.append(n)
		_strip(p, from, sides)
	count += 1


## A pipe through the points of `line`, its corners bent round at `bend` m (0: as tight as it takes).
func pipe(mat: Material, line: Array, radius: float, sides := 10, bend := 0.0) -> void:
	var points: Array[Vector3] = []
	points.assign(line)
	if points.size() < 2:
		return
	var turn := bend if bend > 0.0 else radius * 2.5
	var path: Array[Vector3] = [points[0]]
	for i in range(1, points.size() - 1):
		var q := points[i]
		var back := points[i - 1] - q
		var on := points[i + 1] - q
		var r := minf(turn, minf(back.length(), on.length()) * 0.49)
		var p0 := q + back.normalized() * r
		var p1 := q + on.normalized() * r
		for s in 5:
			var t := s / 4.0
			path.append(p0.lerp(q, t).lerp(q.lerp(p1, t), t))
	path.append(points[points.size() - 1])
	curve(mat, path, radius, sides)


## A round line through every point of `line` as it is (a hose, a cable, a bent pipe).
func curve(mat: Material, line: Array, radius: float, sides := 8) -> void:
	var path: Array[Vector3] = []
	path.assign(line)
	if path.size() < 2:
		return
	var mid := AABB(path[0], Vector3.ZERO)
	for q in path:
		mid = mid.expand(q)
	var p := _batch(mat, mid.get_center())
	boxes.append(mid.grow(radius))
	var frames: Array[Basis] = []
	var radii: Array[float] = []
	var last := Vector3.ZERO
	var side := Vector3.ZERO
	for i in path.size():
		var dir := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if i == 0:
			side = _frame(dir).x
		else:   # carried along without twisting
			side = (Quaternion(last, dir) * side).normalized() if last.dot(dir) > -0.999 else side
		last = dir
		frames.append(Basis(side, dir.cross(side).normalized(), dir))
		radii.append(radius)
	_tube(p, path, frames, radii, sides, 0.0)
	count += 1


## A line hanging between `a` and `b`, sagging `sag` m (along `down`) in the middle.
func hose(mat: Material, a: Vector3, b: Vector3, sag: float, radius: float, sides := 8, steps := 12, down := Vector3.DOWN) -> void:
	var path: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / steps
		path.append(a.lerp(b, t) + down * sag * 4.0 * t * (1.0 - t))
	curve(mat, path, radius, sides)


## An I-beam from `a` to `b`: `size` (flange width, depth), its web standing along `up`.
func i_beam(mat: Material, a: Vector3, b: Vector3, size: Vector2, up := Vector3.UP) -> void:
	var dir := (b - a).normalized()
	var u := up if absf(dir.dot(up)) < 0.98 else Vector3.RIGHT
	var v := (u - dir * u.dot(dir)).normalized()
	var t := maxf(size.y * 0.09, 0.012)
	for s: float in [-1.0, 1.0]:
		bar(mat, a + v * s * (size.y - t) * 0.5, b + v * s * (size.y - t) * 0.5, Vector2(size.x, t), u)
	bar(mat, a, b, Vector2(t * 0.8, size.y - t * 1.8), u)


## A six-sided bolt head on a surface at `at`, standing `height` m along `normal`.
func bolt(mat: Material, at: Vector3, normal: Vector3, radius: float, height: float) -> void:
	cone(mat, at, at + normal.normalized() * height, radius, radius * 0.88, 6)


## A ring of `n` bolts round `at`, `ring` m out.
func bolt_ring(mat: Material, at: Vector3, normal: Vector3, ring: float, n: int, radius: float, height: float) -> void:
	var f := _frame(normal.normalized())
	for i in n:
		var a := TAU * i / n
		bolt(mat, at + (f.x * cos(a) + f.y * sin(a)) * ring, normal, radius, height)


## A flat plate cut to `outline` (points in the plane of `basis`' x and y, either way round),
## `depth` m thick along its z, centred on `at`. Convex outlines only.
func plate(mat: Material, outline: PackedVector2Array, depth: float, at: Vector3, basis := Basis.IDENTITY) -> void:
	if outline.size() < 3:
		return
	var o := outline.duplicate()
	if not Geometry2D.is_polygon_clockwise(o):
		o.reverse()
	var p := _batch(mat, at)
	var t := Transform3D(basis, at)
	var bounds := AABB(t * Vector3(o[0].x, o[0].y, 0), Vector3.ZERO)
	for z: float in [-0.5, 0.5]:
		var from := p.verts.size()
		for q in o:
			var v := t * Vector3(q.x, q.y, z * depth)
			bounds = bounds.expand(v)
			p.verts.append(v)
			p.normals.append((basis.z * signf(z)).normalized())
		for i in range(1, o.size() - 1):
			_tri(p, from, from + i, from + i + 1)
	for i in o.size():
		var a := o[i]
		var b := o[(i + 1) % o.size()]
		var d := (b - a).normalized()
		var n := (basis * Vector3(-d.y, d.x, 0)).normalized()
		var from := p.verts.size()
		for q: Vector3 in [Vector3(a.x, a.y, -0.5), Vector3(b.x, b.y, -0.5), Vector3(b.x, b.y, 0.5), Vector3(a.x, a.y, 0.5)]:
			p.verts.append(t * Vector3(q.x, q.y, q.z * depth))
			p.normals.append(n)
		_tri(p, from, from + 1, from + 2)
		_tri(p, from, from + 2, from + 3)
	boxes.append(bounds)
	count += 1


## Another mesher's shapes, moved by `t` (a prop stood in place).
func add(other: RefCounted, t: Transform3D) -> void:
	for key: String in other.get("_parts"):
		var o: Batch = other.get("_parts")[key]
		var p := _batch(o.mat, t.origin)
		var from := p.verts.size()
		p.verts.append_array(t * o.verts)
		p.normals.append_array(Transform3D(t.basis.orthonormalized(), Vector3.ZERO) * o.normals)
		for i in o.index:
			p.index.append(from + i)
	for b: AABB in other.get("boxes"):
		boxes.append(t * b)
	count += int(other.get("count"))


## Every gathered shape as meshes under `parent`, named `prefix`N; with `shadows` off they cast
## none (seams and bolts a few mm proud of a wall throw nothing worth a shadow pass). `far` (m):
## past this they aren't drawn (0: always), for detail too fine to see from there.
func commit(parent: Node3D, prefix: String, shadows := true, far := 0.0) -> int:
	var n := 0
	for key: String in _parts:
		var p: Batch = _parts[key]
		var mi := MeshInstance3D.new()
		mi.name = "%s%d" % [prefix, n]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, p.arrays())
		mi.mesh = mesh
		mi.material_override = p.mat
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if far > 0.0:
			mi.visibility_range_end = far + cell
			mi.visibility_range_end_margin = cell * 0.5
		parent.add_child(mi)
		n += 1
	_parts.clear()
	return n


## Every gathered shape as one mesh, a surface per material (a prop drawn many times over).
func build_mesh() -> ArrayMesh:
	var by_mat: Dictionary = {}
	for key: String in _parts:
		var p: Batch = _parts[key]
		if not by_mat.has(p.mat):
			by_mat[p.mat] = Batch.new()
		var m: Batch = by_mat[p.mat]
		var from := m.verts.size()
		m.verts.append_array(p.verts)
		m.normals.append_array(p.normals)
		for i in p.index:
			m.index.append(from + i)
	var mesh := ArrayMesh.new()
	for mat: Material in by_mat:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, (by_mat[mat] as Batch).arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


## Triangles gathered and not yet committed (for budgets).
func triangles() -> int:
	var n := 0
	for key: String in _parts:
		n += (_parts[key] as Batch).index.size() / 3
	return n


func _batch(mat: Material, at: Vector3) -> Batch:
	if not _mats.has(mat):
		_mats[mat] = _mats.size()
	var key := "%d/%d/%d" % [_mats[mat], floori(at.x / cell), floori(at.z / cell)]
	if not _parts.has(key):
		var b := Batch.new()
		b.mat = mat
		_parts[key] = b
	return _parts[key]


## Two directions square to `w` and to each other (x, y), and w (z).
static func _frame(w: Vector3) -> Basis:
	var u := w.cross(Vector3.UP if absf(w.y) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(u, w.cross(u), w)


## A skin round `path`; `slope` tips its normals along it (a cone's).
static func _tube(p: Batch, path: Array[Vector3], frames: Array[Basis], radii: Array[float], sides: int, slope: float) -> void:
	for i in path.size() - 1:
		var from := p.verts.size()
		for s in sides + 1:
			var ang := TAU * s / sides
			for j in 2:
				var f := frames[i + j]
				var out := f.x * cos(ang) + f.y * sin(ang)
				p.verts.append(path[i + j] + out * radii[i + j])
				p.normals.append((out + f.z * slope).normalized())
		_strip(p, from, sides)


## Quads between vertex pairs laid round (near, far, near, far...).
static func _strip(p: Batch, from: int, sides: int) -> void:
	for s in sides:
		var a := from + s * 2
		_tri(p, a, a + 1, a + 3)
		_tri(p, a, a + 3, a + 2)


static func _cap(p: Batch, at: Vector3, n: Vector3, f: Basis, radius: float, sides: int) -> void:
	if radius < 0.0005:
		return
	var from := p.verts.size()
	for s in sides:
		var ang := TAU * s / sides
		p.verts.append(at + (f.x * cos(ang) + f.y * sin(ang)) * radius)
		p.normals.append(n)
	for s in range(1, sides - 1):
		_tri(p, from, from + s, from + s + 1)


## A triangle turned to face the way its first corner's normal does (Godot's front faces wind
## clockwise seen from outside).
static func _tri(p: Batch, a: int, b: int, c: int) -> void:
	var va := p.verts[a]
	var flat := (p.verts[b] - va).cross(p.verts[c] - va)
	if flat.length_squared() < 1e-14:
		return
	p.index.append(a)
	if flat.dot(p.normals[a] + p.normals[b] + p.normals[c]) > 0.0:
		p.index.append(c)
		p.index.append(b)
	else:
		p.index.append(b)
		p.index.append(c)


static func _make_indices() -> void:
	var b := Batch.new()
	for c in 8:
		var s := Vector3(1.0 if c & 1 else -1.0, 1.0 if c & 2 else -1.0, 1.0 if c & 4 else -1.0)
		for axis in 3:
			var v := s * 0.8
			v[axis] = s[axis]
			var n := Vector3.ZERO
			n[axis] = s[axis]
			b.verts.append(v)
			b.normals.append(n)
	for axis in 3:   # faces
		var u := 1 << ((axis + 1) % 3)
		var v := 1 << ((axis + 2) % 3)
		for side in 2:
			var c := side << axis
			_tri(b, c * 3 + axis, (c | u) * 3 + axis, (c | u | v) * 3 + axis)
			_tri(b, c * 3 + axis, (c | u | v) * 3 + axis, (c | v) * 3 + axis)
	_box_index = b.index.duplicate()
	for axis in 3:   # edges along `axis`, between the faces of the other two
		var p := (axis + 1) % 3
		var q := (axis + 2) % 3
		for su in 2:
			for sv in 2:
				var c0 := (su << p) | (sv << q)
				var c1 := c0 | (1 << axis)
				_tri(b, c0 * 3 + p, c1 * 3 + p, c1 * 3 + q)
				_tri(b, c0 * 3 + p, c1 * 3 + q, c0 * 3 + q)
	for c in 8:
		_tri(b, c * 3, c * 3 + 1, c * 3 + 2)
	_bevel_index = b.index
