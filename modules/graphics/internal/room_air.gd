extends RefCounted
## G9, air in the rooms (flag "graphics.air"). Outside is a vacuum, so nothing hangs in it but
## the thinnest dust. Inside there is air, and air has haze: each "gfx_room" gets a box of thin
## mist its own size (a FogVolume), so lamps throw cones down through it, sun comes through a
## window as shafts, and the far end of the stores hall goes soft. It stops dead at the walls:
## step out through the airlock and the view snaps clear.
## Needs volumetric lighting on (any level) and follows the "Light beams" slider.

const NAME := "GfxAir"
## How much of the view the haze takes over the room's longest side (0..1): a long hall gets
## thinner air than a cabin, so no room ever fogs its own far wall.
const VEIL := 0.16
## Limits, 1/m.
const THINNEST := 0.0012
const THICKEST := 0.012
## The haze keeps this far inside the walls (m), so none leaks out through them.
const INSET := 0.15
const TINT := Color(0.93, 0.95, 1.0)


static func wanted() -> bool:
	return int(GraphicsOptions.live_value("volumetrics")) > 0 \
			and float(GraphicsOptions.get_value("beams")) > 0.0 \
			and RenderingServer.get_current_rendering_method() != "gl_compatibility"


static func apply(room: Node3D, on: bool) -> FogVolume:
	var box: AABB = room.get_meta("gfx_box", AABB())
	var air := room.get_node_or_null(NAME) as FogVolume
	if not on or box.size == Vector3.ZERO:
		if air:
			room.remove_child(air)
			air.queue_free()
		return null
	if air == null:
		air = FogVolume.new()
		air.name = NAME
		air.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		var m := FogMaterial.new()
		m.albedo = TINT
		m.edge_fade = 0.02
		air.material = m
		room.add_child(air)
	air.position = box.get_center()
	air.size = (box.size - Vector3.ONE * INSET * 2.0).maxf(0.1)
	(air.material as FogMaterial).density = density(box.size)
	return air


## The haze for a room this size, 1/m, by the player's "Light beams" slider.
static func density(size: Vector3) -> float:
	var far := maxf(size.x, maxf(size.y, size.z))
	return clampf(-log(1.0 - VEIL) / maxf(far, 1.0), THINNEST, THICKEST) * float(GraphicsOptions.get_value("beams"))
