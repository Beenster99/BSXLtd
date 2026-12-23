extends Node3D
## The yard's surroundings in deep space (0.4.1 playtest: "no planet nearby, it may be cooler
## to be in deep space with a stunning galaxy as a backdrop, maybe one or two distant
## planets"): stars, the home galaxy's band, a great spiral galaxy, nebulae, a ringed gas
## giant and a small blue world far off (all in the sky shader), and the sun. A faint cool
## fill from the spiral's side stands in for the galaxy's light.
##
## Drawn in high definition per pixel (see the shader). How fine its detail goes follows the
## player's Model detail setting: Low gives the standard sky, Medium high, High and Ultra the
## full one (SKY_DETAIL).

const SkyShader := preload("res://modules/yard/internal/shaders/space_sky.gdshader")

## Where the sun is (the way its light travels is the opposite).
@export var sun_direction := Vector3(0.55, 0.45, -0.35)
@export var sun_energy := 2.0

## Bloom per level, finest to widest.
const GLOW_LEVELS: Array[float] = [0.6, 0.9, 0.8, 0.55, 0.4, 0.3, 0.2]

## The sky's detail (0 standard, 1 high, 2 ultra) for each Model detail choice (Low .. Ultra).
const SKY_DETAIL: Array[int] = [0, 1, 2, 2]

var environment: Environment
var sun: DirectionalLight3D
## The spiral galaxy's faint fill. It has no shadows, so the station dims it for an eye in a
## room with no sky over it (FILL is its energy under the open sky).
var fill: DirectionalLight3D
const FILL := 0.2
var sky_material: ShaderMaterial


func _ready() -> void:
	name = "SpaceSky"
	add_to_group("gfx_world")
	sky_material = ShaderMaterial.new()
	sky_material.shader = SkyShader
	sky_material.set_shader_parameter("sun_way", sun_direction.normalized())
	apply_detail()
	var graphics := get_node_or_null("/root/Graphics")
	if graphics != null and graphics.has_signal("changed"):
		graphics.connect("changed", apply_detail)
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.32, 0.38, 0.5)
	environment.ambient_light_energy = 0.28
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.0
	environment.tonemap_white = 6.0
	# Bloom like a good lens: a tight glow at the lamp and a wide, faint one round it. Only what
	# is really bright blooms (the threshold), so pale walls stay crisp.
	environment.glow_enabled = true
	environment.glow_normalized = true
	for i in GLOW_LEVELS.size():
		environment.set_glow_level(i, GLOW_LEVELS[i])
	environment.glow_intensity = 0.8
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.15
	environment.glow_hdr_luminance_cap = 24.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.1
	environment.adjustment_contrast = 1.06
	environment.adjustment_color_correction = _grade()
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_energy = sun_energy
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 250.0
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -sun_direction.normalized(), Vector3.UP)

	# The spiral galaxy's light: faint and cool, from its side of the sky.
	fill = DirectionalLight3D.new()
	fill.name = "GalaxyLight"
	fill.light_energy = FILL
	fill.light_color = Color(0.6, 0.7, 1.0)
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	# A faint fill needs no shadows: Core's Graphics gave it a sun's, and the whole yard was
	# drawn into a second set of shadow maps every frame.
	fill.set_meta("gfx_no_shadow", true)
	add_child(fill)
	fill.look_at_from_position(Vector3.ZERO, Vector3(0.35, -0.42, 0.84), Vector3.UP)   # travels away from it


## The grade: shadows lean a little to blue-green and highlights to warm, so lamplight and
## starlight pull apart. Grey in the middle stays grey, black black and white white.
static func _grade() -> GradientTexture1D:
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 0.8, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0), Color(0.186, 0.2, 0.214), Color(0.5, 0.5, 0.5),
			Color(0.812, 0.8, 0.784), Color(1, 1, 1)])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


## The sky's detail level for the player's Model detail setting (0..2).
static func detail_level() -> int:
	return SKY_DETAIL[clampi(int(GraphicsOptions.get_value("detail")), 0, SKY_DETAIL.size() - 1)]


func apply_detail() -> void:
	sky_material.set_shader_parameter("detail", detail_level())
