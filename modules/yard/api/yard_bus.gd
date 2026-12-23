class_name YardBus
extends Node
## Orbital yard module bus (Modules.bus("yard")). The place the game happens: a station with
## gravity (design room, contracts desk, stores hall, crew room, airlock) and,
## outside its windows, the weightless dock with one build berth and two holding berths, in
## deep space. Master plan Wave 1, stages 1.1 (station) and 1.2 (dock).
##
## Station space: metres, floor y = 0, -Z towards the dock, +X towards the racking hall.
##
## Other modules furnish rooms through this bus instead of reaching into the scene:
##   var yard := Modules.bus("yard") as YardBus
##   yard.station_ready.connect(func(station): ...)
##   var root := yard.design_room_root()        # add the design room's contents here
##   for w in yard.design_room_walls(): ...      # {id, transform, size} whole wall planes for screens
## The design room's root sits at the room's floor centre: +X right, -Z towards the window,
## y = 0 the floor. Its middle rectangle (DESIGN_CLEAR_SIZE) is left empty for the holotable.

## The station scene was built (and its rooms are ready to furnish).
signal station_ready(station: Node3D)
## The scene closed.
signal station_closed
## Worker bots in the build berth need TartanCo (one faulted, or worn past its call point): the
## bots to see to (Node3Ds, see worker_bots). Sent once until they've all been seen to. While
## anything is connected here, the yard's own stand-in service visit stays away and the
## listener (the TartanCo maintenance ship) does the servicing:
##   yard.workers_need_service.connect(func(bots): ...)
##   yard.worker_condition(bot)      # {productivity 0..1, errors: Array[String], wear, model, serial}
##   yard.begin_worker_service(bot)  # it stops work and keeps still: yours to move or hold
##   yard.end_worker_service(bot)    # as new, its errors cleared, back to work
## Each bot has metas "tartanco_model" (W-3, R-3, B-3, F-3) and "serial".
signal workers_need_service(bots: Array)
## The yard's shared clock: an event was logged for a tick (see yard_sim.gd).
signal sim_logged(entry: Dictionary)
## The company's berth tier changed (reputation): the dock grows (or shrinks) to it.
signal berth_tier_changed(tier: int)
## The shared clock started again from another moment (a new session's yard).
signal sim_reset
## Your riveter, welder or socket put in a planned fastening (Wave 5's hand building), on the
## machine of the player holding the tool: the workpiece (new_workpiece's), the joint made and
## how well (0..1: a weld's bead; a rivet or bolt by how square the tool was held to the work).
signal hand_fastened(body: RigidBody3D, c: ConnectionData, quality: float)

const SCENE := "yard.station"
const SCENE_PATH := "res://modules/yard/internal/station.tscn"
const FLAG := "yard"
## Stage flags (each needs "yard" on too).
const STATION := "yard.station"
const DOCK := "yard.dock"
const RACKING := "yard.racking"
## The freight lines' own couriers, haulers and freighters (19 Nov), else the 0.4.1 looks.
const DELIVERY_SHIPS := "yard.delivery_ships"
## The stores' and yard's bots go home to charger racks (0.4.4 playtest).
const CHARGER_RACKS := "yard.charger_racks"
## The station's rooms dressed to Void Salvage's standard: panelled walls, ribs, cased
## openings, beamed ceilings, plated floors (beenster, 20 Nov).
const ROOM_DETAIL := "yard.room_detail"
## The rich geometry pass (beenster, 23 Dec: "add geometry where needed ... make this game really
## pop"): rounded edges, set dressing, richer hull, dock and stores, joined into few draws.
const RICH_GEOMETRY := "yard.rich_geometry"
## Delivery ships leave the yard by warp, with a flash and a sound (beenster, 21 Nov).
const WARP_OUT := "yard.warp_out"
## The airlocks' control panels (a housing, a status screen, a big lit button) and their
## detail: door frames, handrails, gauges, a vacuum sign, vents (beenster, 21 Nov).
const AIRLOCK_DETAIL := "yard.airlock_detail"
## The controls screen's group for the yard's keys (Help lists it third, by this name).
const KEY_GROUP := "Deep space yard"

## The design room's inside (m): width (x), the side walls' height, depth (z).
const DESIGN_ROOM_SIZE := Vector3(24, 6, 18)
## The top of its glass barrel vault, which runs from the window to the back (m over the floor).
const DESIGN_ROOM_PEAK := 11.0
## The mezzanine along its back wall: its deck's top over the floor and its depth (m).
const DESIGN_MEZZANINE_Y := 3.4
const DESIGN_MEZZANINE_DEPTH := 4.0
## Its floor centre in station space.
const DESIGN_ROOM_CENTRE := Vector3(0, 0, -13)
## The clear rectangle in its middle, kept free for the holotable (m: along x, along z),
## centred on the room root and marked on the floor.
const DESIGN_CLEAR_SIZE := Vector2(10, 6)
## The old clear circle's radius (m): the rectangle holds it. Kept until the design room's
## test reads DESIGN_CLEAR_SIZE.
const DESIGN_CLEAR_RADIUS := 3.0

const Workpiece := preload("res://modules/yard/internal/tools/yard_workpiece.gd")
## Who has the build berth (claim_build_berth), "" for the TartanCo stand-in keel.
var berth_claimed_by := ""

## The racking hall's store (shared by the scene and anyone who asks while it is open).
var rack_store: YardRackStore
var _station: Node3D

## The yard's shared clock (co-op sync, 19 Nov): tick 0 on the host's clock (s, the Multiplayer
## module's server_time), -1 until known, and what players did, stamped with the tick it
## happens at: [{kind, tick, n, peer, ...}] in order. The station's YardSim runs to it.
const SIM_EVENT := "yard.sim"
const SAVE_SECTION := "yard"
const Upgrades := preload("res://modules/yard/internal/tartanco_upgrades.gd")
const Workers := preload("res://modules/yard/internal/yard_workers.gd")
## Sim events that change the worker crew.
const FLEET_KINDS := ["fleet", "bot_add", "bot_mark", "bot_fit", "bot_unfit"]
const SIM_TICK := 1.0 / 60.0
## How far ahead the host stamps what a player does (ticks: half a second, for the trip out).
const SIM_LEAD := 30
var sim_epoch := -1.0
## The worker crew as it stood at tick 0 (every machine builds it so, then replays the log).
var sim_fleet: Array = []
## What the stores' racks held at tick 0: {"parts": {YardRackStore.PARTS id: qty}}, or {} for
## the demo stock (YardRackStore.fill_demo). Carried like sim_fleet, so every machine starts
## its racks from the same stock.
var sim_stock: Dictionary = {}
## Where a fresh clock's starting stock comes from (host): a Callable returning {part id: qty}
## (the Warehouse stock module sets it to the company's books). Unset: the demo stock.
var stock_source: Callable
## This company's worker crew, saved ({role, mark, modules} a bot; [] is TartanCo's first six).
var worker_fleet: Array = []
var sim_log: Array[Dictionary] = []
## The pace of the yard's work (Game time's: 0 paused, 0.5 to 4): the host's latest, and the
## pace the clock started at. A change is a "rate" entry in the log, so every player's yard
## changes pace at the same tick; each tick moves things on by SIM_TICK * the pace.
var sim_rate := 1.0
var sim_epoch_rate := 1.0
var _sim_n := 0
var _net: Object
var _seen_tier := 1


func register_module() -> void:
	if not Flags.is_on(STATION):
		return
	Router.register_scene(SCENE, SCENE_PATH)
	Router.set_loading_title(SCENE, "Deep space yard")
	# The new game starts in the orbital yard, ahead of the old yard by the sea (priority 10).
	Menu.set_start(SCENE, 20)
	_hook_net.call_deferred()
	Saves.register_section(SAVE_SECTION, self)
	Keys.register("yard.up", "Fly up (in zero g)", KEY_SPACE, KEY_GROUP)
	Keys.register("yard.down", "Fly down (in zero g)", KEY_CTRL, KEY_GROUP)
	Keys.register("yard.brake", "Stop drifting (in zero g)", KEY_X, KEY_GROUP)
	Keys.register("yard.roll_left", "Roll left (in zero g)", KEY_Q, KEY_GROUP)
	Keys.register("yard.roll_right", "Roll right (in zero g)", KEY_E, KEY_GROUP)
	Keys.register("yard.dampeners", "Suit dampeners on / off", KEY_Z, KEY_GROUP)
	Keys.register("yard.lamp", "Helmet lamp", KEY_L, KEY_GROUP)
	Keys.register("yard.view", "First / third person", KEY_V, KEY_GROUP)
	var names := ["grinder", "cutter", "socket", "grabber", "tractor", "beam tablet", "riveter", "welder"]
	for i in names.size():
		Keys.register("yard.tool_%d" % (i + 1), "Tool %d (%s)" % [i + 1, names[i]], KEY_1 + i, KEY_GROUP)
	Keys.register("yard.holster", "Put the tool away", KEY_H, KEY_GROUP)
	Keys.register("yard.kit", "Call a mover bot with the next kit", KEY_K, KEY_GROUP)
	for view: String in ["station_outside", "corridor", "design_room", "design_vault", "design_mezzanine", "design_window", "design_lock", "stores_hall",
			"stores_long", "stores_components", "stores_heavy", "stores_goods_in", "stores_yard_side",
			"stores_deliveries", "stores_put_away", "stores_to_yard", "contracts", "crew", "airlock"]:
		Shots.register("yard_" + view, SCENE, func(scene: Node) -> void: scene.call("show_view", view))
	if Flags.is_on(DOCK):
		for view: String in ["dock", "build_berth", "holding_berths", "station_from_berth"]:
			Shots.register("yard_" + view, SCENE, func(scene: Node) -> void: scene.call("show_view", view))


func unregister_module() -> void:
	Saves.unregister_section(SAVE_SECTION)
	Menu.clear_start(SCENE)


## The open station scene, or null.
func station() -> Node3D:
	return _station if is_instance_valid(_station) else null


## Buys parts for the stores: [{part, qty}...] (YardRackStore.PARTS ids). Haulers bring them
## to goods in and bots put them away. Nothing happens while no station is open.
func order_parts(items: Array) -> void:
	sim_request({"kind": "order", "items": items})


## Asks for parts at the yard side: bots take them off the racks and out to the build berth.
func send_to_yard(items: Array) -> void:
	sim_request({"kind": "send", "items": items})


# --- Building in the berth (Wave 5) -----------------------------------------------------------

## A body built from parts and joints that the hand tools work, as the practice frame is
## (frozen, gravity off): build parts into its `model` (the shared PartModel) and plan the
## fastenings to make with `plan(kind, a, b, at, normal, seam_up, seam_size)` (body space, as
## PartModel.connect_parts takes them; it returns the plan, a Dictionary). Planned ones are in
## `planned`; work one in with `work_planned(plan, 1.0)` (a crewmate's, from the network). The
## riveter sets RIVET plans, the welder runs WELD plans and the socket runs BOLT plans home, and
## each one finished emits hand_fastened here. Set `anchor_part` to the part that stays put
## when a cut frees the rest.
func new_workpiece() -> RigidBody3D:
	var w: RigidBody3D = Workpiece.new()
	w.freeze = true
	return w


## Where a ship being built in the build berth goes (station space): a node at the middle of
## the company's build berth, turned so its -Z (a ship's bow) runs along the berth to -X, +Y up.
## Made on asking; null while no station is open.
func build_berth_root() -> Node3D:
	var s := station()
	if s == null:
		return null
	var root := s.get_node_or_null("BuildBerthRoot") as Node3D
	if root == null:
		root = Node3D.new()
		root.name = "BuildBerthRoot"
		s.add_child(root)
	for b: Dictionary in current_berths():
		if String(b.kind) == "build":
			root.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), (b.box as AABB).get_center())
	return root


## Another module builds in the build berth (`by`: its name): the TartanCo crew's stand-in keel
## is hidden and the worker bots stay on their docks till release_build_berth. On the shared
## clock, so every player's crew stands down at the same tick.
func claim_build_berth(by: String) -> void:
	if by != "" and by != berth_claimed_by:
		sim_request({"kind": "berth_claim", "by": by})


func release_build_berth() -> void:
	if berth_claimed_by != "":
		sim_request({"kind": "berth_claim", "by": ""})


func _traffic() -> Node:
	var s := station()
	return s.get("traffic") as Node if s else null


## Where the design room's contents go (see the header), or null while no station is open.
func design_room_root() -> Node3D:
	var s := station()
	return s.get_node_or_null("DesignRoomRoot") as Node3D if s else null


func design_room_size() -> Vector3:
	return DESIGN_ROOM_SIZE


## The design room's walls as whole planes for screens (0.4.0 playtest: "the walls themselves
## should be interactive"), in the room root's space: {id, transform, size (Vector2, m)}, the
## convention the old mounts had (origin the plane's middle on the wall's face, -Z into the
## room). Nothing of the station's stands on them. Ids: wall_left, wall_right (the side walls
## in front of the stair and the mezzanine), wall_back_low_left and wall_back_low_right
## (under the mezzanine, either side of the corridor door), wall_back_high (above it).
static func design_room_walls() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var half := DESIGN_ROOM_SIZE * 0.5
	var c := DESIGN_ROOM_CENTRE
	# Side walls: from just off the window wall to in front of the stair's landing.
	var z0 := -21.7 - c.z
	var z1 := -9.8 - c.z
	var side := Vector2(z1 - z0, 5.5)
	out.append({"id": "wall_left", "size": side,
			"transform": Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-half.x + 0.06, 0.3 + side.y * 0.5, (z0 + z1) * 0.5))})
	out.append({"id": "wall_right", "size": side,
			"transform": Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(half.x - 0.06, 0.3 + side.y * 0.5, (z0 + z1) * 0.5))})
	# The back wall (z = +9 in the root), under the mezzanine either side of the door
	# (x 5..7.5) and above it.
	var back := half.z - 0.06
	for p: Array in [["wall_back_low_left", -11.7, 4.8], ["wall_back_low_right", 7.7, 11.7]]:
		var x0: float = p[1]
		var x1: float = p[2]
		out.append({"id": p[0], "size": Vector2(x1 - x0, 2.7),
				"transform": Transform3D(Basis.IDENTITY, Vector3((x0 + x1) * 0.5, 0.3 + 1.35, back))})
	out.append({"id": "wall_back_high", "size": Vector2(23.4, 2.2),
			"transform": Transform3D(Basis.IDENTITY, Vector3(0.0, 4.7, back))})
	return out


## Station rooms by id: {name, box (AABB, station space)}.
static func rooms() -> Dictionary:
	return YardLayout.ROOMS.duplicate(true)


## The room a station-space point is in, or "" (outside, in the dock).
static func room_at(point: Vector3) -> String:
	return YardLayout.room_at(point)


## True where the station's gravity holds (inside its hull), false in the weightless dock.
static func has_gravity(point: Vector3) -> bool:
	return YardLayout.has_gravity(point)


## The dock's berths at `tier` (1, the starter yard, by default; current_berths() for the
## company's now): {id, name, kind ("build" or "holding"), box (AABB, station space)}.
static func berths(tier := 1) -> Array[Dictionary]:
	return YardLayout.berths(tier)


## The berth tiers (data): [{tier, name, reputation (0-100 it comes at), size (the build
## berth's frame inside, m: length along x, height, beam along z)}].
static func berth_tiers() -> Array:
	return YardLayout.BERTH_TIERS.duplicate(true)


## The company's berth tier now: it follows reputation (the business module's; the starter
## berth without it). The max reputation debug setting gives the largest at once.
func berth_tier() -> int:
	var business := Modules.bus("business")
	if business == null or not business.has_method("get_reputation"):
		return 1
	return YardLayout.berth_tier_for(float(business.call("get_reputation")))


## The company's berths now (as berths()).
func current_berths() -> Array[Dictionary]:
	return YardLayout.berths(berth_tier())


## The company's build berth now, for the design room's fit check: {name, tier, length (x),
## height, beam (z)}, the frame's full clear space inside (m; leave the bots their room).
func build_berth() -> Dictionary:
	var tier := berth_tier()
	var info := YardLayout.berth_tier_info(tier)
	var size: Vector3 = info.size
	return {"name": info.name, "tier": tier, "length": size.x, "height": size.y, "beam": size.z}


## The biggest hull the build berth takes now (bounding box, m: length along x, height, beam),
## leaving the worker bots YardLayout.WORK_CLEARANCE all round. At `tier` with one given.
func build_berth_clear_size(tier := 0) -> Vector3:
	return YardLayout.berth_clear_size(tier if tier > 0 else berth_tier())


## The smallest tier whose build berth takes a hull of bounding box `size` (m: length,
## height, beam), or 0 when none does.
static func berth_tier_for_hull(size: Vector3) -> int:
	for t: Dictionary in YardLayout.BERTH_TIERS:
		var clear := YardLayout.berth_clear_size(int(t.tier))
		if size.x <= clear.x and size.y <= clear.y and size.z <= clear.z:
			return int(t.tier)
	return 0


## The smallest berth tier a ship `length_m` long needs (the contracts' ship orders), 0 when
## none takes it. Mass doesn't count: the berths hold any weight.
static func berth_for(length_m: float, _mass_t := 0.0) -> int:
	return YardLayout.berth_for_length(length_m)


## True when the company's build berth takes a hull of bounding box `size` now.
func hull_fits_berth(size: Vector3) -> bool:
	var need := berth_tier_for_hull(size)
	return need > 0 and need <= berth_tier()


func _hook_business() -> void:
	var business := Modules.bus("business")
	if business and business.has_signal("reputation_changed") and not business.is_connected("reputation_changed", _on_reputation):
		business.connect("reputation_changed", _on_reputation)
	_seen_tier = berth_tier()


func _on_reputation(_value: float = 0.0, _delta: float = 0.0, _reason: String = "") -> void:
	var tier := berth_tier()
	if tier != _seen_tier:
		_seen_tier = tier
		berth_tier_changed.emit(tier)


func _station_opened(s: Node3D) -> void:
	_station = s
	berth_claimed_by = ""
	_hook_net()
	_hook_business()
	sim_start()
	var crew := _workers()
	if crew and crew.has_signal("service_needed"):
		crew.connect("service_needed", func(bots: Array) -> void: workers_need_service.emit(bots))
	if crew and crew_lent_to != "":
		crew.call("set_lent", true)
	station_ready.emit(s)


## Who runs the TartanCo crew instead of the yard ("" the yard itself): see lend_worker_crew.
var crew_lent_to := ""


## Another module runs TartanCo's fleet (the bots module builds contracts with it: 0.5.3
## playtest, "only the tartanco fleet should exist"): the yard's own crew bodies are hidden and
## still, worker_bots() is [] (so TartanCo's maintenance ship has nobody to see to), and `by`
## draws and drives the fleet itself from worker_fleet_state(), hanging them on worker_dock_spot.
## Their docks stay. Call it from register_module (before a station opens) on every machine.
func lend_worker_crew(by: String) -> void:
	crew_lent_to = by
	var crew := _workers()
	if crew:
		crew.call("set_lent", by != "")


## Where TartanCo bot `i` hangs on its charge dock (station space), at the berth's tier.
func worker_dock_spot(i: int) -> Vector3:
	var crew := _workers()
	if crew:
		var docks: Array = crew.get("docks")
		if i < docks.size():
			return crew.call("dock_spot", i)
	var d: Array[Vector3] = Workers.DOCKS
	return d[i % d.size()] + Vector3(0, 0, -float(worker_look().get_script_constant_map().get("DOCK_OUT", 0.9)))


## What a TartanCo bot of `mark` with `modules` fitted does, as factors (1 = a new Mk1): {pace,
## fly, drain, charge, wear, faults} (TartanCoUpgrades.effects).
static func worker_effects(mark: int, modules: Array) -> Dictionary:
	return Upgrades.effects(mark, modules)


## The modules fitted, as the screens show them: [{id, name, line}].
static func worker_fitted(modules: Array) -> Array:
	return Upgrades.fitted(modules)


## How many module slots a TartanCo bot of `mark` has.
static func worker_slots(mark: int) -> int:
	return Upgrades.slots(mark)


## TartanCo's android look (yard_worker_look.gd) for other modules' crews (the build bots,
## beenster 20 Nov: "TartanCo androids build them"): its static make(role, number), reach,
## rest, tuck, stand, tip_of and ROLES ("F", "W", "R", "B", "E").
static func worker_look() -> Script:
	return preload("res://modules/yard/internal/yard_worker_look.gd")


## The worker bots building in the build berth (TartanCo's androids), [] while no station is
## open.
func worker_bots() -> Array[Node3D]:
	var out: Array[Node3D] = []
	var crew := _workers()
	if crew and crew_lent_to == "":
		out.assign(crew.call("bots"))
	return out


## A worker bot's condition: {productivity 0..1 (0 while it has an error), errors, wear, model,
## serial}, or {} for a node that isn't one.
func worker_condition(bot: Node3D) -> Dictionary:
	var crew := _workers()
	return crew.call("condition", bot) if crew else {}


## TartanCo's engineers take a worker bot: it puts its job down and keeps still till
## end_worker_service. False if it isn't one.
func begin_worker_service(bot: Node3D) -> bool:
	var crew := _workers()
	return bool(crew.call("begin_service", bot)) if crew else false


## TartanCo's engineers are done with a worker bot: as new, back to work.
func end_worker_service(bot: Node3D) -> void:
	var crew := _workers()
	if crew:
		crew.call("end_service", bot)


func _workers() -> Node:
	var s := station()
	return s.get("workers") as Node if s else null


func _station_closed(s: Node3D) -> void:
	if _station == s:
		_station = null
		station_closed.emit()


# --- The shared clock ------------------------------------------------------------------------

func _hook_net() -> void:
	if _net != null and is_instance_valid(_net):
		return
	_net = Modules.bus("multiplayer")
	if _net == null:
		return
	_net.call("register_event", SIM_EVENT, _sim_apply, _sim_validate)
	_net.call("register_snapshot_provider", "yard", self)
	if _net.has_signal("session_ended"):
		_net.connect("session_ended", _on_session_ended)


## Plays through this Multiplayer bus (tests run two players in one process).
func use_net(net: Object) -> void:
	_net = net
	_net.call("register_event", SIM_EVENT, _sim_apply, _sim_validate)
	_net.call("register_snapshot_provider", "yard", self)


func _now() -> float:
	return float(_net.call("server_time")) if _net else Time.get_ticks_usec() / 1_000_000.0


## The tick the yard should be at now, or -1 while the clock is not known.
func sim_target_tick() -> int:
	if sim_epoch < 0.0:
		return -1
	# A guest's clock is the host's only once a ping has come back.
	if _net and bool(_net.call("is_online")) and not bool(_net.call("is_host")) and float(_net.call("round_trip")) <= 0.0:
		return -1
	return maxi(-1, floori((_now() - sim_epoch) / SIM_TICK))


## The station opened: start the clock, or ask the host for the one the others are on.
func sim_start() -> void:
	if _net == null or not bool(_net.call("is_online")):
		sim_epoch = _now()
		sim_epoch_rate = sim_rate
		sim_log.clear()
		sim_fleet = worker_fleet.duplicate(true)
		sim_stock = starting_stock()
		return
	if not bool(_net.call("is_host")):
		sim_epoch = -1.0   # wait for the host's answer
	sim_request({"kind": "epoch"})


## The stock a fresh clock starts the racks from (host): {"parts": {...}} from stock_source, or
## {} (the demo stock) without one.
func starting_stock() -> Dictionary:
	if not stock_source.is_valid():
		return {}
	var parts: Variant = stock_source.call()
	return {"parts": (parts as Dictionary).duplicate(true)} if parts is Dictionary else {}


## Game time (host): the yard's work runs at `rate` times its own pace from a tick a moment
## ahead, on every player's machine. Before the clock starts it is the pace it starts at.
func set_sim_rate(rate: float) -> void:
	rate = maxf(0.0, rate)
	if is_equal_approx(rate, sim_rate):
		return
	sim_rate = rate
	if sim_epoch >= 0.0:
		sim_request({"kind": "rate", "rate": rate})


## Asks for something to happen in the yard at a tick every player agrees on.
func sim_request(entry: Dictionary) -> void:
	if _net:
		_net.call("request", SIM_EVENT, entry)
		return
	var out: Variant = _sim_validate(1, entry)
	if out is Dictionary:
		_sim_apply(out)


func _sim_validate(sender: int, p: Dictionary) -> Variant:
	var out := p.duplicate(true)
	if String(p.get("kind", "")) == "epoch":
		out.fresh = sim_epoch < 0.0 or not _anyone_in_yard(sender)
		out.epoch = _now() + 0.1 if out.fresh else sim_epoch
		out.rate = sim_rate if out.fresh else sim_epoch_rate
		out.fleet = worker_fleet.duplicate(true) if out.fresh else sim_fleet.duplicate(true)
		out.stock = starting_stock() if out.fresh else sim_stock.duplicate(true)
		return out
	if sim_epoch < 0.0 and not String(p.get("kind", "")) in FLEET_KINDS:
		return "the yard's clock has not started"
	_sim_n += 1
	out.n = _sim_n
	out.peer = sender
	var online := _net != null and bool(_net.call("is_online"))
	out.tick = maxi(0, sim_target_tick()) + (SIM_LEAD if online else 0)
	return out


func _sim_apply(p: Dictionary) -> void:
	if String(p.get("kind", "")) == "epoch":
		var changed := not is_equal_approx(float(p.epoch), sim_epoch)
		if bool(p.get("fresh", false)):
			sim_log.clear()
			berth_claimed_by = ""
			sim_fleet = (p.get("fleet", []) as Array).duplicate(true)
			sim_stock = (p.get("stock", {}) as Dictionary).duplicate(true)
		sim_epoch = float(p.epoch)
		sim_epoch_rate = float(p.get("rate", sim_epoch_rate))
		if changed:
			sim_reset.emit()
		return
	var at := sim_log.size()
	while at > 0 and int(sim_log[at - 1].tick) > int(p.tick):
		at -= 1
	sim_log.insert(at, p)
	if String(p.get("kind", "")) == "berth_claim":
		berth_claimed_by = String(p.get("by", ""))
	if String(p.get("kind", "")) in FLEET_KINDS and _keeps_fleet():
		worker_fleet = fleet_after(worker_fleet, p)
	sim_logged.emit(p)


## Someone other than `sender` has the yard open (the host's own station, or a player's held
## state says so).
func _anyone_in_yard(sender: int) -> bool:
	var me := int(_net.call("local_peer_id")) if _net else 1
	if sender != me and station() != null:
		return true
	if _net == null or not bool(_net.call("is_online")):
		return false
	for peer: int in _net.call("peers"):
		if peer != sender and peer != me and bool((_net.call("held", peer) as Dictionary).get("yard", false)):
			return true
	return false


## A guest left the host's session: the clock goes on from where it is on this machine's own.
func _on_session_ended(_reason: String = "") -> void:
	if sim_epoch < 0.0 or station() == null:
		sim_epoch = -1.0
		return
	var sim: Node = station().get("sim")
	var at := int(sim.get("tick")) if sim else 0
	# The Multiplayer module's clock is this machine's own again now.
	sim_epoch = _now() - at * SIM_TICK


func get_net_snapshot() -> Dictionary:
	return {"epoch": sim_epoch, "rate": sim_epoch_rate, "log": sim_log.duplicate(true), "fleet": sim_fleet.duplicate(true),
			"stock": sim_stock.duplicate(true)}


func apply_net_snapshot(data: Dictionary) -> void:
	var epoch := float(data.get("epoch", -1.0))
	if is_equal_approx(epoch, sim_epoch):
		return
	sim_epoch = epoch
	sim_epoch_rate = float(data.get("rate", 1.0))
	sim_log.assign(data.get("log", []))
	sim_fleet = (data.get("fleet", []) as Array).duplicate(true)
	sim_stock = (data.get("stock", {}) as Dictionary).duplicate(true)
	sim_reset.emit()


# --- The worker crew: buying and upgrading TartanCo bots ---------------------------------------
# For whoever sells them (the money is theirs to take first). Each change goes on the yard's
# shared clock, so every player's yard adds the bot or fits the module on the same tick. Bots are
# only ever added, so a bot's index (its place in worker_fleet_state()) never changes.

## Buys in a new Mk1 bot of trade `role` (F fitter, W welder, R riveter, B bolter). False when
## the trade is unknown or every dock is taken (TartanCo's MAX_BOTS).
func add_worker_bot(role: String) -> bool:
	if not Upgrades.BOT_PRICES.has(role) or _planned().size() >= Workers.MAX_BOTS:
		return false
	sim_request({"kind": "bot_add", "role": role})
	return true


## Makes bot `index` a Mk`mark` (1 to 5); modules past its slots come out.
func set_worker_mark(index: int, mark: int) -> bool:
	if not _is_bot(index) or not Upgrades.MARKS.has(mark):
		return false
	sim_request({"kind": "bot_mark", "index": index, "mark": mark})
	return true


## Fits module `id` (TartanCoUpgrades.MODULES) in a free slot of bot `index`.
func fit_worker_module(index: int, id: String) -> bool:
	if not _is_bot(index) or not Upgrades.MODULES.has(id):
		return false
	var b: Dictionary = _planned()[index]
	if (b.modules as Array).has(id) or (b.modules as Array).size() >= Upgrades.slots(int(b.mark)):
		return false
	sim_request({"kind": "bot_fit", "index": index, "id": id})
	return true


func remove_worker_module(index: int, id: String) -> bool:
	if not _is_bot(index) or not (_planned()[index].modules as Array).has(id):
		return false
	sim_request({"kind": "bot_unfit", "index": index, "id": id})
	return true


## The crew as it stands: one {role, mark, modules} a bot, in order (the yard's live crew while
## it is open, else the company's saved one).
func worker_fleet_state() -> Array:
	var crew := _workers()
	if crew:
		return crew.call("fleet_state")
	return fleet_after(worker_fleet, {})


## The crew with every change asked so far on the host (or solo), ahead of the tick each lands
## on: what a module driving the crew (lend_worker_crew) follows. Elsewhere as it stands.
func worker_fleet_planned() -> Array:
	return _planned()


## Puts a crew back (as worker_fleet_state gave it).
func restore_worker_fleet(state: Array) -> void:
	sim_request({"kind": "fleet", "state": state.duplicate(true)})


## Prices (credits): a new bot of a trade, a mark, a module. -1 for one that isn't.
static func worker_bot_price(role: String) -> int:
	return int(Upgrades.BOT_PRICES.get(role, -1))


static func worker_mark_price(mark: int) -> int:
	return int(Upgrades.MARKS[mark].price) if Upgrades.MARKS.has(mark) else -1


static func worker_module_price(id: String) -> int:
	return int(Upgrades.MODULES[id].price) if Upgrades.MODULES.has(id) else -1


## Everything TartanCo sells: {bots: {role: {name, price}}, marks: {mark: {name, slots, price}},
## modules: {id: {name, line, price}}}.
static func tartanco_catalogue() -> Dictionary:
	var bots := {}
	for r: String in Upgrades.BOT_PRICES:
		bots[r] = {"name": Upgrades.BOT_NAMES.get(r, r), "price": int(Upgrades.BOT_PRICES[r])}
	var marks := {}
	for m: int in Upgrades.MARKS:
		marks[m] = {"name": Upgrades.MARKS[m].name, "slots": int(Upgrades.MARKS[m].slots), "price": int(Upgrades.MARKS[m].price)}
	var modules := {}
	for id: String in Upgrades.MODULES:
		modules[id] = {"name": Upgrades.MODULES[id].name, "line": Upgrades.MODULES[id].line, "price": int(Upgrades.MODULES[id].price)}
	return {"bots": bots, "marks": marks, "modules": modules}


func _is_bot(index: int) -> bool:
	return index >= 0 and index < _planned().size()


## The crew with every change asked so far (the host's, a solo player's), else as it stands.
func _planned() -> Array:
	return fleet_after(worker_fleet, {}) if _keeps_fleet() else worker_fleet_state()


## The saved crew is the host's (or a solo player's): a friend's own save keeps their company's.
func _keeps_fleet() -> bool:
	return _net == null or not bool(_net.call("is_online")) or bool(_net.call("is_host"))


## `fleet` (saved form, [] TartanCo's first six) after the crew event `e`, by the rules
## YardWorkers keeps ({} for none).
static func fleet_after(fleet: Array, e: Dictionary) -> Array:
	var out: Array = fleet.duplicate(true)
	if out.is_empty():
		for r: String in Workers.CREW:
			out.append({"role": r, "mark": Upgrades.FIRST_MARK, "modules": []})
	var i := int(e.get("index", -1))
	var b: Dictionary = out[i] if i >= 0 and i < out.size() else {}
	match String(e.get("kind", "")):
		"fleet":
			var state: Array = e.get("state", [])
			if not state.is_empty():
				out = state.duplicate(true)
		"bot_add":
			if Upgrades.BOT_PRICES.has(String(e.get("role", ""))) and out.size() < Workers.MAX_BOTS:
				out.append({"role": String(e.role), "mark": Upgrades.FIRST_MARK, "modules": []})
		"bot_mark":
			if not b.is_empty() and Upgrades.MARKS.has(int(e.get("mark", 0))):
				b.mark = int(e.mark)
				(b.modules as Array).resize(mini((b.modules as Array).size(), Upgrades.slots(int(b.mark))))
		"bot_fit":
			var id := String(e.get("id", ""))
			if not b.is_empty() and Upgrades.MODULES.has(id) and not (b.modules as Array).has(id) \
					and (b.modules as Array).size() < Upgrades.slots(int(b.mark)):
				(b.modules as Array).append(id)
		"bot_unfit":
			if not b.is_empty():
				(b.modules as Array).erase(String(e.get("id", "")))
	return out


func save_version() -> int:
	return 1


func save_data() -> Dictionary:
	return {"fleet": worker_fleet.duplicate(true)}


func load_data(data: Dictionary, _from_version: int) -> void:
	worker_fleet = (data.get("fleet", []) as Array).duplicate(true)


func reset_data() -> void:
	worker_fleet = []
