class_name Shields
extends ShipSystem
## GUNNER STATION, part 1: the shields.
##
## There are four shields, one per side, numbered like PlayerShip's facings.
## The Gunner can shift strength towards one side, or lower the shields: they
## then stop nothing but recharge faster, and the guns fire faster as well.

## How strong they are, and how they are shared out. config.gd explains all of these. Some of every hit
## leaks through even a full shield, so there is always something for the Engineer to mend.
const CAPACITY := maxf(Config.SHIELD_CAPACITY, 1.0)
const RECHARGE := Config.SHIELD_RECHARGE
const LEAK := Config.SHIELD_LEAK
const FOCUS_STEP := Config.SHIELD_FOCUS_STEP
const FOCUS_MIN := Config.SHIELD_FOCUS_MIN

## Current strength of each side.
var charge := PackedFloat32Array([CAPACITY / 4.0, CAPACITY / 4.0, CAPACITY / 4.0, CAPACITY / 4.0])
## Share of the total given to each side. Adds up to 1.
var focus := PackedFloat32Array([0.25, 0.25, 0.25, 0.25])
var raised := true


func synced() -> Array[StringName]:
	return [&"charge", &"focus", &"raised"]


## The most a side can hold at the moment.
func limit(facing: int) -> float:
	return focus[facing] * CAPACITY


# --------------------------------------------------------------- requests

func strengthen(facing: int) -> void:
	_strengthen.rpc_id(1, facing)


func balance() -> void:
	_balance.rpc_id(1)


func toggle() -> void:
	_toggle.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _strengthen(facing: int) -> void:
	if not from_station(Roles.GUNNER) or facing < 0 or facing > 3:
		return
	var gained := 0.0
	for side in 4:
		if side != facing:
			var given := clampf(focus[side] - FOCUS_MIN, 0.0, FOCUS_STEP / 3.0)
			focus[side] -= given
			gained += given
	focus[facing] += gained
	_move_excess()
	changed()


@rpc("any_peer", "call_local", "reliable")
func _balance() -> void:
	if from_station(Roles.GUNNER):
		focus = PackedFloat32Array([0.25, 0.25, 0.25, 0.25])
		_move_excess()
		changed()


@rpc("any_peer", "call_local", "reliable")
func _toggle() -> void:
	if from_station(Roles.GUNNER):
		raised = not raised
		changed()


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	var pool := RECHARGE * ship.power.level(Roles.GUNNER) * delta
	if not raised:
		pool *= Config.SHIELD_RECHARGE_LOWERED
	_fill(pool)


## Host only: soaks up damage and returns whatever got through.
func absorb(facing: int, amount: float) -> float:
	if not raised:
		return amount
	var soaked := minf(charge[facing], amount * (1.0 - LEAK))
	charge[facing] -= soaked
	return amount - soaked


func on_arrival() -> void:
	_fill(CAPACITY * 0.5)


func on_docked() -> void:
	_fill(CAPACITY)


## Strength above a side's limit flows to the sides that have room.
func _move_excess() -> void:
	var excess := 0.0
	for side in 4:
		if charge[side] > limit(side):
			excess += charge[side] - limit(side)
			charge[side] = limit(side)
	_fill(excess)


func _fill(amount: float) -> void:
	var room := 0.0
	for side in 4:
		room += maxf(0.0, limit(side) - charge[side])
	if room <= 0.0:
		return
	var share := minf(1.0, amount / room)
	for side in 4:
		charge[side] += maxf(0.0, limit(side) - charge[side]) * share
