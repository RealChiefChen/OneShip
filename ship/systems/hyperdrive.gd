class_name Hyperdrive
extends ShipSystem
## ENGINEER STATION, part 3: the hyperdrive.
##
## It takes the ship very far away in an instant, the way the nose points. First it
## has to charge for a full minute, and it only does that while the Engineer has 100%
## power or more. With less it waits, but it keeps what it has.

## How far a jump goes, in kilometers.
const RANGE := 10000.0
## Seconds that it charges.
const CHARGE_TIME := 60.0

## Whether the Engineer has switched it on.
var charging := false
## 0 to 1. At 1 the ship can jump.
var charge := 0.0


func synced() -> Array[StringName]:
	return [&"charging", &"charge"]


func is_ready() -> bool:
	return charge >= 1.0


## Whether the Engineer has enough power for it.
func has_full_power() -> bool:
	return ship.power.level(Roles.ENGINEER) > 0.999


func seconds_left() -> float:
	return (1.0 - charge) * CHARGE_TIME


# --------------------------------------------------------------- requests

## Starts charging, or stops again. Jumps once it is charged.
func press() -> void:
	_press.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _press() -> void:
	var mission := Game.current.mission
	if not from_station(Roles.ENGINEER) or mission.is_over() or mission.is_safe():
		return
	if is_ready():
		charge = 0.0
		mission.hyperjump(RANGE)
	else:
		charging = not charging
	changed()


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	if not charging or not has_full_power():
		return
	charge = minf(1.0, charge + delta / CHARGE_TIME)
	if is_ready():
		charging = false
		Game.current.broadcast(Game.current, &"play_sound", ["attention"])
		changed()
