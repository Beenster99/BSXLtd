extends CanvasLayer
## G9, the camera's lens (flag "graphics.lens"; the player's "Camera lens effects" slider): a
## soft vignette, a trace of colour fringing in the corners, fine film grain in the darks, and
## the sun's flare (ghosts through the middle of the frame, a wide blue streak and a veil of
## light) which fades as something slides in front of the sun. One full-screen pass over the 3D
## view and under every menu, HUD and screen, only in the yard. Off with the slider at 0 and on
## the Low preset's settings (no volumetric lighting).

const LensShader := preload("res://modules/graphics/internal/lens_pass.gdshader")
const LAYER := -100
## How far a thing can be and still hide the sun (m), and how fast the flare comes and goes.
const SUN_REACH := 600.0
const SUN_EASE := 9.0

## The sun to flare (null: none).
var sun: DirectionalLight3D
## How much of the sun is showing, 0..1 (eased; tests read it).
var sun_seen := 0.0
var _rect: ColorRect
var _mat: ShaderMaterial


func _init() -> void:
	name = "LensPass"
	layer = LAYER
	visible = false
	_mat = ShaderMaterial.new()
	_mat.shader = LensShader
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)


static func wanted() -> bool:
	return float(GraphicsOptions.get_value("lens")) > 0.0 and int(GraphicsOptions.get_value("volumetrics")) > 0


func update(delta: float, on: bool) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	on = on and cam != null and wanted()
	if visible != on:
		visible = on
	if not on:
		return
	_mat.set_shader_parameter("amount", float(GraphicsOptions.get_value("lens")))
	var goal := 0.0
	if is_instance_valid(sun) and sun.is_visible_in_tree():
		var way := sun.global_basis.z.normalized()
		var at := cam.global_position + way * 1000.0
		if not cam.is_position_behind(at):
			var size := get_viewport().get_visible_rect().size
			var uv := cam.unproject_position(at) / size
			_mat.set_shader_parameter("sun_at", uv)
			_mat.set_shader_parameter("sun_colour", sun.light_color)
			if uv.x > -0.15 and uv.x < 1.15 and uv.y > -0.15 and uv.y < 1.15 and _clear(cam, way):
				goal = 1.0
	sun_seen = lerpf(sun_seen, goal, 1.0 - exp(-SUN_EASE * delta))
	_mat.set_shader_parameter("sun_seen", 0.0 if sun_seen < 0.004 else sun_seen)


func _clear(cam: Camera3D, way: Vector3) -> bool:
	var world := cam.get_world_3d()
	if world == null or world.direct_space_state == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + way * SUN_REACH)
	return world.direct_space_state.intersect_ray(q).is_empty()
