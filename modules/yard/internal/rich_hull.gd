extends RefCounted
## The station's outside for the rich geometry pass (yard.rich_geometry): its rooms were plain
## white boxes from the dock. Every outer wall and roof is panelled in armour plate of mixed
## sizes with vents, pipe runs, service boxes, hatches and light slots let into it; ribs and a
## parapet on the stores hall; a comms mast with its dish and cooling units on the roof; a tank
## farm slung under the crew rooms; radiators beside the corridor; a collar round the airlock.
## A cell is left bare wherever something already stands on it (a window, a door, a lamp, a
## solar array's leg, another room). Look only, except the tanks, which are solid.

const Props := preload("res://modules/yard/internal/rich_props.gd")
const DetailMesh := preload("res://modules/yard/internal/detail_mesh.gd")

## How far out from a face its cells must be clear (m).
const CLEAR := 0.45
## The size a cell aims for on a wall (along, up), and on a roof (m).
const WALL_CELL := Vector2(2.5, 2.1)
const ROOF_CELL := Vector2(4.0, 4.0)
## The refurb annex's outer walls (its own module builds them): {origin, along, out, size}.
const ANNEX: Array[Array] = [
	[Vector3(47.9, 0.0, -3.9), Vector3.BACK, Vector3.LEFT, Vector2(30.0, 16.2)],
	[Vector3(84.1, 0.0, -3.9), Vector3.BACK, Vector3.RIGHT, Vector2(30.0, 16.2)],
	[Vector3(47.9, 0.0, 26.1), Vector3.RIGHT, Vector3.BACK, Vector2(36.2, 16.2)],
]
## The stores hall's outside: x from, to; z from, to; roof top (m).
const HALL := AABB(Vector3(13.9, -0.3, -64.0), Vector3(70.2, 33.0, 60.1))

var big := DetailMesh.new()    # throws shadows
var plates := DetailMesh.new() # none
var fine := DetailMesh.new()   # none, fades out
var props: RefCounted
var _second: Material   # the plates that aren't hull white: a shade darker
## Cells drawn, and cells left bare because something was there.
var cells := 0
var bare := 0
var _solids: Array[AABB] = []
var _rng := RandomNumberGenerator.new()


func build(kit, station: Node3D) -> void:
	props = Props.new(kit)
	_rng.seed = 2312
	_second = kit.paint(Color(0.68, 0.7, 0.73), 0.15, 0.45, "satin_paint")
	big.cell = 40.0
	plates.cell = 40.0
	fine.cell = 20.0
	_find_solids(kit, station)
	_hall()
	_mast(Vector3(79.0, 32.7, -57.5))
	_tanks(kit)
	_radiators()
	_airlock()
	_walls(kit)
	_roofs()
	var node := Node3D.new()
	node.name = "RichHull"
	station.add_child(node)
	big.commit(node, "Big", true)
	plates.commit(node, "Plates", false)
	fine.commit(node, "Fine", false, 70.0)


# --- What is in the way ---------------------------------------------------------------------

func _find_solids(kit, station: Node3D) -> void:
	for id: String in YardLayout.ROOMS:
		var b: AABB = YardLayout.ROOMS[id].box
		_solids.append(AABB(b.position - Vector3(0.09, 0.3, 0.09), b.size + Vector3(0.18, 0.58, 0.18)))
	for b: AABB in kit.opaque:
		_solids.append(b)
	for n: Node in station.find_children("*", "GeometryInstance3D", true, false):
		if n.has_meta(&"yard_tile"):
			continue
		var v := n as GeometryInstance3D
		var b := v.global_transform * v.get_aabb()
		# (The merged fittings inside the rooms span whole cells: they are indoors.)
		if not String(n.name).begins_with("Detail"):
			_solids.append(b)
	for w: Dictionary in kit.walls:
		for g: Array in w.gaps:
			var y0 := float(w.y0) + (float(g[3]) if g.size() > 3 else 0.0) - 0.25
			var y1 := float(w.y0) + float(g[2]) + 0.35
			var a := float(g[0]) - 0.35
			var b := float(g[1]) + 0.35
			var at := float(w.at)
			_solids.append(AABB(Vector3(a, y0, at - 1.5), Vector3(b - a, y1 - y0, 3.0)) if w.along_x else AABB(Vector3(at - 1.5, y0, a), Vector3(3.0, y1 - y0, b - a)))


static func _clear(box: AABB, solids: Array[AABB]) -> bool:
	for s in solids:
		if s.intersects(box):
			return false
	return true


# --- Panelled faces -------------------------------------------------------------------------

func _walls(kit) -> void:
	for w: Dictionary in kit.walls:
		if float(w.height) < 2.0:
			continue
		var length := float(w.to) - float(w.from)
		for side: float in [-1.0, 1.0]:
			var at := float(w.at) + side * float(w.thick) * 0.5
			var o := Vector3(float(w.from), float(w.y0), at) if w.along_x else Vector3(at, float(w.y0), float(w.from))
			var out := Vector3(0, 0, side) if w.along_x else Vector3(side, 0, 0)
			_face(o, Vector3.RIGHT if w.along_x else Vector3.BACK, Vector3.UP, out, Vector2(length, float(w.height) + 0.2), WALL_CELL)
	for a in ANNEX:
		_face(a[0], a[1], Vector3.UP, a[2], a[3], WALL_CELL)


func _roofs() -> void:
	for id: String in YardLayout.ROOMS:
		if id == "design":
			continue
		var b: AABB = YardLayout.ROOMS[id].box
		_face(Vector3(b.position.x, b.end.y + 0.3, b.position.z), Vector3.RIGHT, Vector3.BACK, Vector3.UP, Vector2(b.size.x, b.size.z), ROOF_CELL if b.size.x > 30.0 and b.size.z > 10.0 else WALL_CELL)


## Fills a face from corner `o` along `u` and `v`, facing `out`, with cells of about `cell` m.
func _face(o: Vector3, u: Vector3, v: Vector3, out: Vector3, size: Vector2, cell: Vector2) -> void:
	var whole := AABB(o + out * 0.02, Vector3.ZERO).expand(o + u * size.x + v * size.y + out * CLEAR)
	var near: Array[AABB] = []
	for s in _solids:
		if s.intersects(whole):
			if s.encloses(whole):
				return   # indoors
			near.append(s)
	var nx := maxi(1, roundi(size.x / cell.x))
	var ny := maxi(1, roundi(size.y / cell.y))
	var c := Vector2(size.x / nx, size.y / ny)
	var b := Basis(u, v, out)
	if b.determinant() < 0.0:
		b = Basis(-u, v, out)
	for j in ny:
		var i := 0
		while i < nx:
			var n := 1
			# Now and then a plate two cells long.
			var wide := i + 1 < nx and _rng.randf() < 0.3
			var a := o + u * (c.x * i) + v * (c.y * j)
			if wide and _clear(_cell_box(a, u, v, out, Vector2(c.x * 2.0, c.y)), near):
				n = 2
			var s := Vector2(c.x * n, c.y)
			if n == 2 or _clear(_cell_box(a, u, v, out, s), near):
				_cell(a + u * s.x * 0.5 + v * s.y * 0.5, b, s)
				cells += 1
			else:
				bare += 1
			i += n


static func _cell_box(a: Vector3, u: Vector3, v: Vector3, out: Vector3, s: Vector2) -> AABB:
	return AABB(a + u * 0.03 + v * 0.03 + out * 0.02, Vector3.ZERO).expand(a + u * (s.x - 0.03) + v * (s.y - 0.03) + out * CLEAR)


## One cell of armour, its middle at `at` on the face; `b` is (along, up, out).
func _cell(at: Vector3, b: Basis, s: Vector2) -> void:
	var p = props
	var kind := _rng.randf()
	var w := s.x - 0.07
	var h := s.y - 0.07
	var t := _rng.randf_range(0.05, 0.11)
	var mat: Material = p.white if _rng.randf() < 0.8 else _second
	if kind < 0.72:
		_plate(mat, at, b, Vector2(w, h), t)
	elif kind < 0.87:   # split in two, one proud of the other
		var cut := _rng.randf_range(0.3, 0.65)
		_plate(mat, at - b.x * w * (0.5 - cut * 0.5), b, Vector2(w * cut - 0.05, h), t)
		_plate(p.white if mat == _second else _second, at + b.x * w * cut * 0.5, b, Vector2(w * (1.0 - cut), h), t * 0.6)
	elif kind < 0.905:   # a louvred vent
		_frame(at, b, Vector2(w, h), 0.14)
		plates.box(p.dark, Vector3(w - 0.3, h - 0.3, 0.03), at + b.z * 0.02, b)
		var n := maxi(3, int((h - 0.4) / 0.2))
		for i in n:
			plates.box(p.grey, Vector3(w - 0.3, 0.13, 0.03), at + b.y * ((i + 0.5) / n - 0.5) * (h - 0.36) + b.z * 0.09, b * Basis(Vector3.RIGHT, 0.6))
	elif kind < 0.935:   # pipes across a recess
		_plate(p.grey, at, b, Vector2(w, h), 0.035)
		var n := 2 + _rng.randi() % 3
		for i in n:
			var y := ((i + 0.5) / n - 0.5) * h * 0.72
			var r := _rng.randf_range(0.05, 0.1)
			plates.rod([p.steel, p.copper, p.white, p.orange][_rng.randi() % 4], at + b.y * y - b.x * w * 0.5 + b.z * 0.14, at + b.y * y + b.x * w * 0.5 + b.z * 0.14, r, 10)
		for x: float in [-0.32, 0.32]:
			plates.box(p.grey, Vector3(0.09, h * 0.86, 0.12), at + b.x * x * w + b.z * 0.09, b)
	elif kind < 0.96:   # a service box with cooling fins
		_plate(mat, at, b, Vector2(w, h), 0.05)
		var bw := w * 0.5
		plates.box(p.grey, Vector3(bw, h * 0.6, 0.24), at + b.z * 0.17, b)
		for i in 6:
			fine.box(p.dark, Vector3(0.035, h * 0.5, 0.07), at + b.x * ((i + 0.5) / 6.0 - 0.5) * bw * 0.85 + b.z * 0.32, b)
		plates.pipe(p.black, [at + b.x * bw * 0.45 + b.z * 0.18, at + b.x * w * 0.42 + b.z * 0.18, at + b.x * w * 0.42 + b.z * 0.03], 0.035, 8)
	elif kind < 0.98:   # a round hatch
		_plate(mat, at, b, Vector2(w, h), 0.05)
		var r := minf(w, h) * 0.36
		plates.lathe(p.grey, at + b.z * 0.05, b.z, [Vector2(r, 0), Vector2(r, 0.07), Vector2(r * 0.86, 0.1), Vector2(r * 0.78, 0.05), Vector2(r * 0.3, 0.09), Vector2(0, 0.09)], 28)
		fine.bolt_ring(p.dark, at + b.z * 0.115, b.z, r * 0.92, 12, 0.03, 0.03)
		fine.rod(p.orange, at - b.x * r * 0.5 + b.z * 0.17, at + b.x * r * 0.5 + b.z * 0.17, 0.03, 8, true)
	else:   # a light slot
		_plate(mat, at, b, Vector2(w, h), 0.05)
		plates.box(p.dark, Vector3(w * 0.7, 0.34, 0.1), at + b.z * 0.08, b)
		plates.box(p.lit_white, Vector3(w * 0.62, 0.14, 0.02), at + b.z * 0.135, b)


## A plate `t` m proud, now and then with an orange flash; bolts near its corners.
func _plate(mat: Material, at: Vector3, b: Basis, s: Vector2, t: float) -> void:
	var p = props
	plates.box(mat, Vector3(s.x, s.y, t), at + b.z * t * 0.5, b)
	if _rng.randf() < 0.05 and s.x > 1.2:
		plates.box(p.orange, Vector3(s.x * 0.8, 0.12, 0.012), at + b.z * (t + 0.005) + b.y * (s.y * 0.5 - 0.25), b)
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			fine.bolt(p.steel, at + b.x * x * (s.x * 0.5 - 0.13) + b.y * y * (s.y * 0.5 - 0.13) + b.z * t, b.z, 0.032, 0.022)


func _frame(at: Vector3, b: Basis, s: Vector2, t: float) -> void:
	for e: float in [-1.0, 1.0]:
		plates.box(props.white, Vector3(s.x, 0.15, t), at + b.y * e * (s.y * 0.5 - 0.075) + b.z * t * 0.5, b)
		plates.box(props.white, Vector3(0.15, s.y - 0.3, t), at + b.x * e * (s.x * 0.5 - 0.075) + b.z * t * 0.5, b)


# --- The stores hall ------------------------------------------------------------------------

## Buttress ribs up its blank walls, a parapet round its roof, cooling units between the arrays.
func _hall() -> void:
	var p = props
	var top := HALL.end.y
	for z: float in [-63.6, -53.6, -43.6, -33.6, -23.2, -13.6]:
		var low := -0.3 if z < -23.0 else 11.6
		_rib(Vector3(HALL.position.x, low, z), Vector3.LEFT, top)
	for x: float in [14.4, 25.0, 35.5, 46.0, 57.0, 68.0, 83.6]:
		_rib(Vector3(x, 3.7 if x < 47.0 else 16.6, HALL.end.z), Vector3.BACK, top)
	for z: float in [-63.6, -9.4, -4.4]:
		_rib(Vector3(HALL.end.x, -0.3, z), Vector3.RIGHT, top)
	for z: float in [-48.0, -34.0, -20.0]:
		_rib(Vector3(HALL.end.x, 12.8, z), Vector3.RIGHT, top)
	# The parapet, set in from the edge, broken by its posts.
	var x0 := HALL.position.x + 0.7
	var x1 := HALL.end.x - 0.7
	var z0 := HALL.position.z + 0.7
	var z1 := HALL.end.z - 0.7
	for z: float in [z0, z1]:
		_keep(big, p.white, Vector3(x1 - x0, 0.5, 0.28), Vector3((x0 + x1) * 0.5, top + 0.25, z))
	for x: float in [x0, x1]:
		_keep(big, p.white, Vector3(0.28, 0.5, z1 - z0 - 0.3), Vector3(x, top + 0.25, (z0 + z1) * 0.5))
	for at: Vector3 in [Vector3(36.0, top, -36.0), Vector3(56.0, top, -36.0), Vector3(77.0, top, -36.0), Vector3(17.5, top, -36.0)]:
		_cooler(at)


## A buttress: a tapered web between two flanges, standing on the hull from `at` up to `y1`.
func _rib(at: Vector3, out: Vector3, y1: float) -> void:
	var p = props
	var side := out.cross(Vector3.UP)
	var b := Basis(side, Vector3.UP, side.cross(Vector3.UP))
	var h := y1 - at.y
	var mid := at + Vector3(0, h * 0.5, 0)
	_keep(big, p.white, _abs(b * Vector3(0.7, h, 0.34)), mid + out * 0.17)
	_keep(big, p.grey, _abs(b * Vector3(0.34, h - 0.6, 0.36)), mid + out * 0.5)
	var y := at.y + 1.2
	while y < y1 - 1.0:
		plates.box(p.dark, Vector3(0.78, 0.22, 0.42), Vector3(at.x, y, at.z) + out * 0.2, b)
		y += 3.4
	plates.box(p.orange, Vector3(0.36, 1.4, 0.02), Vector3(at.x, y1 - 1.6, at.z) + out * 0.69, b)


## A roof cooling unit: a skid, a finned block and two fans in shrouds.
func _cooler(at: Vector3) -> void:
	var p = props
	_keep(big, p.dark, Vector3(5.4, 0.25, 2.8), at + Vector3(0, 0.125, 0))
	_keep(big, p.grey, Vector3(5.0, 1.3, 2.4), at + Vector3(0, 0.95, 0))
	for i in 20:
		for s: float in [-1.0, 1.0]:
			plates.box(p.steel, Vector3(0.05, 1.05, 0.1), at + Vector3(-2.3 + i * 0.242, 0.95, s * 1.24))
	for x: float in [-1.2, 1.2]:
		var c := at + Vector3(x, 1.6, 0)
		big.lathe(p.white, c, Vector3.UP, [Vector2(1.08, 0), Vector2(1.02, 0.4), Vector2(1.08, 0.46), Vector2(0.96, 0.46), Vector2(0.94, 0.05)], 32)
		plates.drum(p.black, c + Vector3(0, 0.04, 0), Vector3.UP, 0.95, 0.06, 28)
		for i in 7:
			var a := TAU * i / 7.0
			plates.box(p.dark, Vector3(0.62, 0.02, 0.26), c + Vector3(cos(a), 0, sin(a)) * 0.55 + Vector3(0, 0.2, 0), Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, 0.5))
		plates.drum(p.steel, c + Vector3(0, 0.22, 0), Vector3.UP, 0.2, 0.2, 18)
		for i in 4:
			var a := PI * i / 4.0
			plates.rod(p.steel, c + Vector3(cos(a), 0, sin(a)) * 1.0 + Vector3(0, 0.44, 0), c - Vector3(cos(a), 0, sin(a)) * 1.0 + Vector3(0, 0.44, 0), 0.018, 6)
	big.pipe(p.copper, [at + Vector3(2.5, 0.7, 0.6), at + Vector3(3.3, 0.7, 0.6), at + Vector3(3.3, 0.0, 0.6)], 0.12, 12)
	big.pipe(p.copper, [at + Vector3(2.5, 1.1, -0.6), at + Vector3(3.3, 1.1, -0.6), at + Vector3(3.3, 0.0, -0.6)], 0.12, 12)


## The comms mast: a lattice tower with a dish, whip aerials and a red lamp.
func _mast(at: Vector3) -> void:
	var p = props
	_solids.append(AABB(at - Vector3(1.4, 0, 1.4), Vector3(2.8, 14, 2.8)))
	big.box(p.grey, Vector3(2.4, 0.3, 2.4), at + Vector3(0, 0.15, 0))
	var h := 11.0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			big.rod(p.white, at + Vector3(sx * 0.9, 0.3, sz * 0.9), at + Vector3(sx * 0.32, h, sz * 0.32), 0.07, 10, true)
	for i in 8:
		var a := 0.9 - 0.58 * i / 8.0
		var c := 0.9 - 0.58 * (i + 1) / 8.0
		var y0 := 0.3 + (h - 0.3) * i / 8.0
		var y1 := 0.3 + (h - 0.3) * (i + 1) / 8.0
		for q in 4:
			var r := Basis(Vector3.UP, PI * 0.5 * q)
			big.rod(p.steel, at + r * Vector3(-a, y0, a), at + r * Vector3(c, y1, c), 0.03, 6)
			big.rod(p.steel, at + r * Vector3(-c, y1, c), at + r * Vector3(c, y1, c), 0.03, 6)
	big.drum(p.dark, at + Vector3(0, h, 0), Vector3.UP, 0.7, 0.16, 20)
	for i in 3:
		var a := TAU * i / 3.0
		big.rod(p.white, at + Vector3(cos(a) * 0.5, h, sin(a) * 0.5), at + Vector3(cos(a) * 0.5, h + 2.2 + i * 0.7, sin(a) * 0.5), 0.025, 6, true)
	plates.lathe(p.lit_red, at + Vector3(0, h + 0.08, 0), Vector3.UP, [Vector2(0.14, 0), Vector2(0.14, 0.2), Vector2(0.08, 0.3), Vector2(0, 0.32)], 14)
	# The dish, looking out over the dock.
	var look := Vector3(-0.35, 0.45, -0.8).normalized()
	var c := at + Vector3(0, h * 0.62, 0) + Vector3(-0.35, 0, -0.8).normalized() * 1.5
	big.bar(p.dark, at + Vector3(0, h * 0.62, 0), c, Vector2(0.3, 0.3))
	big.lathe(p.white, c, look, [Vector2(0.0, 0.0), Vector2(0.7, 0.1), Vector2(1.3, 0.36), Vector2(1.8, 0.78), Vector2(1.86, 0.78), Vector2(1.76, 0.82), Vector2(1.26, 0.42), Vector2(0.66, 0.16), Vector2(0.0, 0.06)], 36)
	for i in 3:
		var a := TAU * i / 3.0
		var f := DetailMesh._frame(look)
		big.rod(p.steel, c + look * 0.7 + (f.x * cos(a) + f.y * sin(a)) * 1.6, c + look * 1.9, 0.025, 6)
	big.drum(p.dark, c + look * 1.92, look, 0.14, 0.3, 16)


# --- Under and beside -------------------------------------------------------------------------

## Two rows of tanks slung under the crew room and the quarters, plumbed together.
func _tanks(kit) -> void:
	var p = props
	for row in 2:
		var z := 4.0 + row * 4.2
		for i in 4:
			var x := 3.0 + i * 10.0
			var c := Vector3(x, -2.35, z)
			var mat: Material = p.white if (i + row) % 3 != 0 else p.orange
			big.lathe(mat, c - Vector3(4.2, 0, 0), Vector3.RIGHT, [Vector2(0, 0), Vector2(0.7, 0.12), Vector2(1.15, 0.45), Vector2(1.4, 1.0), Vector2(1.4, 7.4), Vector2(1.15, 7.95), Vector2(0.7, 8.28), Vector2(0, 8.4)], 32)
			for dx: float in [-2.6, 0.0, 2.6]:
				big.lathe(p.dark, c + Vector3(dx - 0.1, 0, 0), Vector3.RIGHT, [Vector2(1.4, 0), Vector2(1.46, 0), Vector2(1.46, 0.2), Vector2(1.4, 0.2)], 32)
				if dx != 0.0:
					for s: float in [-1.0, 1.0]:
						big.box(p.grey, Vector3(0.24, 2.05, 0.2), c + Vector3(dx, 1.03, s * 1.4))
			big.pipe(p.steel, [c + Vector3(4.15, 0, 0), c + Vector3(5.0, 0, 0), c + Vector3(5.0, 1.6, 0), c + Vector3(5.0, 1.6, 2.1 if row == 0 else -2.1)], 0.1, 10)
			big.drum(p.red, c + Vector3(5.0, 0.9, 0), Vector3.UP, 0.24, 0.05, 18)
			var box := AABB(c - Vector3(4.2, 1.45, 1.45), Vector3(8.4, 2.9, 2.9))
			kit.solid(box.size, box.get_center())
	big.rod(p.steel, Vector3(-1.0, -0.75, 6.1), Vector3(39.0, -0.75, 6.1), 0.16, 12, true)
	for x in range(0, 40, 5):
		plates.box(p.grey, Vector3(0.16, 0.5, 0.5), Vector3(x, -0.55, 6.1))


## Radiator panels off the corridor's south side, coolant pipes along their roots.
func _radiators() -> void:
	var p = props
	for i in 4:
		var x := -31.0 + i * 4.4
		var a := Vector3(x, 1.7, 0.1)
		_keep(big, p.grey, Vector3(0.5, 0.5, 0.9), a + Vector3(1.9, 0, 0.45))
		_keep(big, p.white, Vector3(3.8, 0.09, 6.6), a + Vector3(1.9, 0, 4.2))
		for e: float in [0.0, 3.8]:
			big.box(p.dark, Vector3(0.12, 0.2, 6.7), a + Vector3(e, 0, 4.2))
		for j in 13:
			for s: float in [-1.0, 1.0]:
				plates.rod(p.steel, a + Vector3(0.1, s * 0.055, 1.2 + j * 0.5), a + Vector3(3.7, s * 0.055, 1.2 + j * 0.5), 0.035, 6)
	for y: float in [1.35, 2.05]:
		_keep(big, p.copper, Vector3(17.6, 0.14, 0.14), Vector3(-22.6, y, 0.55))


## A docking collar round the airlock's outer door: a deep frame, a lit ring, grab rails.
func _airlock() -> void:
	var p = props
	var x := YardLayout.AIRLOCK_OUTER_X - 0.1
	var z0 := YardLayout.AIRLOCK_DOOR_Z.x - 0.4
	var z1 := YardLayout.AIRLOCK_DOOR_Z.y + 0.4
	var h := YardLayout.AIRLOCK_DOOR_H + 0.3
	for z: float in [z0 - 0.2, z1 + 0.2]:
		_keep(big, p.white, Vector3(0.5, h + 0.5, 0.4), Vector3(x - 0.25, h * 0.5 + 0.2, z))
		plates.box(p.hazard, Vector3(0.02, h, 0.3), Vector3(x - 0.51, h * 0.5, z))
	_keep(big, p.white, Vector3(0.5, 0.45, z1 - z0 + 0.8), Vector3(x - 0.25, h + 0.42, (z0 + z1) * 0.5))
	plates.box(p.lit_blue, Vector3(0.03, 0.08, z1 - z0), Vector3(x - 0.51, h + 0.35, (z0 + z1) * 0.5))
	for s: float in [-1.0, 1.0]:
		var z := (z0 + z1) * 0.5 + s * ((z1 - z0) * 0.5 + 0.75)
		plates.pipe(p.orange, [Vector3(x, 0.7, z), Vector3(x - 0.35, 0.7, z), Vector3(x - 0.35, 2.1, z), Vector3(x, 2.1, z)], 0.03, 8, 0.1)


func _keep(d: RefCounted, mat: Material, size: Vector3, at: Vector3) -> void:
	d.call("box", mat, size, at)
	_solids.append(AABB(at - size * 0.5, size))


static func _abs(v: Vector3) -> Vector3:
	return v.abs()
