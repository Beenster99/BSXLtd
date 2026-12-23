# Sound

Every sound and piece of music in BSX Ltd is made in code here and checked in as Ogg files.
Nothing is recorded, sampled or downloaded, and Void Salvage's recordings never come to BSX.

- `make_sounds.py` makes the effects (`modules/ui/assets/sounds/`) and the list the game reads
  (`modules/ui/api/sound_list.gd`). `python3 tools/sound/make_sounds.py step tool` makes only
  the names starting with those words.
- `make_music.py` makes the music (`modules/ui/assets/music/`).
- `synth.py` is what both are built from. Needs numpy, scipy and ffmpeg.

In the game (`modules/ui/api/`):

- `Sounds.play("hit.medium", at)` plays any of them; `Sounds.loop(...)` a hum. One-shots peak at
  -3 dB and loops sit at -20 dB RMS, so a volume means the same whichever sound it is on.
- `SoundMix` is the desk: buses, the room you are in, the muffle of your suit and the glass.
  Call `SoundMix.follow(player)` for a player of your own that moves about.
- `MusicBox.set_mood("yard")`, `set_drive(0..1)`, `cue("launch")`.
- `modules/sound` plays the sounds of things that happen (a stage done, a friend joining): add a
  line to `SoundBus.MOMENTS`.

A new sound: write its function in `make_sounds.py`, run it for that name, open the project once
so Godot imports it, and commit the `.ogg` with its `.import`. Flags: `sound`, `ui.sound_rooms`,
`ui.music`, `yard.sounds`.
