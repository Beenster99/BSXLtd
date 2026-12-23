extends RefCounted
## The stores hall dressed for the rich geometry pass (yard.rich_geometry): lattice trusses and
## purlins under both ceilings (in place of the shell's plain beams), wall columns, round air
## ducts with diffusers, red sprinkler mains, cable trays, the gantries over the heavy cradles,
## and the kit a working store has standing about: a forklift, drums, crates, cable reels, a
## workbench. Floor kit stands only in the strips along the walls, clear of the aisles, the
## doors and the marked bays, and is solid. Everything overhead stays above the bots' cruise.

const Props := preload("res://modules/yard/internal/rich_props.gd")
const DetailMesh := preload("res://modules/yard/internal/detail_mesh.gd")
const Shell := preload("res://modules/yard/internal/stores_shell.gd")

const Z0 := Shell.Z_YARD + 1.0
const Z1 := Shell.Z_BACK - 0.35
## Trusses under each storey's ceiling, over the racks (x), and the two over the well.
const TRUSSES: Array[float] = [20.5, 29.0, 38.0, 47.0, 58.5]
const WELL_TRUSSES: Array[float] = [70.0, 78.0]
## Purlins across them (z), between the lamps.
const PURLINS: Array[float] = [-61.5, -49.0, -35.0, -21.0, -7.0]
## Columns down the back wall (x: clear of its two doors) and the west and east walls (z).
const BACK_COLUMNS: Array[float] = [15.0, 25.5, 35.0, 43.0, 51.5, 60.0]
const SIDE_COLUMNS: Array[float] = [-59.0, -50.0, -41.0, -32.0, -23.0, -14.0]
## Floor kit: {id, at (on its floor), turn}, on both storeys along the west and back walls.
const FLOOR := [
	["drums", Vector3(15.0, 0, -54.5), PI * 0.5], ["crates", Vector3(14.95, 0, -45.5), PI * 0.5], ["gas_rack", Vector3(14.75, 0, -36.5), PI * 0.5],
	["cable_reel", Vector3(15.0, 0, -27.5), PI * 0.5], ["pallet_truck", Vector3(15.0, 0, -18.5), 0.0], ["tool_chest", Vector3(14.75, 0, -9.5), PI * 0.5],
	["workbench", Vector3(18.0, 0, -4.85), PI], ["tool_chest", Vector3(20.2, 0, -4.75), PI], ["drums", Vector3(22.4, 0, -5.1), PI],
	["forklift", Vector3(39.2, 0, -5.3), PI * 0.5], ["crates", Vector3(45.0, 0, -5.0), PI], ["crates", Vector3(46.8, 0, -5.0), 0.0],
	["cable_reel", Vector3(49.0, 0, -5.1), PI * 0.5], ["gas_rack", Vector3(53.6, 0, -4.75), PI], ["workbench", Vector3(56.8, 0, -4.85), PI],
	["barrier", Vector3(80.0, 0, -5.6), PI],
	["crates", Vector3(14.95, 16, -54.5), PI * 0.5], ["cable_reel", Vector3(15.0, 16, -36.5), PI * 0.5], ["drums", Vector3(15.0, 16, -27.5), PI * 0.5],
	["tool_chest", Vector3(14.75, 16, -18.5), PI * 0.5], ["crates", Vector3(19.0, 16, -5.0), PI], ["pallet_truck", Vector3(30.0, 16, -5.1), PI * 0.5],
	["workbench", Vector3(39.0, 16, -4.85), PI], ["gas_rack", Vector3(46.0, 16, -4.75), PI], ["crates", Vector3(55.0, 16, -5.0), 0.0],
]

var big := DetailMesh.new()   # drawn from anywhere in the hall
var dm := DetailMesh.new()    # fades out
var props: RefCounted
## What stands on the floor or up a wall, for what else is hung there: {id, box}.
var placed: Array[Dictionary] = []


func build(kit, station: Node3D) -> void:
	props = Props.new(kit)
	big.cell = 36.0
	dm.cell = 18.0
	for ceiling: float in [Shell.DECK_Y - Shell.DECK_T, Shell.HEIGHT]:
		_overhead(ceiling)
	for x in WELL_TRUSSES:
		_truss(x, Shell.HEIGHT, 1.5)
	_columns()
	for f: Array in FLOOR:
		_stand(kit, f[0], f[1], f[2])
	var node := Node3D.new()
	node.name = "RichStores"
	station.add_child(node)
	big.commit(node, "Big", false)
	dm.commit(node, "Kit", false, 50.0)


## Trusses, purlins and the services between them under a ceiling at `y`.
func _overhead(y: float) -> void:
	var p = props
	for x in TRUSSES:
		_truss(x, y, 0.9)
	var x1 := Shell.DECK_X1 - 0.4 if y < Shell.HEIGHT else Shell.X1 - 0.3
	for z in PURLINS:
		big.i_beam(p.grey, Vector3(Shell.X0 + 0.25, y - 0.15, z), Vector3(x1, y - 0.15, z), Vector2(0.18, 0.24))
	# Two round air mains, a diffuser every 8 m.
	for x: float in [26.95, 55.4]:
		var at := y - 0.68
		big.pipe(p.white, [Vector3(x, y - 0.68, Z1 + 0.2), Vector3(x, at, Z0 + 1.0), Vector3(x, y - 0.1, Z0 + 1.0)], 0.36, 20, 0.5)
		var z := Z0 + 3.0
		while z < Z1:
			big.lathe(p.steel, Vector3(x, at, z), Vector3.BACK, [Vector2(0.36, 0), Vector2(0.41, 0), Vector2(0.41, 0.07), Vector2(0.36, 0.07)], 20)
			z += 4.0
		z = Z0 + 5.0
		while z < Z1 - 1.0:
			for s: float in [-1.0, 1.0]:
				dm.lathe(p.dark, Vector3(x + s * 0.24, at - 0.24, z), Vector3(s, -1, 0), [Vector2(0.13, 0), Vector2(0.13, 0.06), Vector2(0.22, 0.16), Vector2(0.19, 0.16), Vector2(0, 0.08)], 16)
			z += 8.0
	# Sprinkler mains, a head every 3 m.
	for x: float in [18.7, 36.2, 45.0]:
		var at := y - 0.42
		big.rod(p.red, Vector3(x, at, Z0 + 0.6), Vector3(x, at, Z1 + 0.15), 0.055, 10)
		var z := Z0 + 2.0
		while z < Z1:
			dm.drum(p.red, Vector3(x, at, z), Vector3.BACK, 0.085, 0.16, 12)
			dm.rod(p.chrome, Vector3(x, at, z), Vector3(x, at - 0.2, z), 0.022, 8)
			dm.drum(p.chrome, Vector3(x, at - 0.21, z), Vector3.UP, 0.06, 0.012, 12)
			dm.rod(p.dark, Vector3(x, at, z + 1.0), Vector3(x, y, z + 1.0), 0.012, 6)
			z += 3.0
	# Cable trays: side rails, rungs and the cables lying in them.
	for x: float in [31.3, 49.3, 60.8]:
		var at := y - 0.5
		for s: float in [-0.25, 0.25]:
			big.box(p.steel, Vector3(0.025, 0.1, Z1 - Z0 - 0.4), Vector3(x + s, at, (Z0 + Z1) * 0.5))
		for i in 4:
			big.rod([p.black, p.orange, p.black, p.blue][i], Vector3(x - 0.15 + i * 0.1, at - 0.005, Z0 + 0.3), Vector3(x - 0.15 + i * 0.1, at - 0.005, Z1 - 0.1), 0.032, 6)
		var z := Z0 + 0.6
		while z < Z1:
			dm.box(p.steel, Vector3(0.48, 0.02, 0.05), Vector3(x, at - 0.05, z))
			if int(z) % 3 == 0:
				for s: float in [-0.265, 0.265]:
					dm.rod(p.dark, Vector3(x + s, at, z), Vector3(x + s, y, z), 0.01, 6)
			z += 1.0


## A lattice truss along the hall at `x`, hung under `y`, `deep` m deep: twin-angle chords with
## a zigzag of web members between, a gusset plate at every node.
func _truss(x: float, y: float, deep: float) -> void:
	var p = props
	var top := y - 0.32
	var low := y - deep
	for s: float in [-0.13, 0.13]:
		big.box(p.grey, Vector3(0.09, 0.14, Z1 - Z0), Vector3(x + s, top, (Z0 + Z1) * 0.5))
		big.box(p.grey, Vector3(0.09, 0.14, Z1 - Z0), Vector3(x + s, low, (Z0 + Z1) * 0.5))
	var step := deep * 1.6
	var n := int((Z1 - Z0) / step)
	step = (Z1 - Z0) / n
	for i in n:
		var z := Z0 + step * i
		big.bar(p.grey, Vector3(x, low, z), Vector3(x, top, z + step * 0.5), Vector2(0.07, 0.07))
		big.bar(p.grey, Vector3(x, top, z + step * 0.5), Vector3(x, low, z + step), Vector2(0.07, 0.07))
		dm.box(p.dark, Vector3(0.05, 0.24, 0.34), Vector3(x, low + 0.08, z))
		dm.box(p.dark, Vector3(0.05, 0.24, 0.34), Vector3(x, top - 0.08, z + step * 0.5))
		for s: float in [-1.0, 1.0]:
			dm.bolt(p.steel, Vector3(x + s * 0.175, low, z), Vector3(s, 0, 0), 0.03, 0.02)
			dm.bolt(p.steel, Vector3(x + s * 0.175, top, z + step * 0.5), Vector3(s, 0, 0), 0.03, 0.02)


## Wall columns: I-beams on base plates with a haunch up to the ceiling, both storeys.
func _columns() -> void:
	for base: float in [0.0, Shell.DECK_Y]:
		var y1 := (Shell.DECK_Y - Shell.DECK_T if base == 0.0 else Shell.HEIGHT) - 0.03
		for x in BACK_COLUMNS:
			_column(Vector3(x, base, Shell.Z_BACK - 0.1), Vector3.FORWARD, y1)
		for z in SIDE_COLUMNS:
			_column(Vector3(Shell.X0 + 0.1, base, z), Vector3.RIGHT, y1)
	for z: float in [-59.5, -8.0]:
		_column(Vector3(Shell.X1 - 0.1, 0, z), Vector3.LEFT, Shell.HEIGHT - 0.03)


func _column(at: Vector3, out: Vector3, y1: float) -> void:
	var p = props
	var c := at + out * 0.17
	big.i_beam(p.grey, c, Vector3(c.x, y1, c.z), Vector2(0.3, 0.32), out)
	var side := out.cross(Vector3.UP)
	var b := Basis(side, Vector3.UP, side.cross(Vector3.UP))
	big.box(p.dark, Vector3(0.5, 0.05, 0.42), at + out * 0.22 + Vector3(0, 0.025, 0), b)
	big.bar(p.grey, Vector3(at.x, y1 - 1.3, at.z) + out * 0.3, Vector3(at.x, y1 - 0.12, at.z) + out * 1.35, Vector2(0.2, 0.16), out)
	dm.box(p.hazard, Vector3(0.32, 1.1, 0.012), at + out * 0.337 + Vector3(0, 0.75, 0), b)
	for s: float in [-1.0, 1.0]:
		for d: float in [0.08, 0.36]:
			dm.bolt(p.steel, at + out * d + side * s * 0.21 + Vector3(0, 0.05, 0), Vector3.UP, 0.025, 0.03)
	var box := AABB(at - side * 0.27, Vector3.ZERO).expand(Vector3(at.x, y1, at.z) + side * 0.27 + out * 0.45)
	placed.append({"id": "column", "box": box})


## A fitting stood on the floor, solid.
func _stand(kit, id: String, at: Vector3, turn: float) -> void:
	var b := Basis(Vector3.UP, turn)
	dm.add(props.call("prop", id), Transform3D(b, at))
	var size: Vector3 = Props.SOLID[id]
	var box := Transform3D(b, at) * AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
	kit.solid(box.size, box.get_center())
	placed.append({"id": id, "box": box})
