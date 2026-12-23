class_name Sfx
extends RefCounted
## The game's everyday sounds by short name, played from the made files in Sounds (none are
## recorded). Any module plays them:
##   Sfx.play("clunk", crate)               # 3D, follows a Node3D
##   Sfx.play("ratchet", Vector3(4, 1, 2))  # 3D, at a point in the current scene
##   Sfx.play("click")                      # flat, for screens
##   Sfx.press(button)                      # "tick" on the wrist screen, else "click"
##   var hum := Sfx.loop("beam", beam_node) # a looping 3D player; free it to stop
## Sounds has every sound there is, by its full name.
## Footsteps come from a Footsteps node on the walker. BsxTheme's buttons click on their own.

## name -> what it is for (the Key binds screen and tests list them).
const SOUNDS := {
	"step_concrete": "a footstep on concrete or rock",
	"step_metal": "a footstep on a steel deck or ramp",
	"step_grating": "a footstep on open grating",
	"land": "landing after a jump or a drop",
	"click": "a button press",
	"hover": "the pointer over a button",
	"tick": "anything pressed or typed on the wrist screen",
	"holo_open": "the wrist screen opening",
	"holo_close": "the wrist screen closing",
	"holo_switch": "the wrist screen changing channel",
	"clunk": "a part or crate set down on metal",
	"thud": "something heavy dropped on the ground",
	"ratchet": "a bolt run in or out",
	"rivet": "a rivet set",
	"spark": "a weld or cut crackling",
	"beam": "the tractor beam's hum (loops)",
	"servo": "a lift or trolley motor (loops)",
	"hover_drive": "a hover trolley or truck (loops)",
	"chime": "a delivery in or a job done",
	"error": "something refused",
	"whoosh": "a door or a truck going past",
}
## Short name -> the sound's name in Sounds.
const FILES := {
	"step_concrete": "step.concrete", "step_metal": "step.metal", "step_grating": "step.grating", "land": "step.land",
	"click": "ui.click", "hover": "ui.hover", "tick": "ui.tick", "holo_open": "ui.holo_open", "holo_close": "ui.holo_close",
	"holo_switch": "ui.holo_switch", "clunk": "sfx.clunk", "thud": "sfx.thud", "ratchet": "sfx.ratchet", "rivet": "sfx.rivet",
	"spark": "sfx.spark", "beam": "sfx.beam", "servo": "sfx.servo", "hover_drive": "sfx.hover_drive", "chime": "ui.chime",
	"error": "ui.error", "whoosh": "sfx.whoosh",
}
## The interface's sounds sit under the rest (dB): you hear them hundreds of times.
const TRIM := {"click": -4.0, "hover": -14.0, "tick": -4.0, "holo_open": -4.0, "holo_close": -4.0, "holo_switch": -7.0,
	"chime": -5.0, "error": -5.0}
const LOOPS := ["beam", "servo", "hover_drive"]


static func names() -> PackedStringArray:
	return PackedStringArray(SOUNDS.keys())


## One of the sound's takes.
static func stream(sound: String) -> AudioStream:
	assert(SOUNDS.has(sound), "Sfx: no sound '%s'" % sound)
	return Sounds.stream(str(FILES.get(sound, "")))


## The audio bus game sounds go to (Settings > Sound > Effects), made by the UI bus; Master
## until it exists. Other modules' players can use it too: player.bus = Sfx.bus(). A player that
## stays in one place is better on SoundMix.bus_at(where it is), which gives it its room.
const BUS := SoundMix.EFFECTS


static func bus() -> StringName:
	return BUS if AudioServer.get_bus_index(BUS) >= 0 else &"Master"


## Plays a sound once. `at`: a Node3D to follow, a Vector3 in the current scene, or null
## for a flat (2D) sound. Returns the player (it frees itself when done), or null when it is out
## of earshot.
static func play(sound: String, at: Variant = null, volume_db: float = 0.0, pitch: float = 1.0) -> Node:
	if not FILES.has(sound):
		return null
	var p := Sounds.play(FILES[sound], at, volume_db + float(TRIM.get(sound, 0.0)), pitch)
	if p:
		p.set_meta("sound", sound)
	return p


## The sound of pressing `control`: a holo tick on the wrist screen (anything under a node
## with meta "holo"), else a click.
static func press(control: Node, volume_db: float = -10.0) -> Node:
	var n := control
	while n != null:
		if n.has_meta("holo"):
			return play("tick", null, volume_db - 4.0, randf_range(0.97, 1.04))
		n = n.get_parent()
	return play("click", null, volume_db)


## A looping sound on `parent`, playing. Stop it by freeing the returned player.
static func loop(sound: String, parent: Node3D, volume_db: float = -6.0) -> AudioStreamPlayer3D:
	return Sounds.loop(str(FILES.get(sound, "")), parent, volume_db)
