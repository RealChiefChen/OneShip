class_name Hyperdrive
extends ShipSystem
## ENGINEER STATION, part 3: the hyperdrive.
##
## It takes the ship very far away in an instant, the way the nose points. It charges all by
## itself, and starts over after every jump. How fast it does that depends on how much power the
## Engineer has. Without any it waits, but it keeps what it has.

## How far a jump goes, in kilometers, and how long it takes to charge. See config.gd.
const RANGE := Config.HYPERDRIVE_RANGE
const CHARGE_TIME := maxf(Config.HYPERDRIVE_CHARGE_TIME, 0.001)

## 0 to 1. At 1 the ship can jump.
var charge := 0.0


func synced() -> Array[StringName]:
	return [&"charge"]


func is_ready() -> bool:
	return charge >= 1.0


## Seconds until it can jump if nobody changes the power, or infinite without any.
func seconds_left() -> float:
	var level := ship.power.level(Roles.ENGINEER)
	return (1.0 - charge) * CHARGE_TIME / level if level > 0.0 else INF


# --------------------------------------------------------------- requests

## Jumps, if it is charged.
func jump() -> void:
	_jump.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _jump() -> void:
	var mission := Game.current.mission
	if not from_station(Roles.ENGINEER) or not is_ready() or mission.is_over() or mission.is_safe():
		return
	charge = 0.0
	mission.hyperjump(RANGE)
	changed()


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	if is_ready():
		return
	charge = minf(1.0, charge + ship.power.level(Roles.ENGINEER) * delta / CHARGE_TIME)
	if is_ready():
		Game.current.broadcast(Game.current, &"play_sound", ["attention"])
		changed()
