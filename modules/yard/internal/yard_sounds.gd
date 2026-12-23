class_name YardSounds
extends Node3D
## The station's sound (flag yard.sounds): everything in the yard that has a voice, heard from where
## it is. Presentation only: it reads the station's parts and makes noise, it never changes them,
## and nothing is sent (each machine hears its own).
##
##   ambience  life support humming all through the station, with each room's own air over it
##             (the stores' great hollow hall, the crew room's kettle and pipes...); out in the dock,
##             the frame's rumble through your suit and your own breath. Now and then a creak, a
##             vent, or work somewhere far off.
##   you       footsteps by what the deck is made of, a thud when you land, your jets (a kick as
##             they start, then the hiss), your lamp, a tool drawn and put away, a knock when you
##             float into something.
##   crew      your friends' footsteps, jets and tools (YardCrew feeds the tools' voices).
##   airlocks  both locks: a beep as a cycle starts, each door's motor and its seal, the pump, and
##             the sound itself thinning as the air goes (SoundMix.air).
##   bots      stores and mover bots' lift fans (bot_hover) and the worker androids' jets
##             (worker_jets), louder and higher the faster they fly; the welders' arcs
##             (weld_arc), rivet guns (rivet_punch) and nut runners (bolt_run).
##   ships     the delivery and service ships' engines (ship_engine) as they come and go.
##   pieces    anything loose knocking into anything else, by how hard and how heavy.
##   music     which mood the music takes, and how busy the yard is (MusicBox).
## It also tells the sound desk (SoundMix.place) which room a point is in. The sounds are
## YardSoundBank's and Sounds'. Any `@export` here is a level or a timing to tune by ear.

const Bank := preload("res://modules/yard/internal/yard_sound_bank.gd")
const FLAG := "yard.sounds"
const EMITTER := "YardSoundHum"

@export_group("Levels (dB)")
@export var station_hum_db := -22.0
@export var room_db := -17.0
@export var dock_hum_db := -18.0
@export var breath_db := -23.0
@export var jet_db := -11.0
@export var step_db := -17.0
@export var mate_db := -13.0
@export var bot_db := -11.0
@export var worker_db := -9.0
@export var ship_db := -1.0
@export var airlock_db := -8.0
@export var work_db := -8.0
@export var creak_db := -20.0
@export var hand_db := -16.0
@export var knock_db := -7.0
@export_group("Timing")
## Seconds between creaks and vent puffs inside, at random within this range.
@export var creak_every := Vector2(18.0, 45.0)
## Metres between footsteps walking and running.
@export var stride := 0.75
@export var run_stride := 1.2
## How often new bots and ships are looked for (s).
@export var scan_every := 0.5
@export_group("Knocks")
## The change of speed (m/s) of a knock worth hearing, and of the hardest one.
@export var knock_from := 0.35
@export var knock_full := 5.0
## The fewest seconds between two knocks of one thing.
@export var knock_every := 0.18

## Each room's own air.
const BEDS := {"design": "room.design", "corridor": "room.corridor", "contracts": "room.quarters", "crew": "room.crew",
	"quarters": "room.quarters", "racking": "room.stores", "refurb": "room.refurb", "airlock": "room.corridor",
	"design_lock": "room.corridor"}
## What the decks are made of (step.<this>); steel plate where not named.
const DECKS := {"corridor": "grating", "airlock": "grating", "design_lock": "grating", "racking": "concrete", "refurb": "concrete"}

var station: Node3D
## Every moving thing with a hum on it: {node, player, kind, last, speed, base_db, top}.
var hums: Array[Dictionary] = []
var station_hum: AudioStreamPlayer
var dock_hum: AudioStreamPlayer
var jet: AudioStreamPlayer
var breath: AudioStreamPlayer
## The rooms' beds by sound name.
var beds: Dictionary = {}
## The room you are in ("" the dock), and how busy the yard is (0..1).
var room := "corridor"
var busy := 0.0
var steps := 0
var played: Dictionary = {}   # sound -> times played (tests read it)

var _rng := RandomNumberGenerator.new()
var _scan_left := 0.0
var _creak_left := 0.0
var _walked := 0.0
var _was_grounded := true
var _fall := 0.0
var _locks: Dictionary = {}     # airlock node -> {state, pump (player)}
var _workers: Dictionary = {}   # worker node id -> {arc (player), fired, phase}
var _inside := 1.0
var _pushing := false
var _lamp := false
var _held_body: RigidBody3D
var _loose: Dictionary = {}     # body id -> {body, v, at (s)}
var _mates: Dictionary = {}     # avatar id -> true
var _clock := 0.0
var _airing := 1.0


static func enabled() -> bool:
	return Flags.is_on(FLAG)


func setup(of_station: Node3D) -> YardSounds:
	station = of_station
	name = "YardSounds"
	return self


func _ready() -> void:
	_rng.randomize()
	_creak_left = _rng.randf_range(creak_every.x * 0.4, creak_every.y * 0.6)
	SoundMix.place = room_of
	station_hum = _flat("station_hum", station_hum_db, SoundMix.AMBIENCE)
	dock_hum = _flat("dock_hum", -80.0, SoundMix.AMBIENCE)
	jet = _flat("jet", -80.0)
	breath = AudioStreamPlayer.new()
	breath.name = "Breath"
	breath.stream = Sounds.stream("suit.breath")
	breath.bus = _bus(SoundMix.AMBIENCE)
	breath.volume_db = -80.0
	add_child(breath)
	for bed: String in BEDS.values():
		if not beds.has(bed):
			var p := AudioStreamPlayer.new()
			p.name = bed.replace(".", "_").to_pascal_case()
			p.stream = Sounds.stream(bed)
			p.bus = _bus(SoundMix.AMBIENCE)
			p.volume_db = -80.0
			p.set_meta("level", 0.0)
			add_child(p)
			beds[bed] = p
	MusicBox.set_mood("yard")
	var traffic := _get_node("traffic")
	if traffic and traffic.has_signal("kit_delivered"):
		traffic.connect("kit_delivered", func(_id: int, _kit: String) -> void: _play("chime", null, -18.0))


func _exit_tree() -> void:
	# The next station may be up already: only take down what is ours.
	if SoundMix.place == Callable(self, "room_of"):
		SoundMix.place = Callable()
		SoundMix.air = 1.0
		SoundMix.here = "?"
		MusicBox.set_drive(0.0)


## The room at a point in the world, "" out in the dock.
func room_of(point: Vector3) -> String:
	return YardLayout.room_at(station.to_local(point)) if is_instance_valid(station) and station.is_inside_tree() else ""


func _process(delta: float) -> void:
	_clock += delta
	if station == null or not is_instance_valid(station) or delta <= 0.0:
		return
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = scan_every
		_scan()
		_mood()
	_ambience(delta)
	_you(delta)
	_hands()
	_airing = 1.0
	for lock: String in ["airlock", "design_lock"]:
		_airlock(_get_node(lock))
	SoundMix.air = _airing
	_update_hums(delta)
	_worker_trades()


func _physics_process(_delta: float) -> void:
	var rig := _get_node("mover") as RigidBody3D
	if rig:
		_rig_v = rig.linear_velocity
	for l: Dictionary in _loose.values():
		if is_instance_valid(l.body):
			l.v = (l.body as RigidBody3D).linear_velocity


# --- Ambience ------------------------------------------------------------------------------

func _ambience(delta: float) -> void:
	var rig := _get_node("mover") as Node3D
	var ear := SoundMix.listener()
	var at := ear.global_position if ear else (rig.global_position if rig else global_position)
	room = room_of(at)
	SoundMix.here = "?"
	if ear and rig and room != "design" and not rig.is_ancestor_of(ear) and _in_a_design(ear):
		room = "design"
		SoundMix.here = room
	var inside := room != "" or rig == null or (bool(rig.get("in_gravity")) and ear == null)
	_inside = move_toward(_inside, 1.0 if inside else 0.0, delta * 1.5)
	station_hum.volume_db = lerpf(-60.0, station_hum_db, _inside)
	dock_hum.volume_db = lerpf(dock_hum_db, -60.0, _inside)
	for bed: String in beds:
		_fade(beds[bed], str(BEDS.get(room, "")) == bed, room_db, delta)
	# Out there you hear yourself: slow at rest, quicker as you work the jets.
	var effort := clampf(float(rig.get("throttle")), 0.0, 1.0) if rig and "throttle" in rig else 0.0
	_fade(breath, not inside, breath_db, delta)
	breath.pitch_scale = move_toward(breath.pitch_scale, 1.0 + 0.18 * effort, delta * 0.05)
	_creak_left -= delta
	if _creak_left > 0.0:
		return
	_creak_left = _rng.randf_range(creak_every.x, creak_every.y)
	var roll := _rng.randf()
	if inside:
		var sound := "creak" if roll < 0.4 else ("vent_puff" if roll < 0.7 else "far_work")
		var off := 8.0 if sound != "far_work" else 22.0
		_play(sound, at + Vector3(_rng.randf_range(-off, off), 2.0, _rng.randf_range(-off, off)), creak_db, _rng.randf_range(0.85, 1.15))
	elif roll < 0.7:
		# Through the frame and into your boots.
		_play("far_work" if roll < 0.45 else "creak", at + Vector3(_rng.randf_range(-20, 20), -6, _rng.randf_range(-20, 20)),
				creak_db, _rng.randf_range(0.7, 0.9))


## Walking inside a design at full size: the camera is out where the ship would be, you are not.
func _in_a_design(ear: Node) -> bool:
	var n := ear.get_parent()
	while n and n != station:
		if n.name == &"DesignFurnishing":
			return true
		n = n.get_parent()
	return false


## A loop coming or going at `db`; it stops altogether when it is gone, so it costs nothing.
func _fade(p: AudioStreamPlayer, on: bool, db: float, delta: float) -> void:
	var level := move_toward(float(p.get_meta("level", 0.0)), 1.0 if on else 0.0, delta * 0.6)
	p.set_meta("level", level)
	if level <= 0.0:
		if p.playing:
			p.stop()
		return
	if not p.playing:
		p.play(_rng.randf() * p.stream.get_length())
	p.volume_db = db + linear_to_db(sqrt(level))


## The music's mood and how hard it drives: work near you, and your own.
func _mood() -> void:
	MusicBox.set_mood("design" if room == "design" else "yard")
	var going := 0.0
	for w: Dictionary in _list(_get_node("workers"), "workers"):
		var sparks: Variant = w.get("sparks")
		if sparks is CPUParticles3D and (sparks as CPUParticles3D).emitting:
			going += 0.12
	for h: Dictionary in hums:
		if float(h.speed) > 1.5:
			going += 0.05
	var rig := _get_node("mover") as YardRig
	if rig and rig.tools and not rig.tools.holstered:
		going += 0.45 if rig.tools.trigger else 0.15
	busy = lerpf(busy, clampf(going, 0.0, 1.0), 0.15)
	MusicBox.set_drive(busy)


# --- You -----------------------------------------------------------------------------------

func _you(delta: float) -> void:
	var rig := _get_node("mover") as RigidBody3D
	if rig == null:
		jet.volume_db = -80.0
		return
	var grounded := bool(rig.call("grounded")) if rig.has_method("grounded") else false
	var vel := rig.linear_velocity
	if rig.has_method("ground_velocity"):
		vel -= rig.call("ground_velocity") as Vector3
	# Jets: only off the deck, as loud as you push.
	var push := 0.0
	if not grounded and not bool(rig.get("in_gravity")):
		var thrust: Vector3 = rig.get("thrust_input")
		push = clampf(thrust.length(), 0.0, 1.0)
	if push > 0.3 and not _pushing:
		_play("jet_puff", rig, jet_db + 1.0, _rng.randf_range(0.92, 1.08))
	_pushing = push > (0.05 if _pushing else 0.3)
	var want := lerpf(-50.0, jet_db, push) if push > 0.02 else -80.0
	jet.volume_db = move_toward(jet.volume_db, want, delta * 120.0)
	jet.pitch_scale = 0.9 + 0.2 * push
	# Footsteps and landings.
	if not grounded:
		_fall = maxf(_fall, -vel.y)
		_was_grounded = false
		return
	if not _was_grounded:
		_was_grounded = true
		if _fall > 2.5:
			_play("land", rig, step_db + 2.0, _rng.randf_range(0.9, 1.05))
		_fall = 0.0
		_walked = stride * 0.5
		return
	var flat := Vector2(vel.x, vel.z).length()
	if flat < 0.4:
		_walked = stride * 0.6
		return
	_walked += flat * delta
	var length := lerpf(stride, run_stride, clampf((flat - 3.0) / 2.5, 0.0, 1.0))
	if _walked >= length:
		_walked -= length
		steps += 1
		_step(rig, step_db + clampf((flat - 2.0) * 1.2, 0.0, 4.0), 1.03 if steps % 2 == 0 else 0.97)


## A footfall under `who`, by the deck they are on.
func _step(who: Node3D, db: float, lean := 1.0) -> void:
	var sound := "step." + str(DECKS.get(room_of(who.global_position), "metal"))
	played[sound] = int(played.get(sound, 0)) + 1
	Sounds.play(sound, who, db, _rng.randf_range(0.94, 1.06) * lean, 2.5, 30.0)


## What your hands do: the lamp, letting go of what you carried.
func _hands() -> void:
	var rig := _get_node("mover") as YardRig
	if rig == null:
		return
	if rig.lamp and rig.lamp.visible != _lamp:
		_lamp = rig.lamp.visible
		if _clock > 1.0:
			_play("lamp", rig, hand_db)
	if rig.tools == null:
		return
	if not rig.has_meta("heard"):
		rig.set_meta("heard", true)
		rig.tools.tool_changed.connect(_on_tool_changed)
		rig.tools.fastened.connect(_on_fastened)
		rig.body_entered.connect(_on_rig_knock)
	if rig.tools.grab_body != _held_body:
		if is_instance_valid(_held_body) and rig.tools.grab_body == null:
			Sounds.play("tool.grabber_drop", rig, hand_db + 2.0)
		_held_body = rig.tools.grab_body


func _on_tool_changed(_index: int, holstered: bool) -> void:
	_play("tool_holster" if holstered else "tool_draw", _get_node("mover"), hand_db, _rng.randf_range(0.95, 1.05))


func _on_fastened(c: ConnectionData) -> void:
	var rig := _get_node("mover") as YardRig
	if c and c.kind == ConnectionData.Kind.WELD and rig:
		var tool := rig.tools.active_tool()
		Sounds.play("tool.weld_done", tool.global_position if tool else rig.global_position, -8.0)


# --- Knocks --------------------------------------------------------------------------------

## Keeps an ear on every loose piece: a piece fixed in the berth never knocks.
func _listen_to_loose() -> void:
	for id: int in _loose.keys():
		if not is_instance_valid(_loose[id].body):
			_loose.erase(id)
	for n in get_tree().get_nodes_in_group(YardWorkpiece.GROUP):
		var body := n as RigidBody3D
		if body == null or body.freeze or _loose.has(body.get_instance_id()):
			continue
		body.contact_monitor = true
		body.max_contacts_reported = maxi(body.max_contacts_reported, 1)
		_loose[body.get_instance_id()] = {"body": body, "v": body.linear_velocity, "at": 0.0}
		body.body_entered.connect(_on_knock.bind(body.get_instance_id()))


func _on_knock(other: Node, id: int) -> void:
	if not _loose.has(id) or not is_instance_valid(_loose[id].body):
		return
	var l: Dictionary = _loose[id]
	var body := l.body as RigidBody3D
	var hard := ((l.v as Vector3) - body.linear_velocity).length()
	# Two loose things meeting: the lighter one, which moves most, speaks for both.
	if other is RigidBody3D and _loose.has(other.get_instance_id()) and (other as RigidBody3D).mass < body.mass:
		return
	if hard < knock_from or _clock < float(l.at) + knock_every:
		return
	l.at = _clock
	knock(body.global_position, hard, body.mass)


## The noise of `mass` kg stopped by `hard` m/s at `at`.
func knock(at: Vector3, hard: float, mass: float) -> void:
	var sound := "hit.light" if mass < 60.0 else ("hit.medium" if mass < 900.0 else "hit.heavy")
	var k := clampf(inverse_lerp(knock_from, knock_full, hard), 0.0, 1.0)
	played[sound] = int(played.get(sound, 0)) + 1
	Sounds.play(sound, at, lerpf(knock_db - 22.0, knock_db, sqrt(k)), _rng.randf_range(0.9, 1.08) * lerpf(1.06, 0.94, k), 6.0, 80.0)


var _rig_v := Vector3.ZERO
var _rig_knock := 0.0


## You, floating into something: your suit takes it, so you hear it close.
func _on_rig_knock(_other: Node) -> void:
	var rig := _get_node("mover") as RigidBody3D
	if rig == null or bool(rig.get("in_gravity")):
		return
	var hard := (_rig_v - rig.linear_velocity).length()
	if hard < 0.8 or _clock < _rig_knock:
		return
	_rig_knock = _clock + 0.25
	knock(rig.global_position, hard, 100.0)


# --- Airlocks ------------------------------------------------------------------------------

func _airlock(lock: Node) -> void:
	if lock == null or not ("state" in lock):
		return
	var key := lock.get_instance_id()
	if not _locks.has(key):
		var pump := AudioStreamPlayer3D.new()
		pump.stream = Bank.stream("airlock_pump")
		pump.unit_size = 4.0
		pump.max_distance = 30.0
		pump.volume_db = airlock_db + 2.0
		lock.add_child(pump)
		pump.position = _lock_middle(lock)
		pump.bus = SoundMix.bus_at(pump.global_position)
		_locks[key] = {"state": int(lock.get("state")), "pump": pump}
	var rec: Dictionary = _locks[key]
	var state := int(lock.get("state"))
	if room == ("airlock" if lock == _get_node("airlock") else "design_lock"):
		_airing = air_in(state, bool(lock.get("going_out")), float(lock.get("_t")) / maxf(float(lock.get("pump_time")), 0.01))
	if state == int(rec.state):
		return
	var was := int(rec.state)
	rec.state = state
	var going_out := bool(lock.get("going_out"))
	var pump: AudioStreamPlayer3D = rec.pump
	# Airlock.State: INNER_OPEN, OUTER_OPEN, CLOSING, PUMPING, OPENING.
	match state:
		2:  # closing the door being left
			_play_bank("lock_beep", pump.global_position, airlock_db - 2.0)
			_play_bank("door_motor", _door(lock, not going_out), airlock_db)
		3:  # pumping
			_play_bank("door_seal", _door(lock, not going_out), airlock_db)
			pump.play()
		4:  # opening the other door
			pump.stop()
			_play_bank("door_motor", _door(lock, going_out), airlock_db, 1.06)
		0, 1:
			if was == 4:
				_play_bank("door_seal", _door(lock, state == 1), airlock_db - 6.0, 1.3)


## How much air a lock holds: `state` as Airlock.State, `through` the pumping (0..1).
static func air_in(state: int, going_out: bool, through: float) -> float:
	match state:
		0:
			return 1.0
		1:
			return 0.0
		2:
			return 1.0 if going_out else 0.0
		3:
			return clampf(1.0 - through if going_out else through, 0.0, 1.0)
	return 0.0 if going_out else 1.0


func _door(lock: Node, outer: bool) -> Variant:
	var d: Variant = lock.get("outer_door" if outer else "inner_door")
	if d is Node3D and is_instance_valid(d):
		return (d as Node3D).global_position
	return (lock as Node3D).global_position if lock is Node3D else null


func _lock_middle(lock: Node) -> Vector3:
	var a: Variant = lock.get("inner_door")
	var b: Variant = lock.get("outer_door")
	if a is Node3D and b is Node3D:
		return ((a as Node3D).position + (b as Node3D).position) * 0.5
	return Vector3.ZERO


# --- Bots and ships ------------------------------------------------------------------------

## Finds bots and ships that have no hum yet and gives them one.
func _scan() -> void:
	var traffic := _get_node("traffic")
	if traffic:
		for b: Dictionary in _list(traffic, "bots"):
			_hum_on(b.get("node"), "bot_hover", bot_db, 6.0)
		for h: Dictionary in _list(traffic, "haulers"):
			_hum_on(h.get("node"), "ship_engine", ship_db, 25.0)
			for c: Variant in h.get("crew", []):
				if c is Dictionary:
					_hum_on((c as Dictionary).get("node"), "bot_hover", bot_db - 4.0, 6.0)
		var ship: Variant = traffic.get("_ship")
		if ship is Dictionary:
			_hum_on((ship as Dictionary).get("node"), "ship_engine", ship_db + 2.0, 25.0)
	var workers := _get_node("workers")
	if workers:
		for w: Dictionary in _list(workers, "workers"):
			_hum_on(w.get("node"), "worker_jets", worker_db, 4.0)
		var service: Variant = workers.get("service")
		if service is Node:
			var ts: Variant = (service as Node).get("ship")
			_hum_on(ts, "ship_engine", ship_db, 25.0)
			for e: Dictionary in _list(service as Node, "team"):
				_hum_on(e.get("node"), "worker_jets", worker_db - 6.0, 4.0)
	_listen_to_loose()
	var crew := _get_node("crew")
	if crew:
		for c in crew.get_children():
			if c is YardCrew.Crewmate:
				_hear_mate(c as YardCrew.Crewmate)
	hums = hums.filter(func(h: Dictionary) -> bool: return is_instance_valid(h.node) and is_instance_valid(h.player))


## A friend's feet and jets.
func _hear_mate(c: YardCrew.Crewmate) -> void:
	if c.avatar == null:
		return
	_hum_on(c, "mate_jet", mate_db, 5.0)
	var id := c.avatar.get_instance_id()
	if _mates.has(id):
		return
	_mates[id] = true
	c.avatar.footfall.connect(func(_foot: String, _speed: float, _surface: Node3D) -> void:
		if c.is_visible_in_tree():
			_step(c, step_db + 4.0))


func _hum_on(node: Variant, kind: String, base_db: float, top: float) -> void:
	if not (node is Node3D) or not is_instance_valid(node):
		return
	var n := node as Node3D
	if not n.is_inside_tree() or n.has_node(EMITTER):
		return
	var p := AudioStreamPlayer3D.new()
	p.name = EMITTER
	p.stream = Bank.stream("jet" if kind == "mate_jet" else kind)
	var ship := kind == "ship_engine"
	p.unit_size = 30.0 if ship else 3.0
	p.max_distance = 600.0 if ship else 40.0
	p.volume_db = -80.0
	p.max_db = minf(base_db + 2.0, 3.0)
	n.add_child(p)
	SoundMix.follow(p)
	p.play(_rng.randf() * p.stream.get_length())
	hums.append({"node": n, "player": p, "kind": kind, "last": n.global_position, "speed": 0.0,
			"base_db": base_db, "top": top, "pitch": _rng.randf_range(0.93, 1.07)})


## Each hum follows its body's speed: idling quiet and low, flat out loud and high.
func _update_hums(delta: float) -> void:
	for h: Dictionary in hums:
		var n: Node3D = h.node
		if not is_instance_valid(n) or not is_instance_valid(h.player):
			continue
		var at := n.global_position
		var speed := (at - (h.last as Vector3)).length() / delta
		h.last = at
		if speed > 200.0:
			speed = 0.0   # a teleport, not a flight
		h.speed = lerpf(float(h.speed), speed, minf(1.0, delta * 4.0))
		var k := clampf(float(h.speed) / float(h.top), 0.0, 1.0)
		var p: AudioStreamPlayer3D = h.player
		var idle := -14.0 if h.kind == "ship_engine" else -10.0
		var on := n.is_visible_in_tree()
		if h.kind == "mate_jet":
			# Only as they push off, turn or brake: a friend drifting is silent.
			var mate := n as YardCrew.Crewmate
			var pushing := absf(float(h.speed) - float(h.get("was", h.speed))) / delta > 0.6
			h.was = h.speed
			h.push = move_toward(float(h.get("push", 0.0)), 1.0 if pushing else 0.0, delta * 5.0)
			on = on and mate != null and not mate.avatar.on_deck and float(h.push) > 0.0
			idle = linear_to_db(maxf(float(h.push), 0.001))
			k = 0.0
		p.volume_db = float(h.base_db) + lerpf(idle, 0.0, k) if on else -80.0
		p.pitch_scale = float(h.pitch) * lerpf(0.85, 1.15, k)


# --- The worker androids' trades -----------------------------------------------------------

func _worker_trades() -> void:
	var workers := _get_node("workers")
	if workers == null:
		return
	for w: Dictionary in _list(workers, "workers"):
		var node: Variant = w.get("node")
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		var key := (node as Node).get_instance_id()
		if not _workers.has(key):
			var arc := AudioStreamPlayer3D.new()
			arc.stream = Bank.stream("weld_arc")
			arc.unit_size = 3.0
			arc.max_distance = 40.0
			arc.volume_db = work_db
			(node as Node3D).add_child(arc)
			SoundMix.follow(arc)
			_workers[key] = {"arc": arc, "fired": false, "phase": ""}
		var rec: Dictionary = _workers[key]
		var arc: AudioStreamPlayer3D = rec.arc
		# Welding: the arc runs while the torch throws sparks.
		var sparks: Variant = w.get("sparks")
		var welding := sparks is CPUParticles3D and (sparks as CPUParticles3D).emitting
		if welding and not arc.playing:
			arc.pitch_scale = _rng.randf_range(0.92, 1.08)
			arc.play()
			played["weld_arc"] = int(played.get("weld_arc", 0)) + 1
		elif not welding and arc.playing:
			arc.stop()
		var task: Variant = w.get("task")
		if not (task is Dictionary) or (task as Dictionary).is_empty():
			rec.fired = false
			rec.phase = ""
			continue
		var t := task as Dictionary
		var kind := String(t.get("kind", ""))
		var phase := String(t.get("phase", ""))
		if kind == "rivet":
			var fired := t.has("fired")
			if fired and not bool(rec.fired):
				_play_bank("rivet_punch", node, work_db, _rng.randf_range(0.94, 1.06))
			rec.fired = fired
		elif kind == "bolt":
			# Each bolt the runner seats: phase "run" with a new bolt or a new joint.
			var bolt_key := "%s:%d:%d" % [phase, int(t.get("bolt", 0)), (t.get("joints", []) as Array).size()]
			if phase == "run" and bolt_key != String(rec.get("bolt", "")):
				_play_bank("bolt_run", node, work_db - 2.0, _rng.randf_range(0.94, 1.06))
			rec.bolt = bolt_key
		rec.phase = phase


# --- Helpers -------------------------------------------------------------------------------

func _flat(sound: String, db: float, bus_name := SoundMix.EFFECTS) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = sound.capitalize().replace(" ", "")
	p.stream = Bank.stream(sound)
	p.bus = _bus(bus_name)
	p.volume_db = db
	p.autoplay = true
	add_child(p)
	return p


static func _bus(bus_name: StringName) -> StringName:
	return bus_name if AudioServer.get_bus_index(bus_name) >= 0 else &"Master"


## A bank sound once, at a node or a point (Sounds.play: null when out of earshot).
func _play_bank(sound: String, at: Variant, db: float, pitch: float = 1.0) -> Node:
	if at == null:
		return null
	played[sound] = int(played.get(sound, 0)) + 1
	return Sounds.play(Bank.file(sound), at, db, pitch, 5.0, 60.0)


## A bank sound, or else one of Sfx's.
func _play(sound: String, at: Variant, db: float, pitch: float = 1.0) -> Node:
	if Bank.SOUNDS.has(sound):
		return _play_bank(sound, at, db, pitch)
	played[sound] = int(played.get(sound, 0)) + 1
	return Sfx.play(sound, at, db, pitch)


func _get_node(prop: String) -> Node:
	var v: Variant = station.get(prop) if station else null
	return v as Node if v is Node and is_instance_valid(v) else null


func _list(of: Node, prop: String) -> Array:
	var v: Variant = of.get(prop)
	return v if v is Array else []
