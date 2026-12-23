class_name YardSoundBank
extends RefCounted
## The orbital yard's own sounds by the names YardSounds uses, each a made file in Sounds (Dec
## 2026; before that they were synthesised as the game ran). None are recorded: Void Salvage's
## recordings are on Dan's licence and never come to BSX. Tools keep their own list
## (YardToolSounds), and the UI and footsteps theirs (Sfx).

## What each sound is for (tests and the sound list read it).
const SOUNDS := {
	"station_hum": "life support inside the station (loops)",
	"dock_hum": "the dock heard through your suit (loops)",
	"jet": "your jet-rig's thrusters (loops)",
	"bot_hover": "a stores or mover bot's lift fans (loops)",
	"worker_jets": "a worker android's manoeuvring jets (loops)",
	"ship_engine": "a delivery or service ship's engines (loops)",
	"airlock_pump": "the airlock pumping (loops)",
	"weld_arc": "a worker's welding arc (loops)",
	"door_motor": "a heavy door sliding",
	"door_seal": "a door sealing shut",
	"lock_beep": "the airlock starting a cycle",
	"creak": "the station's frame groaning",
	"vent_puff": "a vent breathing out",
	"far_work": "work somewhere else on the station, through the frame",
	"jet_puff": "your jets kicking in",
	"lamp": "your helmet lamp's switch",
	"tool_draw": "a tool drawn",
	"tool_holster": "a tool put away",
	"rivet_punch": "a worker's rivet gun firing",
	"bolt_run": "a worker's nut runner spinning a bolt home",
	"warp_jump": "a delivery ship spooling up and jumping out to warp",
}
const LOOPS := ["station_hum", "dock_hum", "jet", "bot_hover", "worker_jets", "ship_engine", "airlock_pump", "weld_arc"]
## A name here -> its name in Sounds, where it is not "yard.<name>".
const FILES := {"station_hum": "room.station", "dock_hum": "room.dock", "rivet_punch": "bot.rivet", "bolt_run": "bot.bolt_run"}


static func names() -> PackedStringArray:
	return PackedStringArray(SOUNDS.keys())


static func file(sound: String) -> String:
	return str(FILES.get(sound, "yard." + sound))


## One of the sound's takes, or null if there is no such sound.
static func stream(sound: String) -> AudioStream:
	return Sounds.stream(file(sound)) if SOUNDS.has(sound) else null
