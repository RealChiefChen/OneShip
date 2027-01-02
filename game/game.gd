class_name Game
extends Node3D
## The running mission.
##
## The host simulates everything and sends the results out:
##   - Movement of the ship and everything around it, 30 times a second. While everything
##     is flying straight on, 10 times are enough.
##   - Whatever has changed about the ship's systems, about 10 times a second.
##   - One-off events (something appeared, exploded, fired) as they happen.
## The first two and every shot go into one small message. See Message and SharedState.
## The other players draw what they receive a tenth of a second late, which
## leaves room to blend smoothly between updates.
##
## Space has no end, but positions in a 3D scene are only exact near its middle. So
## the ship stays there and everything else moves. See Universe. Every player has their
## own middle, so each position that is sent comes with the origin it was measured from.

const MOTION_EVERY := 2  # physics ticks between updates while something is moving about
const CALM_EVERY := 6    # the same for all other updates. A multiple of the one above.
const RENDER_DELAY := 0.1

## Everything the host can create during a mission. Add new types here.
const ENTITY_SCENES := {
	"drone": "res://enemies/drone.tscn",
	"raider": "res://enemies/raider.tscn",
	"gunship": "res://enemies/gunship.tscn",
	"kraken": "res://enemies/kraken.tscn",
	"torpedo": "res://projectiles/torpedo.tscn",
	"hostile_torpedo": "res://projectiles/hostile_torpedo.tscn",
	"supply_pod": "res://world/supply_pod.tscn",
	"jump_gate": "res://world/jump_gate.tscn",
	"space_station": "res://world/space_station.tscn",
	"titan": "res://world/titan.tscn",
	"drone_nest": "res://world/drone_nest.tscn",
}
const DOCKING_VIEW := preload("res://ui/docking_view.tscn")
## This one is large, so it is only loaded when the ship docks.
const BAR_SCENE := "res://bar/space_bar.tscn"
const ARRIVAL_FLASH := Color(0.75, 0.9, 1.0)

## What a player can look at: the own station, a dock from outside, or the space bar from inside.
enum View { STATION, DOCK, BAR }

## The ship is somewhere else, and everything around it is there.
signal arrived

## The mission being played, or null.
static var current: Game

## True while time is stopped. See request_pause().
var frozen := false
## True while the pause menu is open, so stations ignore input.
var input_blocked := false
## False while the screen is still covered at the start. See _prepare().
var prepared := false
## Set by the host to send the ship's systems at once. See ShipSystem.changed().
var systems_changed := false
## What has taken the ship on its last jump.
var jump_way := Chart.Way.HYPERDRIVE

var _entities := {}               # id -> Contact
## The same things as lists, because they are needed all the time. These are never changed.
## When something comes or goes there are new ones, so it does not matter if that happens
## while somebody is going through a list.
var _contacts: Array[Contact] = []
var _hostiles: Array[Contact] = []
var _targets: Array[Contact] = []
var _moving: Array[Contact] = []
var _drifting: Array[Contact] = []
var _next_id := 1
var _players_ready: Array[int] = []  # peers whose game scene has loaded
var _holders := PackedInt32Array([0, 0, 0, 0, 0])
var _tick := 0                    # host: physics steps since the mission began
var _time := 0.0                  # host: mission clock. Others: the moment being drawn.
var _newest_time := 0.0           # others: what the host's clock says now
var _shared: SharedState
## How the ship was flying when that was sent last. As long as it goes on like that,
## everyone else can tell where it is.
var _sent_velocity := Vector3.INF
var _sent_facing := Basis.IDENTITY
## How often the ship has appeared somewhere else. Movement from before that is ignored.
var _arrivals := 0
var _station: Station
## Replaces the station while the ship is docked.
var _docking_view: DockingView
## Replaces that while we are in the space bar. See bar/space_bar.gd.
var _bar: Control
var _shown_view := View.STATION
var _shown_role := Roles.NONE
var _engine_sound := 0.0
## Everything in ENTITY_SCENES that has been loaded, so that it does not have to come from
## the disk again.
var _scenes := {}  # key -> PackedScene

@onready var ship: PlayerShip = $PlayerShip
@onready var universe: Universe = $Universe
@onready var mission: Mission = $Mission
@onready var storms: IonStorms = $IonStorms
@onready var encounters: Encounters = $Encounters
@onready var chart: Chart = $Chart
@onready var shore_leave: ShoreLeave = $ShoreLeave
@onready var bolts: Bolts = $Bolts
@onready var effects: Effects = $Effects
@onready var storm_particles: StormParticles = $StormParticles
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
	var nodes: Array[SyncedNode] = [mission, storms, shore_leave]
	nodes.append_array(ship.systems)
	_shared = SharedState.new(nodes)
	if multiplayer.is_server():
		mission.begin()
		_on_crew_changed()
	else:
		# Positions arrive over the network and are smoothed here instead.
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_prepare()


## Opens our station and draws one of everything while the screen is still covered, so that
## the game does not stop for a moment when something is needed later. The first time on a
## computer it opens the other stations as well. See WarmUp.
func _prepare() -> void:
	if not Settings.is_headless():
		hud.cover("Getting the ship ready")
		await get_tree().process_frame
		for key: String in ENTITY_SCENES:
			scene_of(key)
		AsteroidCluster.meshes()
		if multiplayer.is_server():
			Titan.make_shapes(scene_of("titan"))
			for mesh in Asteroid.MESHES:
				Asteroid.shape_of(mesh)
		var samples := WarmUp.new()
		ship.add_child(samples)
		var ours := Net.my_role()
		var is_new := not WarmUp.is_done()
		for i in Roles.COUNT:
			var role := posmod(ours + 1 + i, Roles.COUNT)  # our own comes last
			if is_inside_tree() and (role == ours or is_new):
				_shown_role = role
				_show_station()
				await samples.draw_for(role)
		if not is_inside_tree():
			return  # we have left in the meantime
		if is_new:
			await samples.draw_bar()
			if not is_inside_tree():
				return
			WarmUp.remember()
		samples.queue_free()
	ship.weapons.firing_arc(Weapons.TOP)  # or this is worked out in the middle of a fight
	prepared = true
	_on_crew_changed()
	if multiplayer.is_server():
		hud.flash(ARRIVAL_FLASH, 1.4)
	else:
		hud.cover()  # until _receive_world() has something to show
		_loaded.rpc_id(1)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_stay_in_the_middle()
	ship.remember()
	for item in _moving:
		item.remember()
	_tick += 1
	_time = float(_tick) / Engine.physics_ticks_per_second
	for item in _drifting:
		item.drift_to(_time)
	ship.simulate(delta)
	mission.simulate(delta)
	shore_leave.simulate()
	universe.simulate(delta)
	storms.simulate(delta)
	encounters.simulate(delta)
	chart.simulate(delta)
	_send_update()


func _process(delta: float) -> void:
	if not Settings.is_headless():
		_update_engine_sound(delta)
	if _wanted_view() != _shown_view:
		_show_station()
	if multiplayer.is_server():
		for item in _drifting:
			item.drift_to(shown_time())
		return
	# Follow the host's clock a little behind, correcting gently for drift.
	_time += delta
	_newest_time += delta
	var error := (_newest_time - RENDER_DELAY) - _time
	_time += error if absf(error) > 0.4 else error * minf(1.0, delta * 3.0)
	ship.follow(_time)
	for item in _moving:
		item.follow(_time)
	for item in _drifting:
		item.drift_to(_time)
	_stay_in_the_middle()


## Moves everything back when the ship has got too far from the middle of the scene.
## The host does this before anything else happens in a physics step, so that nobody
## can see it.
func _stay_in_the_middle() -> void:
	var by := universe.recenter(ship.global_position)
	if by == Vector3.ZERO:
		return
	ship.shift(by)
	for item in _contacts:
		item.shift(by)
	bolts.shift(by)
	effects.shift(by)
	storm_particles.shift(by)


## The mission clock: the moment where everything is that the host works out, or that the others
## have received, in seconds since the mission began.
func now() -> float:
	return _time


## The moment that is on the screen, in seconds since the mission began. It is the same for
## everyone who is looking at the same thing.
func shown_time() -> float:
	if multiplayer.is_server():
		return _time - (1.0 - Engine.get_physics_interpolation_fraction()) * get_physics_process_delta_time()
	return _time


# ----------------------------------------------------- finding things out

func contact(id: int) -> Contact:
	return _entities.get(id)


## Everything that is there. The list cannot be changed.
func contacts() -> Array[Contact]:
	return _contacts


## Everybody who is after the ship, and their torpedoes. The list cannot be changed either.
func hostiles() -> Array[Contact]:
	return _hostiles


## Everything that the guns can be aimed at, hostile or not. See Contact.is_target().
func targets() -> Array[Contact]:
	return _targets


## Sorts everything into lists again. Call this when a contact has become an enemy, or no longer
## is one.
func update_lists() -> void:
	_contacts = []
	_contacts.assign(_entities.values())
	_hostiles = _contacts.filter(func(c: Contact) -> bool: return c.kind == Contact.Kind.HOSTILE)
	_targets = _contacts.filter(func(c: Contact) -> bool: return c.is_target())
	_moving = _contacts.filter(func(c: Contact) -> bool: return c.moves)
	_drifting = _contacts.filter(func(c: Contact) -> bool: return c.is_drifting())
	_contacts.make_read_only()
	_hostiles.make_read_only()
	_targets.make_read_only()


# ------------------------------------------------- creating and removing

## Host only: creates something for every player. `extra` is passed along to it
## as contact.setup.
func spawn(key: String, where: Transform3D, extra := {}) -> Contact:
	while _next_id == 0 or _entities.has(_next_id):
		_next_id = (_next_id + 1) & 0xFFFF  # they are sent as two bytes
	var id := _next_id
	_next_id = (_next_id + 1) & 0xFFFF
	broadcast(self, &"_spawn", [id, key, universe.origin.cell, universe.origin.inside, where, randf_range(0.12, 0.88), extra])
	return _entities[id]


## Host only: removes something for every player.
func despawn(gone: Contact, exploded: bool) -> void:
	if not _entities.has(gone.id):
		return
	ship.sensors.forget(gone.id)
	broadcast(self, &"_despawn", [gone.id, universe.origin.cell, universe.origin.inside, gone.position, exploded])


## `cell` and `inside` are the origin that the position was measured from.
@rpc("authority", "reliable")
func _spawn(id: int, key: String, cell: Vector3i, inside: Vector3, where: Transform3D, frequency: float, extra: Dictionary) -> void:
	var body: Node3D = scene_of(key).instantiate()
	var new_contact: Contact = body.get_node("Contact")
	new_contact.id = id
	new_contact.scene_key = key
	new_contact.frequency = frequency
	new_contact.setup = extra
	body.name = "%s_%d" % [key, id]
	where.origin += universe.offset_from(cell, inside)
	body.transform = where
	_entities[id] = new_contact
	update_lists()
	_entity_root.add_child(body)


## One of ENTITY_SCENES.
func scene_of(key: String) -> PackedScene:
	if not _scenes.has(key):
		_scenes[key] = load(ENTITY_SCENES[key])
	return _scenes[key]


@rpc("authority", "reliable")
func _despawn(id: int, cell: Vector3i, inside: Vector3, at: Vector3, exploded: bool) -> void:
	var gone := contact(id)
	if gone == null:
		return
	_entities.erase(id)
	update_lists()
	if exploded and gone.blast > 0.0:
		effects.show_explosion(at + universe.offset_from(cell, inside), gone.blast)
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
	for item in _contacts:
		entities.append([item.id, item.scene_key, universe.origin.cell, universe.origin.inside, item.body.global_transform, item.frequency, item.setup])
	var place := universe.place_of(ship.global_position)
	var systems := Message.new()
	_shared.write_all(systems)
	_receive_world.rpc_id(id, {
		"seed": universe.world_seed,
		"broken": universe.broken,
		"time": _time,
		"arrivals": _arrivals,
		"cell": place.cell,
		"inside": place.inside,
		"facing": ship.global_basis,
		"entities": entities,
		"systems": systems.data_array,
		"chart": chart.pack(),
	})
	_players_ready.append(id)


## Everything a player needs to know when they arrive.
@rpc("authority", "reliable")
func _receive_world(world: Dictionary) -> void:
	universe.world_seed = world.seed
	universe.broken = world.broken
	_time = world.time
	_newest_time = world.time
	_shared.read(Message.from(world.systems))
	chart.unpack(world.chart)
	arrive(world.arrivals, world.cell, world.inside, world.facing)
	for item: Array in world.entities:
		_spawn.callv(item)
	hud.flash(ARRIVAL_FLASH, 1.4)
	if mission.is_over():
		hud.show_result()


## Host only, at the end of every physics step: tells the others what has happened, if it
## is time for that. First what has changed about the ship's systems, then the shots, and
## then where everything is.
func _send_update() -> void:
	if _tick % MOTION_EVERY != 0:
		return
	var calm_turn := _tick % CALM_EVERY == 0
	var systems := calm_turn or systems_changed
	var motion := calm_turn or _is_ship_steering() or _is_somebody_close()
	if not systems and not motion and not bolts.has_news():
		return
	systems_changed = false
	if _players_ready.is_empty():
		bolts.forget_news()
		return
	var news := Message.new()
	if systems:
		_shared.write_changes(news)
	else:
		_shared.write_nothing(news)
	bolts.write_news(news)
	if motion:
		_write_motion(news, calm_turn)
	for id in _players_ready:
		_receive_update.rpc_id(id, news.data_array)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _receive_update(data: PackedByteArray) -> void:
	var news := Message.from(data)
	_shared.read(news)
	bolts.read_news(news)
	if news.get_available_bytes() > 0:
		_read_motion(news)


## False while the ship drifts or flies straight on.
func _is_ship_steering() -> bool:
	return ship.velocity != _sent_velocity or ship.global_basis != _sent_facing


## Whether anything that moves is close enough to be seen.
func _is_somebody_close() -> bool:
	return _moving.any(func(c: Contact) -> bool: return c.is_in_sight())


## Where the ship is, and everything that moves around it. What nobody can see is only
## written now and then.
func _write_motion(news: Message, everything: bool) -> void:
	_sent_velocity = ship.velocity
	_sent_facing = ship.global_basis
	news.put_u32(_tick)
	news.put_u8(_arrivals & 0xFF)
	news.put_place(universe.place_of(ship.global_position))
	news.put_rotation(ship.global_basis.get_rotation_quaternion())
	news.put_vector(ship.velocity)
	for item in _moving:
		var offset := item.position - ship.global_position
		if everything or offset.length() < Universe.SIGHT + item.reach:
			news.put_u16(item.id)
			news.put_offset(offset)
			news.put_rough_rotation(item.body.global_basis.get_rotation_quaternion())


func _read_motion(news: Message) -> void:
	var time := float(news.get_u32()) / Engine.physics_ticks_per_second
	if news.get_u8() != _arrivals & 0xFF:
		return  # from before a jump, or from after one that we have not heard of yet
	_newest_time = time
	var at := universe.to_scene(news.get_place(universe.origin))
	ship.receive_motion(time, at, news.get_rotation(), news.get_vector())
	while news.get_available_bytes() > 0:
		var item := contact(news.get_u16())
		var offset := news.get_offset()
		var facing := news.get_rough_rotation()
		if item:
			item.receive_motion(time, at + offset, facing)


# ---------------------------------------------------------- mission events

## Host only: the ship appears somewhere else, for everyone.
func move_ship_to(place: Place, facing: Basis) -> void:
	broadcast(self, &"arrive", [_arrivals + 1, place.cell, place.inside, facing])


## Leaves everything behind and builds the world around the new place.
@rpc("authority", "reliable")
func arrive(arrivals: int, cell: Vector3i, inside: Vector3, facing: Basis) -> void:
	_arrivals = arrivals
	for item in _contacts:
		item.body.queue_free()
	_entities.clear()
	update_lists()
	bolts.clear()
	var place := Place.new(cell, inside)
	universe.go_to(place)
	ship.arrive(Transform3D(facing, universe.to_scene(place)))
	storms.settle()
	arrived.emit()


## Everybody hears it, but only the Pilot sees something, see JumpTunnel.
@rpc("authority", "reliable")
func start_jump(way: Chart.Way) -> void:
	jump_way = way
	Sfx.play("jump", -2.0)


@rpc("authority", "reliable")
func play_sound(sound: String) -> void:
	Sfx.play(sound)


## Host only.
func end_mission() -> void:
	systems_changed = true
	broadcast(self, &"_show_result", [])


@rpc("authority", "reliable")
func _show_result() -> void:
	await get_tree().create_timer(2.5).timeout
	hud.show_result()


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
	if prepared and Net.my_role() != _shown_role:
		_shown_role = Net.my_role()
		_show_station.call_deferred()


func _wanted_view() -> View:
	if not mission.is_docked():
		return View.STATION
	var is_open := mission.phase == Mission.Phase.DOCKED and contact(mission.dock_id) != null
	return View.BAR if is_open and shore_leave.am_inside() else View.DOCK


## Shows the player's own station, the view from outside while the ship is docked, or the space bar.
func _show_station() -> void:
	var view := _wanted_view()
	if _station:
		_station.queue_free()
		_station = null
	if view != _shown_view:
		if _docking_view:
			_docking_view.queue_free()
			_docking_view = null
		if _bar:
			_bar.queue_free()
			_bar = null
		if view == View.DOCK:
			_docking_view = DOCKING_VIEW.instantiate()
			add_child(_docking_view)
			if not Settings.is_headless():  # so that nobody has to wait for it later
				ResourceLoader.load_threaded_request(BAR_SCENE)
		elif view == View.BAR:
			var scene: PackedScene = ResourceLoader.load_threaded_get(BAR_SCENE) if ResourceLoader.load_threaded_get_status(BAR_SCENE) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else load(BAR_SCENE)
			_bar = scene.instantiate()
			_station_root.add_child(_bar)
		_shown_view = view
		hud.change_scene()
	if view == View.STATION and _shown_role != Roles.NONE:
		_station = load(Roles.STATION_SCENES[_shown_role]).instantiate()
		_station_root.add_child(_station)


func _update_engine_sound(delta: float) -> void:
	var effort := ship.helm.effort() * ship.engines.thrust() * (1.5 if ship.helm.boosting else 1.0)
	_engine_sound = move_toward(_engine_sound, effort, delta * 2.0)
	Sfx.loop("engine", not ship.destroyed and _bar == null, -22.0 + 7.0 * _engine_sound, 0.75 + 0.35 * _engine_sound)
	Sfx.loop("vent", ship.engines.coolant > 0.0 and ship.engines.venting.has(1), -17.0)
	Sfx.loop("alarm", _shown_role == Roles.ENGINEER and not mission.is_over() and ship.damage_control.sections[ship.damage_control.weakest()] < 25.0, -20.0)
