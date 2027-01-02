class_name Engines
extends ShipSystem
## ENGINEER STATION, part 1: the two engines. Index 0 is port, 1 is starboard.
##
## Flying makes heat. Venting dumps it quickly but uses coolant, which refills
## with time. An engine that reaches 100 heat goes out and stays out until it has
## cooled down and the Engineer restarts it.

const NAMES: Array[String] = ["Port engine", "Starboard engine"]
## How the vents cool them, and when they can be restarted. See config.gd, where the rest of the numbers are as well.
const VENT_COOLING := Config.ENGINE_VENT_COOLING
const VENT_COOLANT := Config.ENGINE_VENT_COOLANT
const RESTART_BELOW := Config.ENGINE_RESTART_BELOW

## 0 to 100.
var heat := PackedFloat32Array([20, 20])
## 0 to 100. A worn engine gives less thrust.
var condition := PackedFloat32Array([100, 100])
## 1 while running, 0 after a flame-out.
var online := PackedByteArray([1, 1])
var venting := PackedByteArray([0, 0])
## Shared coolant tank, 0 to 100.
var coolant := 100.0


func synced() -> Array[StringName]:
	return [&"heat", &"condition", &"online", &"venting", &"coolant"]


# ------------------------------------------------------- reading the state

## Thrust from both engines together, 0 to 1.
func thrust() -> float:
	return (_thrust_of(0) + _thrust_of(1)) / 2.0


## Positive when the port engine is the weaker one.
func imbalance() -> float:
	return _thrust_of(1) - _thrust_of(0)


func can_boost() -> bool:
	return online[0] == 1 and online[1] == 1 and maxf(heat[0], heat[1]) < Config.ENGINE_NO_BOOST_FROM


## Heat gained (or lost, if negative) per second.
func heat_rate(engine: int) -> float:
	var gained := 0.0
	if online[engine]:
		gained = Config.ENGINE_HEAT + Config.ENGINE_HEAT_THROTTLE * ship.helm.effort() + (Config.ENGINE_HEAT_BOOST if ship.helm.boosting else 0.0)
	var lost := Config.ENGINE_COOLING + Config.ENGINE_COOLING_POWERED * ship.power.level(Roles.ENGINEER)
	if venting[engine] and coolant > 0.0:
		lost += VENT_COOLING
	return gained - lost


func can_restart(engine: int) -> bool:
	return online[engine] == 0 and heat[engine] < RESTART_BELOW


func _thrust_of(engine: int) -> float:
	return lerpf(0.35, 1.0, condition[engine] / 100.0) if online[engine] else 0.0


# --------------------------------------------------------------- requests

func set_vent(engine: int, open: bool) -> void:
	_set_vent.rpc_id(1, engine, open)


## Restarts every engine that is out and cool enough.
func restart() -> void:
	_restart.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _set_vent(engine: int, open: bool) -> void:
	if from_station(Roles.ENGINEER) and engine in [0, 1]:
		venting[engine] = 1 if open else 0
		changed()


@rpc("any_peer", "call_local", "reliable")
func _restart() -> void:
	if not from_station(Roles.ENGINEER):
		return
	for engine in 2:
		if can_restart(engine):
			online[engine] = 1
	changed()


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	var level := ship.power.level(Roles.ENGINEER)
	if ship.power.is_off(Roles.ENGINEER):
		venting = PackedByteArray([0, 0])
	var vents_open := false
	for engine in 2:
		heat[engine] = clampf(heat[engine] + heat_rate(engine) * delta, 0.0, 100.0)
		if venting[engine] and coolant > 0.0:
			vents_open = true
			coolant = maxf(0.0, coolant - VENT_COOLANT * delta)
		if online[engine]:
			if heat[engine] > Config.ENGINE_WEARS_ABOVE:
				condition[engine] = maxf(0.0, condition[engine] - Config.ENGINE_WEAR * delta)
			if heat[engine] >= 100.0:
				_flame_out(engine)
	if not vents_open:
		coolant = minf(100.0, coolant + (Config.ENGINE_REFILL + Config.ENGINE_REFILL_POWERED * level) * delta)


## Host only: repairs an engine.
func repair(engine: int, amount: float) -> void:
	condition[engine] = clampf(condition[engine] + amount, 0.0, 100.0)


## Host only: hits on the stern damage one of the engines too.
func shake_up(damage: float) -> void:
	var engine := randi() % 2
	condition[engine] = maxf(0.0, condition[engine] - damage * Config.ENGINE_DAMAGE)


func on_vacated(role: int) -> void:
	if role == Roles.ENGINEER:
		venting = PackedByteArray([0, 0])


func on_arrival() -> void:
	for engine in 2:
		heat[engine] = minf(heat[engine], 40.0)
		online[engine] = 1


func on_docked() -> void:
	heat.fill(0.0)
	condition.fill(100.0)
	online.fill(1)
	coolant = 100.0


func _flame_out(engine: int) -> void:
	online[engine] = 0
	condition[engine] = maxf(0.0, condition[engine] - 12.0)
	Game.current.broadcast(Game.current, &"play_sound", ["breaker"])
	changed()
