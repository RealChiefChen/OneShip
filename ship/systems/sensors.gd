class_name Sensors
extends ShipSystem
## COMMS STATION: sensors.
##
## Everything out there starts as an unknown blip. Comms selects one and keeps
## the dial tuned to its drifting signal until the scan is done. That reveals
## what it is, puts it on the Gunner's tracker, makes hits on it count for more,
## and is the only way to find jump gates and space stations: they send out a beacon,
## but a beacon does not tell what it is or where. Titans and the kraken are so large that
## their echo comes back from much farther away than that of anything else. Comms can then
## mark all of them for the Pilot or the Gunner, as many contacts at once as they like.

## How far they reach, how long a scan takes, and how many pings there can be. config.gd explains all of these.
const BASE_RANGE := Config.SENSOR_RANGE
const POWERED_RANGE := Config.SENSOR_RANGE_POWERED
const HUGE_RANGE := Config.SENSOR_RANGE_HUGE
const SCAN_TIME := maxf(Config.SCAN_TIME, 0.001)
const TOLERANCE := maxf(Config.SCAN_TOLERANCE, 0.001)
const MOST_PINGS := maxi(Config.PINGS_AT_ONCE, 1)
const PING_REACHED := Config.PING_REACHED
const PING_TIME := Config.PING_TIME
## How far they reach with all the power that there can be.
const FARTHEST := BASE_RANGE + POWERED_RANGE * (1.0 + (PowerGrid.MAX_PIPS - PowerGrid.SAFE_PIPS) * PowerGrid.EXTRA_PER_PIP)

## Id of the contact being scanned, or 0.
var scan_target := 0
## Where Comms has set the dial.
var tuning := 0.5
## Where the signal is right now.
var signal_position := 0.5
## Ids of the contacts marked for the Pilot, in the order they were sent.
var nav_targets := PackedInt32Array()
## Ids of the contacts marked for the Gunner, in the order they were sent.
var fire_targets := PackedInt32Array()
## Places that Comms has pointed out to the Pilot. There does not have to be anything there.
## number -> [cell, inside, when it was sent]. The numbers run from 1 to MOST_PINGS.
var pings := {}
## contact id -> scan progress, 0 to 1.
var progress := {}
## Ids of everything that has been scanned.
var identified := PackedInt32Array()

var _time := 0.0


func synced() -> Array[StringName]:
	return [&"scan_target", &"signal_position", &"nav_targets", &"fire_targets", &"pings", &"progress", &"identified"]


# ------------------------------------------------------- reading the state

func has_power() -> bool:
	return not ship.power.is_off(Roles.COMMS)


func detection_range() -> float:
	return BASE_RANGE + POWERED_RANGE * ship.power.level(Roles.COMMS) if has_power() else 0.0


## Beacons can be picked up from far away. Anything else has to be in range. Without
## power the sensors pick up nothing.
func can_detect(contact: Contact) -> bool:
	if contact.is_beacon():
		return has_power()
	return has_power() and contact.gap_to_ship() <= detection_range() * (HUGE_RANGE if contact.is_huge() else 1.0)


## Where the instruments say that something is. An echo is only as good as its middle, until
## a scan tells where the docking bays of a titan are, or the mouth of the kraken.
func whereabouts(contact: Contact) -> Vector3:
	return contact.goal() if is_identified(contact) or not contact.is_huge() else contact.middle()


func is_identified(contact: Contact) -> bool:
	return contact.auto_identify or identified.has(contact.id)


## Whether Comms can mark this for the Gunner. It has to be scanned first, because
## until then nobody knows what it is.
func can_send_to_gunner(contact: Contact) -> bool:
	return contact.is_target() and is_identified(contact)


## Whether the Gunner's instruments follow something: only scanned ships that are still in
## range, and the kraken.
func on_tracker(contact: Contact) -> bool:
	return contact.is_target() and is_identified(contact) and can_detect(contact)


func progress_of(contact: Contact) -> float:
	return 1.0 if is_identified(contact) else progress.get(contact.id, 0.0)


## Where the Pilot is going: the marked contact closest to straight ahead. Null if
## Comms has not marked any.
func course() -> Contact:
	return _closest_to(nav_targets, ship.global_position, -ship.global_basis.z, INF)


## The contact marked for the Gunner that is closest to a line of sight and in
## reach, or null.
func fire_target_near(from: Vector3, direction: Vector3, reach: float) -> Contact:
	return _closest_to(fire_targets, from, direction, reach)


func _closest_to(ids: PackedInt32Array, from: Vector3, direction: Vector3, reach: float) -> Contact:
	var best: Contact = null
	var best_angle := INF
	for id in ids:
		var contact := Game.current.contact(id)
		if contact and from.distance_to(contact.goal()) <= reach:
			var angle := direction.angle_to(contact.goal() - from)
			if angle < best_angle:
				best = contact
				best_angle = angle
	return best


func ping_place(number: int) -> Place:
	return Place.new(pings[number][0], pings[number][1])


## How many seconds ago a ping was sent.
func ping_age(number: int) -> float:
	return maxf(0.0, Game.current.now() - pings[number][2])


## Seconds for a scan with perfect tuning at 100% power, here and now.
func scan_time() -> float:
	return SCAN_TIME * (IonStorms.SCAN_SLOWDOWN if Game.current.storms.is_inside() else 1.0)


## How well a dial position matches the signal, 0 to 1.
func match_quality(dial: float) -> float:
	return clampf(1.0 - absf(dial - signal_position) / TOLERANCE, 0.0, 1.0)


# --------------------------------------------------------------- requests

## Sends the selected contact and the dial. Called up to 15 times a second.
func tune(contact_id: int, dial: float) -> void:
	_tune.rpc_id(1, contact_id, dial)


## Marks one more contact for the Pilot, or unmarks it if it already was.
func send_to_helm(contact_id: int) -> void:
	_send_to_helm.rpc_id(1, contact_id)


## Marks one more scanned contact for the Gunner, or unmarks it if it already was.
func send_to_gunner(contact_id: int) -> void:
	_send_to_gunner.rpc_id(1, contact_id)


## Points out a place to the Pilot, whatever is there or not.
func ping(place: Place) -> void:
	_ping.rpc_id(1, place.cell, place.inside)


## Takes back a ping, or all of them if the number is 0.
func clear_ping(number := 0) -> void:
	_clear_ping.rpc_id(1, number)


@rpc("any_peer", "call_local", "unreliable_ordered", 1)
func _tune(contact_id: int, dial: float) -> void:
	if from_station(Roles.COMMS) and is_finite(dial):
		scan_target = contact_id
		tuning = clampf(dial, 0.0, 1.0)


@rpc("any_peer", "call_local", "reliable")
func _send_to_helm(contact_id: int) -> void:
	if not from_station(Roles.COMMS) or Game.current.contact(contact_id) == null:
		return
	if not _unmark(nav_targets, contact_id):
		nav_targets.append(contact_id)
	changed()


@rpc("any_peer", "call_local", "reliable")
func _send_to_gunner(contact_id: int) -> void:
	var contact := Game.current.contact(contact_id)
	if not from_station(Roles.COMMS) or contact == null or not can_send_to_gunner(contact):
		return
	if not _unmark(fire_targets, contact_id):
		fire_targets.append(contact_id)
	changed()


## Every ping gets the lowest number that is free. If there is none, the oldest one goes.
@rpc("any_peer", "call_local", "reliable")
func _ping(cell: Vector3i, inside: Vector3) -> void:
	if not from_station(Roles.COMMS) or not inside.is_finite():
		return
	var number := 1
	while pings.has(number):
		number += 1
	if number > MOST_PINGS:
		number = pings.keys().reduce(func(a: int, b: int) -> int: return a if pings[a][2] <= pings[b][2] else b)
	var place := Place.new(cell, inside)
	pings[number] = [place.cell, place.inside, Game.current.now()]
	changed()


@rpc("any_peer", "call_local", "reliable")
func _clear_ping(number: int) -> void:
	if from_station(Roles.COMMS):
		if number == 0:
			pings.clear()
		else:
			pings.erase(number)
		changed()


## What the crew calls a contact: its name once scanned, a number until then.
func label_of(contact: Contact) -> String:
	if not is_identified(contact):
		return "%s %02d" % ["Beacon" if contact.is_beacon() else "Huge echo" if contact.is_huge() else "Unknown", contact.id % 100]
	var has_number := contact.body is Enemy or contact.body is Torpedo  # there is only one of everything else
	return "%s %02d" % [contact.display_name, contact.id % 100] if has_number else contact.display_name


# ------------------------------------------------------------- simulation

func simulate(delta: float) -> void:
	_time += delta
	_tidy_up_pings()
	var contact := Game.current.contact(scan_target)
	if contact == null or Net.holder_of(Roles.COMMS) == 0:
		return
	signal_position = clampf(contact.frequency + Config.SCAN_DRIFT * sin(_time * Config.SCAN_DRIFT_SPEED + contact.id), 0.0, 1.0)
	if is_identified(contact) or not can_detect(contact):
		return
	var gained := match_quality(tuning) * ship.power.level(Roles.COMMS) * delta / scan_time()
	progress[contact.id] = progress_of(contact) + gained
	if progress[contact.id] >= 1.0:
		_identify(contact)


func _tidy_up_pings() -> void:
	if pings.is_empty():
		return
	var here := Game.current.universe.place_of(ship.global_position)
	for number: int in pings.keys():
		if ping_age(number) > PING_TIME or here.to(ping_place(number)).length() < PING_REACHED:
			pings.erase(number)
			changed()


func _identify(contact: Contact) -> void:
	progress.erase(contact.id)
	identified.append(contact.id)
	Game.current.universe.remember_scan(contact)
	Game.current.mission.count(Job.Task.SCAN)
	Game.current.broadcast(Game.current, &"play_sound", ["scan_done"])
	changed()


## Host only: the crew has been here before and knows what this is.
func recognize(contact: Contact) -> void:
	if not identified.has(contact.id):
		identified.append(contact.id)
		changed()


## Host only: something is gone.
func forget(contact_id: int) -> void:
	progress.erase(contact_id)
	_unmark(identified, contact_id)
	_unmark(nav_targets, contact_id)
	_unmark(fire_targets, contact_id)
	if scan_target == contact_id:
		scan_target = 0


## Takes an id off a list. Returns false if it was not on it.
func _unmark(ids: PackedInt32Array, contact_id: int) -> bool:
	var index := ids.find(contact_id)
	if index >= 0:
		ids.remove_at(index)
	return index >= 0


func on_vacated(role: int) -> void:
	if role == Roles.COMMS:
		scan_target = 0


func on_arrival() -> void:
	scan_target = 0
	nav_targets.clear()
	fire_targets.clear()
	progress.clear()
	identified.clear()
