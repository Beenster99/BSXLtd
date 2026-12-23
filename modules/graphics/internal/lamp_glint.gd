extends RefCounted
## G9, the glint of a bright lamp (flag "graphics.glints"): a floodlight, headlamp or welding
## arc seen face on flares in the lens, with a soft halo, a fine star and a wide streak. It is
## a camera-facing card at the lamp: brightest looking down the beam, gone from behind, hidden
## when something stands in front of the lamp (the shader looks at the depth round its middle)
## and never smaller than a few pixels, so the dock's floods twinkle from across the yard.
##   - every big spot lamp has one (as for its beam: range 10 m or more, or group "gfx_beam";
##     meta "gfx_no_beam" for none);
##   - an OmniLight3D in group "gfx_glint" has one that follows its energy (arcs, flashes).

const NAME := "GfxGlint"
const GROUP := "gfx_glint"
const GlintShader := preload("res://modules/graphics/internal/lamp_glint.gdshader")
## Half the card's width beside the lamp (m), and its least on screen (share of its height).
const SIZE_SPOT := 1.5
const SIZE_OMNI := 0.7
## Glint brightness per unit of the lamp's energy.
const PER_ENERGY := 0.16
const MOST := 2.2
const DRAW_RANGE := 320.0

static var _card: QuadMesh


static func wants(l: Light3D) -> bool:
	if l.has_meta("gfx_no_beam"):
		return false
	if l is SpotLight3D:
		return not l.has_meta("gfx_fixed") and (l.is_in_group("gfx_beam") or (l as SpotLight3D).spot_range >= 10.0)
	return l is OmniLight3D and l.is_in_group(GROUP)


static func apply(l: Light3D) -> MeshInstance3D:
	if not wants(l):
		return null
	var g := l.get_node_or_null(NAME) as MeshInstance3D
	if g == null:
		if _card == null:
			_card = QuadMesh.new()
			_card.size = Vector2(2.0, 2.0)
		var spot := l is SpotLight3D
		g = MeshInstance3D.new()
		g.name = NAME
		g.mesh = _card
		var m := ShaderMaterial.new()
		m.shader = GlintShader
		m.set_shader_parameter("half_size", SIZE_SPOT if spot else SIZE_OMNI)
		m.set_shader_parameter("directional", 1.0 if spot else 0.0)
		m.render_priority = 20
		g.material_override = m
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		g.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
		g.visibility_range_end = DRAW_RANGE
		l.add_child(g)
	refresh(g)
	return g


static func refresh(g: MeshInstance3D) -> void:
	var l := g.get_parent() as Light3D
	if l == null:
		return
	var strength := minf(l.light_energy * PER_ENERGY, MOST) * lens()
	var on := strength > 0.005
	if g.visible != on:
		g.visible = on
	if not on:
		return
	var now := Vector4(l.light_color.r, l.light_color.g, l.light_color.b, strength)
	if g.get_meta("gfx_now", Vector4.ZERO) == now:
		return
	g.set_meta("gfx_now", now)
	var m := g.material_override as ShaderMaterial
	m.set_shader_parameter("colour", l.light_color)
	m.set_shader_parameter("strength", strength)


## The player's "Camera lens effects" setting.
static func lens() -> float:
	return float(GraphicsOptions.get_value("lens"))
