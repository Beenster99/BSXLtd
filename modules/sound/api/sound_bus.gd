class_name SoundBus
extends Node
## Sound module bus (Modules.bus("sound")): the sounds of things that happen, wherever you are. It
## listens to the other modules' signals and plays a sound for each, so none of them needs to know:
##
##   building   a job done, a stage done, a stage signed off, a ship handed over
##   business   a contract signed, money in, a delivery in, something refused
##   crew       a friend joining or leaving, a line of chat, a ping, a level gained
##   design     rooms, parts, doors, frames and lines going into the design, moving, coming out;
##              the ship's moving parts driven over (OPERATE)
##
## It names no other module's classes: MOMENTS says which signal of which bus plays what, and a
## bus or signal that is not there is passed over. What has a place in the yard is played there by
## its own module (YardSounds, the bots, the refurb shop). Flag: "sound".

const FLAG := "sound"
## [module, signal, sound, level (dB), the fewest seconds between two]
const MOMENTS := [
	["build", "job_done", "moment.job_done", -12.0, 6.0],
	["build", "stage_done", "moment.stage_done", -8.0, 5.0],
	["contracts", "contract_accepted", "moment.signed", -8.0, 2.0],
	["contracts", "contract_accepted_staged", "moment.signed", -8.0, 2.0],
	["contracts", "stage_signed_off", "ui.stamp", -8.0, 2.0],
	["contracts", "contract_handed_over", "moment.handed_over", -6.0, 5.0],
	["orders", "arrived", "moment.arrived", -10.0, 4.0],
	["business", "company_refused", "ui.error", -10.0, 1.0],
	["business", "order_refused", "ui.error", -10.0, 1.0],
	["multiplayer", "peer_joined", "ui.joined", -10.0, 1.0],
	["multiplayer", "peer_left", "ui.left", -10.0, 1.0],
	["multiplayer", "chat_received", "ui.notice", -14.0, 0.4],
	["multiplayer", "ping_received", "ui.ping", -10.0, 0.3],
	["progression", "level_up", "ui.level_up", -8.0, 4.0],
	["progression", "cert_awarded", "ui.level_up", -8.0, 4.0],
]
## Money in worth hearing (CR), and the seconds between two.
const CASH_FROM := 100
const CASH_EVERY := 5.0
## Seconds after a game loads or a scene opens with no moments: a save being read back fires them all.
const HUSH := 3.0
## What an edit of the design sounds like, by how its op begins; the first that fits.
const EDITS := [
	["add_stroke", "design.draw"], ["add_line", "design.draw"], ["set_hull", "design.big_change"],
	["shift_decks", "design.big_change"], ["batch", "design.big_change"], ["add_", "design.place"],
	["remove_", "design.remove"], ["move_", "design.move"], ["set_", "design.move"],
]
const EDIT_DB := -16.0
## Dragging sends an edit a frame: no more than one sound in this many seconds.
const EDIT_EVERY := 0.12

var played: Dictionary = {}   # sound -> times (tests)
var _hush := HUSH
var _next: Dictionary = {}    # sound -> the clock it may play again at
var _clock := 0.0
var _hydraulics: AudioStreamPlayer
var _motion: Node


func register_module() -> void:
	Modules.modules_ready.connect(_connect_all, CONNECT_ONE_SHOT)
	Saves.game_started.connect(_on_game_started)
	Router.scene_changed.connect(_on_scene_changed)


func unregister_module() -> void:
	if Modules.modules_ready.is_connected(_connect_all):
		Modules.modules_ready.disconnect(_connect_all)
	Saves.game_started.disconnect(_on_game_started)
	Router.scene_changed.disconnect(_on_scene_changed)


func _process(delta: float) -> void:
	_clock += delta
	_hush = maxf(0.0, _hush - delta)


func _connect_all() -> void:
	for m: Array in MOMENTS:
		_listen(Modules.bus(m[0]), m[1], moment.bind(m[2], m[3], m[4]))
	_listen(Modules.bus("business"), "cash_changed", _on_cash, false)
	_motion = Modules.bus("motion")
	_listen(_motion, "operate_changed", _on_operate)
	var design := Modules.bus("design")
	var library: Object = design.get("library") if design else null
	_listen(library, "edited", on_edit, false)


## Connects a signal to `to`, its own arguments dropped (they come before the bound ones) unless
## `plain` is false.
func _listen(from: Object, signal_name: String, to: Callable, plain := true) -> void:
	if from == null or not from.has_signal(signal_name):
		return
	var arguments := 0
	for s in from.get_signal_list():
		if s.name == signal_name:
			arguments = (s.args as Array).size()
	from.connect(signal_name, to.unbind(arguments) if plain and arguments > 0 else to)


func _on_game_started(_slot: String, _is_new: bool) -> void:
	_hush = HUSH


func _on_scene_changed(_id: String) -> void:
	_hush = HUSH


## Plays a moment's sound, unless the game is just opening or it has only just played.
func moment(sound: String, volume_db := -10.0, every := 1.0) -> bool:
	if _hush > 0.0 or _clock < float(_next.get(sound, 0.0)):
		return false
	_next[sound] = _clock + every
	played[sound] = int(played.get(sound, 0)) + 1
	Sounds.play(sound, null, volume_db)
	return true


func _on_cash(_balance: int, delta: int, _category: String) -> void:
	if delta >= CASH_FROM:
		moment("ui.cash", -14.0, CASH_EVERY)


# --- The design --------------------------------------------------------------------------------

## The sound for a design op ("" for none).
static func edit_sound(op: Dictionary) -> String:
	var kind := str(op.get("op", ""))
	if kind == "batch":
		# A batch of one thing sounds like that thing.
		var ops: Array = op.get("ops", [])
		if ops.size() > 0 and ops.size() <= 3 and ops[0] is Dictionary and str(ops[0].get("op", "")) != "batch":
			return edit_sound(ops[0])
	if kind in ["", "set_meta"]:
		return ""
	for e: Array in EDITS:
		if kind.begins_with(e[0]):
			return e[1]
	return ""


func on_edit(op: Dictionary) -> void:
	var sound := edit_sound(op)
	if sound == "" or _clock < float(_next.get("edit", 0.0)):
		return
	if moment(sound, EDIT_DB, EDIT_EVERY):
		_next["edit"] = _clock + EDIT_EVERY


## OPERATE: the hydraulics run while the ship's parts are driven over, and settle when they stop.
func _on_operate() -> void:
	var on := _motion != null and bool(_motion.get("operating"))
	if on == (_hydraulics != null):
		return
	if on:
		_hydraulics = AudioStreamPlayer.new()
		_hydraulics.stream = Sounds.stream("design.hydraulics")
		_hydraulics.bus = SoundMix.screen_bus()
		_hydraulics.volume_db = -18.0
		add_child(_hydraulics)
		_hydraulics.play()
	else:
		_hydraulics.queue_free()
		_hydraulics = null
		moment("design.hydraulics_stop", -14.0, 0.2)
