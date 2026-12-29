class_name DamageControl
extends ShipSystem
## ENGINEER STATION, part 2: the hull.
##
## The hull has four sections. If any one of them reaches zero the ship is lost,
## so the crew has to turn, shield and repair to protect the weakest side.
## The Engineer picks what to work on and times each weld. The two engines can be
## repaired the same way.
##
## Every weld in a row makes the torch move faster, and a faster torch repairs
## more. A miss puts it back to normal. When something is as good as new, the
## torch moves on to the next broken thing by itself.

## Things that can be repaired: the four hull sections (numbered like
## PlayerShip's facings), then the two engines.
const TARGETS: Array[String] = ["Fore hull", "Aft hull", "Port hull", "Starboard hull", "Port engine", "Starboard engine"]
const WELD_GOOD := 4.0
const WELD_PERFECT := 7.0
## How much faster the torch gets with each weld, and the fastest it can be.
const TORCH_STEP := 0.10
const TORCH_MAX := 100.0
## Slow repair per second on the chosen target, even without welding.
const STEADY_REPAIR := 0.7
## The fastest the host will accept welds, in seconds.
const WELD_INTERVAL := 0.05
## Anything below this counts as broken.
const WHOLE := 99.5

## Health of each hull section, 0 to 100.
var sections := PackedFloat32Array([100, 100, 100, 100])
## What the Engineer is working on: an index into TARGETS.
var assigned := 0
## How fast the torch is: 1 is normal. Welds repair this many times as much.
var torch := 1.0
## Total repaired during the mission, for the results screen.
var repaired := 0.0

var _last_weld := -10.0
## True while the chosen target needs nothing more, unless the Engineer picked it
## by hand. The torch then goes to whatever is broken.
var _done := true


func synced() -> Array[StringName]:
	return [&"sections", &"assigned", &"torch", &"repaired"]


# ------------------------------------------------------- reading the state

func weakest() -> int:
	var lowest := 0
	for i in sections.size():
		if sections[i] < sections[lowest]:
			lowest = i
	return lowest


## Health of anything in TARGETS.
func health_of(target: int) -> float:
	return sections[target] if target < 4 else ship.engines.condition[target - 4]


## What one weld repairs at the moment, in percent.
func weld_amount(perfect: bool) -> float:
	return (WELD_PERFECT if perfect else WELD_GOOD) * torch * ship.power.level(Roles.ENGINEER)


## The first broken thing after this one in the list, or -1 if there is none.
func next_broken(after: int) -> int:
	for step in range(1, TARGETS.size()):
		var target := (after + step) % TARGETS.size()
		if health_of(target) < WHOLE:
			return target
	return -1


func is_ship_lost() -> bool:
	return sections[weakest()] <= 0.0


# --------------------------------------------------------------- requests

func assign(target: int) -> void:
	_assign.rpc_id(1, target)


func weld(perfect: bool) -> void:
	_weld.rpc_id(1, perfect)


## The Engineer struck outside the lit zone.
func miss() -> void:
	_miss.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _assign(target: int) -> void:
	if from_station(Roles.ENGINEER) and target >= 0 and target < TARGETS.size():
		assigned = target
		_done = false
		changed()


@rpc("any_peer", "call_local", "reliable")
func _weld(perfect: bool) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if from_station(Roles.ENGINEER) and now - _last_weld >= WELD_INTERVAL:
		_last_weld = now
		repair(assigned, weld_amount(perfect))
		torch = minf(TORCH_MAX, torch + TORCH_STEP)
		changed()


@rpc("any_peer", "call_local", "reliable")
func _miss() -> void:
	if from_station(Roles.ENGINEER):
		torch = 1.0
		changed()


func on_vacated(role: int) -> void:
	if role == Roles.ENGINEER:
		torch = 1.0


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	if Net.holder_of(Roles.ENGINEER) != 0:
		repair(assigned, STEADY_REPAIR * ship.power.level(Roles.ENGINEER) * delta)
	if _done:
		_move_on()


## Goes to the next broken thing. If nothing is, this waits until something is.
func _move_on() -> void:
	var next := next_broken(assigned)
	if health_of(assigned) < WHOLE:
		_done = false  # it was damaged again in the meantime
	elif next >= 0:
		assigned = next
		_done = false
		changed()


## Host only.
func repair(target: int, amount: float) -> void:
	var before := health_of(target)
	if target < 4:
		sections[target] = minf(100.0, sections[target] + amount)
	else:
		ship.engines.repair(target - 4, amount)
	repaired += health_of(target) - before
	if target == assigned and before < 100.0 and health_of(target) >= 100.0:
		_done = true


## Host only.
func damage(facing: int, amount: float) -> void:
	var before := sections[facing]
	sections[facing] = maxf(0.0, before - amount)
	if before >= 35.0 and sections[facing] < 35.0:
		ship.intercom.notice("%s is CRITICAL." % TARGETS[facing], Roles.ENGINEER, true)
