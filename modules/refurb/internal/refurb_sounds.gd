extends RefCounted
## The refurb shop's sounds, made files in Sounds (never recordings): a loop per tool (scanner,
## nut_runner, blaster, welder, probe, cutter), the crane's motor, the cart's reversing beep, the
## pass chime, the fail buzz, the scrap clang and the thunk of a part set down.


static func stream(id: String) -> AudioStream:
	return Sounds.stream("refurb." + id)
