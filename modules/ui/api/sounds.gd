class_name Sounds
extends RefCounted
## Every sound effect in the game (SoundList: 139 of them, most in several takes), played from the
## Ogg files tools/sound/make_sounds.py makes. All of them are our own, made in code: nothing is
## recorded, and nothing comes from Void Salvage.
##   Sounds.play("design.place")                       # flat, for screens
##   Sounds.play("hit.medium", crate, -6.0)            # 3D, follows a Node3D
##   Sounds.play("tool.joint_break", Vector3(4, 1, 2)) # 3D, at a point in the current scene
##   var hum := Sounds.loop("sfx.servo", lift, -12.0)  # a looping 3D player; free it to stop
##   Sounds.stream("tool.welder")                      # for a player of your own
## A 3D sound goes to the bus for where it is (SoundMix.bus_at), so it takes on its room, or the
## muffle of your suit and the station's glass. A name's takes are drawn at random, never the
## same one twice running.
## Sfx (the older, short names) and each module's own sound list play through this.

const FOLDER := "res://modules/ui/assets/sounds/"
## The most copies of one sound at once; a further one is dropped (a berth of bots riveting would
## otherwise stack dozens of players for nothing you could tell apart).
const MOST_AT_ONCE := 8
## How much louder than its level a sound may get with your head right in it (dB): a step under
## you would otherwise be ten times as loud as the same step a few metres off.
const NEAR_DB := 2.0

static var _files: Dictionary = {}     # "name/take" -> AudioStream
static var _last: Dictionary = {}      # name -> the take last drawn
static var _playing: Dictionary = {}   # name -> how many are playing


static func has(sound: String) -> bool:
	return SoundList.SOUNDS.has(sound)


static func loops(sound: String) -> bool:
	return has(sound) and bool(SoundList.SOUNDS[sound][1])


static func takes(sound: String) -> int:
	return int(SoundList.SOUNDS[sound][0]) if has(sound) else 0


static func path(sound: String, number: int) -> String:
	return "%s%s_%d.ogg" % [FOLDER, sound.replace(".", "_"), number + 1]


## Take `number` (from 0) of a sound, or null.
static func take(sound: String, number: int) -> AudioStream:
	if number < 0 or number >= takes(sound):
		return null
	var key := "%s/%d" % [sound, number]
	if not _files.has(key):
		var s := load(path(sound, number)) as AudioStreamOggVorbis
		if s:
			s.loop = loops(sound)
		_files[key] = s
	return _files[key]


## A take of the sound at random, not the one drawn last (null if there is no such sound).
static func stream(sound: String) -> AudioStream:
	var n := takes(sound)
	if n == 0:
		return null
	var pick := 0
	if n > 1:
		var last := int(_last.get(sound, -1))
		pick = randi() % n if last < 0 else (last + 1 + randi() % (n - 1)) % n
		_last[sound] = pick
	return take(sound, pick)


## Plays a sound once. `at`: a Node3D to follow, a Vector3 in the current scene, or null for a flat
## sound. `size` is how far off it is still at full loudness (m), `reach` where it ends. Returns
## the player, which frees itself, or null when there is nothing to hear (no such sound, out of
## reach, or enough of them already).
static func play(sound: String, at: Variant = null, volume_db := 0.0, pitch := 1.0, size := 6.0, reach := 60.0) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or not has(sound) or int(_playing.get(sound, 0)) >= MOST_AT_ONCE:
		return null
	var node := at as Node3D if at is Node3D else null
	if at is Object and (node == null or not node.is_inside_tree()):
		node = null
		at = null
	var player: Node
	if node or at is Vector3:
		var where: Vector3 = node.global_position if node else at
		if not SoundMix.in_reach(where, reach):
			return null
		var p := AudioStreamPlayer3D.new()
		p.unit_size = size
		p.max_distance = reach
		p.max_db = minf(volume_db + NEAR_DB, 3.0)
		p.bus = SoundMix.bus_at(where)
		var host: Node = node if node else (tree.current_scene if tree.current_scene else tree.root)
		host.add_child(p)
		if node == null:
			p.global_position = at
		player = p
	else:
		player = AudioStreamPlayer.new()
		player.set("bus", SoundMix.screen_bus())
		tree.root.add_child(player)
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.set("stream", stream(sound))
	player.set("volume_db", volume_db)
	player.set("pitch_scale", pitch)
	player.set_meta("sound", sound)
	_playing[sound] = int(_playing.get(sound, 0)) + 1
	player.tree_exited.connect(func() -> void: _playing[sound] = maxi(0, int(_playing.get(sound, 1)) - 1), CONNECT_ONE_SHOT)
	player.connect("finished", player.queue_free)
	player.call("play")
	return player


## A looping sound on `parent`, playing from a random place in its loop so that two never run in
## step. Stop it by freeing the returned player.
static func loop(sound: String, parent: Node3D, volume_db := -6.0, size := 6.0, reach := 60.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(sound)
	p.volume_db = volume_db
	p.unit_size = size
	p.max_distance = reach
	p.max_db = minf(volume_db + NEAR_DB, 3.0)
	parent.add_child(p)
	SoundMix.follow(p)
	if p.is_inside_tree():
		p.play(randf() * p.stream.get_length())
	else:
		p.autoplay = true
	return p


## Every file, for loading ahead a few at a time (SoundMix does it from the main menu on).
static func all_takes() -> Array:
	var out: Array = []
	for sound: String in SoundList.SOUNDS:
		for i in takes(sound):
			out.append([sound, i])
	return out
