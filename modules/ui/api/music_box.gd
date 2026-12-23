class_name MusicBox
extends Node
## The game's music, a child of the UI bus. Whoever knows what is going on says so; the box picks
## the pieces, fades between them and leaves quiet in between:
##   MusicBox.set_mood("yard")     # what you are doing: a MOODS key, or "" for none
##   MusicBox.set_drive(0.8)       # how busy it is, 0..1: brings in a yard piece's second stem
##   MusicBox.cue("launch")        # plays one piece through once, over everything else
## All of it is written and played in code by tools/sound/make_music.py (our own).

const FLAG := "ui.music"
const FOLDER := "res://modules/ui/assets/music/"
## Each mood's pieces; `wait` (s) before the first, `rest` (s) of quiet between two, `rounds` how
## often a piece goes round before it ends, `forever` one that never does, `db` its level.
const MOODS := {
	"menu": {"pieces": ["menu"], "wait": 0.6, "rest": Vector2(0, 0), "rounds": 1, "forever": true, "db": -1.0},
	"yard": {"pieces": ["yard_shift", "yard_beam", "yard_night"], "wait": 14.0, "rest": Vector2(50, 110), "rounds": 2, "forever": false, "db": -8.0},
	"design": {"pieces": ["design_board", "design_blueprint"], "wait": 7.0, "rest": Vector2(40, 90), "rounds": 2, "forever": false, "db": -8.0},
}
## Pieces in two stems: the base, and the drive over it.
const TWO_STEMS := ["yard_shift", "yard_beam", "yard_night"]
const CUE_DB := 0.0
const FADE_IN := 2.5
const FADE_OUT := 4.0
## A mood must hold this long before the music follows it (walking through a room is not a change).
const SETTLE := 5.0

static var _one: MusicBox

var mood := ""
## The piece playing now, "" in the quiet between.
var piece := ""
var drive := 0.0
var cueing := ""
var _asked := ""
var _asked_for := 0.0
var _drive_want := 0.0
var _quiet := 0.0
var _left := 0.0
var _last_piece := ""
var _player: AudioStreamPlayer
var _cue: AudioStreamPlayer
var _loading := ""


static func set_mood(to: String) -> void:
	if is_instance_valid(_one) and _one._asked != to:
		_one._asked = to
		_one._asked_for = 0.0


static func set_drive(to: float) -> void:
	if is_instance_valid(_one):
		_one._drive_want = clampf(to, 0.0, 1.0)


static func cue(which: String) -> void:
	if is_instance_valid(_one):
		_one._play_cue(which)


static func box() -> MusicBox:
	return _one if is_instance_valid(_one) else null


func _init() -> void:
	name = "MusicBox"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _enter_tree() -> void:
	_one = self


func _exit_tree() -> void:
	if _one == self:
		_one = null


func _process(delta: float) -> void:
	if _asked != mood:
		_asked_for += delta
		# The first music, and going to and from the menu, need no settling.
		if mood in ["", "menu"] or _asked in ["", "menu"] or _asked_for >= SETTLE:
			_change()
	drive = move_toward(drive, _drive_want, delta * (0.25 if _drive_want > drive else 0.08))
	if not cueing.is_empty() or mood == "":
		return
	if piece == "":
		_quiet -= delta
		if _quiet <= 0.0:
			_next()
		return
	if _player and _player.stream is AudioStreamSynchronized:
		(_player.stream as AudioStreamSynchronized).set_sync_stream_volume(1, linear_to_db(maxf(drive, 0.0001)))
	if not bool(MOODS[mood].forever) and not piece.is_empty() and _player:
		_left -= delta
		if _left <= 0.0:
			_end(FADE_OUT)
			var rest: Vector2 = MOODS[mood].rest
			_quiet = randf_range(rest.x, rest.y)


func _change() -> void:
	mood = _asked if MOODS.has(_asked) else ""
	_asked = mood
	_loading = ""
	_end(FADE_OUT * 0.6)
	_quiet = float(MOODS[mood].wait) if mood != "" else 0.0


## The mood's next piece (not the last one again), loaded on another thread first.
func _next() -> void:
	if _loading == "":
		var from: Array = (MOODS[mood].pieces as Array).filter(func(p: String) -> bool: return p != _last_piece)
		_loading = str((from if not from.is_empty() else MOODS[mood].pieces as Array).pick_random())
		for f in files(_loading):
			ResourceLoader.load_threaded_request(f)
	for f in files(_loading):
		if ResourceLoader.load_threaded_get_status(f) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	piece = _loading
	_loading = ""
	_last_piece = piece
	var s := stream(piece)
	if s == null:
		_quiet = 60.0
		piece = ""
		return
	_player = _start(s, float(MOODS[mood].db), FADE_IN)
	_left = length(piece) * int(MOODS[mood].rounds) - FADE_OUT


func _start(s: AudioStream, db: float, fade: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = SoundMix.MUSIC if AudioServer.get_bus_index(SoundMix.MUSIC) >= 0 else &"Master"
	p.volume_db = -50.0
	add_child(p)
	p.play()
	create_tween().tween_property(p, "volume_db", db, fade).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	return p


func _end(fade: float) -> void:
	piece = ""
	if _player == null:
		return
	var p := _player
	_player = null
	var t := create_tween()
	t.tween_property(p, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_callback(p.queue_free)


func _play_cue(which: String) -> void:
	var s := stream(which)
	if s == null:
		return
	if is_instance_valid(_cue):
		_cue.queue_free()
	_end(1.2)
	cueing = which
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = false
	_cue = _start(s, CUE_DB, 0.05)
	_cue.finished.connect(_cue_done.bind(_cue))


func _cue_done(p: AudioStreamPlayer) -> void:
	p.queue_free()
	if p != _cue:
		return
	_cue = null
	cueing = ""
	_quiet = 25.0


static func files(which: String) -> PackedStringArray:
	if which in TWO_STEMS:
		return PackedStringArray([FOLDER + which + "_base.ogg", FOLDER + which + "_drive.ogg"])
	return PackedStringArray([FOLDER + which + ".ogg"])


## A piece as one stream, going round; the two stems of a yard piece locked together.
static func stream(which: String) -> AudioStream:
	var parts: Array[AudioStreamOggVorbis] = []
	for f in files(which):
		if not ResourceLoader.exists(f):
			return null
		var s := load(f) as AudioStreamOggVorbis
		s.loop = true
		parts.append(s)
	if parts.size() == 1:
		return parts[0]
	var both := AudioStreamSynchronized.new()
	both.stream_count = parts.size()
	for i in parts.size():
		both.set_sync_stream(i, parts[i])
	both.set_sync_stream_volume(1, -80.0)
	return both


## How long a piece is (s).
static func length(which: String) -> float:
	var f := files(which)[0]
	return (load(f) as AudioStream).get_length() if ResourceLoader.exists(f) else 0.0
