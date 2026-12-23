class_name GfxBus
extends Node
## Graphics module bus (Modules.bus("graphics")). The game's look: lighting, bounce light,
## reflections, materials, shaders, post-processing and the in-world screen style. The plan
## and its stages G1..G8 are in the "BSX Graphics plan" doc.
##
## Other modules don't call Graphics to get a look; they say what a thing is and Graphics
## restyles it while a stage's flag is on (off, everything keeps the look its owner gave it):
##   - every WorldEnvironment under an AlienSky (group "alien_sky"), or in group "gfx_world",
##     gets the outdoor lighting baseline (G1, flag "graphics.light");
##   - a node in group "gfx_interactable" is something the player can use: it highlights
##     while the pointer is over it within reach ("graphics.hover") and lights up in the
##     pinger's colour when pinged ("graphics.ping", middle mouse or Z). Give it meta "gfx_id"
##     (the same stable data id on every machine, e.g. "trolley:2") so a crewmate's ping
##     finds it; without one a ping lights the usable thing it lands on or beside. A ping
##     writes what it's on by its marker: meta "gfx_name" if set, else the title of its
##     look hint (HudSlots), else its node name;
##   - a Node3D in group "gfx_room" with meta "gfx_box" (an AABB, the room's inside in the
##     node's own space) gets a reflection probe and baked bounce light ("graphics.gi").
##     Tag it before adding it to the tree; its meshes bake BAKE_DELAY after it arrives
##     (or call queue_bake again after rebuilding it);
##   - a SpotLight3D gets a reflector's pool of light, and a big one (range 10 m or more, or
##     in group "gfx_beam") a soft beam of lit dust that follows it on and off
##     ("graphics.lamps", G3; meta "gfx_no_beam" keeps a lamp plain);
##   - every player wears a helmet torch, L, on by itself at night ("graphics.torch"). A
##     crewmate's shows on their avatar's head: a Node3D in group "crew_head" with meta
##     "peer_id";
##   - the AlienSky (group "alien_sky") gets Graphics's sky: a deep blue day, scattered light,
##     clouds, more stars, ground haze and a properly dark night ("graphics.sky", G4);
##   - zfight_scan(scene) lists faces of two meshes that lie in one plane and flicker
##     (Z-fighting); Graphics's tests run it on every scene with screenshot points and fail
##     when a scene has more than its budget. Lift a layer 0.6 mm off what it lies on, or
##     give a mesh meant to lie flush (a decal with its own depth offset) meta
##     "gfx_coplanar_ok";
##   - a material with meta "gfx_surface" ("concrete", "ground", "epoxy" or "asphalt") is
##     drawn as that ground surface, in its own colour and roughness: patches, a tint per
##     slab, aggregate, dirt, oil stains, scuffs and relief ("graphics.surfaces", G5). Set
##     the meta on the material (shared paints are fine) before a node using it is added;
##   - a node in group "gfx_held" is something the local player holds that isn't under their
##     body's node (a tool and its screen): helmet torches never shadow it, as they never
##     shadow the body wearing them ("graphics.torch");
##   - a calmer sky (smaller, dimmer planets, fewer stars) while "graphics.calm_sky" is on;
##   - sea(size) gives the water for a shore ("graphics.sea");
##   - a ceiling lamp's SpotLight3D with meta "gfx_panel" (its panel's size, Vector2, m) lights
##     as that panel does, and the nearest few cast shadows ("graphics.panels", G9);
##   - a "gfx_room" has haze in its air that lamps and sun shafts show up in ("graphics.air");
##     an OmniLight3D of its own with meta "gfx_fill" is a stand-in for bounced light, and
##     burns lower where real bounce light is on;
##   - big spot lamps, and OmniLight3Ds in group "gfx_glint" (arcs, flashes), glint in the lens
##     ("graphics.glints");
##   - an engine's cone in group "gfx_plume" burns ("graphics.plumes");
##   - in space (a "gfx_world" scene) motes drift past outside the rooms ("graphics.dust") and
##     the camera has a lens: vignette, grain, sun flare ("graphics.lens");
##   - the frame rate guard eases quality off when the graphics card falls behind the player's
##     "Keep frame rate above" ("graphics.steady");
##   - more groups (gfx_screen...) arrive with later stages.
##   Example:  unit.add_to_group("gfx_interactable"); unit.set_meta("gfx_id", "unit:3")
## Group names are plain strings, so tagging a node needs no dependency on this module.
##
## Core's Graphics autoload still applies the player's quality options (shadows, GI, AO...)
## first; this module tunes on top of what it set, and again whenever it re-applies them.

signal look_applied(node: Node)
## The usable thing under the pointer changed (null: nothing). Contextual hints can follow it.
signal hovered(target: Node)

## Feature flag of each stage.
const LIGHT := "graphics.light"
const HOVER := "graphics.hover"
const PING := "graphics.ping"
const PROFILER := "graphics.profiler"
const GI := "graphics.gi"
const LAMPS := "graphics.lamps"
const TORCH := "graphics.torch"
const SKY := "graphics.sky"
const SURFACES := "graphics.surfaces"
const SCREENS := "graphics.screens"
## The yard darker by day and night, night lamps in pools (beenster, 0.3.23).
const MOOD := "graphics.mood"
const CALM_SKY := "graphics.calm_sky"
const SEA := "graphics.sea"
## G9: panel lamps, room haze, lamp glints, motes in space, the lens and the frame rate guard.
const PANELS := "graphics.panels"
const AIR := "graphics.air"
const GLINTS := "graphics.glints"
const DUST := "graphics.dust"
const PLUMES := "graphics.plumes"
const LENS := "graphics.lens"
const STEADY := "graphics.steady"
## Group of rooms (halls, the bay) that get their own bounce light and reflections.
const ROOM := "gfx_room"
## Meta on a room: its inside as an AABB in the room node's space.
const BOX_META := "gfx_box"
## Group of things the player can use (highlight on hover, ping targets).
const INTERACTABLE := "gfx_interactable"
## Meta on an interactable: its stable id, the same on every machine.
const ID_META := "gfx_id"
## Group that opts a WorldEnvironment outside an AlienSky into the outdoor baseline.
const WORLD_GROUP := "gfx_world"

const LightBaseline := preload("res://modules/graphics/internal/light_baseline.gd")
const PointerLook := preload("res://modules/graphics/internal/pointer_look.gd")
const Profiler := preload("res://modules/graphics/internal/profiler.gd")
const RoomLight := preload("res://modules/graphics/internal/room_light.gd")
const LampLook := preload("res://modules/graphics/internal/lamp_look.gd")
const HelmetTorch := preload("res://modules/graphics/internal/helmet_torch.gd")
const SkyLook := preload("res://modules/graphics/internal/sky_look.gd")
const ZFightCheck := preload("res://modules/graphics/internal/zfight_check.gd")
const SurfaceLook := preload("res://modules/graphics/internal/surface_look.gd")
const LedScreen := preload("res://modules/graphics/internal/led_screen.gd")
const MoodLook := preload("res://modules/graphics/internal/mood_look.gd")
const SeaLook := preload("res://modules/graphics/internal/sea_look.gd")
const PanelLamps := preload("res://modules/graphics/internal/panel_lamps.gd")
const RoomAir := preload("res://modules/graphics/internal/room_air.gd")
const LampGlint := preload("res://modules/graphics/internal/lamp_glint.gd")
const PlumeLook := preload("res://modules/graphics/internal/plume_look.gd")
const SpaceDust := preload("res://modules/graphics/internal/space_dust.gd")
const LensPass := preload("res://modules/graphics/internal/lens_pass.gd")
const SteadyFps := preload("res://modules/graphics/internal/steady_fps.gd")
## Seconds after a room appears before its bounce light bakes (its owner may still be
## building it).
const BAKE_DELAY := 0.5

## Hover highlight and pings.
var pointer: Node
## The profiler overlay (null while its flag is off).
var profiler: CanvasLayer
## The helmet torch (null while its flag is off).
var torch: Node
## Lamp beams in the scene, refreshed each frame from their lamps.
var beams: Array[MeshInstance3D] = []
## Ceiling panels (G9) and which of them cast shadows.
var panel_lamps := PanelLamps.new()
## Lamp glints in the scene, refreshed each frame from their lamps.
var glints: Array[MeshInstance3D] = []
## The camera's lens and the frame rate guard (null while their flags are off).
var lens: CanvasLayer
var steady: Node
## The motes round the camera in space (null elsewhere, or while the flag is off).
var dust: MeshInstance3D
## Every WorldEnvironment in the tree, for the guard's steps.
var worlds: Array[WorldEnvironment] = []
## The sun of the space scene that is open (null: none is).
var space_sun: DirectionalLight3D
var _daylight := -1.0
var _sky_on := false
var _surfaces_on := false
var _mood_on := false
var _calm_on := false
## VoxelGIs waiting to bake, one per frame after BAKE_DELAY: [{gi, at}].
var _bakes: Array[Dictionary] = []
## The loading screen's hold while rooms bake behind it, and how many it has had.
const LOADING_HOLD := "graphics.gi"
var _load_bakes := 0
var _sky_hour := -100.0


func register_module() -> void:
	var tree := get_tree()
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	var core_gfx := tree.root.get_node_or_null("Graphics")
	if core_gfx and core_gfx.has_signal("changed") and not core_gfx.changed.is_connected(apply_all):
		core_gfx.changed.connect(apply_all)
	apply_all.call_deferred()
	if core_gfx and core_gfx.has_signal("changed") and not core_gfx.changed.is_connected(_settle_steady):
		core_gfx.changed.connect(_settle_steady)
	pointer = PointerLook.new()
	pointer.name = "Pointer"
	add_child(pointer)
	pointer.hovered.connect(func(t: Node) -> void: hovered.emit(t))
	pointer.attach_net(Modules.bus("multiplayer"))
	if not Flags.changed.is_connected(_on_flags):
		Flags.changed.connect(_on_flags)
	_on_flags()


func unregister_module() -> void:
	if Keys.has(Profiler.ACTION):
		Keys.unregister(Profiler.ACTION)
	if Keys.has(PointerLook.ACTION):
		Keys.unregister(PointerLook.ACTION)
	_drop_torch()
	if pointer:
		pointer.detach()
	if Flags.changed.is_connected(_on_flags):
		Flags.changed.disconnect(_on_flags)
	var tree := get_tree()
	if tree == null:
		return
	if tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)
	var core_gfx := tree.root.get_node_or_null("Graphics")
	if core_gfx and core_gfx.has_signal("changed") and core_gfx.changed.is_connected(apply_all):
		core_gfx.changed.disconnect(apply_all)
	if core_gfx and core_gfx.has_signal("changed") and core_gfx.changed.is_connected(_settle_steady):
		core_gfx.changed.disconnect(_settle_steady)


## The player changed a setting: the guard looks again from their settings.
func _settle_steady() -> void:
	if steady:
		steady.reset()
		steady.settle()


## Restyles everything already in the scene (after a settings change, or on load).
func apply_all() -> void:
	if is_inside_tree():
		_walk(get_tree().root)


## Applies the stages that are on to one node, if it is something Graphics styles.
func restyle(n: Node) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree():
		return
	if n is WorldEnvironment and not worlds.has(n):
		worlds.append(n as WorldEnvironment)
	if n is DirectionalLight3D and n.name == &"Sun" and in_space(n):
		_open_space(n as DirectionalLight3D)
	if Flags.is_on(LIGHT):
		if n is WorldEnvironment and is_outdoor(n):
			LightBaseline.apply_environment(n as WorldEnvironment)
			if Flags.is_on(MOOD) and _daylight >= 0.0:
				MoodLook.exposure(n as WorldEnvironment, _daylight)   # after Core's camera attributes
			look_applied.emit(n)
		elif n is DirectionalLight3D:
			LightBaseline.apply_sun(n as DirectionalLight3D)
			look_applied.emit(n)
	if Flags.is_on(LAMPS) and n is SpotLight3D:
		var beam := LampLook.apply(n as Light3D)
		if beam and not beams.has(beam):
			beams.append(beam)
		look_applied.emit(n)
	if n is SpotLight3D and n.has_meta(PanelLamps.META):
		panel_lamps.apply(n as SpotLight3D, Flags.is_on(PANELS) and PanelLamps.wanted())
	if n is Light3D and Flags.is_on(GLINTS):
		var glint := LampGlint.apply(n as Light3D)
		if glint and not glints.has(glint):
			glints.append(glint)
	if n.is_in_group(PlumeLook.GROUP) and Flags.is_on(PLUMES) and PlumeLook.apply(n):
		look_applied.emit(n)
	if n.is_in_group(ROOM) and n is Node3D:
		RoomAir.apply(n as Node3D, Flags.is_on(AIR) and RoomAir.wanted())
		RoomLight.fills(n as Node3D, Flags.is_on(GI) and RoomLight.wants_gi())
		if Flags.is_on(GI):
			var gi := RoomLight.apply(n as Node3D)
			if gi:
				queue_bake(gi)
			look_applied.emit(n)
	if n.is_in_group("alien_sky") and not n.is_connected("time_changed", _on_sky_time):
		n.connect("time_changed", _on_sky_time)
		_daylight = AlienSky.daylight_at(float(n.get("hour")))
		if torch:
			torch.set_daylight(_daylight)
	if n.is_in_group("alien_sky"):
		_dress_sky(n)
	if n is GeometryInstance3D and Flags.is_on(SURFACES) and SurfaceLook.apply(n as GeometryInstance3D):
		look_applied.emit(n)
	if Flags.is_on(MOOD) and MoodLook.is_night_lamp(n) and MoodLook.lamp(n as Light3D):
		look_applied.emit(n)


## Puts Graphics's sky on an AlienSky while "graphics.sky" is on, and takes it off when not.
func _dress_sky(sky: Node) -> void:
	if Flags.is_on(SKY):
		SkyLook.apply(sky, Flags.is_on(CALM_SKY))
		look_applied.emit(sky)
	else:
		SkyLook.remove(sky)


## The usable thing under the pointer now, or null.
func hover_target() -> Node:
	return pointer.target if pointer else null


## Pings a point (and the usable thing there), as the middle mouse does.
func ping(at: Vector3, thing: Node = null, normal := Vector3.UP, label := "") -> void:
	if pointer and Flags.is_on(PING):
		pointer.ping(at, thing, normal, label)


## G6, a ship's screen ("graphics.screens"): a glowing page laid over `glass` (a quad facing
## its +Z, like Void Salvage's ShipParts screens), in the look of Void Salvage's monitors.
## `kind` picks the page: "monitor" (the hold monitor with its soft keys), "cockpit_screen"
## (flight readout and gauges), "cockpit_monitor", "nav_display" (a radar sweep),
## "map_screen" (orbits); anything else is text only. `text`'s first line is the title; a
## line starting "!" shows amber. The screen starts off: call set_on(true) when the ship has
## power (it boots with a flicker) and set_on(false) to blank it; set_text() changes the page.
## Null while the flag is off (keep your own text then).
func led_screen(glass: MeshInstance3D, kind: String, text: String) -> Node3D:
	if not Flags.is_on(SCREENS) or glass == null or glass.get_parent() == null:
		return null
	return LedScreen.over(glass, kind, text)


## A sea ("graphics.sea"): a flat plane `size` metres across (x, z) at y 0 of whatever you add it
## to, its top the water: slow swells, the sky's reflection by the hour, deeper colour further
## out and foam where it laps against anything solid. No collision. Off, a plain dark-blue
## plane, so the call always gives water. Lay the shore, quay walls and the seabed yourself.
## The flag is off since the orbital-yard pivot (Wave 0): the sea yard is dropped.
##   yard.add_child(Modules.bus("graphics").sea(Vector2(2000, 2000)))
func sea(size: Vector2) -> MeshInstance3D:
	return SeaLook.make(size, Flags.is_on(SEA))


## Faces under root that Z-fight: [{a, b, area, at, normal}], biggest overlap first (a and b
## the two meshes' paths, area in m², at a point in the overlap). describe_zfights() prints them.
func zfight_scan(root: Node) -> Array[Dictionary]:
	return ZFightCheck.scan(root)


func describe_zfights(hits: Array[Dictionary], most := 20) -> String:
	return ZFightCheck.describe(hits, most)


## True for the yard's environment: one under an AlienSky, or tagged "gfx_world".
static func is_outdoor(n: Node) -> bool:
	var p := n
	while p:
		if p.is_in_group("alien_sky") or p.is_in_group(WORLD_GROUP):
			return true
		p = p.get_parent()
	return false


## True in a scene set in open space: under a node in group "gfx_world" (the yard's SpaceSky).
static func in_space(n: Node) -> bool:
	var p := n.get_parent()
	while p:
		if p.is_in_group(WORLD_GROUP):
			return true
		p = p.get_parent()
	return false


## A space scene's sun has come up: its motes and the lens's flare.
func _open_space(sun: DirectionalLight3D) -> void:
	space_sun = sun
	if steady:
		steady.settle()
	if lens:
		lens.sun = sun
	if not Flags.is_on(DUST) or is_instance_valid(dust):
		return
	dust = SpaceDust.new()
	sun.get_parent().add_child(dust)
	dust.set_sun(sun.global_basis.z.normalized(), sun.light_color)
	_fence_dust.call_deferred()


## No motes inside the rooms.
func _fence_dust() -> void:
	if not is_instance_valid(dust):
		return
	var boxes: Array[AABB] = []
	for room in get_tree().get_nodes_in_group(ROOM):
		if room is Node3D and room.has_meta(BOX_META):
			boxes.append((room as Node3D).global_transform * (room.get_meta(BOX_META) as AABB))
	dust.set_rooms(boxes)


## The guard moved a step: hand the renderer its new caps, without walking the whole scene.
func _on_steady(_step: int) -> void:
	var core_gfx := get_tree().root.get_node_or_null("Graphics") if is_inside_tree() else null
	if core_gfx == null:
		return
	core_gfx.apply_viewport()
	for i in range(worlds.size() - 1, -1, -1):
		if not is_instance_valid(worlds[i]):
			worlds.remove_at(i)
		elif worlds[i].is_inside_tree():
			core_gfx.apply_environment(worlds[i])
			restyle(worlds[i])


func _walk(n: Node) -> void:
	restyle(n)
	for c in n.get_children():
		_walk(c)


## Bakes a room's bounce light soon (after BAKE_DELAY, one room per frame). Behind the
## loading screen (Router.is_loading) the bakes hold it up, so they happen before you can
## move rather than as long stalls just after.
func queue_bake(gi: VoxelGI) -> void:
	for b in _bakes:
		if is_instance_valid(b.gi) and b.gi == gi:
			return
	_bakes.append({"gi": gi, "at": Time.get_ticks_msec() / 1000.0 + BAKE_DELAY})
	if Router.is_loading():
		if not Router.is_holding_loading(LOADING_HOLD):
			_load_bakes = 0
		_load_bakes += 1
		Router.hold_loading(LOADING_HOLD, "Lighting the rooms...")
		_loading_bakes()


func _loading_bakes() -> void:
	if not Router.is_holding_loading(LOADING_HOLD):
		return
	if _bakes.is_empty():
		Router.release_loading(LOADING_HOLD)
		return
	var done := _load_bakes - _bakes.size()
	Router.loading_progress(LOADING_HOLD, float(done) / maxf(1.0, _load_bakes),
			"Lighting the rooms (%d of %d)..." % [mini(done + 1, _load_bakes), _load_bakes])


## Rooms whose bounce light is still waiting to bake.
func pending_bakes() -> int:
	return _bakes.size()


func _process(delta: float) -> void:
	_refresh_beams()
	_refresh_space(delta)
	_loading_bakes()
	if _bakes.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	for b in _bakes.duplicate():
		if not is_instance_valid(b.gi):
			_bakes.erase(b)   # its room left (the yard unloaded) before the bake
			continue
		if now >= float(b.at):
			_bakes.erase(b)
			RoomLight.bake(b.gi)
			_loading_bakes()
			return


## Each frame: panels follow their lamps, glints theirs, and the lens the sun.
func _refresh_space(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		panel_lamps.update(delta, cam.global_position)
	for i in range(glints.size() - 1, -1, -1):
		if not is_instance_valid(glints[i]):
			glints.remove_at(i)
		else:
			LampGlint.refresh(glints[i])
	_reach_sun(cam)
	if lens:
		lens.update(delta, is_instance_valid(space_sun) and space_sun.is_inside_tree())


## In a closed room (a "gfx_room" with meta "gfx_closed": no window onto the works) the sun's
## shadows only reach as far as its doors show: at their full reach they drew the whole yard,
## stores, dock and ships, several times a frame for someone standing in a corridor.
const CLOSED_META := "gfx_closed"
const CLOSED_SUN_REACH := 85.0
var _sun_reach := 0.0   # its full reach, while shortened


func _reach_sun(cam: Camera3D) -> void:
	if not is_instance_valid(space_sun) or not space_sun.is_inside_tree() or cam == null:
		return
	var shut := false
	for room in get_tree().get_nodes_in_group(ROOM):
		if room.has_meta(CLOSED_META) and (room.get_meta(BOX_META) as AABB).has_point((room as Node3D).to_local(cam.global_position)):
			shut = true
			break
	if shut and space_sun.directional_shadow_max_distance > CLOSED_SUN_REACH:
		_sun_reach = space_sun.directional_shadow_max_distance
		space_sun.directional_shadow_max_distance = CLOSED_SUN_REACH
	elif not shut and _sun_reach > 0.0:
		space_sun.directional_shadow_max_distance = _sun_reach
		_sun_reach = 0.0


## Each beam's colour and brightness from its lamp (night lights come on and dim at dusk).
func _refresh_beams() -> void:
	for i in range(beams.size() - 1, -1, -1):
		var b := beams[i]
		if not is_instance_valid(b):
			beams.remove_at(i)
		elif b.is_visible_in_tree():
			LampLook.refresh(b)


func _on_sky_time(hour: float, daylight: float) -> void:
	_daylight = daylight
	if Flags.is_on(SKY):
		for sky in get_tree().get_nodes_in_group("alien_sky"):
			SkyLook.night(sky, hour, daylight)
	if Flags.is_on(MOOD):
		for sky in get_tree().get_nodes_in_group("alien_sky"):
			MoodLook.sky(sky, daylight)
	if torch:
		torch.set_daylight(daylight)
	if absf(hour - _sky_hour) < RoomLight.REPROBE_HOURS or not Flags.is_on(GI):
		return
	_sky_hour = hour
	for room in get_tree().get_nodes_in_group(ROOM):
		if room is Node3D:
			RoomLight.reprobe(room as Node3D)


func _on_node_added(n: Node) -> void:
	if n.is_in_group(ROOM) or n.is_in_group("alien_sky") or n.is_in_group(PlumeLook.GROUP):
		restyle.call_deferred(n)
		return
	if n is GeometryInstance3D:
		var m := (n as GeometryInstance3D).material_override
		if m and m.has_meta(SurfaceLook.META):
			restyle.call_deferred(n)
		return
	if n is WorldEnvironment or n is DirectionalLight3D or n is Light3D:
		# Core's Graphics tunes these deferred too; queued after it, so this lands on top.
		restyle.call_deferred(n)


func _on_flags() -> void:
	if pointer:
		pointer.hover_on = Flags.is_on(HOVER)
		pointer.ping_on = Flags.is_on(PING)
		pointer.set_process(pointer.hover_on or pointer.ping_on)
		if pointer.ping_on and not Keys.has(PointerLook.ACTION):
			Keys.register(PointerLook.ACTION, "Ping (also the middle mouse button)", KEY_Z)
		elif not pointer.ping_on and Keys.has(PointerLook.ACTION):
			Keys.unregister(PointerLook.ACTION)
	var want := Flags.is_on(PROFILER)
	if want and profiler == null:
		Keys.register(Profiler.ACTION, "Profiler (frame rate, GPU time)", KEY_F3)
		profiler = Profiler.new()
		add_child(profiler)
	elif not want and profiler:
		profiler.queue_free()
		profiler = null
		Keys.unregister(Profiler.ACTION)
	if is_inside_tree() and (Flags.is_on(SKY) != _sky_on or Flags.is_on(CALM_SKY) != _calm_on):
		_sky_on = Flags.is_on(SKY)
		_calm_on = Flags.is_on(CALM_SKY)
		for sky in get_tree().get_nodes_in_group("alien_sky"):
			_dress_sky(sky)
	if is_inside_tree() and Flags.is_on(SURFACES) != _surfaces_on:
		_surfaces_on = Flags.is_on(SURFACES)
		if _surfaces_on:
			apply_all()
		else:
			_strip_surfaces(get_tree().root)
	if is_inside_tree() and Flags.is_on(MOOD) != _mood_on:
		_mood_on = Flags.is_on(MOOD)
		if not _mood_on:
			_unmood(get_tree().root)
		else:
			apply_all()
		for sky in get_tree().get_nodes_in_group("alien_sky"):
			sky.call("apply")   # the hour again from AlienSky's own numbers, then time_changed
	if Flags.is_on(LENS) and lens == null:
		lens = LensPass.new()
		add_child(lens)
		lens.sun = space_sun if is_instance_valid(space_sun) else null
	elif not Flags.is_on(LENS) and lens:
		lens.queue_free()
		lens = null
	if Flags.is_on(STEADY) and steady == null:
		steady = SteadyFps.new()
		steady.stepped.connect(_on_steady)
		add_child(steady)
	elif not Flags.is_on(STEADY) and steady:
		steady.reset()
		steady.queue_free()
		steady = null
	if not Flags.is_on(DUST) and is_instance_valid(dust):
		dust.queue_free()
		dust = null
	var torch_on := Flags.is_on(TORCH)
	if torch_on and torch == null:
		Keys.register(HelmetTorch.ACTION, "Helmet torch", KEY_L)
		torch = HelmetTorch.new()
		torch.name = "Torch"
		add_child(torch)
		torch.attach_net(Modules.bus("multiplayer"))
		if _daylight >= 0.0:
			torch.set_daylight(_daylight)
	elif not torch_on:
		_drop_torch()


func _strip_surfaces(n: Node) -> void:
	if n is GeometryInstance3D:
		SurfaceLook.remove(n as GeometryInstance3D)
	for c in n.get_children():
		_strip_surfaces(c)


func _unmood(n: Node) -> void:
	if n is Light3D:
		MoodLook.unlamp(n as Light3D)
	elif n is WorldEnvironment:
		MoodLook.unexpose(n as WorldEnvironment)
	for c in n.get_children():
		_unmood(c)


func _drop_torch() -> void:
	if torch == null:
		return
	torch.detach()
	torch.queue_free()
	torch = null
	if Keys.has(HelmetTorch.ACTION):
		Keys.unregister(HelmetTorch.ACTION)
