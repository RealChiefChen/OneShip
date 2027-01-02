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
	DOCKED,   ## Inside, until everybody in the crew has pressed Space.
	LEAVING,  ## On the way out again.
	LOST,
}

## Seconds that the ship has to stay inside a gate to charge the jump drive, with the
## helm at 100% power. At 0 it jumps as soon as it is inside.
const CHARGE_TIME := 0.0
## How long a jump takes, while the screen turns white.
const JUMP_TIME := 2.6
## How long the crew has to enjoy the view before Space sends them off again.
const SHORTEST_STAY := 1.0

var phase := Phase.FLY
## Seconds since this phase began.
var clock := 0.0
## How far the jump drive is charged, 0 to 1.
var charge := 0.0
## The gate that the ship is in, or 0.
var gate_id := 0
## The station or titan that has the ship, or 0. And in which of its docking bays.
var dock_id := 0
var bay := 0
## For the results screen.
var jumps := 0
var visits := 0
var kills := 0
var distance := 0.0
## Whether it was the kraken that got the ship in the end.
var eaten := false
## The job that the captain has taken for the ship, what it is called, and how far the crew is with it. Or
## nothing. See Job.
var job := ""
var job_name := ""
var job_progress := ""
## How many jobs the crew has done.
var jobs_done := 0
## Mission time in seconds.
var elapsed := 0.0

## The same as `clock`, but it runs evenly for everyone. For animations.
var shown_clock := 0.0

## Where the jump leads, which way the ship will be facing, and what takes it there.
var _target: Place
var _target_facing := Basis.IDENTITY
var _target_way := Chart.Way.START
## How the ship came in, as seen from the station.
var _entry := Transform3D.IDENTITY
var _entry_velocity := Vector3.ZERO
var _shown_phase := Phase.FLY
## Host only: the job, and how much of it is done. The same for those that the captain has given back:
## id -> how much. If they take one again, it goes on from there.
var _job: Job
var _done := 0.0
var _left_behind := {}


func synced() -> Array[StringName]:
	return [&"phase", &"clock", &"charge", &"gate_id", &"dock_id", &"bay", &"jumps", &"visits", &"kills", &"distance", &"eaten", &"elapsed", &"job", &"job_name", &"job_progress", &"jobs_done"]


## Before all others, so that nobody sees a new phase together with the clock of the last one. The doors
## of a station would be shut for a moment when the ship comes in, for example.
func _init() -> void:
	process_priority = -1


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


## The docking bay that has the ship, or null.
func docking_bay() -> Bay:
	var contact := Game.current.contact(dock_id)
	return (contact.body as Dock).bays[bay] if contact else null


## Nothing can hurt the ship while it is jumping or in a station.
func is_safe() -> bool:
	return phase == Phase.JUMP or is_docked()


## How strong the opposition is. Small crews face fewer and weaker attackers.
func threat() -> float:
	var for_crew: float = [0.4, 0.4, 0.5, 0.62, 0.74, 0.85][clampi(Net.crew.size(), 0, 5)]
	return for_crew * [0.7, 0.7, 1.0, 1.2][Net.difficulty]


func damage_scale() -> float:
	return lerpf(0.6, 1.0, threat())


## Our job and how far we are with it, in one line. Nothing if there is none.
func job_line() -> String:
	return "%s   (%s)" % [job_name, job_progress] if job_progress else job_name


# --------------------------------------------------------- host: flying around

func begin() -> void:
	var game := Game.current
	game.universe.world_seed = Net.world_number()
	var start := game.universe.start_at_cluster() if Net.meet.has("cluster") else game.universe.start()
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
			var meters := Game.current.ship.helm.speed() * delta
			distance += meters
			count(Job.Task.FLY, meters / Place.KILOMETER)
			_look_for_gates(delta)
			if phase == Phase.FLY:
				_look_for_docks(delta)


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
	_go_on_to(Phase.FLY)
	Game.current.encounters.leave_behind()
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
	Game.current.broadcast(Game.current, &"start_jump", [way])


# ------------------------------------------------------------- host: docking

func _look_for_docks(delta: float) -> void:
	var ship := Game.current.ship
	for contact in Game.current.contacts():
		# A titan that is shooting at the ship does not take it in.
		var entered: Bay = (contact.body as Dock).bay_entered_by(ship, delta) if contact.body is Dock and contact.kind != Contact.Kind.HOSTILE else null
		if entered:
			var into_bay := entered.global_transform.affine_inverse()
			_entry = into_bay * ship.global_transform
			_entry_velocity = into_bay.basis * (ship.velocity - contact.velocity())
			dock_id = contact.id
			bay = entered.number
			visits += 1
			if contact.setup.has("site"):  # a titan does not stay where it is
				Game.current.chart.visit(contact.setup.site)
			ship.helm.hand_over()
			ship.service()
			_go_on_to(Phase.DOCKING)
			return


func _stay_docked(delta: float) -> void:
	var ship := Game.current.ship
	var here := docking_bay()
	var before := ship.global_position
	match phase:
		Phase.DOCKING:
			ship.global_transform = here.way_in(_entry, _entry_velocity, clock)
			if clock >= Bay.DOCK_TIME:
				_go_on_to(Phase.DOCKED)
		Phase.DOCKED:
			ship.global_transform = here.berth()
		Phase.LEAVING:
			ship.global_transform = here.way_out(clock)
			ship.helm.throttle = 0.6 if clock > Bay.GLIDE_OUT_FROM else 0.0  # for the flames
	ship.velocity = (ship.global_position - before) / delta
	if phase == Phase.LEAVING and clock >= Bay.LEAVE_TIME:
		ship.helm.carried = here.dock.contact.velocity()
		ship.velocity = here.global_basis.z * Bay.EXIT_SPEED + ship.helm.carried
		ship.helm.throttle = 0.0
		dock_id = 0
		_go_on_to(Phase.FLY)


## Everybody in the crew is ready. See ShoreLeave.queue_up().
func undock() -> void:
	if phase == Phase.DOCKED and clock >= SHORTEST_STAY:
		Game.current.ship.service()  # the reactor may have become hot in the meantime
		_go_on_to(Phase.LEAVING)


# ------------------------------------------------------------- host: the job

## The captain has picked something from the board in the bar. The ship has one job at a time.
func take_job(new_job: Job) -> void:
	drop_job()
	_job = new_job
	_done = _left_behind.get(_job.id, 0.0)
	job = _job.id
	job_name = _job.name
	job_progress = _job.progress(_done)


func drop_job() -> void:
	if _job:
		_left_behind[_job.id] = _done
	_job = null
	job = ""
	job_name = ""
	job_progress = ""
	Game.current.systems_changed = true


## The type of ship that the job is about, or nothing. See Encounters.spawn_patrol().
func wanted() -> String:
	return _job.target if _job else ""


## The crew has destroyed something.
func count_kill(what: Contact) -> void:
	kills += 1
	match what.scene_key:
		"kraken":
			count(Job.Task.KRAKEN)
		"drone_nest":
			count(Job.Task.NEST)
		_:
			count(Job.Task.SHIP, 1.0, what.scene_key)


## The crew has done something. If that is what its job is about, it has come a bit further. And when
## there is nothing left to do, the ship does not have that job any more.
func count(task: Job.Task, amount := 1.0, target := "") -> void:
	if _job == null or _job.task != task or _job.target != target:
		return
	_done += amount
	var is_done := _done >= _job.amount
	job_progress = _job.progress(_done)
	if is_done or task != Job.Task.FLY:
		Game.current.broadcast(self, &"_tell_progress", [job_name, "" if is_done else job_progress])
	if is_done:
		jobs_done += 1
		drop_job()
		_left_behind.clear()  # from now on, there are other jobs on the boards


@rpc("authority", "reliable")
func _tell_progress(name_: String, progress: String) -> void:
	if progress.is_empty():
		Game.current.hud.announce("Job done", name_, "There are more in every space bar", Job.COLOR)
	else:
		Game.current.hud.show_progress(name_, progress)
