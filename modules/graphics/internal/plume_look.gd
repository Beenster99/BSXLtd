extends RefCounted
## G9, engine plumes (flag "graphics.plumes"): a cone mesh (CylinderMesh) in group "gfx_plume"
## is drawn as burning exhaust (plume.gdshader) in place of its owner's flat glow. Its wider
## end is the nozzle. The owner still shows, hides and stretches it.

const GROUP := "gfx_plume"
const PlumeShader := preload("res://modules/graphics/internal/plume.gdshader")

static var _mats: Dictionary = {}


static func apply(n: Node) -> bool:
	var mi := n as MeshInstance3D
	if mi == null or not mi.mesh is CylinderMesh:
		return false
	var cone := mi.mesh as CylinderMesh
	var low := cone.bottom_radius > cone.top_radius
	var key := "%.2f/%s" % [cone.height, low]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = PlumeShader
		m.set_shader_parameter("length", cone.height)
		m.set_shader_parameter("nozzle_low", 1.0 if low else 0.0)
		_mats[key] = m
	mi.material_override = _mats[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true
