class_name SoundMix
extends Node
## The game's sound desk, a child of the UI bus: the audio buses, what the place you are in does to
## them, and the volume settings.
##
##   Master    everything, with a limiter so a crash next to your head never distorts
##   Effects   Settings > Sound > Effects
##     Inside    sounds in the station: the room's echo, heard clear from in there
##     Outside   sounds in the dock: through your suit out there, through the glass from inside
##     Screens   flat interface sounds, untouched by any room
##   Ambience  Settings > Sound > Ambience: the rooms' own air
##   Music     Settings > Sound > Music; dips a little under loud effects
##
## Which side a point is on, and which room you stand in, come from whoever owns the place: the
## yard sets `place` to a function from a point to a room id ("" outside). With none set (the
## menus, the old shipyard, tests) sounds stay on Effects, as they always were.

const EFFECTS := &"Effects"
const INSIDE := &"Inside"
const OUTSIDE := &"Outside"
const SCREENS := &"Screens"
const AMBIENCE := &"Ambience"
const MUSIC := &"Music"
const FLAG := "ui.sound_rooms"

## A filter this high (Hz) lets everything by.
const OPEN_HZ := 20000.0
## How each room answers: {size, damp (0..1), wet (0..1)}. "" is the dock: next to no echo, only
## your helmet's.
const ROOMS := {
	"": {"size": 0.12, "damp": 0.7, "wet": 0.05},
	"design": {"size": 0.72, "damp": 0.35, "wet": 0.2},
	"corridor": {"size": 0.5, "damp": 0.4, "wet": 0.2},
	"contracts": {"size": 0.3, "damp": 0.7, "wet": 0.1},
	"crew": {"size": 0.32, "damp": 0.75, "wet": 0.1},
	"quarters": {"size": 0.2, "damp": 0.9, "wet": 0.07},
	"racking": {"size": 0.93, "damp": 0.35, "wet": 0.3},
	"refurb": {"size": 0.78, "damp": 0.4, "wet": 0.24},
	"airlock": {"size": 0.34, "damp": 0.2, "wet": 0.24},
	"design_lock": {"size": 0.3, "damp": 0.2, "wet": 0.24},
}
const ANY_ROOM := {"size": 0.4, "damp": 0.5, "wet": 0.12}
## The dock through your suit, the dock through the station's walls and glass, and the station
## from out in the dock: [low-pass (Hz), level (dB)].
const SUIT := [4200.0, 0.0]
const THROUGH_GLASS := [650.0, -9.0]
const FROM_THE_DOCK := [380.0, -16.0]
## Settings: section "audio".
const DEFAULTS := {"master": 1.0, "effects": 1.0, "ambience": 0.8, "music": 0.6}
## Sound files loaded a frame while they are being loaded ahead.
const LOAD_A_FRAME := 3
## Moving players checked for their side of the glass a frame (`follow`).
const FOLLOW_A_FRAME := 12

## A point (Vector3) -> room id, "" for outside. Set by the place you are in, cleared when it goes.
static var place := Callable()
## The room you are in, where the camera does not tell (walking inside a design at full size, you
## are still in the design room); "?" to go by the camera.
static var here := "?"
## The air round you, 1 full to 0 none: an airlock pumping takes the top off everything with it.
static var air := 1.0

static var _followed: Array[AudioStreamPlayer3D] = []
static var _follow_at := 0

## The room you are in ("" outside).
var room := ""
var _now := {"in_hz": OPEN_HZ, "in_db": 0.0, "out_hz": OPEN_HZ, "out_db": 0.0, "size": 0.4, "damp": 0.5, "wet": 0.0}
var _to_load: Array = []


func _ready() -> void:
	name = "SoundMix"
	process_mode = Node.PROCESS_MODE_ALWAYS
	build()
	_to_load = Sounds.all_takes()


# --- The buses -------------------------------------------------------------------------------

## Makes the buses (once; they outlive the modules being loaded again).
static func build() -> void:
	if AudioServer.get_bus_index(INSIDE) >= 0:
		return
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limit)
	_bus(EFFECTS, &"Master")
	for side: StringName in [INSIDE, OUTSIDE]:
		var i := _bus(side, EFFECTS)
		var low := AudioEffectLowPassFilter.new()
		low.cutoff_hz = OPEN_HZ
		low.resonance = 0.4
		low.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(i, low)
		var echo := AudioEffectReverb.new()
		echo.dry = 1.0
		echo.wet = 0.0
		echo.hipass = 0.15
		echo.predelay_msec = 18.0
		echo.predelay_feedback = 0.1
		AudioServer.add_bus_effect(i, echo)
	_bus(SCREENS, EFFECTS)
	_bus(AMBIENCE, &"Master")
	var m := _bus(MUSIC, &"Master")
	var duck := AudioEffectCompressor.new()
	duck.sidechain = EFFECTS
	duck.threshold = -20.0
	duck.ratio = 2.5
	duck.attack_us = 8000.0
	duck.release_ms = 900.0
	AudioServer.add_bus_effect(m, duck)


static func _bus(bus_name: StringName, to: StringName) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, to)
	return i


## The volume settings onto their buses.
static func apply_settings() -> void:
	build()
	for pair: Array in [["master", &"Master"], ["effects", EFFECTS], ["ambience", AMBIENCE], ["music", MUSIC]]:
		var v: Variant = Settings.get_value("audio", pair[0])
		var level := float(v if v != null else DEFAULTS[pair[0]])
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(pair[1]), linear_to_db(maxf(level, 0.0001)))
		AudioServer.set_bus_mute(AudioServer.get_bus_index(pair[1]), level <= 0.0)


static func _known(bus_name: StringName) -> StringName:
	return bus_name if AudioServer.get_bus_index(bus_name) >= 0 else &"Master"


static func rooms_on() -> bool:
	return place.is_valid() and Flags.is_on(FLAG)


## The bus for a sound at `point` (world).
static func bus_at(point: Vector3) -> StringName:
	if not rooms_on():
		return _known(EFFECTS)
	return _known(OUTSIDE if str(place.call(point)) == "" else INSIDE)


## Keeps a player on the bus for where it is as it moves about (a bot, a tool in the hand); until
## it is freed. Its own `bus` need not be set.
static func follow(p: AudioStreamPlayer3D) -> void:
	p.bus = bus_at(p.global_position) if p.is_inside_tree() else _known(EFFECTS)
	if p not in _followed:
		_followed.append(p)


static func _follow_some() -> void:
	for n in mini(FOLLOW_A_FRAME, _followed.size()):
		_follow_at = (_follow_at + 1) % _followed.size()
		var p: Variant = _followed[_follow_at]
		if not is_instance_valid(p):
			_followed.remove_at(_follow_at)
			_follow_at -= 1
			if _followed.is_empty():
				_follow_at = 0
				return
			continue
		var player := p as AudioStreamPlayer3D
		if player.is_inside_tree():
			var to := bus_at(player.global_position)
			if player.bus != to:
				player.bus = to


static func screen_bus() -> StringName:
	return _known(SCREENS)


## Whether a sound at `point` reaching `reach` m could be heard from where you are.
static func in_reach(point: Vector3, reach: float) -> bool:
	var ear := listener()
	return ear == null or reach <= 0.0 or ear.global_position.distance_squared_to(point) <= reach * reach


## The camera you hear from.
static func listener() -> Camera3D:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_camera_3d() if tree else null


# --- Where you are -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	for i in LOAD_A_FRAME:
		if _to_load.is_empty():
			break
		var next: Array = _to_load.pop_back()
		Sounds.take(next[0], next[1])
	_follow_some()
	var want := target()
	var k := 1.0 - exp(-delta * 5.0)
	var moved := false
	for key: String in want:
		var was: float = _now[key]
		var to: float = want[key]
		if absf(was - to) < 0.0005 * maxf(1.0, absf(to)):
			continue
		moved = true
		# Pitch goes by octaves, so a filter opening sweeps evenly.
		_now[key] = exp(lerpf(log(was), log(to), k)) if key.ends_with("hz") else lerpf(was, to, k)
	if moved:
		_apply()


## Where the desk should sit for where you are now.
func target() -> Dictionary:
	if not rooms_on() or listener() == null:
		room = ""
		return {"in_hz": OPEN_HZ, "in_db": 0.0, "out_hz": OPEN_HZ, "out_db": 0.0, "size": 0.4, "damp": 0.5, "wet": 0.0}
	room = str(place.call(listener().global_position)) if here == "?" else here
	var r: Dictionary = ROOMS.get(room, ANY_ROOM)
	var out := {"size": r.size, "damp": r.damp, "wet": r.wet}
	var thin := clampf(air, 0.0, 1.0)
	if room == "":
		out.merge({"in_hz": FROM_THE_DOCK[0], "in_db": FROM_THE_DOCK[1], "out_hz": SUIT[0], "out_db": SUIT[1]})
	else:
		out.merge({"in_hz": exp(lerpf(log(float(SUIT[0]) * 0.5), log(OPEN_HZ), thin)), "in_db": lerpf(-6.0, 0.0, thin),
				"out_hz": exp(lerpf(log(float(SUIT[0])), log(float(THROUGH_GLASS[0])), thin)),
				"out_db": lerpf(SUIT[1], THROUGH_GLASS[1], thin)})
	return out


func _apply() -> void:
	for pair: Array in [[INSIDE, "in"], [OUTSIDE, "out"]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i < 0:
			continue
		AudioServer.set_bus_volume_db(i, _now[pair[1] + "_db"])
		(AudioServer.get_bus_effect(i, 0) as AudioEffectLowPassFilter).cutoff_hz = _now[pair[1] + "_hz"]
		var echo := AudioServer.get_bus_effect(i, 1) as AudioEffectReverb
		echo.room_size = _now.size
		echo.damping = _now.damp
		echo.wet = _now.wet
		AudioServer.set_bus_effect_enabled(i, 1, float(_now.wet) > 0.004)


## How the desk sits now (tests).
func now() -> Dictionary:
	return _now.duplicate()


## Straight to where it should be, no glide (a cut, tests).
func jump() -> void:
	_now = target()
	_apply()
