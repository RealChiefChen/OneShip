class_name Mission
extends SyncedNode
## What the ship is up to: flying around freely, jumping somewhere else, or docked at
## a space station or a titan. The host runs this and everyone else watches it.
##
## There is no finish line. The crew flies wherever it likes until the ship is lost.

enum Phase {
	FLY,
	CHARGE,   ## Inside a jump gate, charging the jump drive. Skipped if CHARGE_TIME is 0.
	JUMP,     ## On the way somewhere else. Nothing can hurt the ship.
	DOCKING,  ## A station or a titan has the ship and brings it in.
	DOCKED,   ## Inside, until somebody in the crew presses Space.
	LEAVING,  ## On the way out again.
	LOST,
}

## Seconds that the ship has to stay inside a gate to charge the jump drive, with the
## helm at 100% power. At 0 it jumps as soon as it is inside, so the ambush at the
## gate never comes.
const CHARGE_TIME := 0.0
## How long a jump takes, while the screen turns white.
const JUMP_TIME := 2.6
const FIRST_WAVE := 16.0
const WAVE_INTERVAL := 38.0
const MAX_HOSTILES := 100
## Hostiles that are farther away than this have lost the ship. In a station it is
## hidden, so they give up sooner.
const LOST_TRACK := 4000.0
const LOST_TRACK_DOCKED := 1200.0
## How long the crew has to enjoy the view before Space sends them off again.
const SHORTEST_STAY := 1.0

## Who attacks, harder after every jump up to the last line: [regular waves, ambush at
## a gate].
const WAVES: Array = [
	[["drone", "drone", "drone"], ["drone", "drone", "drone", "drone"]],
	[["drone", "drone", "raider"], ["raider", "raider", "drone", "drone"]],
	[["raider", "raider", "drone", "drone"], ["gunship", "raider", "drone", "drone"]],
	[["gunship", "raider", "drone", "drone"], ["gunship", "gunship", "raider", "drone", "drone"]],
]

var phase := Phase.FLY
## Seconds since this phase began.
var clock := 0.0
## How far the jump drive is charged, 0 to 1.
var charge := 0.0
## The gate that the ship is in, or 0.
var gate_id := 0
## The station or titan that has the ship, or 0.
var dock_id := 0
## For the results screen.
var jumps := 0
var visits := 0
var kills := 0
var distance := 0.0
## Whether it was the kraken that got the ship in the end.
var eaten := false
## Mission time in seconds.
var elapsed := 0.0

## The same as `clock`, but it runs evenly for everyone. For animations.
var shown_clock := 0.0

var _wave_timer := FIRST_WAVE
var _tidy_timer := 0.0
## Where the jump leads, which way the ship will be facing, and what takes it there.
var _target: Place
var _target_facing := Basis.IDENTITY
var _target_way := Chart.Way.START
## How the ship came in, as seen from the station.
var _entry := Transform3D.IDENTITY
var _entry_velocity := Vector3.ZERO
var _shown_phase := Phase.FLY


func synced() -> Array[StringName]:
	return [&"phase", &"clock", &"charge", &"gate_id", &"dock_id", &"jumps", &"visits", &"kills", &"distance", &"eaten", &"elapsed"]


func _process(delta: float) -> void:
	if _shown_phase != phase:
		_shown_phase = phase
		shown_clock = clock
	shown_clock += delta
	var error := clock - shown_clock
	shown_clock += error if absf(error) > 0.5 else error * minf(1.0, delta * 2.0)


func is_over() -> bool:
	return phase == Phase.LOST


## True while a space station or a titan has the ship. The crew's stations are off, and everyone
## watches from outside.
func is_docked() -> bool:
	return phase == Phase.DOCKED or phase == Phase.DOCKING or phase == Phase.LEAVING


## Nothing can hurt the ship while it is jumping or in a station.
func is_safe() -> bool:
	return phase == Phase.JUMP or is_docked()


## How strong the opposition is. Small crews face fewer and weaker attackers.
func threat() -> float:
	var for_crew: float = [0.4, 0.4, 0.5, 0.62, 0.74, 0.85][clampi(Net.crew.size(), 0, 5)]
	return for_crew * [0.7, 0.7, 1.0, 1.2][Net.difficulty]


func damage_scale() -> float:
	return lerpf(0.6, 1.0, threat())


# --------------------------------------------------------- host: flying around

func begin() -> void:
	var game := Game.current
	game.universe.world_seed = Net.world_number()
	var start := game.universe.start()
	_arrive(start[0], start[1], Chart.Way.START)


func simulate(delta: float) -> void:
	if is_over():
		return
	elapsed += delta
	clock += delta
	match phase:
		Phase.JUMP:
			if clock >= JUMP_TIME:
				jumps += 1
				_arrive(_target, _target_facing, _target_way)
		Phase.DOCKING, Phase.DOCKED, Phase.LEAVING:
			_stay_docked(delta)
		_:
			distance += Game.current.ship.velocity.length() * delta
			_look_for_gates(delta)
			if phase == Phase.FLY:
				_look_for_docks(delta)
			if phase == Phase.FLY or phase == Phase.CHARGE:
				_run_waves(delta)
	_tidy_up(delta)


func ship_lost() -> void:
	_go_on_to(Phase.LOST)
	Game.current.end_mission()


func _go_on_to(next: Phase) -> void:
	phase = next
	clock = 0.0
	Game.current.systems_changed = true


## The ship appears somewhere, at rest.
func _arrive(place: Place, facing: Basis, way: Chart.Way) -> void:
	charge = 0.0
	gate_id = 0
	dock_id = 0
	_wave_timer = FIRST_WAVE
	_go_on_to(Phase.FLY)
	Game.current.move_ship_to(place, facing)
	Game.current.chart.arrive(place, way)
	Game.current.encounters.start_over()


# ------------------------------------------------------------- host: jumping

func _look_for_gates(delta: float) -> void:
	var game := Game.current
	for contact in game.contacts():
		if contact.kind == Contact.Kind.GATE and (contact.body as JumpGate).is_entered_by(game.ship, delta):
			if CHARGE_TIME <= 0.0:
				_jump_through(contact)
			elif phase == Phase.FLY:
				gate_id = contact.id
				_go_on_to(Phase.CHARGE)
				_send_wave(WAVES[mini(jumps, WAVES.size() - 1)][1])
			break
	if phase == Phase.CHARGE:
		_charge_drive(game.contact(gate_id), delta)


func _charge_drive(gate: Contact, delta: float) -> void:
	if gate == null or gate.distance_to_ship() > JumpGate.RADIUS * 1.15:
		_go_on_to(Phase.FLY)
		return
	charge += delta / CHARGE_TIME * Game.current.ship.power.level(Roles.PILOT)
	if charge >= 1.0:
		_jump_through(gate)


## Comes out in front of the gate at the other end.
func _jump_through(gate: Contact) -> void:
	var other := Game.current.universe.gate_beyond(gate.setup.region)
	gate_id = gate.id
	Game.current.chart.visit(gate.setup.site)
	Game.current.chart.visit(other.key)
	_jump(other.place.moved(other.facing.z * JumpGate.EXIT), Basis.looking_at(other.facing.z), Chart.Way.GATE)


## The hyperdrive takes the ship this many kilometers the way its nose points. See
## Hyperdrive.
func hyperjump(kilometers: float) -> void:
	var game := Game.current
	var nose := -game.ship.global_basis.z
	var there := game.universe.place_of(game.ship.global_position).moved(nose * kilometers * Place.KILOMETER)
	_jump(game.universe.room_near(there), game.ship.global_basis, Chart.Way.HYPERDRIVE)


func _jump(to: Place, facing: Basis, way: Chart.Way) -> void:
	charge = 1.0
	_target = to
	_target_facing = facing
	_target_way = way
	_go_on_to(Phase.JUMP)
	Game.current.broadcast(Game.current, &"start_jump", [])


# ------------------------------------------------------------- host: docking

func _look_for_docks(delta: float) -> void:
	var ship := Game.current.ship
	for contact in Game.current.contacts():
		if contact.body is Dock and (contact.body as Dock).is_entered_by(ship, delta):
			var into_dock := contact.body.global_transform.affine_inverse()
			_entry = into_dock * ship.global_transform
			_entry_velocity = into_dock.basis * (ship.velocity - contact.velocity())
			dock_id = contact.id
			visits += 1
			if contact.setup.has("site"):  # a titan does not stay where it is
				Game.current.chart.visit(contact.setup.site)
			ship.helm.hand_over()
			ship.service()
			_go_on_to(Phase.DOCKING)
			return


func _stay_docked(delta: float) -> void:
	var ship := Game.current.ship
	var contact := Game.current.contact(dock_id)
	var dock := contact.body as Dock
	var before := ship.global_position
	match phase:
		Phase.DOCKING:
			ship.global_transform = dock.way_in(_entry, _entry_velocity, clock)
			if clock >= Dock.DOCK_TIME:
				_go_on_to(Phase.DOCKED)
		Phase.DOCKED:
			ship.global_transform = dock.berth()
		Phase.LEAVING:
			ship.global_transform = dock.way_out(clock)
			ship.helm.throttle = 0.6 if clock > Dock.GLIDE_OUT_FROM else 0.0  # for the flames
	ship.velocity = (ship.global_position - before) / delta
	if phase == Phase.LEAVING and clock >= Dock.LEAVE_TIME:
		ship.velocity = dock.global_basis.z * Dock.EXIT_SPEED + contact.velocity()
		ship.helm.throttle = 0.0
		dock_id = 0
		_wave_timer = maxf(_wave_timer, FIRST_WAVE)
		_go_on_to(Phase.FLY)


## Somebody in the crew pressed Space.
func undock() -> void:
	if phase == Phase.DOCKED and clock >= SHORTEST_STAY:
		Game.current.ship.service()  # the reactor may have become hot in the meantime
		_go_on_to(Phase.LEAVING)


# ------------------------------------------------------------- host: hostiles

func _run_waves(delta: float) -> void:
	if Game.current.encounters.is_hunted():
		return  # nobody comes close to an angry kraken
	_wave_timer -= delta
	if _wave_timer <= 0.0:
		_wave_timer = WAVE_INTERVAL
		_send_wave(WAVES[mini(jumps, WAVES.size() - 1)][0])


func _send_wave(types: Array) -> void:
	var game := Game.current
	var room := MAX_HOSTILES - game.hostiles().size()
	var count := mini(maxi(1, roundi(types.size() * threat())), room)
	if count <= 0:
		return
	var from := _side_to_attack_from()
	for i in count:
		var at := Vector3.ZERO
		for attempt in 8:
			at = game.ship.global_position + from * randf_range(650.0, 800.0) + Vector3(randfn(0.0, 40.0), randfn(0.0, 25.0), randfn(0.0, 40.0)) * (1.0 + attempt)
			if game.universe.is_open(at, 15.0):
				break
		game.spawn(types[i % types.size()], Transform3D(Basis.looking_at(-from), at))


## They arrive together from one side, roughly ahead of the ship, but not from inside
## a space station or a titan.
func _side_to_attack_from() -> Vector3:
	var game := Game.current
	var ahead := -game.ship.global_basis.z
	var from := ahead
	for attempt in 12:
		from = (ahead + Vector3(randfn(0.0, 0.6), randfn(0.0, 0.3), randfn(0.0, 0.6)) * (1.0 + attempt * 0.4)).normalized()
		var at := game.ship.global_position + from * 725.0
		if game.contacts().all(func(c: Contact) -> bool: return not c.body is Dock or (c.body as Dock).is_clear_of(at, 120.0)):
			break
	return from


## Forgets hostiles that have lost the ship, so that they do not pile up behind it.
func _tidy_up(delta: float) -> void:
	_tidy_timer -= delta
	if _tidy_timer > 0.0:
		return
	_tidy_timer = 1.0
	var limit := LOST_TRACK_DOCKED if is_docked() else LOST_TRACK
	for contact in Game.current.hostiles():
		if contact.distance_to_ship() > limit and not contact.body is Kraken:
			Game.current.despawn(contact, false)
