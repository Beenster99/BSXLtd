extends Node
## G9, the frame rate guard (flag "graphics.steady"; the player's "Keep frame rate above"
## setting, 60 to begin with). It watches how long frames take and how long the graphics card
## works on each. When frames run late because of the card, it steps down a short ladder of
## savings the eye misses least (LADDER): first the 3D view renders a little smaller and FSR 2.2
## sharpens it back up, then the costliest effects come down a level. When the card has had room
## to spare for a while it steps back up. The menus, HUD and the player's own settings are never
## touched: the ladder only caps what GraphicsOptions hands the renderer (GraphicsOptions.caps).
##
## The processor's own time preparing the drawing is watched the same way, with its own ladder
## (DRAW_LADDER): fewer lamps casting shadows, the bulk of what it prepares.
##
## A late frame that is neither's doing (the game's own logic, loading) is left alone: a plainer
## picture would not help it.

signal stepped(step: int)

## Caps at each step, on top of the steps before.
const LADDER: Array[Dictionary] = [
	{},
	{"render_scale": 0.85},
	{"render_scale": 0.77, "volumetrics": 2},
	{"render_scale": 0.67, "volumetrics": 1, "ao": 2},
	{"render_scale": 0.59, "gi": 1, "gi_quality": 0, "reflections": 1, "shadows": 2},
	{"render_scale": 0.5, "gi": 0, "reflections": 0},
]
## Caps for when the processor is late preparing the drawing.
const DRAW_LADDER: Array[Dictionary] = [
	{},
	{"shadows": 3},
	{"shadows": 2, "reflections": 1},
	{"shadows": 1, "reflections": 0},
]
## Seconds of frames each decision looks at.
const WINDOW := 1.0
## Fewer frames than this in the window is a stall, not a rate to judge.
const FEWEST := 8
## Late when the mean frame is this much over the target.
const LATE := 1.06
## The card (or the drawing's preparation) is to blame when it works for at least this share of the target frame.
const BUSY := 0.8
## Room to spare: the card needs less than this share of the target frame, for CALM seconds.
const SPARE := 0.62
const CALM := 6.0
## After a step up that had to be taken back, wait this many times longer for the next (to MOST).
const BACK_OFF := 2.0
const CALM_MOST := 180.0
## Nothing is judged for this long after a scene opens, a step or a settings change (s).
const SETTLE := 2.0

var step := 0
var draw_step := 0
var _card := Climb.new(LADDER.size())
var _draw := Climb.new(DRAW_LADDER.size())
var _time := 0.0
var _frames := 0
var _card_ms := 0.0
var _draw_ms := 0.0
var _settle := SETTLE
var _measuring := false


func _init() -> void:
	name = "SteadyFps"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	step = 0
	draw_step = 0
	GraphicsOptions.caps = {}


## The frame rate to keep (0: the guard is off). Never more than the screen or the player's
## own limit allows: a 50 Hz screen can't show 60.
static func target() -> float:
	var want: float = [0.0, 60.0, 90.0, 120.0][clampi(int(GraphicsOptions.get_value("steady_fps")), 0, 3)]
	if want <= 0.0:
		return 0.0
	var limit := GraphicsOptions.max_fps()
	if limit > 0:
		want = minf(want, limit)
	if int(GraphicsOptions.get_value("vsync")) != 0 and DisplayServer.get_name() != "headless":
		var hz := DisplayServer.screen_get_refresh_rate()
		if hz > 0.0:
			want = minf(want, hz)
	return want


## Back to the player's own settings.
func reset() -> void:
	_settle = SETTLE
	_card.reset()
	_draw.reset()
	if step != 0 or draw_step != 0:
		_changed()


## Leaves the next moments out of the judgement (a scene is opening, a setting changed).
func settle() -> void:
	_settle = SETTLE


func _process(delta: float) -> void:
	var goal := target()
	if goal <= 0.0:
		if step != 0 or draw_step != 0:
			reset()
		return
	if DisplayServer.get_name() == "headless":
		return
	var vp := get_viewport().get_viewport_rid()
	if not _measuring:
		_measuring = true
		RenderingServer.viewport_set_measure_render_time(vp, true)
	if Router.is_loading() or not get_window().has_focus():
		_settle = SETTLE
	if _settle > 0.0:
		_settle -= delta
		_clear()
		return
	_time += delta
	_frames += 1
	_card_ms += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	_draw_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
	if _time < WINDOW:
		return
	if _frames < FEWEST:   # one long stall (the disk, a window dragged), not a frame rate
		_clear()
		return
	var frame_ms := _time / _frames * 1000.0
	judge(frame_ms, _card_ms / _frames, _time, 1000.0 / goal)
	judge_draw(frame_ms, _draw_ms / _frames, _time, 1000.0 / goal)
	_clear()


func _clear() -> void:
	_time = 0.0
	_frames = 0
	_card_ms = 0.0
	_draw_ms = 0.0


## One decision about the card from the last window: the mean frame and the card's share of it
## (ms), how long the window was (s) and the frame to keep to (ms). Returns the step it leaves
## the card's ladder on.
func judge(frame_ms: float, card_ms: float, seconds: float, goal_ms: float) -> int:
	if _card.judge(frame_ms, card_ms, seconds, goal_ms):
		_changed()
	return step


## The same about the processor's time preparing the drawing, on its own ladder.
func judge_draw(frame_ms: float, draw_ms: float, seconds: float, goal_ms: float) -> int:
	if _draw.judge(frame_ms, draw_ms, seconds, goal_ms):
		_changed()
	return draw_step


func _changed() -> void:
	step = _card.step
	draw_step = _draw.step
	_settle = SETTLE
	GraphicsOptions.caps = caps_at(step, draw_step)
	stepped.emit(step)


## Everything capped at a step of the card's ladder and one of the drawing's: the lower of each.
static func caps_at(at: int, draw_at := 0) -> Dictionary:
	var out := {}
	for i in range(1, at + 1):
		out.merge(LADDER[i], true)
	for i in range(1, draw_at + 1):
		for key: String in DRAW_LADDER[i]:
			out[key] = minf(out.get(key, INF), DRAW_LADDER[i][key]) if DRAW_LADDER[i][key] is float \
					else mini(out.get(key, 99), DRAW_LADDER[i][key])
	return out


## One ladder's place and patience.
class Climb extends RefCounted:
	var step := 0
	var last := 0
	var spare := 0.0
	var calm := CALM
	var went_up := false

	func _init(steps: int) -> void:
		last = steps - 1

	func reset() -> void:
		step = 0
		spare = 0.0
		calm = CALM
		went_up = false

	## True when the step changed.
	func judge(frame_ms: float, work_ms: float, seconds: float, goal_ms: float) -> bool:
		var was := step
		if frame_ms > goal_ms * LATE and work_ms > goal_ms * BUSY:
			spare = 0.0
			if went_up:
				calm = minf(calm * BACK_OFF, CALM_MOST)
				went_up = false
			# Far behind: two steps at once.
			step = mini(step + (2 if work_ms > goal_ms * 1.5 else 1), last)
		elif step > 0 and work_ms < goal_ms * SPARE:
			spare += seconds
			if spare >= calm:
				spare = 0.0
				went_up = true
				step -= 1
		else:
			spare = 0.0
		return step != was
