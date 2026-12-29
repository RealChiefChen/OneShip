class_name Mission
extends SyncedNode
## The journey home: find the jump gate, fly into it, jump, repeat. The host runs
## this and everyone else watches it.

enum Phase {
	SEARCH,  ## The gate has not been scanned yet. It works anyway if the ship flies in.
	TRAVEL,  ## The gate is known. Fly there.
	CHARGE,  ## Inside the gate, charging the jump drive. Skipped if CHARGE_TIME is 0.
	JUMP,    ## Jumping to the next sector. Nothing can hurt the ship any more.
	WON,
	LOST,
}

const SECTORS := 4
## Seconds that the ship has to stay inside the gate to charge the jump drive, with
## the helm at 100% power. At 0 it jumps as soon as it is inside, so the ambush at
## the gate never comes.
const CHARGE_TIME := 0.0
## How long the jump itself takes, while the screen turns white.
const JUMP_TIME := 2.6
const FIRST_WAVE := 16.0
const WAVE_INTERVAL := 38.0
const MAX_HOSTILES := 100

## Who attacks in each sector: [regular waves, ambush at the gate].
const WAVES: Array = [
	[["drone", "drone", "drone"], ["drone", "drone", "drone", "drone"]],
	[["drone", "drone", "raider"], ["raider", "raider", "drone", "drone"]],
	[["raider", "raider", "drone", "drone"], ["gunship", "raider", "drone", "drone"]],
	[["gunship", "raider", "drone", "drone"], ["gunship", "gunship", "raider", "drone", "drone"]],
]

var phase := Phase.SEARCH
var sector := 1
## How far the jump drive is charged, 0 to 1.
var charge := 0.0
var kills := 0
## Mission time in seconds.
var elapsed := 0.0
var gate_id := 0

var _wave_timer := FIRST_WAVE
var _ambush_sent := false
var _jump_timer := 0.0


func synced() -> Array[StringName]:
	return [&"phase", &"sector", &"charge", &"kills", &"elapsed", &"gate_id"]


func is_over() -> bool:
	return phase == Phase.WON or phase == Phase.LOST


## What the crew should do next: [role that has to act, text].
func objective() -> Array:
	var game := Game.current
	var gate := game.contact(gate_id)
	match phase:
		Phase.SEARCH:
			return [Roles.COMMS, "Scan the gate beacon to find the way out"]
		Phase.TRAVEL:
			if gate == null:
				return [Roles.NONE, ""]
			if not game.ship.sensors.nav_targets.has(gate_id) and gate.distance_to_ship() > 400.0:
				return [Roles.COMMS, "Send the jump gate's position to the helm"]
			return [Roles.PILOT, "Fly into the jump gate"]
		Phase.CHARGE:
			if game.ship.power.is_off(Roles.PILOT):
				return [Roles.POWER, "The jump drive runs on the helm's power. Give the helm some"]
			return [Roles.PILOT, "Hold inside the gate while the drive charges: %d%%" % floori(charge * 100.0)]
		Phase.JUMP:
			return [Roles.NONE, "Jumping…"]
	return [Roles.NONE, ""]


## How strong the opposition is. Small crews face fewer and weaker attackers.
func threat() -> float:
	var for_crew: float = [0.4, 0.4, 0.5, 0.62, 0.74, 0.85][clampi(Net.crew.size(), 0, 5)]
	return for_crew * [0.7, 0.7, 1.0, 1.2][Net.difficulty]


func damage_scale() -> float:
	return lerpf(0.6, 1.0, threat())


# --------------------------------------------------------- host: the story

func begin() -> void:
	_enter_sector(1)


func simulate(delta: float) -> void:
	if is_over():
		return
	elapsed += delta
	if phase == Phase.JUMP:
		_jump_timer -= delta
		if _jump_timer <= 0.0:
			if sector >= SECTORS:
				phase = Phase.WON
				Game.current.end_mission(true)
			else:
				_enter_sector(sector + 1)
		return

	var gate := Game.current.contact(gate_id)
	if gate == null:
		return
	if phase == Phase.SEARCH and Game.current.ship.sensors.is_identified(gate):
		phase = Phase.TRAVEL
	if phase in [Phase.SEARCH, Phase.TRAVEL] and gate.distance_to_ship() < JumpGate.RADIUS:
		if CHARGE_TIME > 0.0:
			_start_charging()
		else:
			_jump()
	elif phase == Phase.CHARGE:
		_charge_drive(gate, delta)
	if phase != Phase.JUMP:
		_run_waves(delta)


func ship_lost() -> void:
	phase = Phase.LOST
	Game.current.end_mission(false)


func _start_charging() -> void:
	phase = Phase.CHARGE
	if not _ambush_sent:
		_ambush_sent = true
		_send_wave(WAVES[sector - 1][1])
		Game.current.ship.intercom.notice("Jump drive charging. Hostiles closing in!")


func _charge_drive(gate: Contact, delta: float) -> void:
	if gate.distance_to_ship() > JumpGate.RADIUS * 1.15:
		phase = Phase.TRAVEL if Game.current.ship.sensors.is_identified(gate) else Phase.SEARCH
		return
	charge += delta / CHARGE_TIME * Game.current.ship.power.level(Roles.PILOT)
	if charge >= 1.0:
		_jump()


func _jump() -> void:
	charge = 1.0
	phase = Phase.JUMP
	_jump_timer = JUMP_TIME
	Game.current.broadcast(Game.current, &"start_jump", [])


func _enter_sector(number: int) -> void:
	sector = number
	phase = Phase.SEARCH
	charge = 0.0
	_ambush_sent = false
	_wave_timer = FIRST_WAVE
	var game := Game.current
	game.broadcast(game, &"enter_sector", [number, randi()])
	var gate_facing := Basis.looking_at(game.sector.gate_position.normalized())
	gate_id = game.spawn("jump_gate", Transform3D(gate_facing, game.sector.gate_position)).id
	_drop_supplies()
	game.ship.intercom.notice("Sector %d of %d. Gate beacon detected." % [number, SECTORS], Roles.COMMS)


## Hides three supply pods off to the sides of the route.
func _drop_supplies() -> void:
	var gate := Game.current.sector.gate_position
	var sideways := gate.normalized().cross(Vector3.UP)
	for i in 3:
		var at := gate * randf_range(0.2 + i * 0.22, 0.34 + i * 0.22)
		at += sideways * randf_range(140.0, 330.0) * (1.0 if randf() < 0.5 else -1.0) + Vector3.UP * randf_range(-90.0, 90.0)
		Game.current.spawn("supply_pod", Transform3D(Basis.IDENTITY, at), {"contents": i})


func _run_waves(delta: float) -> void:
	_wave_timer -= delta
	if _wave_timer <= 0.0:
		_wave_timer = WAVE_INTERVAL
		_send_wave(WAVES[sector - 1][0])


func _send_wave(types: Array) -> void:
	var game := Game.current
	var room := MAX_HOSTILES - game.hostiles().size()
	var count := mini(maxi(1, roundi(types.size() * threat())), room)
	if count <= 0:
		return
	# Arrive together from one side, roughly ahead of the ship.
	var ahead := -game.ship.global_basis.z
	var from := (ahead + Vector3(randfn(0.0, 0.6), randfn(0.0, 0.3), randfn(0.0, 0.6))).normalized()
	for i in count:
		var at := game.ship.global_position + from * randf_range(650.0, 800.0) + Vector3(randfn(0.0, 40.0), randfn(0.0, 25.0), randfn(0.0, 40.0))
		game.spawn(types[i % types.size()], Transform3D(Basis.looking_at(-from), at))
