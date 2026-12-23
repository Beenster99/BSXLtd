extends RefCounted
## The station's fittings for the rich geometry pass (yard.rich_geometry), each modelled once in
## its own space and then stood wherever a room wants one: `prop("fire_point")` gives a
## DetailMesh to add to another. Wall fittings: origin on the wall's face at floor level, +x
## along the wall, +y up, +z out into the room; they stay inside a panel 1 m wide. Floor
## fittings: origin on the floor under their middle, front +z. Shapes only; no collision, no
## lights (lit faces are YardKit.glow).

const Kit := preload("res://modules/yard/internal/yard_kit.gd")
const DetailMesh := preload("res://modules/yard/internal/detail_mesh.gd")

## Each floor fitting's solid size (m, width, height, depth), for what stands one up.
const SOLID := {
	"drums": Vector3(1.3, 0.95, 1.3), "tool_chest": Vector3(1.1, 1.15, 0.6), "crates": Vector3(1.3, 1.5, 1.1),
	"cable_reel": Vector3(0.9, 1.3, 1.3), "pallet_truck": Vector3(0.75, 1.3, 1.9), "gas_rack": Vector3(1.2, 1.7, 0.5),
	"workbench": Vector3(2.2, 1.0, 0.8), "barrier": Vector3(1.6, 1.05, 0.4), "forklift": Vector3(1.25, 2.2, 2.9),
}

var white: Material
var grey: Material
var dark: Material
var black: Material
var steel: Material
var chrome: Material
var copper: Material
var orange: Material
var yellow: Material
var red: Material
var blue: Material
var green: Material
var rubber: Material
var hazard: Material
var tread: Material
var wood: Material
var canvas: Material
var lit_white: Material
var lit_green: Material
var lit_amber: Material
var lit_blue: Material
var lit_red: Material
var _made: Dictionary = {}


func _init(kit) -> void:
	var k = kit
	white = k.paint(Color(0.84, 0.85, 0.87), 0.1, 0.4, "gloss_paint")
	grey = k.paint(Color(0.5, 0.53, 0.58), 0.2, 0.5, "satin_paint")
	dark = k.paint(Color(0.2, 0.215, 0.24), 0.6, 0.5, "gunmetal")
	black = k.paint(Color(0.07, 0.07, 0.08), 0.1, 0.6, "plastic_textured")
	steel = k.paint(Color(0.6, 0.62, 0.65), 0.75, 0.38, "brushed_steel")
	chrome = k.paint(Color(0.8, 0.82, 0.85), 0.85, 0.2, "polished_steel")
	copper = k.paint(Color(0.72, 0.43, 0.27), 0.8, 0.38, "copper")
	orange = k.paint(Kit.ORANGE, 0.1, 0.4, "enamel")
	yellow = k.paint(Color(1.0, 0.76, 0.1), 0.1, 0.4, "enamel")
	red = k.paint(Color(0.72, 0.09, 0.07), 0.1, 0.3, "gloss_paint")
	blue = k.paint(Color(0.16, 0.32, 0.55), 0.15, 0.4, "enamel")
	green = k.paint(Color(0.18, 0.42, 0.3), 0.15, 0.4, "enamel")
	rubber = k.paint(Color(0.06, 0.06, 0.065), 0.0, 0.88, "rubber")
	hazard = k.paint(Color(1.0, 0.78, 0.1), 0.1, 0.6, "hazard_stripes")
	tread = k.paint(Color(0.4, 0.42, 0.45), 0.6, 0.5, "tread_diamond_steel")
	wood = k.paint(Color(0.55, 0.42, 0.26), 0.0, 0.85, "wood")
	canvas = k.paint(Color(0.32, 0.36, 0.3), 0.0, 0.92, "canvas")
	lit_white = k.glow(Kit.LAMP, 3.0)
	lit_green = k.glow(Color(0.25, 1.0, 0.45), 2.5)
	lit_amber = k.glow(Color(1.0, 0.62, 0.15), 2.5)
	lit_blue = k.glow(Color(0.3, 0.7, 1.0), 2.0)
	lit_red = k.glow(Color(1.0, 0.2, 0.14), 2.5)


## The fitting `id`, made on first use.
func prop(id: String) -> RefCounted:
	if not _made.has(id):
		var d := DetailMesh.new()
		d.cell = 1000.0   # one batch a material
		call("_" + id, d)
		_made[id] = d
	return _made[id]


## Where a wall fitting at `at` (on the face, floor level) facing `out` stands.
static func on_wall(at: Vector3, out: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out.normalized()), at)


# --- On a wall ------------------------------------------------------------------------------

func _breaker(d) -> void:
	d.box(grey, Vector3(0.66, 0.92, 0.16), Vector3(0, 1.72, 0.07))
	d.box(white, Vector3(0.6, 0.86, 0.03), Vector3(0, 1.72, 0.165))
	for y: float in [1.44, 1.72, 2.0]:
		d.rod(steel, Vector3(-0.31, y - 0.05, 0.17), Vector3(-0.31, y + 0.05, 0.17), 0.014, 8)
	d.box(black, Vector3(0.05, 0.18, 0.03), Vector3(0.23, 1.72, 0.19))
	d.box(chrome, Vector3(0.022, 0.13, 0.03), Vector3(0.23, 1.72, 0.212))
	d.box(yellow, Vector3(0.16, 0.14, 0.006), Vector3(-0.08, 1.95, 0.183))
	for i in 5:
		d.box(black, Vector3(0.3, 0.012, 0.012), Vector3(-0.04, 1.4 + i * 0.03, 0.184))
	for i in 3:
		d.drum([lit_green, lit_green, lit_amber][i], Vector3(0.06 + i * 0.06, 2.08, 0.183), Vector3.BACK, 0.014, 0.014, 10)
	# Conduits up out of its top and down to the floor, on saddles.
	for x: float in [-0.2, -0.08, 0.14]:
		d.rod(steel, Vector3(x, 2.17, 0.07), Vector3(x, 3.02, 0.07), 0.022, 8)
		d.cone(dark, Vector3(x, 2.17, 0.07), Vector3(x, 2.24, 0.07), 0.036, 0.03, 8)
		d.box(dark, Vector3(0.09, 0.03, 0.05), Vector3(x, 2.62, 0.055))
	d.rod(steel, Vector3(0.2, 0.0, 0.06), Vector3(0.2, 1.28, 0.06), 0.028, 8)
	d.cone(dark, Vector3(0.2, 1.2, 0.06), Vector3(0.2, 1.27, 0.06), 0.034, 0.044, 8)


func _pipes(d) -> void:
	var cols: Array = [[-0.33, 0.055, copper], [-0.16, 0.038, steel], [0.02, 0.075, white], [0.21, 0.038, blue], [0.34, 0.028, steel]]
	for c: Array in cols:
		var x: float = c[0]
		var r: float = c[1]
		d.rod(c[2], Vector3(x, 0.0, 0.13), Vector3(x, 3.18, 0.13), r, 14)
		for y: float in [0.05, 1.18, 2.55, 3.1]:
			d.drum(dark, Vector3(x, y, 0.13), Vector3.UP, r + 0.018, 0.035, 14)
	for y: float in [0.72, 2.18]:
		d.box(dark, Vector3(0.88, 0.05, 0.04), Vector3(0, y, 0.03))
		for c: Array in cols:
			d.box(steel, Vector3(float(c[1]) * 2.0 + 0.05, 0.035, 0.012), Vector3(c[0], y, 0.13 + float(c[1]) + 0.005))
	# A valve with its handwheel on the big one, a gauge on the copper.
	d.drum(dark, Vector3(0.02, 1.55, 0.13), Vector3.UP, 0.11, 0.2, 14)
	d.bolt_ring(steel, Vector3(0.02, 1.65, 0.13), Vector3.UP, 0.095, 6, 0.012, 0.012)
	d.rod(chrome, Vector3(0.02, 1.55, 0.2), Vector3(0.02, 1.55, 0.31), 0.014, 8)
	_wheel(d, red, Vector3(0.02, 1.55, 0.31), 0.13)
	d.rod(steel, Vector3(-0.33, 1.62, 0.17), Vector3(-0.33, 1.62, 0.25), 0.012, 8)
	d.drum(dark, Vector3(-0.33, 1.62, 0.262), Vector3.BACK, 0.062, 0.03, 16)
	d.drum(white, Vector3(-0.33, 1.62, 0.2765), Vector3.BACK, 0.052, 0.006, 16)
	d.box(red, Vector3(0.006, 0.042, 0.003), Vector3(-0.323, 1.632, 0.281), Basis(Vector3.BACK, -0.6))


func _wheel(d, mat: Material, at: Vector3, r: float) -> void:
	var ring: Array[Vector3] = []
	for i in 19:
		var a := TAU * i / 18.0
		ring.append(at + Vector3(cos(a) * r, sin(a) * r, 0))
	d.curve(mat, ring, r * 0.09, 8)
	for i in 3:
		var a := TAU * i / 3.0
		d.rod(mat, at, at + Vector3(cos(a) * r, sin(a) * r, 0), r * 0.07, 6)
	d.drum(mat, at, Vector3.BACK, r * 0.2, 0.03, 12)


func _fire_point(d) -> void:
	d.box(red, Vector3(0.56, 1.02, 0.03), Vector3(0, 1.72, 0.015))
	d.box(white, Vector3(0.5, 0.16, 0.006), Vector3(0, 2.11, 0.033))
	d.box(red, Vector3(0.1, 0.1, 0.004), Vector3(-0.16, 2.11, 0.037))
	for x: float in [-0.13, 0.14]:
		var body: Material = red if x < 0.0 else chrome
		d.lathe(body, Vector3(x, 1.32, 0.12), Vector3.UP, [Vector2(0, 0), Vector2(0.066, 0), Vector2(0.078, 0.014), Vector2(0.078, 0.42), Vector2(0.066, 0.47), Vector2(0.03, 0.5), Vector2(0.024, 0.53), Vector2(0, 0.53)], 18)
		d.box(white if x < 0.0 else red, Vector3(0.08, 0.13, 0.01), Vector3(x, 1.6, 0.197))
		d.box(black, Vector3(0.03, 0.06, 0.05), Vector3(x, 1.87, 0.12))
		d.box(chrome, Vector3(0.022, 0.012, 0.13), Vector3(x, 1.905, 0.15), Basis(Vector3.RIGHT, 0.25))
		d.curve(rubber, [Vector3(x + 0.02, 1.87, 0.13), Vector3(x + 0.085, 1.86, 0.15), Vector3(x + 0.105, 1.76, 0.16), Vector3(x + 0.1, 1.58, 0.16), Vector3(x + 0.095, 1.5, 0.16)] as Array[Vector3], 0.011, 8)
		d.cone(black, Vector3(x + 0.095, 1.51, 0.16), Vector3(x + 0.095, 1.4, 0.16), 0.013, 0.03, 10)
		for y: float in [1.42, 1.7]:
			d.box(dark, Vector3(0.18, 0.025, 0.012), Vector3(x, y, 0.2))
			d.box(dark, Vector3(0.012, 0.025, 0.18), Vector3(x - 0.085, y, 0.11))


func _hatch(d) -> void:
	# An access hatch: a frame, a door with a pressed cross, quarter-turn latches, a handle.
	d.box(dark, Vector3(0.82, 0.82, 0.03), Vector3(0, 1.86, 0.012))
	d.box(white, Vector3(0.74, 0.74, 0.03), Vector3(0, 1.86, 0.035))
	for s: float in [-1.0, 1.0]:
		d.box(white, Vector3(0.78, 0.045, 0.016), Vector3(0, 1.86, 0.054), Basis(Vector3.BACK, s * PI * 0.25))
		for y: float in [1.56, 1.86, 2.16]:
			d.drum(steel, Vector3(s * 0.33, y, 0.056), Vector3.BACK, 0.026, 0.014, 12)
			d.box(black, Vector3(0.034, 0.006, 0.004), Vector3(s * 0.33, y, 0.064), Basis(Vector3.BACK, 0.7))
	for s: float in [-1.0, 1.0]:
		d.rod(chrome, Vector3(0.1 * s, 1.63, 0.05), Vector3(0.1 * s, 1.63, 0.1), 0.01, 8)
	d.rod(chrome, Vector3(-0.115, 1.63, 0.1), Vector3(0.115, 1.63, 0.1), 0.012, 8, true)
	d.box(orange, Vector3(0.2, 0.05, 0.005), Vector3(0, 2.11, 0.053))


func _vent(d) -> void:
	# An air scrubber: a housing, two fans behind guards, a filter drawer, a status lamp.
	d.box(grey, Vector3(0.92, 0.6, 0.2), Vector3(0, 2.1, 0.09))
	d.box(dark, Vector3(0.86, 0.42, 0.02), Vector3(0, 2.15, 0.193))
	for x: float in [-0.21, 0.21]:
		d.lathe(steel, Vector3(x, 2.15, 0.2), Vector3.BACK, [Vector2(0.185, 0), Vector2(0.185, 0.03), Vector2(0.165, 0.03), Vector2(0.165, 0)], 24)
		d.drum(black, Vector3(x, 2.15, 0.205), Vector3.BACK, 0.165, 0.006, 24)
		for b in 6:
			d.box(steel, Vector3(0.05, 0.13, 0.006), Vector3(x, 2.15, 0.213) + Vector3(0, 0.085, 0).rotated(Vector3.BACK, TAU * b / 6.0), Basis(Vector3.BACK, TAU * b / 6.0) * Basis(Vector3.UP, 0.5))
		d.drum(dark, Vector3(x, 2.15, 0.22), Vector3.BACK, 0.04, 0.03, 14)
		for r: float in [0.08, 0.125]:
			d.lathe(chrome, Vector3(x, 2.15, 0.231), Vector3.BACK, [Vector2(r, 0), Vector2(r + 0.005, 0.003), Vector2(r, 0.006), Vector2(r - 0.005, 0.003), Vector2(r, 0)], 20)
		for b in 4:
			d.box(chrome, Vector3(0.34, 0.006, 0.005), Vector3(x, 2.15, 0.232), Basis(Vector3.BACK, PI * b / 4.0))
	d.box(white, Vector3(0.7, 0.09, 0.02), Vector3(-0.06, 1.87, 0.197))
	d.box(chrome, Vector3(0.18, 0.014, 0.022), Vector3(-0.06, 1.87, 0.215))
	d.box(lit_green, Vector3(0.05, 0.02, 0.01), Vector3(0.38, 1.87, 0.195))
	d.box(grey, Vector3(0.3, 0.7, 0.16), Vector3(0, 2.72, 0.07))
	for y: float in [2.5, 2.8, 3.05]:
		d.box(dark, Vector3(0.34, 0.03, 0.18), Vector3(0, y, 0.08))


func _hose_reel(d) -> void:
	d.box(red, Vector3(0.7, 0.72, 0.03), Vector3(0, 1.75, 0.015))
	for x: float in [-0.05, 0.05]:
		d.box(dark, Vector3(0.05, 0.1, 0.1), Vector3(x * 0.8, 1.75, 0.05))
	d.lathe(dark, Vector3(0, 1.75, 0.06), Vector3.BACK, [Vector2(0, 0), Vector2(0.31, 0), Vector2(0.31, 0.012), Vector2(0.13, 0.012), Vector2(0.13, 0.15), Vector2(0.31, 0.15), Vector2(0.31, 0.162), Vector2(0, 0.162)], 28)
	for r in 3:
		for l in 4:
			var radius := 0.165 + r * 0.045
			var z := 0.092 + l * 0.032
			var ring: Array[Vector3] = []
			for i in 21:
				var a := TAU * i / 20.0
				ring.append(Vector3(cos(a) * radius, 1.75 + sin(a) * radius, z))
			if r == 2 or l == 3:
				d.curve(yellow, ring, 0.018, 6)
	d.curve(yellow, [Vector3(0.25, 1.75, 0.16), Vector3(0.27, 1.5, 0.17), Vector3(0.24, 1.32, 0.15), Vector3(0.2, 1.28, 0.1)] as Array[Vector3], 0.018, 8)
	d.cone(chrome, Vector3(0.2, 1.3, 0.1), Vector3(0.12, 1.24, 0.09), 0.024, 0.012, 10)
	_wheel(d, chrome, Vector3(0, 1.75, 0.25), 0.07)


func _o2_locker(d) -> void:
	# An emergency locker: rounded door with a window, a mask and bottles behind it, a hazard edge.
	d.box(orange, Vector3(0.7, 1.22, 0.2), Vector3(0, 1.72, 0.09))
	d.box(black, Vector3(0.52, 0.72, 0.01), Vector3(0, 1.84, 0.19))
	for x: float in [-0.13, 0.02]:
		d.lathe(green if x < 0.0 else white, Vector3(x, 1.52, 0.235), Vector3.UP, [Vector2(0, 0), Vector2(0.05, 0), Vector2(0.058, 0.012), Vector2(0.058, 0.36), Vector2(0.03, 0.42), Vector2(0.016, 0.45), Vector2(0, 0.45)], 14)
	d.lathe(rubber, Vector3(0.16, 1.86, 0.2), Vector3.BACK, [Vector2(0.075, 0), Vector2(0.07, 0.05), Vector2(0.03, 0.085), Vector2(0, 0.09)], 14)
	d.curve(rubber, [Vector3(0.16, 1.8, 0.27), Vector3(0.17, 1.66, 0.28), Vector3(0.11, 1.56, 0.29), Vector3(0.03, 1.6, 0.3), Vector3(0.02, 1.95, 0.25)] as Array[Vector3], 0.012, 6)
	for x: float in [-0.27, 0.27]:
		d.box(white, Vector3(0.03, 0.78, 0.12), Vector3(x, 1.84, 0.25))
	for y: float in [1.46, 2.22]:
		d.box(white, Vector3(0.57, 0.03, 0.12), Vector3(0, y, 0.25))
	d.box(hazard, Vector3(0.66, 0.1, 0.01), Vector3(0, 1.24, 0.194))
	d.box(white, Vector3(0.4, 0.07, 0.01), Vector3(0, 2.28, 0.194))
	d.box(lit_white, Vector3(0.46, 0.02, 0.03), Vector3(0, 2.195, 0.22))


func _intercom(d) -> void:
	d.box(dark, Vector3(0.34, 0.5, 0.06), Vector3(0, 1.55, 0.025))
	d.box(grey, Vector3(0.3, 0.46, 0.02), Vector3(0, 1.55, 0.06))
	d.box(lit_blue, Vector3(0.22, 0.13, 0.008), Vector3(0, 1.68, 0.069))
	for i in 5:
		d.box(black, Vector3(0.17, 0.009, 0.006), Vector3(-0.02, 1.53 - i * 0.02, 0.071))
	d.drum(lit_green, Vector3(-0.07, 1.39, 0.073), Vector3.BACK, 0.02, 0.016, 12)
	d.drum(red, Vector3(0.01, 1.39, 0.073), Vector3.BACK, 0.02, 0.016, 12)
	d.pipe(steel, [Vector3(0, 1.8, 0.04), Vector3(0, 3.05, 0.04)] as Array[Vector3], 0.014, 8)
	for y: float in [2.1, 2.7]:
		d.box(dark, Vector3(0.07, 0.025, 0.04), Vector3(0, y, 0.03))


func _screen(d) -> void:
	d.box(dark, Vector3(0.94, 0.6, 0.05), Vector3(0, 1.95, 0.05))
	d.box(black, Vector3(0.89, 0.55, 0.02), Vector3(0, 1.95, 0.075))
	d.box(lit_blue, Vector3(0.8, 0.05, 0.006), Vector3(0, 2.16, 0.084))
	for i in 6:   # a bar chart in lamps
		var h: float = [0.12, 0.2, 0.16, 0.26, 0.22, 0.3][i]
		d.box(lit_green if i < 4 else lit_amber, Vector3(0.05, h, 0.006), Vector3(-0.33 + i * 0.08, 1.76 + h * 0.5, 0.084))
	for i in 5:
		d.box(lit_blue, Vector3([0.28, 0.2, 0.24, 0.14, 0.26][i], 0.016, 0.006), Vector3(0.24, 1.8 + i * 0.06, 0.084))
	d.box(dark, Vector3(0.3, 0.2, 0.06), Vector3(0, 1.95, 0.01))
	d.pipe(rubber, [Vector3(0.3, 1.66, 0.05), Vector3(0.3, 1.45, 0.05), Vector3(0.42, 1.45, 0.05), Vector3(0.42, 0.0, 0.05)] as Array[Vector3], 0.014, 8)


func _cable_run(d) -> void:
	# A tray up the wall with a loom strapped in it, one cable slack.
	for s: float in [-1.0, 1.0]:
		d.box(steel, Vector3(0.02, 3.1, 0.07), Vector3(s * 0.2, 1.57, 0.045))
	for i in 11:
		d.box(steel, Vector3(0.38, 0.025, 0.012), Vector3(0, 0.12 + i * 0.29, 0.02))
	var mats: Array[Material] = [rubber, orange, rubber, blue, rubber, green, rubber]
	for i in 7:
		var x := -0.145 + i * 0.048
		var path: Array[Vector3] = []
		for j in 12:
			var y := 3.12 - j * 0.28
			path.append(Vector3(x + 0.008 * sin(j * 1.9 + i), y, 0.055 + 0.008 * cos(j * 1.3 + i * 2.0)))
		d.curve(mats[i], path, 0.02, 7)
	for y: float in [0.6, 1.47, 2.34]:
		d.box(black, Vector3(0.37, 0.03, 0.012), Vector3(0, y, 0.088))
	d.curve(orange, [Vector3(0.12, 2.3, 0.08), Vector3(0.2, 2.1, 0.13), Vector3(0.22, 1.85, 0.14), Vector3(0.15, 1.62, 0.12), Vector3(0.1, 1.5, 0.08)] as Array[Vector3], 0.014, 7)


# --- On the floor ------------------------------------------------------------------------------

func _drums(d) -> void:
	var at: Array = [[Vector3(-0.32, 0, -0.3), blue], [Vector3(0.33, 0, -0.28), blue], [Vector3(-0.3, 0, 0.34), orange], [Vector3(0.34, 0, 0.33), grey]]
	for a: Array in at:
		var p: Vector3 = a[0]
		d.lathe(a[1], p, Vector3.UP, [Vector2(0, 0.02), Vector2(0.27, 0.02), Vector2(0.285, 0), Vector2(0.29, 0.02), Vector2(0.28, 0.04), Vector2(0.28, 0.28), Vector2(0.292, 0.295), Vector2(0.28, 0.31), Vector2(0.28, 0.58), Vector2(0.292, 0.595), Vector2(0.28, 0.61), Vector2(0.28, 0.86), Vector2(0.29, 0.88), Vector2(0.285, 0.9), Vector2(0.27, 0.88), Vector2(0, 0.88)], 22)
		d.drum(steel, p + Vector3(0.14, 0.885, 0.06), Vector3.UP, 0.035, 0.025, 10)
		d.drum(steel, p + Vector3(-0.15, 0.885, -0.05), Vector3.UP, 0.02, 0.025, 10)


func _tool_chest(d) -> void:
	d.box(red, Vector3(1.0, 0.86, 0.5), Vector3(0, 0.56, 0))
	for i in 5:
		var h: float = [0.22, 0.17, 0.14, 0.11, 0.09][i]
		var y: float = [0.26, 0.47, 0.64, 0.78, 0.89][i]
		d.box(red, Vector3(0.94, h - 0.02, 0.03), Vector3(0, y, 0.255))
		d.box(chrome, Vector3(0.86, 0.018, 0.025), Vector3(0, y + h * 0.5 - 0.035, 0.278))
	d.box(black, Vector3(1.04, 0.03, 0.54), Vector3(0, 1.0, 0))
	for x: float in [-0.42, 0.42]:
		for z: float in [-0.18, 0.18]:
			d.drum(rubber, Vector3(x, 0.065, z), Vector3.RIGHT, 0.065, 0.045, 16)
			d.box(steel, Vector3(0.07, 0.05, 0.08), Vector3(x, 0.115, z))
	d.rod(chrome, Vector3(0.56, 0.86, -0.2), Vector3(0.56, 0.86, 0.2), 0.014, 8, true)
	for z: float in [-0.18, 0.18]:
		d.rod(chrome, Vector3(0.49, 0.86, z), Vector3(0.56, 0.86, z), 0.01, 8)
	# Left out on top: a spanner, a drill, a tray of sockets.
	d.box(chrome, Vector3(0.24, 0.012, 0.03), Vector3(-0.25, 1.022, 0.1), Basis(Vector3.UP, 0.4))
	d.drum(chrome, Vector3(-0.14, 1.024, 0.055), Vector3.UP, 0.03, 0.016, 12)
	d.rod(yellow, Vector3(0.1, 1.09, 0.0), Vector3(0.27, 1.09, -0.05), 0.036, 12, true)
	d.box(black, Vector3(0.05, 0.13, 0.06), Vector3(0.23, 1.05, -0.04))
	d.rod(chrome, Vector3(0.1, 1.09, 0.0), Vector3(0.02, 1.09, 0.024), 0.01, 8)


func _crates(d) -> void:
	_pallet(d, Vector3.ZERO)
	_crate(d, Vector3(-0.29, 0.15, 0), Vector3(0.56, 0.5, 0.9), grey)
	_crate(d, Vector3(0.3, 0.15, 0.02), Vector3(0.56, 0.62, 0.86), blue)
	_crate(d, Vector3(-0.27, 0.66, -0.08), Vector3(0.52, 0.42, 0.62), orange)


## A slatted pallet with its underside boards and blocks.
func _pallet(d, at: Vector3) -> void:
	for i in 6:
		d.box(wood, Vector3(0.17, 0.022, 1.0), at + Vector3(-0.51 + i * 0.204, 0.133, 0))
	for z: float in [-0.44, 0.0, 0.44]:
		d.box(wood, Vector3(1.2, 0.02, 0.1), at + Vector3(0, 0.112, z))
		for x: float in [-0.53, 0.0, 0.53]:
			d.box(wood, Vector3(0.13, 0.08, 0.1), at + Vector3(x, 0.062, z))
		d.box(wood, Vector3(1.2, 0.02, 0.1), at + Vector3(0, 0.012, z))


func _pallets(d) -> void:
	for i in 6:
		_pallet(d, Vector3(sin(i * 2.3) * 0.02, i * 0.147, cos(i * 1.7) * 0.03))


## A transit case: ribbed sides, corner castings, latches, a recessed handle.
func _crate(d, at: Vector3, size: Vector3, mat: Material) -> void:
	var c := at + Vector3(0, size.y * 0.5, 0)
	d.box(mat, size - Vector3(0.03, 0.03, 0.03), c)
	d.box(dark, Vector3(size.x - 0.01, 0.016, size.z - 0.01), at + Vector3(0, size.y * 0.72, 0))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for sy: float in [0.0, 1.0]:
				d.box(dark, Vector3(0.09, 0.07, 0.09), at + Vector3(sx * (size.x * 0.5 - 0.04), 0.035 + sy * (size.y - 0.07), sz * (size.z * 0.5 - 0.04)))
	for s: float in [-1.0, 1.0]:
		for i in 3:
			d.box(mat, Vector3(0.045, size.y * 0.55, 0.02), at + Vector3((i - 1) * size.x * 0.27, size.y * 0.38, s * (size.z * 0.5 - 0.012)))
		for x: float in [-0.25, 0.25]:
			d.box(chrome, Vector3(0.05, 0.09, 0.018), at + Vector3(x * size.x, size.y * 0.74, s * (size.z * 0.5 + 0.002)))


func _cable_reel(d) -> void:
	var c := Vector3(0, 0.62, 0)
	for x: float in [-0.36, 0.36]:
		d.lathe(yellow, c + Vector3(x - 0.02, 0, 0), Vector3.RIGHT, [Vector2(0.09, 0), Vector2(0.58, 0), Vector2(0.6, 0.012), Vector2(0.6, 0.028), Vector2(0.58, 0.04), Vector2(0.09, 0.04)], 32)
		for i in 6:
			d.box(yellow, Vector3(0.03, 0.42, 0.05), c + Vector3(x * 1.07, 0, 0) + Vector3(0, 0.3, 0).rotated(Vector3.RIGHT, TAU * i / 6.0), Basis(Vector3.RIGHT, TAU * i / 6.0))
	for i in 9:   # the wound layers
		var ring: Array[Vector3] = []
		for j in 25:
			var a := TAU * j / 24.0
			ring.append(c + Vector3(-0.3 + i * 0.075, cos(a) * 0.44, sin(a) * 0.44))
		d.curve(rubber, ring, 0.038, 6)
	d.drum(rubber, c, Vector3.RIGHT, 0.43, 0.66, 24)
	for s: float in [-1.0, 1.0]:
		d.bar(steel, Vector3(s * 0.43, 0.03, -0.6), Vector3(s * 0.43, 0.03, 0.6), Vector2(0.06, 0.06))
		for z: float in [-0.45, 0.45]:
			d.bar(steel, Vector3(s * 0.43, 0.04, z), Vector3(s * 0.43, 0.62, 0), Vector2(0.05, 0.05))
	d.rod(chrome, Vector3(-0.47, 0.62, 0), Vector3(0.47, 0.62, 0), 0.045, 12, true)


func _pallet_truck(d) -> void:
	for x: float in [-0.2, 0.2]:
		d.box(yellow, Vector3(0.17, 0.05, 1.15), Vector3(x, 0.115, 0.35))
		d.drum(rubber, Vector3(x, 0.05, 0.78), Vector3.RIGHT, 0.045, 0.1, 14)
	d.box(yellow, Vector3(0.62, 0.3, 0.26), Vector3(0, 0.27, -0.32))
	d.lathe(dark, Vector3(0, 0.42, -0.36), Vector3.UP, [Vector2(0.09, 0), Vector2(0.09, 0.2), Vector2(0.05, 0.22), Vector2(0.05, 0.3), Vector2(0, 0.3)], 14)
	d.drum(rubber, Vector3(-0.07, 0.09, -0.42), Vector3.RIGHT, 0.09, 0.05, 16)
	d.drum(rubber, Vector3(0.07, 0.09, -0.42), Vector3.RIGHT, 0.09, 0.05, 16)
	d.rod(dark, Vector3(0, 0.5, -0.42), Vector3(0, 1.18, -0.72), 0.024, 10)
	d.pipe(black, [Vector3(0, 1.12, -0.69), Vector3(-0.15, 1.16, -0.71), Vector3(-0.15, 1.3, -0.77), Vector3(0.15, 1.3, -0.77), Vector3(0.15, 1.16, -0.71), Vector3(0, 1.12, -0.69)] as Array[Vector3], 0.018, 8)


func _gas_rack(d) -> void:
	d.box(dark, Vector3(1.16, 0.05, 0.42), Vector3(0, 0.03, 0))
	for i in 4:
		var x := -0.42 + i * 0.28
		d.lathe([green, white, orange, blue][i], Vector3(x, 0.05, 0), Vector3.UP, [Vector2(0, 0), Vector2(0.11, 0), Vector2(0.12, 0.02), Vector2(0.12, 1.16), Vector2(0.1, 1.26), Vector2(0.05, 1.32), Vector2(0, 1.32)], 18)
		d.rod(chrome, Vector3(x, 1.36, 0), Vector3(x, 1.46, 0), 0.02, 10)
		d.drum(chrome, Vector3(x, 1.47, 0), Vector3.UP, 0.04, 0.02, 12)
		d.lathe(steel, Vector3(x, 1.32, 0), Vector3.UP, [Vector2(0.075, 0), Vector2(0.075, 0.24), Vector2(0.066, 0.24), Vector2(0.066, 0)], 14)
	for x: float in [-0.57, 0.57]:
		d.box(steel, Vector3(0.04, 1.2, 0.04), Vector3(x, 0.62, -0.18))
	for y: float in [0.45, 0.95]:
		d.box(steel, Vector3(1.18, 0.05, 0.03), Vector3(0, y, -0.18))
		d.box(black, Vector3(1.14, 0.035, 0.012), Vector3(0, y, 0.127))


func _workbench(d) -> void:
	d.box(wood, Vector3(2.2, 0.06, 0.78), Vector3(0, 0.93, 0))
	d.box(steel, Vector3(2.22, 0.05, 0.03), Vector3(0, 0.93, 0.4))
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.32, 0.32]:
			d.box(dark, Vector3(0.07, 0.9, 0.07), Vector3(x, 0.45, z))
	d.box(dark, Vector3(1.95, 0.03, 0.6), Vector3(0, 0.22, 0))
	d.box(red, Vector3(0.5, 0.5, 0.6), Vector3(0.68, 0.63, 0.02))
	for i in 3:
		d.box(chrome, Vector3(0.3, 0.016, 0.02), Vector3(0.68, 0.48 + i * 0.16, 0.335))
	# A vice, a lamp on an arm, a parts bin, a coil of wire under it.
	d.box(blue, Vector3(0.16, 0.13, 0.2), Vector3(-0.8, 1.03, 0.28))
	d.box(blue, Vector3(0.16, 0.13, 0.05), Vector3(-0.8, 1.04, 0.45))
	d.rod(chrome, Vector3(-0.8, 1.02, 0.38), Vector3(-0.8, 1.02, 0.55), 0.014, 8)
	d.rod(chrome, Vector3(-0.88, 1.02, 0.54), Vector3(-0.72, 1.02, 0.54), 0.008, 6, true)
	d.rod(black, Vector3(0.0, 0.96, -0.3), Vector3(-0.12, 1.38, -0.28), 0.012, 8)
	d.rod(black, Vector3(-0.12, 1.38, -0.28), Vector3(0.12, 1.52, -0.02), 0.012, 8)
	d.lathe(black, Vector3(0.12, 1.53, -0.02), Vector3(0.1, -1, 0.15), [Vector2(0.02, 0), Vector2(0.1, 0.1), Vector2(0.095, 0.1), Vector2(0, 0.05)], 16)
	d.drum(lit_white, Vector3(0.13, 1.45, -0.005), Vector3(0.1, -1, 0.15), 0.07, 0.01, 14)
	d.box(orange, Vector3(0.3, 0.12, 0.2), Vector3(0.62, 1.02, -0.18))
	for i in 3:
		var ring: Array[Vector3] = []
		for j in 19:
			var a := TAU * j / 18.0
			ring.append(Vector3(-0.35 + cos(a) * 0.2, 0.27 + i * 0.04, sin(a) * 0.2))
		d.curve(copper, ring, 0.02, 6)


func _barrier(d) -> void:
	for x: float in [-0.7, 0.7]:
		d.box(dark, Vector3(0.07, 0.05, 0.4), Vector3(x, 0.03, 0))
		d.box(dark, Vector3(0.05, 1.0, 0.05), Vector3(x, 0.53, 0))
		d.lathe(lit_amber, Vector3(x, 1.03, 0), Vector3.UP, [Vector2(0.045, 0), Vector2(0.045, 0.06), Vector2(0.03, 0.09), Vector2(0, 0.1)], 12)
	for y: float in [0.5, 0.86]:
		d.box(hazard, Vector3(1.6, 0.17, 0.03), Vector3(0, y, 0.04))


func _forklift(d) -> void:
	# An electric truck, its forks at -z... front +z: chassis, counterweight, mast, cage, seat.
	d.box(yellow, Vector3(1.1, 0.42, 1.5), Vector3(0, 0.48, -0.35))
	d.box(dark, Vector3(1.14, 0.62, 0.42), Vector3(0, 0.55, -1.12))
	d.box(yellow, Vector3(1.0, 0.24, 0.7), Vector3(0, 0.8, -0.62))
	for x: float in [-0.5, 0.5]:
		d.drum(rubber, Vector3(x, 0.27, 0.22), Vector3.RIGHT, 0.27, 0.2, 22)
		d.drum(steel, Vector3(x * 1.13, 0.27, 0.22), Vector3.RIGHT, 0.14, 0.12, 16)
		d.drum(rubber, Vector3(x * 0.94, 0.22, -0.92), Vector3.RIGHT, 0.22, 0.18, 20)
		d.drum(steel, Vector3(x * 1.06, 0.22, -0.92), Vector3.RIGHT, 0.11, 0.1, 14)
	d.box(black, Vector3(0.5, 0.1, 0.48), Vector3(0, 0.97, -0.5))
	d.box(black, Vector3(0.48, 0.55, 0.1), Vector3(0, 1.22, -0.76), Basis(Vector3.RIGHT, -0.15))
	d.rod(dark, Vector3(0, 0.72, 0.28), Vector3(0, 1.12, 0.08), 0.02, 8)
	var ring: Array[Vector3] = []
	for j in 17:
		var a := TAU * j / 16.0
		ring.append(Vector3(cos(a) * 0.15, 1.13 + sin(a) * 0.06, 0.07 + sin(a) * 0.14))
	d.curve(black, ring, 0.014, 6)
	for x: float in [-0.5, 0.5]:
		d.pipe(dark, [Vector3(x, 0.68, 0.36), Vector3(x, 2.1, 0.12), Vector3(x, 2.1, -0.95), Vector3(x, 0.9, -1.1)] as Array[Vector3], 0.032, 8)
		d.box(dark, Vector3(0.09, 2.1, 0.13), Vector3(x * 0.68, 1.13, 0.6))
		d.rod(chrome, Vector3(x * 0.42, 0.3, 0.58), Vector3(x * 0.42, 1.9, 0.58), 0.026, 10)
		d.box(dark, Vector3(0.11, 0.04, 1.05), Vector3(x * 0.5, 0.14, 1.22))
		d.box(dark, Vector3(0.11, 0.55, 0.05), Vector3(x * 0.5, 0.4, 0.71))
		d.drum(lit_white, Vector3(x * 0.8, 1.98, 0.2), Vector3.BACK, 0.07, 0.05, 14)
	for i in 5:
		d.box(dark, Vector3(1.0, 0.03, 0.04), Vector3(0, 2.12, -0.85 + i * 0.22))
	for y: float in [0.3, 0.6, 2.12]:
		d.box(dark, Vector3(0.86, 0.09, 0.06), Vector3(0, y, 0.66))
	d.box(hazard, Vector3(1.0, 0.14, 0.02), Vector3(0, 0.62, -1.34))
	d.lathe(lit_amber, Vector3(0.36, 2.13, -0.88), Vector3.UP, [Vector2(0.05, 0), Vector2(0.05, 0.08), Vector2(0.03, 0.11), Vector2(0, 0.12)], 12)


# --- Small things ------------------------------------------------------------------------------

func _coffee(d) -> void:
	# The coffee machine: a steel body, a boiler dome, two group heads, a drip tray, a hopper of beans.
	d.box(chrome, Vector3(0.5, 0.34, 0.4), Vector3(0, 0.26, 0))
	d.box(black, Vector3(0.52, 0.06, 0.44), Vector3(0, 0.05, 0.02))
	d.box(orange, Vector3(0.52, 0.05, 0.42), Vector3(0, 0.45, 0))
	d.box(black, Vector3(0.46, 0.2, 0.01), Vector3(0, 0.23, 0.2))
	for i in 9:
		d.box(chrome, Vector3(0.44, 0.006, 0.01), Vector3(0, 0.085, 0.05 + i * 0.02))
	for x: float in [-0.12, 0.12]:
		d.drum(chrome, Vector3(x, 0.32, 0.24), Vector3.UP, 0.045, 0.06, 16)
		d.rod(black, Vector3(x, 0.28, 0.27), Vector3(x, 0.265, 0.39), 0.014, 8, true)
		d.lathe(white, Vector3(x, 0.09, 0.24), Vector3.UP, [Vector2(0, 0), Vector2(0.03, 0), Vector2(0.038, 0.075), Vector2(0.033, 0.075), Vector2(0.028, 0.01), Vector2(0, 0.01)], 14)
	d.curve(chrome, [Vector3(0.25, 0.4, 0.2), Vector3(0.28, 0.38, 0.26), Vector3(0.28, 0.24, 0.29), Vector3(0.27, 0.16, 0.27)] as Array[Vector3], 0.008, 8)
	for i in 3:
		d.drum(lit_green if i == 0 else chrome, Vector3(-0.06 + i * 0.06, 0.39, 0.205), Vector3.BACK, 0.014, 0.012, 10)
	d.drum(white, Vector3(0.19, 0.39, 0.205), Vector3.BACK, 0.026, 0.012, 14)
	d.lathe(black, Vector3(-0.12, 0.47, -0.05), Vector3.UP, [Vector2(0.05, 0), Vector2(0.085, 0.13), Vector2(0.085, 0.16), Vector2(0, 0.17)], 16)
	for i in 5:
		d.lathe(white, Vector3(0.04 + (i % 3) * 0.075, 0.475, -0.09 + (i / 3) * 0.08), Vector3.UP, [Vector2(0, 0), Vector2(0.028, 0), Vector2(0.034, 0.06), Vector2(0.03, 0.06), Vector2(0.026, 0.01), Vector2(0, 0.01)], 12)


## A mug, its handle and what's in it, stood at the origin.
func mug(d, mat: Material, at: Vector3, turn: float) -> void:
	d.lathe(mat, at, Vector3.UP, [Vector2(0, 0), Vector2(0.034, 0), Vector2(0.038, 0.006), Vector2(0.04, 0.095), Vector2(0.036, 0.097), Vector2(0.034, 0.08), Vector2(0, 0.08)], 18)
	var side := Vector3(cos(turn), 0, sin(turn))
	d.curve(mat, [at + side * 0.036 + Vector3(0, 0.078, 0), at + side * 0.062 + Vector3(0, 0.072, 0), at + side * 0.066 + Vector3(0, 0.045, 0), at + side * 0.056 + Vector3(0, 0.024, 0), at + side * 0.036 + Vector3(0, 0.02, 0)] as Array[Vector3], 0.006, 6)


## A pot plant: a turned pot, soil, and arching leaves of a few tapering blades each.
func plant(d, at: Vector3, pot: Material, soil: Material, leaf: Material, seed_value: int) -> void:
	d.lathe(pot, at, Vector3.UP, [Vector2(0, 0), Vector2(0.17, 0), Vector2(0.18, 0.02), Vector2(0.25, 0.42), Vector2(0.275, 0.43), Vector2(0.275, 0.5), Vector2(0.245, 0.5), Vector2(0.235, 0.45), Vector2(0, 0.45)], 24)
	d.drum(soil, at + Vector3(0, 0.45, 0), Vector3.UP, 0.235, 0.02, 20)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in 17:
		var a := TAU * i / 17.0 * 2.0 + rng.randf() * 0.5
		var reach := rng.randf_range(0.18, 0.5)
		var high := rng.randf_range(0.55, 1.15)
		var out := Vector3(cos(a), 0, sin(a))
		var wide := rng.randf_range(0.035, 0.06)
		var last := at + Vector3(0, 0.45, 0) + out * 0.05
		for s in range(1, 6):
			var t := s / 5.0
			var p := at + Vector3(0, 0.45, 0) + out * (0.05 + reach * t * t) + Vector3(0, high * (t - 0.32 * t * t * t), 0)
			var dir := (p - last).normalized()
			var across := dir.cross(out.cross(Vector3.UP)).normalized()
			var w := wide * (1.0 - absf(t - 0.45) * 1.3) * 2.0
			d.box(leaf, Vector3(w, 0.008, p.distance_to(last) + 0.012), (p + last) * 0.5, Basis(across.cross(dir).normalized(), across, dir))
			last = p
