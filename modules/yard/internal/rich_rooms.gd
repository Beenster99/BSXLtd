extends RefCounted
## The rooms' set dressing for the rich geometry pass (yard.rich_geometry), over RoomDetail's
## panels: fittings on the wall panels (breakers, pipe stacks, fire points, scrubbers, hatches,
## lockers...), portal frames and a round duct down the corridor, ducts with diffusers and
## sprinklers under the ceilings, cages round the lamps, handrails. It places a fitting only where
## nothing else is: signs, buttons, furniture, openings and lamps are all kept clear.
## Presentation only: no collision, no lights; merged meshes that fade out far off.

const Props := preload("res://modules/yard/internal/rich_props.gd")
const DetailMesh := preload("res://modules/yard/internal/detail_mesh.gd")
const RoomDetail := preload("res://modules/yard/internal/room_detail.gd")

## The rooms dressed, and what each one's walls carry (in rough order of how often).
const WALLS := {
	"corridor": ["hatch", "pipes", "breaker", "cable_run", "fire_point", "intercom", "vent", "o2_locker", "hatch", "screen"],
	"airlock": ["o2_locker", "pipes", "cable_run", "breaker"],
	"crew": ["hatch", "vent", "intercom", "fire_point", "hatch", "screen"],
	"contracts": ["hatch", "intercom", "vent", "screen", "fire_point"],
	"racking": ["breaker", "pipes", "fire_point", "cable_run", "hose_reel", "hatch", "o2_locker", "pipes", "vent"],
}
## One fitting on every Nth free panel.
const EVERY := {"corridor": 2, "airlock": 2, "crew": 3, "contracts": 3, "racking": 2}
## A fitting's place on its panel: half its width, its bottom and top, how far it stands out (m).
const KEEP := {
	"breaker": Vector4(0.36, 0.0, 3.05, 0.23), "pipes": Vector4(0.45, 0.0, 3.18, 0.36), "fire_point": Vector4(0.3, 1.15, 2.3, 0.24),
	"hatch": Vector4(0.42, 1.4, 2.32, 0.12), "vent": Vector4(0.47, 1.75, 3.1, 0.25), "hose_reel": Vector4(0.37, 1.2, 2.15, 0.29),
	"o2_locker": Vector4(0.37, 1.05, 2.4, 0.33), "intercom": Vector4(0.18, 1.25, 3.08, 0.1), "screen": Vector4(0.49, 0.0, 2.3, 0.1),
	"cable_run": Vector4(0.24, 0.0, 3.15, 0.16),
}
## The corridor's portal frames (x), between its lamps and clear of its doors.
const PORTALS: Array[float] = [-27.0, -21.0, -15.0, -3.0, 3.0, 15.0, 21.0, 39.0]
## The corridor's duct runs (from, to in x), broken at the doors' signs.
const DUCTS: Array[Vector2] = [Vector2(-32.6, 3.6), Vector2(9.4, 26.4), Vector2(34.0, 45.4)]

var dm := DetailMesh.new()    # casts no shadow, fades out
var big := DetailMesh.new()   # the big shapes: always drawn
var props: RefCounted
## What was placed: {id, room, box}.
var placed: Array[Dictionary] = []
var _kit
var _keep_out: Array[AABB] = []


## Dresses the rooms `room_detail` lined, under `station`; `standing` ({box}) is what else is there.
func build(kit, station: Node3D, room_detail: RefCounted, standing: Array[Dictionary] = []) -> void:
	_kit = kit
	props = Props.new(kit)
	_find_keep_out(station)
	for s: Dictionary in standing:
		_keep_out.append(s.box)
	_corridor()
	_airlock()
	_ceilings()
	_lamp_cages()
	for p: Dictionary in room_detail.get("panels"):
		_dress(p)
	var node := Node3D.new()
	node.name = "RichRooms"
	station.add_child(node)
	big.commit(node, "Big", false)
	dm.commit(node, "Kit", false, 45.0)


## Everything already standing in or on the rooms: signs, buttons, screens, furniture.
func _find_keep_out(station: Node3D) -> void:
	for n: Node in station.find_children("*", "Node3D", true, false):
		if n is Label3D:
			var l := n as Label3D
			_keep_out.append((l.global_transform * l.get_aabb()).grow(0.08))
		elif n is Area3D and n.is_in_group("gfx_interactable"):
			_keep_out.append(AABB((n as Node3D).global_position, Vector3.ZERO).grow(0.45))
		elif n is MeshInstance3D and (n as MeshInstance3D).mesh != null and not n.has_meta(&"yard_tile") and not String(n.name).begins_with("Detail"):
			var b := (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
			if b.get_longest_axis_size() < 6.0:   # (longer: a wall, a strip, a pipe run)
				_keep_out.append(b.grow(0.03))


func _free(box: AABB) -> bool:
	for b in _keep_out:
		if b.intersects(box):
			return false
	return true


var _seen: Dictionary = {}


func _dress(p: Dictionary) -> void:
	var room: String = p.room
	if not WALLS.has(room):
		return
	var n := int(_seen.get(room, 0))
	_seen[room] = n + 1
	if n % int(EVERY[room]) != 0:
		return
	var list: Array = WALLS[room]
	var w: Dictionary = p.wall
	var side: float = p.side
	var out := Vector3(0, 0, side) if w.along_x else Vector3(side, 0, 0)
	var along := Vector3.RIGHT if w.along_x else Vector3.BACK
	var at := RoomDetail.face_point(w, side, float(p.at), float(w.y0), 0.0)
	# The first of the list, from this panel's turn on, that has room here.
	for i in list.size():
		var id: String = list[(n / int(EVERY[room]) + i) % list.size()]
		var k: Vector4 = KEEP[id]
		var box := AABB(at - along * k.x + Vector3(0, k.y, 0), Vector3.ZERO).expand(at + along * k.x + Vector3(0, k.z, 0) + out * k.w)
		if k.z > float(p.top) - 0.02 or not _free(box.grow(-0.01)):
			continue
		dm.add(props.call("prop", id), Props.on_wall(at + out * 0.0065, out))
		_keep_out.append(box)
		placed.append({"id": id, "room": room, "box": box})
		return


# --- The corridor (x -34..46, z -4..0, 3.2 m high) ----------------------------------------------

func _corridor() -> void:
	var p = props
	for x in PORTALS:
		_portal(x)
	for run in DUCTS:
		_duct([Vector3(run.x, 2.86, -4.0), Vector3(run.x, 2.86, -3.52), Vector3(run.y, 2.86, -3.52), Vector3(run.y, 2.86, -4.0)], 0.17, 1.5, 3.17)
		for x: float in [run.x, run.y]:
			big.box(p.dark, Vector3(0.5, 0.5, 0.05), Vector3(x, 2.86, -3.885))
		# Diffusers along its underside.
		var x := run.x + 2.4
		while x < run.y - 1.0:
			dm.lathe(p.dark, Vector3(x, 2.72, -3.5), Vector3.DOWN, [Vector2(0.06, 0), Vector2(0.06, 0.04), Vector2(0.11, 0.09), Vector2(0.095, 0.09), Vector2(0, 0.05)], 16)
			x += 3.0
	# Couplings and valves on the service pipes the other side.
	for i in range(-31, 45, 4):
		dm.drum(p.dark, Vector3(i, 2.86, -0.38), Vector3.RIGHT, 0.075, 0.12, 14)
		dm.bolt_ring(p.steel, Vector3(i + 0.06, 2.86, -0.38), Vector3.RIGHT, 0.06, 6, 0.008, 0.01)
		dm.drum(p.steel, Vector3(i + 1.3, 2.98, -0.84), Vector3.RIGHT, 0.07, 0.08, 14)
	# Handrails along both walls at hand height, broken at the doors.
	for run: Array in [[-4.0, 1.0, [[-33.4, 4.7], [7.8, 27.7], [32.3, 45.6]]], [0.0, -1.0, [[-33.4, -7.3], [-4.7, 8.7], [11.3, 30.7], [33.3, 45.6]]]]:
		var z := float(run[0]) + float(run[1]) * 0.2
		for r: Array in run[2]:
			dm.rod(p.chrome, Vector3(r[0], 0.98, z), Vector3(r[1], 0.98, z), 0.02, 10, true)
			var n := maxi(2, int((float(r[1]) - float(r[0])) / 1.8))
			for i in n + 1:
				var x := lerpf(float(r[0]) + 0.08, float(r[1]) - 0.08, float(i) / n)
				dm.pipe(p.dark, [Vector3(x, 0.9, z - float(run[1]) * 0.09), Vector3(x, 0.9, z), Vector3(x, 0.965, z)] as Array[Vector3], 0.011, 6, 0.025)
				dm.drum(p.dark, Vector3(x, 0.9, z - float(run[1]) * 0.085), Vector3.BACK, 0.032, 0.012, 12)
	# Deck hatches with their ring pulls, down the middle.
	for x: float in [-24.0, -11.0, 1.2, 13.0, 24.0, 36.0]:
		dm.box(p.dark, Vector3(1.06, 0.012, 1.06), Vector3(x, 0.004, -2.0))
		dm.box(p.tread, Vector3(0.96, 0.012, 0.96), Vector3(x, 0.008, -2.0))
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				dm.bolt(p.steel, Vector3(x + sx * 0.44, 0.012, -2.0 + sz * 0.44), Vector3.UP, 0.02, 0.007)
			dm.box(p.dark, Vector3(0.05, 0.006, 0.16), Vector3(x + sx * 0.32, 0.0135, -2.0))


## A portal frame round the corridor: deep posts with chamfered shoulders up to a head beam, an
## orange edge, bolts, and a lit marker each side.
func _portal(x: float) -> void:
	var p = props
	for s: float in [-1.0, 1.0]:
		var z := -2.0 + s * 1.9
		big.box(p.grey, Vector3(0.34, 2.62, 0.2), Vector3(x, 1.31, z - s * 0.09))
		big.box(p.dark, Vector3(0.44, 0.26, 0.28), Vector3(x, 0.13, z - s * 0.12))
		big.bar(p.grey, Vector3(x, 2.5, z - s * 0.12), Vector3(x, 3.04, z - s * 0.62), Vector2(0.34, 0.2), Vector3.UP)
		for e: float in [-1.0, 1.0]:
			dm.box(p.orange, Vector3(0.02, 2.2, 0.03), Vector3(x + e * 0.12, 1.4, z - s * 0.196))
			for y: float in [0.45, 1.3, 2.3]:
				dm.bolt(p.steel, Vector3(x + e * 0.06, y, z - s * 0.19), Vector3(0, 0, -s), 0.02, 0.014)
		dm.box(p.black, Vector3(0.1, 0.34, 0.02), Vector3(x, 1.78, z - s * 0.196))
		dm.box(p.lit_blue, Vector3(0.05, 0.28, 0.012), Vector3(x, 1.78, z - s * 0.205))
	big.box(p.grey, Vector3(0.34, 0.2, 2.7), Vector3(x, 3.09, -2.0))
	dm.box(p.orange, Vector3(0.345, 0.03, 2.3), Vector3(x, 3.0, -2.0))


## A round duct through `points` with a flange every `every` m, hung from `ceiling` (y).
func _duct(points: Array, radius: float, every: float, ceiling: float, into: RefCounted = null) -> void:
	var p = props
	var path: Array[Vector3] = []
	path.assign(points)
	(into if into else big).call("pipe", p.white, path, radius, 18, radius * 1.6)
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var length := a.distance_to(b)
		var n := int(length / every)
		if n < 1:
			continue
		for j in range(1, n):
			var at := a.lerp(b, float(j) / n)
			var dir := (b - a).normalized()
			dm.lathe(p.steel, at - dir * 0.02, dir, [Vector2(radius, 0), Vector2(radius + 0.025, 0), Vector2(radius + 0.025, 0.04), Vector2(radius, 0.04)], 18)
			if j % 2 == 0:
				var side := dir.cross(Vector3.UP).normalized() * (radius + 0.02)
				for s: float in [-1.0, 1.0]:
					if ceiling > at.y:
						dm.rod(p.dark, at + side * s, Vector3(at.x + side.x * s, ceiling, at.z + side.z * s), 0.008, 6)


# --- The airlock (x -40..-34, z -5..1) ----------------------------------------------------------

func _airlock() -> void:
	var p = props
	# Suit umbilicals looped by the lockers, pump lines round the ceiling, a grating's frame.
	for z: float in [-4.72, 0.72]:
		big.pipe(p.copper, [Vector3(-39.7, 2.96, z), Vector3(-34.3, 2.96, z)] as Array[Vector3], 0.05, 12)
		big.pipe(p.steel, [Vector3(-39.7, 2.8, z), Vector3(-34.3, 2.8, z)] as Array[Vector3], 0.035, 12)
		for i in 4:
			dm.box(p.dark, Vector3(0.05, 0.34, 0.16), Vector3(-39.2 + i * 1.45, 2.9, z))
	for x: float in [-39.55, -34.45]:   # pressure ribs round the chamber
		for z: float in [-4.84, 0.84]:
			big.box(p.grey, Vector3(0.24, 3.16, 0.14), Vector3(x, 1.58, z))
		big.box(p.grey, Vector3(0.24, 0.16, 5.7), Vector3(x, 3.1, -2.0))
	for sx: float in [-1.0, 1.0]:
		dm.box(p.dark, Vector3(0.1, 0.03, 5.06), Vector3(-37.0 + sx * 2.54, 0.01, -2.0))
		dm.box(p.dark, Vector3(5.1, 0.032, 0.1), Vector3(-37.0, 0.01, -2.0 + sx * 2.54))
	# Purge nozzles in the ceiling.
	for x: float in [-38.8, -35.2]:
		for z: float in [-3.8, -0.2]:
			dm.lathe(p.steel, Vector3(x, 3.17, z), Vector3.DOWN, [Vector2(0.12, 0), Vector2(0.12, 0.03), Vector2(0.06, 0.05), Vector2(0.05, 0.12), Vector2(0.09, 0.17), Vector2(0.075, 0.17), Vector2(0, 0.1)], 16)


# --- Ceilings and lamps -------------------------------------------------------------------------

func _ceilings() -> void:
	var p = props
	# The crew room and the contracts desk: a duct down one side, sprinklers down the middle.
	_duct([Vector3(0.6, 2.72, 11.9), Vector3(0.6, 2.72, 10.6), Vector3(19.3, 2.72, 10.6), Vector3(19.3, 2.72, 11.9)], 0.19, 1.5, 3.17)
	for x: float in [4.0, 8.5, 12.5, 16.5]:
		_diffuser(Vector3(x, 2.56, 10.6))
	_duct([Vector3(-11.4, 2.72, 9.9), Vector3(-11.4, 2.72, 8.9), Vector3(-0.8, 2.72, 8.9), Vector3(-0.8, 2.72, 9.9)], 0.17, 1.5, 3.17)
	for x: float in [-9.0, -6.0, -3.0]:
		_diffuser(Vector3(x, 2.58, 8.9))
	for run: Array in [[Vector3(0.4, 3.0, 6.1), Vector3(19.6, 3.0, 6.1)], [Vector3(-11.6, 3.0, 5.3), Vector3(-0.4, 3.0, 5.3)]]:
		_sprinklers(run[0], run[1], 3.17, 3.0, 0.022)


## A round air diffuser hanging off a duct: a neck and three nested cones.
func _diffuser(at: Vector3, size := 1.0) -> void:
	var p = props
	dm.rod(p.white, at + Vector3(0, 0.05, 0), at - Vector3(0, 0.05, 0) * size, 0.09 * size, 14)
	for i in 3:
		var r := (0.12 + i * 0.05) * size
		dm.lathe(p.white, at - Vector3(0, (0.05 + (2 - i) * 0.018) * size, 0), Vector3.DOWN, [Vector2(r - 0.045 * size, 0), Vector2(r, 0.04 * size), Vector2(r - 0.008, 0.044 * size), Vector2(r - 0.05 * size, 0.006)], 18)


## A red sprinkler main from `a` to `b` on hangers, a head every `every` m.
func _sprinklers(a: Vector3, b: Vector3, ceiling: float, every: float, radius: float) -> void:
	var p = props
	dm.rod(p.red, a, b, radius, 10, true)
	var n := maxi(1, int(a.distance_to(b) / every))
	for i in n:
		var at := a.lerp(b, (i + 0.5) / n)
		dm.drum(p.red, at, (b - a).normalized(), radius * 1.6, radius * 3.5, 12)
		dm.rod(p.chrome, at, at - Vector3(0, radius * 4.0, 0), radius * 0.5, 8)
		dm.drum(p.chrome, at - Vector3(0, radius * 4.2, 0), Vector3.UP, radius * 1.4, radius * 0.3, 12)
		var h := at + (b - a).normalized() * every * 0.3
		dm.rod(p.dark, h, Vector3(h.x, ceiling, h.z), 0.007, 6)


## A frame of louvres round each lit panel, so a lamp is a fitting and not a bright tile.
func _lamp_cages() -> void:
	var p = props
	for l: Dictionary in _kit.lamps:
		var at: Vector3 = l.at
		var s: Vector2 = l.panel
		var y := at.y - 0.115
		var room := YardLayout.room_at(at - Vector3(0, 0.5, 0))
		var t := 0.03 if room != "racking" else 0.06
		var drop := 0.09 if room != "racking" else 0.16
		for e: float in [-1.0, 1.0]:
			dm.box(p.dark, Vector3(s.x + 0.2, drop, t), Vector3(at.x, y, at.z + e * (s.y * 0.5 + 0.085)))
			dm.box(p.dark, Vector3(t, drop, s.y + 0.14), Vector3(at.x + e * (s.x * 0.5 + 0.085), y, at.z))
		var long_x := s.x >= s.y
		var length := maxf(s.x, s.y)
		var n := maxi(2, int(length / 0.4))
		for i in range(1, n):
			var o := -length * 0.5 + length * i / n
			var c := Vector3(at.x + (o if long_x else 0.0), y - 0.01, at.z + (0.0 if long_x else o))
			dm.box(p.steel, Vector3(0.008, drop * 0.6, s.y) if long_x else Vector3(s.x, drop * 0.6, 0.008), c)
