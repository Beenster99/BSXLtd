extends ModuleTest
## Every sound in the game (SoundList, Sounds), the sound desk (SoundMix), the music (MusicBox) and
## the sounds of things that happen (SoundBus).
##   tools/run_tests.sh sound


func run_tests() -> void:
	_files()
	_names_used()
	_desk()
	await _music()
	await _moments()


func _files() -> void:
	var missing := 0
	for s: Array in Sounds.all_takes():
		var made := Sounds.take(s[0], s[1]) as AudioStreamOggVorbis
		if made == null or made.get_length() < 0.01 or made.loop != Sounds.loops(s[0]):
			missing += 1
			check(false, "%s take %d is there" % s)
	check(missing == 0, "all %d sound files are there" % Sounds.all_takes().size())
	var last: AudioStream = null
	var repeats := 0
	for i in 40:
		var now := Sounds.stream("step.metal")
		repeats += 1 if now == last else 0
		last = now
	check(repeats == 0, "never the same take twice running")
	check(Sounds.stream("no.such") == null and Sounds.play("no.such") == null, "an unknown sound is silence, not an error")
	var many := 0
	for i in Sounds.MOST_AT_ONCE + 6:
		many += 1 if Sounds.play("ui.tick", null, -60.0) != null else 0
	check(many == Sounds.MOST_AT_ONCE, "no more than %d of one sound at once (%d)" % [Sounds.MOST_AT_ONCE, many])


## Each name the scripts play by is a sound there is.
func _names_used() -> void:
	var re := RegEx.create_from_string("(?<![A-Za-z])Sounds\\.(?:play|loop|stream|take)\\(\"([a-z_.]+)\"[,)]")
	var used := 0
	var todo: Array[String] = ["res://modules"]
	while not todo.is_empty():
		var at: String = todo.pop_back()
		for d in DirAccess.get_directories_at(at):
			if d != "tests":
				todo.append(at.path_join(d))
		for f in DirAccess.get_files_at(at):
			if f.ends_with(".gd"):
				for m in re.search_all(FileAccess.get_file_as_string(at.path_join(f))):
					var sound := m.get_string(1)
					used += 1
					check(Sounds.has(sound), "%s plays a sound there is: %s" % [f, sound])
	check(used > 15, "found the names in use (%d)" % used)
	for m: Array in SoundBus.MOMENTS:
		check(Sounds.has(m[2]), "the moment %s.%s has its sound" % [m[0], m[1]])
	for e: Array in SoundBus.EDITS:
		check(Sounds.has(e[1]), "the edit %s has its sound" % e[0])


func _desk() -> void:
	for b: StringName in [SoundMix.EFFECTS, SoundMix.INSIDE, SoundMix.OUTSIDE, SoundMix.SCREENS, SoundMix.AMBIENCE, SoundMix.MUSIC]:
		check(AudioServer.get_bus_index(b) > 0, "the bus %s is there" % b)
	var was := SoundMix.place
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	SoundMix.place = func(p: Vector3) -> String: return "racking" if p.x > 0.0 else ""
	var desk := (Modules.bus("ui") as UiBus).mix as SoundMix
	cam.global_position = Vector3(5, 0, 0)
	desk.jump()
	check(desk.room == "racking" and float(desk.now().in_hz) > 15000.0 and float(desk.now().out_hz) < 1000.0,
			"in the stores: clear inside, the dock dull through the wall")
	SoundMix.air = 0.0
	desk.jump()
	check(float(desk.now().in_hz) < 3000.0, "with the air gone the room goes quiet and dull")
	SoundMix.air = 1.0
	cam.global_position = Vector3(-5, 0, 0)
	desk.jump()
	check(desk.room == "" and float(desk.now().in_hz) < 1000.0 and float(desk.now().out_hz) > 3000.0,
			"out in the dock: the dock through your suit, the station far off")
	check(Sounds.play("sfx.clunk", Vector3(400, 0, 0)) == null, "nothing plays that is out of earshot")
	var mover := Node3D.new()
	add_child(mover)
	mover.global_position = Vector3(-5, 0, 0)
	var hum := Sounds.loop("sfx.servo", mover, -60.0)
	check(hum.bus == SoundMix.OUTSIDE, "a hum in the dock is outside")
	mover.global_position = Vector3(5, 0, 0)
	for i in 40:
		SoundMix._follow_some()
	check(hum.bus == SoundMix.INSIDE, "and inside once it has flown in")
	mover.free()
	SoundMix._follow_some()
	SoundMix.place = was
	desk.jump()
	cam.free()


func _music() -> void:
	for mood: String in MusicBox.MOODS:
		for piece: String in MusicBox.MOODS[mood].pieces:
			for f in MusicBox.files(piece):
				check(ResourceLoader.exists(f), "the piece %s is there" % f)
	var box := MusicBox.box()
	check(box != null, "the music box is up")
	if box == null:
		return
	MusicBox.set_mood("menu")
	for i in 200:
		await frames(1)
		box._process(0.05)
		if box.piece != "":
			break
	check(box.piece == "menu", "the menu's music starts")
	MusicBox.cue("launch")
	await frames(2)
	check(box.cueing == "launch", "launch day's piece plays over it")
	MusicBox.set_mood("")
	box._process(0.1)
	check(box.mood == "", "and none when nothing asks for it")


func _moments() -> void:
	var bus := Modules.bus("sound") as SoundBus
	check(bus != null, "the sound module is up")
	if bus == null:
		return
	bus._hush = 0.0
	check(bus.moment("ui.stamp", -60.0, 5.0) and not bus.moment("ui.stamp", -60.0, 5.0), "a moment is not repeated at once")
	bus._on_game_started("x", false)
	check(not bus.moment("ui.cash", -60.0), "nothing sounds while a game is read back")
	bus._hush = 0.0
	check(SoundBus.edit_sound({"op": "add_room"}) == "design.place" and SoundBus.edit_sound({"op": "remove_door"}) == "design.remove"
			and SoundBus.edit_sound({"op": "set_hull"}) == "design.big_change" and SoundBus.edit_sound({}) == ""
			and SoundBus.edit_sound({"op": "batch", "ops": [{"op": "add_component"}]}) == "design.place", "each edit has its sound")
	bus.on_edit({"op": "add_room"})
	bus.on_edit({"op": "add_room"})
	check(int(bus.played.get("design.place", 0)) == 1, "a drag's many edits make one sound")
	# Heard through the real signals.
	var build := Modules.bus("build")
	if build:
		bus._next.clear()
		build.emit_signal("stage_done", "none", "keel")
		check(int(bus.played.get("moment.stage_done", 0)) == 1, "a stage done is heard")
	await frames(1)
