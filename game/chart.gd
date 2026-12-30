class_name Chart
extends Node
## The map of the world: everywhere the ship has been, and what it has found on the way that
## stays where it is. Comms can look at it, see stations/comms/world_map.gd.
##
## Space stations, jump gates and supply pods go on the map as soon as Comms has scanned them, or
## when the ship has come close enough to see them. Clusters of asteroids only need to be seen.
##
## The host keeps the map and tells the others whenever there is something new on it.

## How the ship got to a point of its track.
enum Way { START, FLIGHT, GATE, HYPERDRIVE }
## What a mark stands for.
enum Kind { STATION, GATE, SUPPLY, ASTEROIDS }

## Seconds between two looks at where the ship is and what is there.
const LOOK_EVERY := 0.25
## The track is a line from point to point. A new point is added when the ship has been farther
## away from the straight line than this, in meters, or when the line has become this long.
const TOLERANCE := 60.0
const LONGEST := 20000.0
## How far the ship has to fly before that is checked again.
const STEP := 100.0
## With more points than this, every other one in the older half of them is left out.
const MOST_POINTS := 3000
## How close something has to be to be seen, as a share of how far the Pilot can see.
const SEEN_WITHIN := 0.85

## The track: which cubic kilometer each point is in, three numbers for each, where inside of it,
## and the way the ship got there.
var cells := PackedInt32Array()
var insides := PackedVector3Array()
var arrivals := PackedByteArray()
## Everything that has been found: its key -> a Mark.
var marks := {}
## Goes up whenever the track changes, for those who draw it.
var version := 0

## Host only: where the ship has been since the last point.
var _since: Array[Place] = []
var _look_timer := 0.0


class Mark:
	var kind := Kind.STATION
	var name := ""
	var place: Place
	## Whether the ship has been there: docked at the station, or flown through the gate.
	var visited := false
	## The region that a gate belongs to. See Universe.gate_beyond().
	var region := Vector3i.ZERO

	func to_array() -> Array:
		return [kind, name, place.cell, place.inside, visited, region]

	static func from_array(values: Array) -> Mark:
		var mark := Mark.new()
		mark.kind = values[0]
		mark.name = values[1]
		mark.place = Place.new(values[2], values[3])
		mark.visited = values[4]
		mark.region = values[5]
		return mark


# ------------------------------------------------------- reading the map

func point_count() -> int:
	return arrivals.size()


func point(i: int) -> Place:
	return Place.new(Vector3i(cells[i * 3], cells[i * 3 + 1], cells[i * 3 + 2]), insides[i])


# ------------------------------------------------------------------- the host

## The ship appears somewhere.
func arrive(place: Place, way: Way) -> void:
	_since = [place]
	Game.current.broadcast(self, &"_add_point", [place.cell, place.inside, way])


## Called every physics step.
func simulate(delta: float) -> void:
	_look_timer -= delta
	if _look_timer <= 0.0 and point_count() > 0:
		_look_timer = LOOK_EVERY
		_follow_ship()
		_look_around()


func _follow_ship() -> void:
	var game := Game.current
	var here := game.universe.place_of(game.ship.global_position)
	if _since[-1].to(here).length() < STEP:
		return
	var from := _since[0]
	var line := from.to(here)
	if line.length() > LONGEST or _since.any(func(place: Place) -> bool:
			var been := from.to(place)
			return Geometry3D.get_closest_point_to_segment(been, Vector3.ZERO, line).distance_to(been) > TOLERANCE):
		var corner := _since[-1]
		_since = [corner]
		game.broadcast(self, &"_add_point", [corner.cell, corner.inside, Way.FLIGHT])
	_since.append(here)


func _look_around() -> void:
	var game := Game.current
	var sight := Universe.FOG_END * game.universe.visibility * SEEN_WITHIN
	for contact in game.contacts():
		if not contact.setup.has("site"):
			continue
		var key: String = contact.setup.site
		var visited := _is_visiting(contact)
		if marks.has(key) and (marks[key].visited or not visited):
			continue
		if visited or game.ship.sensors.is_identified(contact) or contact.distance_to_ship() < sight:
			var mark := Mark.new()
			mark.kind = {Contact.Kind.STATION: Kind.STATION, Contact.Kind.GATE: Kind.GATE}.get(contact.kind, Kind.SUPPLY)
			mark.name = contact.display_name
			mark.place = Place.new(contact.setup.cell, contact.setup.inside)
			mark.visited = visited
			mark.region = contact.setup.get("region", Vector3i.ZERO)
			_put(key, mark)
	for middle: Place in game.universe.clusters():
		var key := "cluster %s" % middle.cell
		if not marks.has(key) and game.universe.to_scene(middle).distance_to(game.ship.global_position) < AsteroidCluster.RADIUS + sight:
			var mark := Mark.new()
			mark.kind = Kind.ASTEROIDS
			mark.name = "Asteroids"
			mark.place = middle
			_put(key, mark)


## Whether the ship is docked at a station right now, or in a gate.
func _is_visiting(contact: Contact) -> bool:
	var mission := Game.current.mission
	if contact.kind == Contact.Kind.GATE:
		return mission.gate_id == contact.id
	return mission.dock_id == contact.id


func _put(key: String, mark: Mark) -> void:
	Game.current.broadcast(self, &"_add_mark", [key, mark.to_array()])


## The ship has come out of a gate, so that has been visited as well.
func visit_gate(site: Universe.Site) -> void:
	var mark := Mark.new()
	mark.kind = Kind.GATE
	mark.name = "Jump gate %s" % site.extra.name
	mark.place = site.place
	mark.visited = true
	mark.region = site.extra.region
	_put(site.key, mark)


## Something has been used up.
func forget(key: String) -> void:
	if marks.has(key):
		Game.current.broadcast(self, &"_remove_mark", [key])


# ------------------------------------------------------------------- everyone

@rpc("authority", "reliable")
func _add_point(cell: Vector3i, inside: Vector3, way: int) -> void:
	if point_count() >= MOST_POINTS:
		_thin_out()
	cells.append_array([cell.x, cell.y, cell.z])
	insides.append(inside)
	arrivals.append(way)
	version += 1


@rpc("authority", "reliable")
func _add_mark(key: String, values: Array) -> void:
	marks[key] = Mark.from_array(values)


@rpc("authority", "reliable")
func _remove_mark(key: String) -> void:
	marks.erase(key)


## Where the ship has jumped always stays on the map.
func _thin_out() -> void:
	var old := [cells, insides, arrivals]
	cells = PackedInt32Array()
	insides = PackedVector3Array()
	arrivals = PackedByteArray()
	var count: int = old[2].size()
	for i in count:
		var is_jump: bool = old[2][i] != Way.FLIGHT or (i + 1 < count and old[2][i + 1] != Way.FLIGHT)
		if is_jump or i % 2 == 0 or i > count / 2.0:
			cells.append_array(old[0].slice(i * 3, i * 3 + 3))
			insides.append(old[1][i])
			arrivals.append(old[2][i])


## Everything, for somebody who has just arrived.
func pack() -> Dictionary:
	var packed := {}
	for key: String in marks:
		packed[key] = marks[key].to_array()
	return {"cells": cells, "insides": insides, "arrivals": arrivals, "marks": packed}


func unpack(all: Dictionary) -> void:
	cells = all.cells
	insides = all.insides
	arrivals = all.arrivals
	marks.clear()
	for key: String in all.marks:
		marks[key] = Mark.from_array(all.marks[key])
	version += 1
