extends ModuleTest
## The yard's first sound pass (YardSounds, YardSoundBank): every sound is there,
## loops loop, the station gets its sounds under yard.sounds, the ambience runs, the
## airlock's cycle beeps, runs its doors and pumps, and the bots and ships carry hums.
##   tools/run_tests.sh yard

const Bank := preload("res://modules/yard/internal/yard_sound_bank.gd")


func run_tests() -> void:
	_bank()
	for f: String in [YardBus.FLAG, YardBus.STATION, YardBus.DOCK, YardBus.RACKING, YardSounds.FLAG]:
		Flags.set_flag(f, true)
	var bus := Modules.bus("yard") as YardBus
	if bus == null:
		bus = YardBus.new()
		bus.name = "yard"
		Modules.add_child(bus)
		bus.register_module()
	var station := (load(YardBus.SCENE_PATH) as PackedScene).instantiate() as Node3D
	add_child(station)
	await frames(3)
	var sounds := station.get_node_or_null("YardSounds") as YardSounds
	check(sounds != null, "the station has its sounds under yard.sounds")
	if sounds == null:
		station.queue_free()
		return
	check(sounds.station_hum.playing and (sounds.station_hum.stream as AudioStreamOggVorbis).loop,
			"life support hums inside")
	_airlock(station, sounds)
	_rooms(station, sounds)
	await _knock(sounds)
	# Busy stores: the bots and haulers get hums.
	station.call("start_demo_contract")
	for i in 12:
		await frames(5)
	sounds.call("_scan")
	check(sounds.hums.size() > 0, "bots and ships carry hums (%d)" % sounds.hums.size())
	var kinds := {}
	for h: Dictionary in sounds.hums:
		kinds[h.kind] = true
	check(kinds.has("bot_hover"), "a stores bot hums")
	station.queue_free()
	await frames(2)
	check(not SoundMix.place.is_valid(), "the desk forgets the station when it goes")

	Flags.set_flag(YardSounds.FLAG, false)
	var quiet := (load(YardBus.SCENE_PATH) as PackedScene).instantiate() as Node3D
	add_child(quiet)
	await frames(2)
	check(quiet.get_node_or_null("YardSounds") == null, "no station sounds with the flag off")
	quiet.queue_free()
	await frames(2)
	Flags.set_flag(YardSounds.FLAG, true)


func _bank() -> void:
	for sound: String in Bank.names():
		var made := Bank.stream(sound) as AudioStreamOggVorbis
		check(made != null and made.get_length() > 0.02, "%s is there" % sound)
		check(made != null and made.loop == (sound in Bank.LOOPS), "%s loops only if it should" % sound)


## The rooms: the desk knows which one it is in, the beds change over, a lock's air goes.
func _rooms(station: Node3D, sounds: YardSounds) -> void:
	check(SoundMix.place.is_valid() and SoundMix.place.call(station.to_global(Vector3(0, 1.7, -13))) == "design",
			"the sound desk knows the design room")
	check(SoundMix.place.call(station.to_global(Vector3(0, 0, -60))) == "", "and the dock")
	check(SoundMix.bus_at(station.to_global(Vector3(0, 1.7, -13))) == SoundMix.INSIDE
			and SoundMix.bus_at(station.to_global(Vector3(0, 0, -60))) == SoundMix.OUTSIDE, "a sound takes its room's side")
	var bed: AudioStreamPlayer = sounds.beds["room.design"]
	sounds.call("_fade", bed, true, -20.0, 5.0)
	check(bed.playing and is_equal_approx(bed.volume_db, -20.0), "a room's bed comes up")
	sounds.call("_fade", bed, false, -20.0, 5.0)
	check(not bed.playing, "and stops altogether when you have left")
	check(YardSounds.air_in(0, false, 0.0) == 1.0 and YardSounds.air_in(3, true, 0.75) == 0.25
			and YardSounds.air_in(1, true, 0.0) == 0.0, "the lock's air goes as it pumps")
	var before := int(sounds.played.get("hit.heavy", 0))
	sounds.knock(station.to_global(Vector3(0, 1, -13)), 4.0, 2000.0)
	check(int(sounds.played.get("hit.heavy", 0)) == before + 1, "a heavy piece knocks heavily")


## A loose piece run into a wall knocks once.
func _knock(sounds: YardSounds) -> void:
	var wall := StaticBody3D.new()
	var piece := YardWorkpiece.new()
	for b: CollisionObject3D in [wall, piece]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		b.add_child(shape)
	add_child(wall)
	add_child(piece)
	wall.global_position = Vector3(0, 500, 0)
	piece.global_position = Vector3(0, 500, 2)
	piece.mass = 200.0
	piece.linear_velocity = Vector3(0, 0, -4)
	sounds.call("_listen_to_loose")
	var before := int(sounds.played.get("hit.medium", 0))
	for i in 60:
		await get_tree().physics_frame
	check(int(sounds.played.get("hit.medium", 0)) > before, "a loose piece knocks on what it hits")
	wall.queue_free()
	piece.queue_free()


func _airlock(station: Node3D, sounds: YardSounds) -> void:
	var lock: Node = station.get("airlock")
	lock.call("cycle", true)
	sounds.call("_airlock", lock)
	check(int(sounds.played.get("lock_beep", 0)) == 1 and int(sounds.played.get("door_motor", 0)) == 1,
			"a cycle beeps and runs the door")
	var pumped := false
	for i in 200:
		lock.call("advance", 0.05)
		sounds.call("_airlock", lock)
		var rec: Dictionary = sounds.get("_locks")[lock.get_instance_id()]
		if (rec.pump as AudioStreamPlayer3D).playing:
			pumped = true
		if not bool(lock.call("is_busy")):
			break
	check(pumped, "the pump runs while it pumps")
	check(int(sounds.played.get("door_motor", 0)) == 2 and int(sounds.played.get("door_seal", 0)) >= 2,
			"the other door opens and both seal")
