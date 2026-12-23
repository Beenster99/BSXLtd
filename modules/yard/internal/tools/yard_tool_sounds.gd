class_name YardToolSounds
extends RefCounted
## The tools' sounds, keyed by Void Salvage's event names (YardToolVoice and YardSocketSound ask
## for them so). Each is a made file in Sounds: tools/sound/make_sounds.py builds them all, so
## Void Salvage's recordings never come here.
##
##   tool.grinder_free   the disc spinning free (loop)
##   tool.grinder_bite   the disc loaded into metal, gritty (loop; YardToolVoice drops its pitch)
##   tool.grinder_skate  the disc skittering on a metal too hard for it (loop)
##   tool.cutter         the gas torch roaring (loop)      tool.cutter_light  its pop as it lights
##   tool.plasma         the arc's hiss and buzz (loop)    tool.plasma_through  the cut running out
##   tool.grabber        the claw's tractor hum (loop)     tool.grabber_grip  its clamp taking hold
##   tool.battery        the jump-starter's whine (loop)
##   tool.zap            a live joint's crack at the bite  tool.stretch  the boom's clack letting go
##   tool.throw          the thunk through your suit as you throw
##   tool.socket_groan   a seized bolt's creak under the impact gun (loop)
##   tool.spray          the spray can's hiss (loop)
##   socket.run, socket.rattle, socket.stop   the impact gun's motor, its hammer (loops), its wind-down
##   tool.riveter        the rivet gun's air hammer (loop)   tool.riveter_charge  its pressure building (loop)
##   tool.riveter_punch  the blow that drives a rivet home   tool.welder  the MIG arc's crackle (loop)
##
## Loops sit at -20 dB RMS and one-shots peak at -3 dB, so a voice's level in dB means the same
## whichever sound it is on.

## Every event a made sound stands in for.
const EVENTS: Array[String] = ["tool.grinder_free", "tool.grinder_bite", "tool.grinder_skate", "tool.cutter",
		"tool.cutter_light", "tool.plasma", "tool.plasma_through", "tool.grabber", "tool.grabber_grip",
		"tool.battery", "tool.zap", "tool.stretch", "tool.throw", "tool.socket_groan", "tool.spray",
		"socket.run", "socket.rattle", "socket.stop", "tool.riveter", "tool.welder", "tool.riveter_charge", "tool.riveter_punch"]


## Is there a sound for `event`?
static func makes(event: String) -> bool:
	return EVENTS.has(event)


## One of the takes for `event`, or null when there is none.
static func stream(event: String) -> AudioStream:
	if not EVENTS.has(event):
		return null
	return Sounds.stream(event.replace("socket.", "tool.socket_") if event.begins_with("socket.") else event)
