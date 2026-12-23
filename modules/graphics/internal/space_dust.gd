extends MeshInstance3D
## G9, motes in empty space (flag "graphics.dust"): flecks of ice and paint hanging in the dock,
## lit by the sun, that stream past as you fly and stand still when you stop, so you can feel
## how fast you are going with nothing near to judge by. Not a particle system: one mesh of
## COUNT cards whose shader wraps each round the camera (it never runs out and costs no script
## and no simulation). They hang still in the world. Indoors they are gone: the shader
## leaves out every mote inside a room's box.

const COUNT := 700
## The cube round the camera they fill (m).
const FIELD := 36.0
const MAX_ROOMS := 16
const DustShader := preload("res://modules/graphics/internal/space_dust.gdshader")

var _mat: ShaderMaterial


func _init() -> void:
	name = "SpaceDust"
	top_level = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var extra := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in COUNT:
		var at := Vector3(rng.randf(), rng.randf(), rng.randf())
		var kind := Vector2(rng.randf(), rng.randf())
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(at)
			uvs.append(c)
			extra.append(kind)
		var b := i * 4
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = extra
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh = m
	_mat = ShaderMaterial.new()
	_mat.shader = DustShader
	_mat.set_shader_parameter("field", FIELD)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	extra_cull_margin = 16384.0
	ignore_occlusion_culling = true


## The rooms' boxes (world space): no motes inside them.
func set_rooms(boxes: Array[AABB]) -> void:
	var lo := PackedVector3Array()
	var hi := PackedVector3Array()
	for b: AABB in boxes.slice(0, MAX_ROOMS):
		lo.append(b.position - Vector3.ONE * 0.3)
		hi.append(b.end + Vector3.ONE * 0.3)
	var n := lo.size()
	lo.resize(MAX_ROOMS)
	hi.resize(MAX_ROOMS)
	_mat.set_shader_parameter("room_lo", lo)
	_mat.set_shader_parameter("room_hi", hi)
	_mat.set_shader_parameter("rooms", n)


## The sun's way (towards it) and colour.
func set_sun(way: Vector3, colour: Color) -> void:
	_mat.set_shader_parameter("sun_way", way)
	_mat.set_shader_parameter("sun_colour", colour)
