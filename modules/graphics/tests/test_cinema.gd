extends ModuleTest
## G9: a tagged ceiling lamp lights as its panel and the nearest cast shadows, a room gets haze
## in its air, big lamps and arcs glint, a space scene gets motes and a lens, and the frame rate
## guard steps down when the card is late, back up when it has room, and never touches the
## player's own settings.
##   tools/run_tests.sh graphics


func run_tests() -> void:
	for f in [GfxBus.PANELS, GfxBus.AIR, GfxBus.GLINTS, GfxBus.DUST, GfxBus.LENS, GfxBus.PLUMES, GfxBus.STEADY]:
		Flags.set_flag(f, true)
	await _test_panels()
	_test_air()
	await _test_glints()
	await _test_space()
	_test_plume()
	_test_guard()


func _lamp(at: Vector3) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.spot_range = 7.0
	l.light_energy = 1.5
	l.position = at
	l.set_meta("gfx_fixed", true)
	l.set_meta("gfx_panel", Vector2(1.6, 0.4))
	add_child(l)
	return l


func _test_panels() -> void:
	var looks := GfxBus.PanelLamps.new()
	var lamps: Array[SpotLight3D] = []
	for i in 8:
		var l := _lamp(Vector3(i * 2.0, 3, 0))
		lamps.append(l)
		looks.apply(l, true)
	await frames(2)
	var first := lamps[0].get_node_or_null("GfxPanel") as Light3D
	check(first != null and first is AreaLight3D, "a tagged lamp gets an area light")
	check((first as AreaLight3D).area_size.is_equal_approx(Vector2(1.6, 0.4)), "the size of its panel")
	check(lamps[0].light_cull_mask == 0, "its spot no longer lights surfaces as well")
	looks.update(1.0, Vector3.ZERO)
	var most: int = GfxBus.PanelLamps.SHADOWED[int(GraphicsOptions.live_value("shadows"))]
	check(looks.shadowed() == mini(most, 8), "only the nearest few cast shadows")
	if most > 0:
		check(first.shadow_enabled, "the nearest does")
		check(not (lamps[7].get_node("GfxPanel") as Light3D).shadow_enabled, "the furthest doesn't")
		for i in 6:
			looks.update(1.0, Vector3(14, 3, 0))
		check((lamps[7].get_node("GfxPanel") as Light3D).shadow_enabled and not first.shadow_enabled, "and they move with the camera")
	lamps[0].light_energy = 0.5
	looks.update(0.1, Vector3.ZERO)
	check(is_equal_approx(first.light_energy, 0.5 * GfxBus.PanelLamps.ENERGY), "a panel follows its lamp's brightness")
	looks.apply(lamps[0], false)
	check(lamps[0].get_node_or_null("GfxPanel") == null and lamps[0].light_cull_mask != 0, "switched off, the spot is a spot again")
	for l in lamps:
		l.queue_free()


func _test_air() -> void:
	var room := Node3D.new()
	room.set_meta("gfx_box", AABB(Vector3(-5, 0, -4), Vector3(10, 3, 8)))
	add_child(room)
	var air := GfxBus.RoomAir.apply(room, true)
	check(air != null and air.size.x < 10.0 and air.size.x > 9.0, "a room's haze stays inside its walls")
	check(air.position.is_equal_approx(Vector3(0, 1.5, 0)), "and fills it")
	check(GfxBus.RoomAir.density(Vector3(70, 30, 60)) < GfxBus.RoomAir.density(Vector3(10, 3, 8)), "a long hall has thinner air than a cabin")
	GfxBus.RoomAir.apply(room, false)
	check(room.get_node_or_null("GfxAir") == null, "and it can be cleared")
	room.queue_free()


func _test_glints() -> void:
	var flood := SpotLight3D.new()
	flood.spot_range = 70.0
	flood.light_energy = 4.0
	add_child(flood)
	var small := SpotLight3D.new()
	small.spot_range = 5.0
	add_child(small)
	var arc := OmniLight3D.new()
	arc.light_energy = 0.0
	arc.add_to_group("gfx_glint")
	add_child(arc)
	await frames(3)
	check(flood.get_node_or_null("GfxGlint") != null, "a floodlight glints")
	check(small.get_node_or_null("GfxGlint") == null, "a small lamp doesn't")
	var g := arc.get_node_or_null("GfxGlint") as MeshInstance3D
	check(g != null and not g.visible, "an arc that is out shows none")
	arc.light_energy = 2.0
	await frames(2)
	check(g != null and g.visible, "and one that strikes does")
	for l: Node in [flood, small, arc]:
		l.queue_free()


func _test_space() -> void:
	var bus := Modules.bus("graphics") as GfxBus
	var world := Node3D.new()
	world.add_to_group("gfx_world")
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	world.add_child(sun)
	add_child(world)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	await frames(3)
	check(bus.space_sun == sun, "a space scene's sun is found")
	check(is_instance_valid(bus.dust) and bus.dust.is_inside_tree(), "motes drift in it")
	check(bus.lens != null and bus.lens.visible == GfxBus.LensPass.wanted(), "the camera has a lens there")
	check(bus.lens.layer < 0, "under every menu and HUD")
	# In a closed room the sun's shadows only reach its doors.
	var room := Node3D.new()
	room.set_meta("gfx_box", AABB(Vector3(-5, -1, -5), Vector3(10, 3, 10)))
	room.set_meta("gfx_closed", true)
	room.add_to_group("gfx_room")
	sun.directional_shadow_max_distance = 350.0
	world.add_child(room)
	await frames(3)
	check(sun.directional_shadow_max_distance <= GfxBus.CLOSED_SUN_REACH, "a closed room shortens the sun's shadows")
	cam.position = Vector3(0, 0, 40)
	await frames(2)
	check(is_equal_approx(sun.directional_shadow_max_distance, 350.0), "and outside they reach as far as before")
	world.queue_free()
	cam.queue_free()
	await frames(2)
	check(not bus.lens.visible, "no lens once the space scene has gone")


func _test_plume() -> void:
	var cone := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = 0.5
	mesh.height = 3.0
	cone.mesh = mesh
	var flat := StandardMaterial3D.new()
	cone.material_override = flat
	add_child(cone)
	check(GfxBus.PlumeLook.apply(cone), "an engine's cone burns")
	var mat := cone.material_override as ShaderMaterial
	check(mat != null and mat.get_shader_parameter("length") == 3.0 and mat.get_shader_parameter("nozzle_low") == 1.0, "as long as its cone, from the wide end")
	check(cone.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "and flame casts no shadow")
	cone.mesh = BoxMesh.new()
	check(not GfxBus.PlumeLook.apply(cone), "a box is no plume")
	cone.queue_free()


func _test_guard() -> void:
	var guard: Node = GfxBus.SteadyFps.new()
	var scale_was: Variant = GraphicsOptions.get_value("render_scale")
	var goal := 1000.0 / 60.0
	check(guard.judge(16.7, 12.0, 1.0, goal) == 0, "on time: nothing changes")
	check(guard.judge(24.0, 6.0, 1.0, goal) == 0, "late, but not the card's doing: nothing changes")
	check(guard.judge(19.0, 18.8, 1.0, goal) == 1, "the card is late: one step down")
	check(float(GraphicsOptions.live_value("render_scale")) < float(scale_was), "the 3D view renders smaller")
	check(GraphicsOptions.get_value("render_scale") == scale_was, "the player's own setting is as it was")
	check(guard.judge(33.0, 32.0, 1.0, goal) == 3, "far behind: two steps at once")
	for i in 12:
		guard.judge(40.0, 40.0, 1.0, goal)
	check(guard.step == GfxBus.SteadyFps.LADDER.size() - 1, "it stops at the last step")
	for i in 5:
		guard.judge(16.7, 6.0, 1.0, goal)
	check(guard.step == GfxBus.SteadyFps.LADDER.size() - 1, "a moment's room to spare isn't enough")
	guard.judge(16.7, 6.0, 1.0, goal)
	check(guard.step == GfxBus.SteadyFps.LADDER.size() - 2, "a while of it steps back up")
	guard.judge(20.0, 20.0, 1.0, goal)
	for i in 7:
		guard.judge(16.7, 6.0, 1.0, goal)
	check(guard.step == GfxBus.SteadyFps.LADDER.size() - 1, "taken back once, it waits longer to try again")
	guard.reset()
	check(guard.judge_draw(20.0, 5.0, 1.0, goal) == 0, "the processor isn't late drawing: nothing changes")
	check(guard.judge_draw(20.0, 18.0, 1.0, goal) == 1, "late preparing the drawing: fewer shadows")
	check(guard.step == 0 and not GraphicsOptions.caps.has("render_scale"), "and the picture stays as sharp")
	check(GfxBus.SteadyFps.caps_at(4, 3)["shadows"] == 1, "of two caps on one setting the lower holds")
	guard.reset()
	check(guard.step == 0 and GraphicsOptions.caps.is_empty(), "reset, the player's settings stand alone")
	guard.free()
