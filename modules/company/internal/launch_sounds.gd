extends RefCounted
## Launch day's sounds, made files in Sounds (never recordings): the yard's horn, a bottle breaking
## on the bow ("smash") and her engines lighting ("ignite").


static func stream(sound: String) -> AudioStream:
	return Sounds.stream("launch." + sound)
