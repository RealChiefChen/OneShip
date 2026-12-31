class_name ShoreLeave
extends SyncedNode
## Who of the crew is in the space bar while the ship is docked, and what they are doing there.
##
## Every player decides alone whether to go. The host keeps the list of those who are inside, and passes
## on where everybody walks and what they order. Everything else in the bar is the same for all of them
## anyway, because it only depends on the time and on where the ship is. See bar/space_bar.gd.

## Somebody else in the bar has moved, and whatever they are doing. See SpaceBar.
signal moved(id: int, place: Vector3, turn: Vector2, doing: int)
## Somebody has ordered a drink, by its number.
signal ordered(id: int, drink: int)

## Nobody can be farther away from the middle of the bar than this, in meters.
const ROOM := 20.0
const DRINKS := 6

## Everybody who is in the bar.
var guests := PackedInt32Array()
## The best score that somebody from our crew has got on the machines there, and who that was. See Arcade.
var best_score := 0
var best_player := ""


func synced() -> Array[StringName]:
	return [&"guests", &"best_score", &"best_player"]


func _ready() -> void:
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func am_inside() -> bool:
	return guests.has(Net.my_id())


## The names of all guests but ourselves.
func others() -> PackedStringArray:
	var names := PackedStringArray()
	for id in guests:
		if id != Net.my_id() and Net.crew.has(id):
			names.append(Net.name_of(id))
	return names


## Goes to the bar, or back to the ship.
func go(inside: bool) -> void:
	_request_visit.rpc_id(1, inside)


@rpc("any_peer", "call_local", "reliable")
func _request_visit(inside: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if inside == guests.has(id):
		return
	if inside and Net.crew.has(id) and Game.current.mission.phase == Mission.Phase.DOCKED:
		_set_guests(guests + PackedInt32Array([id]))
	elif not inside:
		_leave(id)


func _on_peer_disconnected(id: int) -> void:
	if is_inside_tree() and multiplayer.is_server() and guests.has(id):  # not while the mission ends
		_leave(id)


func _leave(id: int) -> void:
	var left := guests.duplicate()
	left.remove_at(left.find(id))
	_set_guests(left)


func _set_guests(list: PackedInt32Array) -> void:
	guests = list
	Game.current.systems_changed = true


## Host only, every physics step: nobody is left behind when the ship leaves.
func simulate() -> void:
	if not guests.is_empty() and Game.current.mission.phase != Mission.Phase.DOCKED:
		_set_guests(PackedInt32Array())


# ------------------------------------------------------------ inside the bar

## Tells the other guests where we are and what we are doing.
func walk(place: Vector3, turn: Vector2, doing: int) -> void:
	if multiplayer.is_server():
		_pass_on(1, place, turn, doing)
	else:
		_walk.rpc_id(1, place, turn, doing)


@rpc("any_peer", "call_remote", "unreliable_ordered", 3)
func _walk(place: Vector3, turn: Vector2, doing: int) -> void:
	_pass_on(multiplayer.get_remote_sender_id(), place, turn, doing)


func _pass_on(id: int, place: Vector3, turn: Vector2, doing: int) -> void:
	if not guests.has(id) or not place.is_finite() or not turn.is_finite() or place.length() > ROOM:
		return
	for guest in guests:
		if guest == id:
			continue
		if guest == multiplayer.get_unique_id():
			moved.emit(id, place, turn, doing)
		elif guest in multiplayer.get_peers():
			_see.rpc_id(guest, id, place, turn, doing)


@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _see(id: int, place: Vector3, turn: Vector2, doing: int) -> void:
	moved.emit(id, place, turn, doing)


## Orders a drink from the bartender.
func order(drink: int) -> void:
	_request_drink.rpc_id(1, drink)


@rpc("any_peer", "call_local", "reliable")
func _request_drink(drink: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if guests.has(id) and drink >= 0 and drink < DRINKS:
		Game.current.broadcast(self, &"_serve", [id, drink])


@rpc("authority", "reliable")
func _serve(id: int, drink: int) -> void:
	ordered.emit(id, drink)


## Somebody has finished a game on one of the machines.
func report_score(score: int) -> void:
	_request_score.rpc_id(1, score)


@rpc("any_peer", "call_local", "reliable")
func _request_score(score: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if guests.has(id) and score > best_score:
		best_score = score
		best_player = Net.name_of(id)
		Game.current.systems_changed = true


## Captain only: takes a job from the board, by its id. Nothing gives back the one that the ship has.
func choose_job(id: String) -> void:
	_request_job.rpc_id(1, id)


@rpc("any_peer", "call_local", "reliable")
func _request_job(id: String) -> void:
	var who := multiplayer.get_remote_sender_id()
	var mission := Game.current.mission
	var contact := Game.current.contact(mission.dock_id)
	if who != Net.captain() or not guests.has(who) or contact == null:
		return
	var job := Job.find(contact.body as Dock, id)
	if job:
		mission.take_job(job)
	elif id.is_empty():
		mission.drop_job()
	else:
		return
	Game.current.broadcast(self, &"_tell_job", [mission.job_name])


@rpc("authority", "reliable")
func _tell_job(name_: String) -> void:
	if Net.am_captain():
		return  # who is looking at the board and knows
	if name_.is_empty():
		Game.current.hud.announce("The captain has given it back", "No job", "There are more on the board", Color(0.80, 0.86, 0.92))
	else:
		Game.current.hud.announce("The captain has taken a job", name_, "", Color(1.0, 0.78, 0.36))
