extends RefCounted
## G9, ceiling panels that light like panels (flag "graphics.panels"). A ceiling lamp is a wide
## lit panel, but a spot lamp under it lights the room from a single point: hard round pools and
## a pinprick of shine. A SpotLight3D with meta "gfx_panel" (the panel's size, a Vector2 in
## metres) gets an area light of that size, "GfxPanel", which carries the lamp's light on
## surfaces: soft, wide pools and long rectangular reflections down a polished floor. The spot
## itself stays for its beam in the air (the room's haze) and its owner's switch and flicker,
## both of which the panel follows.
##
## The nearest few panels to the camera also cast shadows (SHADOWED, by the Shadows setting),
## fading in and out so none pops: things stand on the floor, and the whole station never
## draws dozens of shadow maps at once.
##
## Medium shadows and up; below that, and on the Compatibility renderer, lamps stay spots.

const META := "gfx_panel"
const NAME := "GfxPanel"
## Shadows setting from which panels are used.
const FROM_SHADOWS := 2
## Panels casting shadows at once, per Shadows setting (Off .. Ultra), and how near (m).
const SHADOWED: Array[int] = [0, 0, 2, 4, 6]
const SHADOW_REACH := 16.0
## A panel already casting keeps its place until another is this much nearer (m).
const HOLD := 1.5
## Seconds a shadow takes to come in or go.
const FADE := 0.5
## The panel's energy for each unit of its spot's (a spot's light is all in its cone; the
## panel's spreads over the half space).
const ENERGY := 1.6
## Panels past this fade out (m): they are small on screen, and the rooms' fill carries on.
const DRAW_RANGE := 70.0
## How often the nearest panels are worked out (s).
const PICK_EVERY := 0.25

var panels: Array[Light3D] = []
var _want: Dictionary = {}
var _wait := 0.0


static func wanted() -> bool:
	return ClassDB.class_exists("AreaLight3D") \
			and int(GraphicsOptions.live_value("shadows")) >= FROM_SHADOWS \
			and RenderingServer.get_current_rendering_method() != "gl_compatibility"


## Gives a tagged lamp its panel (or takes it away when the setting is too low). Returns the
## panel, or null.
func apply(spot: SpotLight3D, on: bool) -> Light3D:
	var panel := spot.get_node_or_null(NAME) as Light3D
	if not on:
		if panel:
			panels.erase(panel)
			panel.queue_free()
			spot.remove_child(panel)
			spot.light_cull_mask = int(spot.get_meta("gfx_cull", 0xFFFFFFFF))
		return null
	if panel:
		return panel
	var size: Vector2 = spot.get_meta(META)
	var area := AreaLight3D.new()
	area.name = NAME
	area.area_size = size
	area.area_normalize_energy = true
	area.area_range = spot.spot_range * 1.15
	area.area_attenuation = 1.0
	area.light_color = spot.light_color
	area.light_specular = 0.8
	# The spot draws the beam in the air; two would double it.
	area.light_volumetric_fog_energy = 0.0
	area.light_bake_mode = Light3D.BAKE_DYNAMIC
	area.shadow_enabled = false
	area.shadow_caster_mask = spot.shadow_caster_mask
	area.shadow_bias = 0.06
	area.shadow_normal_bias = 1.5
	area.distance_fade_enabled = true
	area.distance_fade_begin = DRAW_RANGE * 0.7
	area.distance_fade_length = DRAW_RANGE * 0.3
	area.set_meta("gfx_fixed", true)
	area.set_meta("gfx_no_shadow", true)
	area.light_energy = spot.light_energy * ENERGY
	# The spot stops lighting surfaces, but still lights the haze.
	spot.set_meta("gfx_cull", spot.light_cull_mask)
	spot.light_cull_mask = 0
	spot.light_bake_mode = Light3D.BAKE_DISABLED
	spot.add_child(area)
	panels.append(area)
	return area


## Follows each lamp's brightness, and moves the shadows to the panels nearest `eye`.
func update(delta: float, eye: Vector3) -> void:
	for i in range(panels.size() - 1, -1, -1):
		if not is_instance_valid(panels[i]):
			panels.remove_at(i)
	if panels.is_empty():
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = PICK_EVERY
		_pick(eye)
	for p in panels:
		var spot := p.get_parent() as SpotLight3D
		if spot == null:
			continue
		var e := spot.light_energy * ENERGY
		if p.light_energy != e:
			p.light_energy = e
		var goal := 1.0 if _want.has(p) else 0.0
		if goal > 0.0 and not p.shadow_enabled:
			p.shadow_opacity = 0.0
			p.shadow_enabled = true
		if p.shadow_enabled:
			p.shadow_opacity = move_toward(p.shadow_opacity, goal, delta / FADE)
			if goal == 0.0 and p.shadow_opacity <= 0.0:
				p.shadow_enabled = false


func _pick(eye: Vector3) -> void:
	var most := SHADOWED[clampi(int(GraphicsOptions.live_value("shadows")), 0, SHADOWED.size() - 1)]
	var near: Array = []
	for p in panels:
		if not p.is_visible_in_tree():
			continue
		var d := p.global_position.distance_to(eye)
		if d <= SHADOW_REACH:
			near.append([d - (HOLD if _want.has(p) else 0.0), p])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_want.clear()
	for i in mini(most, near.size()):
		_want[near[i][1]] = true


## How many panels cast shadows now (the profiler and the tests).
func shadowed() -> int:
	return _want.size()
