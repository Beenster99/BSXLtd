extends RefCounted
## The build bots' own sounds, each a made file in Sounds (never recordings):
##   hover_<family>  a bot's lift fans and jets, pitched by its size (loops)
##   weld            a welding arc's crackle and buzz (loops)
##   bolt            a nut runner spinning (loops)
##   scan            an inspector's scanning warble (loops)
##   rivet           a rivet set home (one shot)
##   charge          docking on the charger: a clunk and a rising tone (one shot)
##   chirp, done     a bot speaking up, and pleased with itself (one shots)


static func stream(sound: String) -> AudioStream:
	if sound.begins_with("hover_") and not Sounds.has("bot." + sound):
		sound = "hover_general"
	return Sounds.stream("bot." + sound)
