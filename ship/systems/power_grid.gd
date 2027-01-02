class_name PowerGrid
extends ShipSystem
## POWER STATION: the reactor, and how its output is shared between the roles.
##
## Power is counted in pips, the bars that everyone sees. Six run a role at 100%, but
## there are never enough for everyone. Two more get 125% and 150% out of it, which
## strains its breaker. A role with none is switched off: nothing at that station
## works. The reactor can be pushed past 100% for more pips, which heats it up;
## Power's own share feeds the cooling. If the reactor reaches 100 heat it shuts
## down and has to be restarted by typing a code.
##
## Every other station can also help itself, one pip at a time, to Power's share.

const MAX_PIPS := 8
## Pips for a role to run at 100%. Any more strain its breaker until it trips.
const SAFE_PIPS := 6
## What each pip above that adds.
const EXTRA_PER_PIP := 0.25
## What the reactor makes, how hot it gets, and how much the breakers put up with. config.gd explains all
## of these.
const SUPPLY_AT_FULL := Config.POWER_SUPPLY
const SUPPLY_BACKUP := Config.POWER_BACKUP
const EMERGENCY_LEVEL := Config.POWER_EMERGENCY
const OUTPUT_MIN := Config.POWER_OUTPUT_MIN
const OUTPUT_MAX := Config.POWER_OUTPUT_MAX
const OUTPUT_STEP := Config.POWER_OUTPUT_STEP
const STRAIN_PER_PIP := Config.POWER_STRAIN
const STRAIN_RECOVERY := Config.POWER_STRAIN_RECOVERY
const COOLING := Config.POWER_COOLING
const COOLING_PER_PIP := Config.POWER_COOLING_PER_BAR
const RESTART_BELOW := Config.POWER_RESTART_BELOW

## Pips given to each role, in the order of Roles.
var pips := PackedInt32Array(Config.POWER_AT_START)
## Reactor output in percent.
var output := 100
## Reactor heat, 0 to 100.
var heat := 25.0
var scrammed := false
## Breaker strain for each role, 0 to 100.
var strain := PackedFloat32Array([0, 0, 0, 0, 0])
## A tripped breaker's reset code, made of the letters U, D, L and R. Empty
## while the breaker is fine.
var codes := PackedStringArray(["", "", "", "", ""])
var restart_code := ""


func synced() -> Array[StringName]:
	return [&"pips", &"output", &"heat", &"scrammed", &"strain", &"codes", &"restart_code"]


# ------------------------------------------------------- reading the state

## How well a role's equipment works: 1.0 is normal, up to 1.5 with extra power, and
## 0.0 when it is switched off. Every other system multiplies by this.
func level(role: int) -> float:
	if is_tripped(role) and not is_off(role):
		return EMERGENCY_LEVEL
	return share_of(pips[role]) * coverage()


## What this many pips get out of a role, as a share of 100%.
static func share_of(count: int) -> float:
	return count / float(SAFE_PIPS) if count <= SAFE_PIPS else 1.0 + (count - SAFE_PIPS) * EXTRA_PER_PIP


## True for a role that gets no pips at all. Its station does nothing until it
## has some again. (Power's own station keeps working, but the cooling stops.)
func is_off(role: int) -> bool:
	return pips[role] <= 0


## Whether this role could take a pip from Power's share.
func can_take(role: int) -> bool:
	return role >= 0 and role != Roles.POWER and pips[Roles.POWER] > 0 and pips[role] < MAX_PIPS


func is_tripped(role: int) -> bool:
	return not codes[role].is_empty()


func supply() -> int:
	return SUPPLY_BACKUP if scrammed else roundi(SUPPLY_AT_FULL * output / 100.0)


func demand() -> int:
	var total := 0
	for amount in pips:
		total += amount
	return total


## The share of the requested power that is really there. Below 1.0 the ship is
## in a brownout and every role gets proportionally less.
func coverage() -> float:
	return minf(1.0, supply() / maxf(demand(), 1.0))


## Heat gained (or lost, if negative) per second.
func heat_rate() -> float:
	if scrammed:
		return -Config.POWER_COOLING_DOWN
	var heating := Config.POWER_HEATING * pow(output / 100.0, 2.0)
	var cooling := COOLING + COOLING_PER_PIP * pips[Roles.POWER]
	return heating - cooling


# --------------------------------------------------------------- requests

func add_pip(role: int) -> void:
	_change_pips.rpc_id(1, role, 1)


func remove_pip(role: int) -> void:
	_change_pips.rpc_id(1, role, -1)


## Moves one pip from Power's own share to whoever asks. For every other station.
func take_pip() -> void:
	_take_pip.rpc_id(1)


func change_output(steps: int) -> void:
	_change_output.rpc_id(1, steps)


## Sends a finished code: a role to reset its breaker, or -1 for the reactor.
func enter_code(target: int, code: String) -> void:
	_enter_code.rpc_id(1, target, code)


@rpc("any_peer", "call_local", "reliable")
func _change_pips(role: int, step: int) -> void:
	if not from_station(Roles.POWER) or role < 0 or role >= Roles.COUNT:
		return
	if step > 0 and pips[role] < MAX_PIPS and demand() < supply():
		pips[role] += 1
	elif step < 0 and pips[role] > 0:
		pips[role] -= 1
	changed()


@rpc("any_peer", "call_local", "reliable")
func _take_pip() -> void:
	var role := Net.role_of(multiplayer.get_remote_sender_id())
	if can_take(role):
		pips[Roles.POWER] -= 1
		pips[role] += 1
		changed()


@rpc("any_peer", "call_local", "reliable")
func _change_output(steps: int) -> void:
	if from_station(Roles.POWER) and not scrammed:
		output = clampi(output + signi(steps) * OUTPUT_STEP, OUTPUT_MIN, OUTPUT_MAX)
		changed()


@rpc("any_peer", "call_local", "reliable")
func _enter_code(target: int, code: String) -> void:
	if not from_station(Roles.POWER) or code.is_empty():
		return
	if target == -1:
		if scrammed and heat < RESTART_BELOW and code == restart_code:
			scrammed = false
			output = 100
			restart_code = ""
	elif target >= 0 and target < Roles.COUNT and code == codes[target]:
		codes[target] = ""
		strain[target] = 0.0
	changed()


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	heat = clampf(heat + heat_rate() * delta, 0.0, 100.0)
	if heat >= 100.0 and not scrammed:
		scrammed = true
		restart_code = _new_code(Config.POWER_CODE_REACTOR)
		Game.current.broadcast(Game.current, &"play_sound", ["breaker"])
		changed()
	for role in Roles.COUNT:
		if is_tripped(role):
			continue
		if pips[role] > SAFE_PIPS and not scrammed:
			strain[role] += (pips[role] - SAFE_PIPS) * STRAIN_PER_PIP * delta
			if strain[role] >= 100.0:
				trip(role)
		else:
			strain[role] = maxf(0.0, strain[role] - STRAIN_RECOVERY * delta)


## Host only: cuts the power to one role until its code is typed in.
func trip(role: int) -> void:
	if is_tripped(role):
		return
	codes[role] = _new_code(Config.POWER_CODE)
	Game.current.broadcast(Game.current, &"play_sound", ["breaker"])
	changed()


## Host only: damage to the hull can knock out a breaker.
func surge(damage: float) -> void:
	if randf() < damage * Config.POWER_SURGE:
		trip(randi_range(Roles.PILOT, Roles.COMMS))


func on_arrival() -> void:
	heat = minf(heat, 40.0)


func on_docked() -> void:
	heat = 0.0
	if scrammed:
		scrammed = false
		output = 100
	restart_code = ""
	strain.fill(0.0)
	codes.fill("")


func _new_code(length: int) -> String:
	var code := ""
	for i in length:
		code += "UDLR"[randi() % 4]
	return code
