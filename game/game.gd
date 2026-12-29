class_name Game
extends Node3D
## The running mission.
##
## The host simulates everything and sends the results out:
##   - Movement of the ship and everything around it, 30 times a second.
##   - The state of the ship's systems, about 10 times a second.
##   - One-off events (something appeared, exploded, fired) as they happen.
## The other players draw what they receive a tenth of a second late, which
## leaves room to blend smoothly between updates.

const MOTION_EVERY := 2   # physics ticks between movement updates
const SYSTEMS_EVERY := 6  # physics ticks between ship system updates
const RENDER_DELAY := 0.1

## Everything the host can create during a mission. Add new types here.
const ENTITY_SCENES := {
	"drone": "res://enemies/drone.tscn",
	"raider": "res://enemies/raider.tscn",
	"gunship": "res://enemies/gunship.tscn",
	"torpedo": "res://projectiles/torpedo.tscn",
	"hostile_torpedo": "res://projectiles/hostile_torpedo.tscn",
	"supply_pod": "res://world/supply_pod.tscn",
	"jump_gate": "res://world/jump_gate.tscn",
}

## The mission being played, or null.
static var current: Game

## True while time is stopped. See request_pause().
var frozen := false
## True while the pause menu or chat box is open, so stations ignore input.
var input_blocked := false
## Set by the host to send the ship's systems at once. See ShipSystem.changed().
var systems_changed := false

var _entities := {}               # id -> Contact
var _next_id := 1
var _players_ready: Array[int] = []  # peers whose game scene has loaded
var _holders := PackedInt32Array([0, 0, 0, 0, 0])
var _tick := 0
var _time := 0.0                  # host: mission clock. Others: the moment being drawn.
var _newest_time := 0.0
var _station: Station
var _shown_role := Roles.NONE
var _engine_sound := 0.0

@onready var ship: PlayerShip = $PlayerShip
@onready var sector: Sector = $Sector
@onready var mission: Mission = $Mission
@onready var bolts: Bolts = $Bolts
@onready var effects: Effects = $Effects
@onready var hud: Hud = $Hud
@onready var _entity_root: Node3D = $Entities
@onready var _station_root: Control = $Stations/Root


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null
	_stop_time(false)
	Sfx.stop_loops()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	if Net.crew.is_empty() and not Net.dedicated:
		Net.start_offline()
	Net.crew_changed.connect(_on_crew_changed)
	multiplayer.peer_disconnected.connect(func(id: int) -> void: _players_ready.erase(id))
	hud.setup()
	if multiplayer.is_server():
		mission.begin()
	else:
		# Positions arrive over the network and are smoothed here instead.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		hud.cover()  # until _receive_world() has something to show
		_loaded.rpc_id(1)
	_on_crew_changed()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_time += delta
	ship.simulate(delta)
	mission.simulate(delta)
	_tick += 1
	if _tick % MOTION_EVERY == 0:
		_send_motion()
	if _tick % SYSTEMS_EVERY == 0 or systems_changed:
		_send_systems()


func _process(delta: float) -> void:
	_update_engine_sound(delta)
	if multiplayer.is_server():
		return
	# Follow the host's clock a little behind, correcting gently for drift.
	_time += delta
	var error := (_newest_time - RENDER_DELAY) - _time
	_time += error if absf(error) > 0.4 else error * minf(1.0, delta * 3.0)
	ship.follow(_time)
	for item: Contact in _entities.values():
		if item.moves:
			item.follow(_time)


# ----------------------------------------------------- finding things out

func contact(id: int) -> Contact:
	return _entities.get(id)


func contacts() -> Array[Contact]:
	var list: Array[Contact] = []
	list.assign(_entities.values())
	return list


## Every hostile ship and torpedo.
func hostiles() -> Array[Contact]:
	return contacts().filter(func(c: Contact) -> bool: return c.kind == Contact.Kind.HOSTILE)


# ------------------------------------------------- creating and removing

## Host only: creates something for every player. `extra` is passed along to it
## as contact.setup.
func spawn(key: String, where: Transform3D, extra := {}) -> Contact:
	_next_id += 1
	var id := _next_id
	broadcast(self, &"_spawn", [id, key, where, randf_range(0.12, 0.88), extra])
	return _entities[id]


## Host only: removes something for every player.
func despawn(gone: Contact, exploded: bool) -> void:
	if not _entities.has(gone.id):
		return
	ship.sensors.forget(gone.id)
	broadcast(self, &"_despawn", [gone.id, gone.position, exploded])


@rpc("authority", "reliable")
func _spawn(id: int, key: String, where: Transform3D, frequency: float, extra: Dictionary) -> void:
	var body: Node3D = load(ENTITY_SCENES[key]).instantiate()
	var new_contact: Contact = body.get_node("Contact")
	new_contact.id = id
	new_contact.scene_key = key
	new_contact.frequency = frequency
	new_contact.setup = extra
	body.name = "%s_%d" % [key, id]
	body.transform = where
	_entities[id] = new_contact
	_entity_root.add_child(body)


@rpc("authority", "reliable")
func _despawn(id: int, at: Vector3, exploded: bool) -> void:
	var gone := contact(id)
	if gone == null:
		return
	_entities.erase(id)
	if exploded and gone.blast > 0.0:
		effects.show_explosion(at, gone.blast)
	gone.body.queue_free()


# --------------------------------------------------------------- network

## Host only: calls a method here and for every other player who is in the game.
## The method must be marked @rpc("authority", "reliable").
func broadcast(node: Node, method: StringName, arguments: Array) -> void:
	node.callv(method, arguments)
	for id in _players_ready:
		node.callv(&"rpc_id", [id, method] + arguments)


## Host only: used when the mission is being shut down.
func stop_sending() -> void:
	_players_ready.clear()
	_stop_time(false)


## A player has finished loading, either at the start or by joining later.
@rpc("any_peer", "reliable")
func _loaded() -> void:
	var id := multiplayer.get_remote_sender_id()
	if not Net.crew.has(id) or id in _players_ready:
		return
	var entities := []
	for item: Contact in _entities.values():
		entities.append([item.id, item.scene_key, item.body.global_transform, item.frequency, item.setup])
	_receive_world.rpc_id(id, {
		"sector": sector.number,
		"seed": sector.sector_seed,
		"broken": sector.broken,
		"entities": entities,
		"systems": _capture_systems(),
		"messages": ship.intercom.history.slice(-8),
	})
	_players_ready.append(id)


## Everything a player needs to know when they arrive.
@rpc("authority", "reliable")
func _receive_world(world: Dictionary) -> void:
	enter_sector(world.sector, world.seed)
	for index: int in world.broken:
		sector.break_asteroid(index)
	for item: Array in world.entities:
		_spawn.callv(item)
	_receive_systems(world.systems)
	for message: Dictionary in world.messages:
		ship.intercom.deliver(message)
	if mission.is_over():
		hud.show_result(mission.phase == Mission.Phase.WON)


## Packed as plain numbers to keep it small: time, ship position, rotation and
## velocity, then id, position and rotation for each moving object.
func _send_motion() -> void:
	if _players_ready.is_empty():
		return
	var data := PackedFloat32Array([_time])
	_pack(data, ship.global_position, ship.global_basis.get_rotation_quaternion())
	data.append_array([ship.velocity.x, ship.velocity.y, ship.velocity.z])
	for item: Contact in _entities.values():
		if item.moves:
			data.append(item.id)
			_pack(data, item.body.global_position, item.body.global_basis.get_rotation_quaternion())
	for id in _players_ready:
		_receive_motion.rpc_id(id, data)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_motion(data: PackedFloat32Array) -> void:
	_newest_time = data[0]
	ship.receive_motion(_newest_time, _unpack_position(data, 1), _unpack_rotation(data, 4), _unpack_position(data, 8))
	for i in range(11, data.size() - 7, 8):
		var item := contact(int(data[i]))
		if item:
			item.receive_motion(_newest_time, _unpack_position(data, i + 1), _unpack_rotation(data, i + 4))


func _send_systems() -> void:
	systems_changed = false
	if _players_ready.is_empty():
		return
	var data := _capture_systems()
	for id in _players_ready:
		_receive_systems.rpc_id(id, data)


func _capture_systems() -> Array:
	var data := [mission.capture()]
	for system in ship.systems:
		data.append(system.capture())
	return data


@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _receive_systems(data: Array) -> void:
	mission.apply(data[0])
	for i in ship.systems.size():
		ship.systems[i].apply(data[i + 1])


func _pack(data: PackedFloat32Array, at: Vector3, rotation_now: Quaternion) -> void:
	data.append_array([at.x, at.y, at.z, rotation_now.x, rotation_now.y, rotation_now.z, rotation_now.w])


func _unpack_position(data: PackedFloat32Array, i: int) -> Vector3:
	return Vector3(data[i], data[i + 1], data[i + 2])


func _unpack_rotation(data: PackedFloat32Array, i: int) -> Quaternion:
	return Quaternion(data[i], data[i + 1], data[i + 2], data[i + 3])


# ---------------------------------------------------------- mission events

@rpc("authority", "reliable")
func enter_sector(number: int, new_seed: int) -> void:
	for item: Contact in _entities.values():
		item.body.queue_free()
	_entities.clear()
	bolts.clear()
	sector.build(number, new_seed)
	ship.clear_motion()
	if multiplayer.is_server():
		ship.arrive()
	hud.flash(Color(0.75, 0.9, 1.0), 1.4)


@rpc("authority", "reliable")
func start_jump() -> void:
	Sfx.play("jump", -2.0)
	hud.charge_flash(Mission.JUMP_TIME)


@rpc("authority", "reliable")
func play_sound(sound: String) -> void:
	Sfx.play(sound)


## Host only.
func end_mission(won: bool) -> void:
	_send_systems()
	broadcast(self, &"_show_result", [won])


@rpc("authority", "reliable")
func _show_result(won: bool) -> void:
	await get_tree().create_timer(0.5 if won else 2.5).timeout
	hud.show_result(won)


# ---------------------------------------------------------------- pausing

## Called when the pause menu opens or closes. Everything stops, but only for
## someone who is playing alone on their own computer. With a crew, or on a
## server somewhere else, the ship keeps flying.
func request_pause(on: bool) -> void:
	_request_pause.rpc_id(1, on)


@rpc("any_peer", "call_local", "reliable")
func _request_pause(on: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	var alone := Net.crew.size() == 1 and Net.crew.has(id) and Net.is_on_this_computer(id)
	if on != frozen and (alone or not on):
		broadcast(self, &"_stop_time", [on])


@rpc("authority", "reliable")
func _stop_time(on: bool) -> void:
	frozen = on
	get_tree().paused = on
	Engine.time_scale = 0.0 if on else 1.0  # stops shader animation as well
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_frozen(on)


# --------------------------------------------------------------- stations

## Shows a "swap stations?" question to the player who holds a wanted station.
func offer_swap(from_id: int, to_id: int) -> void:
	if to_id == 1:
		hud.show_swap_offer(from_id)
	else:
		_receive_swap_offer.rpc_id(to_id, from_id)


@rpc("authority", "reliable")
func _receive_swap_offer(from_id: int) -> void:
	hud.show_swap_offer(from_id)


func _on_crew_changed() -> void:
	if multiplayer.is_server():
		for role in Roles.COUNT:
			var holder := Net.holder_of(role)
			if holder != _holders[role]:
				_holders[role] = holder
				for system in ship.systems:
					system.on_vacated(role)
		systems_changed = true
		if frozen and Net.crew.size() > 1:
			broadcast(self, &"_stop_time", [false])  # someone joined a paused game
	if Net.my_role() != _shown_role:
		_shown_role = Net.my_role()
		_show_station.call_deferred()


func _show_station() -> void:
	if _station:
		_station.queue_free()
		_station = null
	if _shown_role != Roles.NONE:
		_station = load(Roles.STATION_SCENES[_shown_role]).instantiate()
		_station_root.add_child(_station)


func _update_engine_sound(delta: float) -> void:
	var effort := ship.helm.effort() * ship.engines.thrust() * (1.5 if ship.helm.boosting else 1.0)
	_engine_sound = move_toward(_engine_sound, effort, delta * 2.0)
	Sfx.loop("engine", not ship.destroyed, -22.0 + 7.0 * _engine_sound, 0.75 + 0.35 * _engine_sound)
	Sfx.loop("vent", ship.engines.coolant > 0.0 and ship.engines.venting.has(1), -17.0)
	Sfx.loop("alarm", _shown_role == Roles.ENGINEER and not mission.is_over() and ship.damage_control.sections[ship.damage_control.weakest()] < 25.0, -20.0)
