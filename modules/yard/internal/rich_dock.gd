extends RefCounted
## The dock's frames for the rich geometry pass (yard.rich_geometry). The berths' ribs were
## black square bars that read as lines against the stars: here they are steel I-beams with
## stiffeners and cable runs, the clamps have forked heads and knuckles, the long beams carry
## walkway strips and marker lights, a travelling crane rides the build berth's top beams, gas
## tanks and a junction box stand on the far side, and the floodlights are proper lamp heads
## (three shared meshes for all twenty-four). Nothing reaches further into a berth than the
## frame and clamps did. Look only: the dock keeps the frames' collision.

const Props := preload("res://modules/yard/internal/rich_props.gd")
const DetailMesh := preload("res://modules/yard/internal/detail_mesh.gd")

## Stiffeners along a rib, one every this far (m).
const STIFFENER := 2.5

var big := DetailMesh.new()   # throws shadows
var dm := DetailMesh.new()    # none, fades out
var props: RefCounted
var _rib_mat: Material
var _flood: Dictionary = {}


func _init(kit) -> void:
	props = Props.new(kit)
	_rib_mat = kit.paint(Color(0.42, 0.46, 0.52), 0.25, 0.45, "satin_paint")
	big.cell = 40.0
	dm.cell = 32.0


## A rib from `a` to `b`, 0.6 m square: flanges facing along `up`, stiffeners down its web.
func rib(a: Vector3, b: Vector3, up: Vector3) -> void:
	var p = props
	big.i_beam(_rib_mat, a, b, Vector2(0.58, 0.6), up)
	var dir := (b - a).normalized()
	var side := dir.cross(up)
	var n := int(a.distance_to(b) / STIFFENER)
	for i in range(1, n):
		var at := a.lerp(b, float(i) / n)
		dm.box(_rib_mat, Vector3(0.54, 0.48, 0.03), at, Basis(side, up, side.cross(up)))
	for s: float in [-1.0, 1.0]:   # looms in the web's hollow
		dm.rod(p.black if s < 0.0 else p.orange, a + side * s * 0.1 + up * 0.12, b + side * s * 0.1 + up * 0.12, 0.045, 6)
		dm.rod(p.steel, a + side * s * 0.1 - up * 0.13, b + side * s * 0.1 - up * 0.13, 0.035, 6)


## A clamp's dressing, its arm from the rib at `at` reaching `inward` (z): knuckles, a forked
## head behind the pad, a hose, a status lamp.
func clamp(at: Vector3, inward: float) -> void:
	var p = props
	var z := Vector3(0, 0, inward)
	dm.drum(p.dark, at + z * 0.45, Vector3.RIGHT, 0.34, 0.62, 18)
	dm.drum(p.steel, at + z * 0.45, Vector3.RIGHT, 0.16, 0.7, 14)
	dm.box(p.dark, Vector3(0.52, 0.52, 0.3), at + z * 1.75)
	for s: float in [-1.0, 1.0]:
		dm.bar(p.grey, at + z * 2.35 + Vector3(0, s * 0.1, 0), at + z * 3.12 + Vector3(0, s * 0.38, 0), Vector2(0.3, 0.12))
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			dm.bolt(p.steel, at + z * 3.15 + Vector3(sx * 0.4, sy * 0.4, 0), -z, 0.05, 0.04)
	dm.hose(p.black, at + z * 0.35 + Vector3(0.12, 0.3, 0), at + z * 2.6 + Vector3(0.12, 0.24, 0), 0.22, 0.035, 6, 8)
	dm.box(p.lit_green, Vector3(0.1, 0.06, 0.1), at + z * 1.75 + Vector3(0, 0.285, 0))


## A berth's beams, `beam` m square, its ribs at `rib_x`; the build berth has the crane.
func berth(box: AABB, beam: float, rib_x: Array[float], build: bool) -> void:
	var p = props
	var lo := box.position
	var hi := box.end
	var h := beam * 0.5
	# Haunches where ribs meet the long beams (outside corners only), marker lights between.
	for x in rib_x:
		for y: float in [lo.y, hi.y]:
			for z: float in [lo.z, hi.z]:
				var sy := 1.0 if y == lo.y else -1.0
				var sz := 1.0 if z == lo.z else -1.0
				big.bar(_rib_mat, Vector3(x, y + sy * 1.7, z), Vector3(x, y, z + sz * 1.7), Vector2(0.24, 0.18), Vector3.RIGHT)
		for z: float in [lo.z, hi.z]:
			var out := -1.0 if z == lo.z else 1.0
			dm.box(p.dark, Vector3(0.5, 0.16, 0.05), Vector3(x + 1.4, hi.y, z + out * (h + 0.02)))
			dm.box(p.lit_white, Vector3(0.42, 0.08, 0.02), Vector3(x + 1.4, hi.y, z + out * (h + 0.05)))
	# Pipes and a cable run along the outside of the long beams.
	for z: float in [lo.z, hi.z]:
		var out := -1.0 if z == lo.z else 1.0
		for i in 3:
			dm.rod([p.copper, p.steel, p.black][i], Vector3(lo.x + beam, hi.y - 0.28 + i * 0.02 - i * 0.14, z + out * (h + 0.12)), Vector3(hi.x - beam, hi.y - 0.28 + i * 0.02 - i * 0.14, z + out * (h + 0.12)), 0.05, 6)
	# On the far side: a junction cabinet and a rack of gas bottles a bay.
	for i in rib_x.size():
		var x := rib_x[i] + 3.6
		if x > hi.x - 3.0 or i % 2 == 1:
			continue
		var at := Vector3(x, lo.y + h, lo.z - h)
		if i % 4 == 0:
			big.box(p.grey, Vector3(2.2, 1.7, 0.8), at + Vector3(0, 0.6, -0.4))
			for d: float in [-0.55, 0.55]:
				dm.box(p.white, Vector3(1.0, 1.5, 0.04), at + Vector3(d, 0.6, -0.82))
				dm.box(p.dark, Vector3(0.05, 0.3, 0.05), at + Vector3(d * 0.25, 0.6, -0.86))
			dm.box(p.lit_amber, Vector3(0.3, 0.08, 0.03), at + Vector3(0.55, 1.2, -0.85))
		else:
			for b in 4:
				big.lathe([p.white, p.orange, p.white, p.green][b], at + Vector3(-1.05 + b * 0.7, -0.6, -0.4), Vector3.UP, [Vector2(0, 0), Vector2(0.2, 0.05), Vector2(0.31, 0.2), Vector2(0.31, 1.9), Vector2(0.2, 2.1), Vector2(0.07, 2.16), Vector2(0.07, 2.3), Vector2(0, 2.3)], 16)
			for y: float in [-0.2, 0.9]:
				dm.box(p.dark, Vector3(3.0, 0.1, 0.72), at + Vector3(0, y, -0.4))
	if build:
		_crane(box, beam)


## The travelling crane parked at the far end of the build berth's top beams.
func _crane(box: AABB, beam: float) -> void:
	var p = props
	var x := box.position.x + 7.0
	var y := box.end.y + beam * 0.5
	var z0 := box.position.z
	var z1 := box.end.z
	for z: float in [z0, z1]:
		big.box(p.steel, Vector3(box.size.x - 2.0, 0.12, 0.16), Vector3(box.get_center().x, y + 0.06, z))
		big.box(p.yellow, Vector3(4.6, 0.7, 0.6), Vector3(x, y + 0.72, z))
		for d: float in [-1.7, 1.7]:
			big.drum(p.dark, Vector3(x + d, y + 0.36, z), Vector3.BACK, 0.25, 0.2, 20)
			dm.box(p.hazard, Vector3(0.12, 0.6, 0.5), Vector3(x + signf(d) * 2.36, y + 0.72, z))
	for d: float in [-1.0, 1.0]:
		big.i_beam(p.yellow, Vector3(x + d, y + 1.5, z0 - 0.3), Vector3(x + d, y + 1.5, z1 + 0.3), Vector2(0.5, 0.95))
		var z := z0 + 2.0
		while z < z1:
			dm.box(p.yellow, Vector3(0.44, 0.8, 0.03), Vector3(x + d, y + 1.5, z))
			z += 2.0
	var c := Vector3(x, y + 2.0, box.get_center().z + 4.0)
	big.box(p.dark, Vector3(2.8, 0.3, 2.6), c + Vector3(0, 0.15, 0))
	big.drum(p.steel, c + Vector3(0, 0.85, 0), Vector3.RIGHT, 0.5, 1.6, 24)
	for d: float in [-0.9, 0.9]:
		big.box(p.grey, Vector3(0.16, 1.1, 1.0), c + Vector3(d, 0.8, 0))
	big.box(p.orange, Vector3(0.7, 0.7, 0.9), c + Vector3(0.7, 0.65, -0.85))
	for d: float in [-0.3, 0.3]:
		dm.rod(p.black, c + Vector3(d, 0.6, 0), c + Vector3(d * 0.5, -1.25, 0), 0.025, 6)
	big.box(p.yellow, Vector3(0.6, 0.5, 0.36), c + Vector3(0, -1.45, 0))
	big.pipe(p.dark, [c + Vector3(0, -1.65, 0), c + Vector3(0, -1.95, 0), c + Vector3(0.22, -2.1, 0), c + Vector3(0.05, -2.3, 0), c + Vector3(-0.16, -2.15, 0)], 0.06, 8, 0.08)
	dm.lathe(p.lit_amber, c + Vector3(-1.1, 0.3, 1.0), Vector3.UP, [Vector2(0.12, 0), Vector2(0.12, 0.2), Vector2(0.07, 0.28), Vector2(0, 0.3)], 12)


## A floodlight's looks under its three nodes, `down` when it hangs under the frame.
func flood(mount: Node3D, pan: Node3D, tilt: Node3D, down: bool) -> void:
	if _flood.is_empty():
		_make_flood()
	var s := 1.0 if down else -1.0
	for a: Array in [[mount, "mount"], [pan, "pan"], [tilt, "tilt"]]:
		var mi := MeshInstance3D.new()
		mi.name = "Look"
		mi.mesh = _flood[a[1]]
		if a[1] != "tilt" and s < 0.0:
			mi.basis = Basis(Vector3.BACK, PI)
		(a[0] as Node3D).add_child(mi)


func _make_flood() -> void:
	var p = props
	var m := DetailMesh.new()   # drawn hanging: its foot at +y
	m.cell = 1000.0
	m.drum(p.dark, Vector3(0, 0.9, 0), Vector3.UP, 0.72, 0.2, 24)
	m.bolt_ring(p.steel, Vector3(0, 0.8, 0), Vector3.DOWN, 0.58, 8, 0.05, 0.04)
	m.lathe(p.grey, Vector3(0, 0.82, 0), Vector3.DOWN, [Vector2(0.34, 0), Vector2(0.2, 0.16), Vector2(0.2, 0.3), Vector2(0, 0.3)], 20)
	_flood["mount"] = m.build_mesh()
	m = DetailMesh.new()
	m.cell = 1000.0
	m.box(p.yellow, Vector3(1.66, 0.12, 0.34), Vector3(0, 0.55, 0))
	for sx: float in [-1.0, 1.0]:
		m.box(p.yellow, Vector3(0.08, 1.0, 0.3), Vector3(sx * 0.79, 0.08, 0))
		m.drum(p.dark, Vector3(sx * 0.85, 0, 0), Vector3.RIGHT, 0.17, 0.1, 16)
	_flood["pan"] = m.build_mesh()
	m = DetailMesh.new()
	m.cell = 1000.0
	m.box(p.dark, Vector3(1.36, 0.92, 0.36), Vector3(0, 0, -0.06))
	m.box(p.grey, Vector3(1.0, 0.64, 0.3), Vector3(0, 0, 0.26))
	for i in 9:
		m.box(p.dark, Vector3(0.035, 0.6, 0.3), Vector3(-0.44 + i * 0.11, 0, 0.5))
	for sy: float in [-1.0, 1.0]:   # the bezel and its hoods
		m.box(p.grey, Vector3(1.44, 0.07, 0.1), Vector3(0, sy * 0.46, -0.27))
		m.box(p.grey, Vector3(0.07, 0.86, 0.1), Vector3(sy * 0.685, 0, -0.27))
		m.box(p.dark, Vector3(1.4, 0.03, 0.42), Vector3(0, sy * 0.55, -0.5), Basis(Vector3.RIGHT, sy * 0.35))
	for ix in 4:
		for iy in 3:
			var at := Vector3(-0.48 + ix * 0.32, -0.27 + iy * 0.27, -0.25)
			m.lathe(p.chrome, at, Vector3.FORWARD, [Vector2(0.06, 0), Vector2(0.125, 0.06), Vector2(0.13, 0.06)], 14)
			m.drum(p.lit_white, at + Vector3(0, 0, -0.015), Vector3.FORWARD, 0.075, 0.03, 12)
	m.pipe(p.black, [Vector3(0.3, 0.1, 0.6), Vector3(0.3, 0.1, 0.8), Vector3(0.6, 0.1, 0.8), Vector3(0.74, 0.1, 0.1)], 0.03, 6)
	_flood["tilt"] = m.build_mesh()


func commit(parent: Node3D) -> void:
	big.commit(parent, "RichBig", true)
	dm.commit(parent, "RichKit", false, 110.0)
