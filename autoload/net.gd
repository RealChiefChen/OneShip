extends Node
## Connections, the crew roster, and who holds which station.
##
## The host (peer 1) is always in charge. Other players only ever *ask*: each
## request arrives in a function marked @rpc("any_peer"), which checks that the
## request makes sense before acting on it.

## Someone joined, left, was renamed, changed station or has asked for one.
signal crew_changed

const DEFAULT_PORT := 7777
const MAX_CREW := Roles.COUNT
## Raise this whenever an RPC, a synced() list or what is written into a Message changes,
## or a rule that every copy works out for itself, such as where the turrets can aim or how
## the world is made from its seed. Old builds are then turned away with a clear message
## instead of failing in strange ways. Other values in config.gd are noticed without that, see _version().
const PROTOCOL := 19

## The longest a world seed can be.
const MAX_SEED := 20
## Whoever asks for the station of another player waits this many seconds for an answer. See config.gd.
const ASK_TIME := Config.SWITCH_ASK_TIME

const DIFFICULTIES: Array[String] = ["Peaceful", "Relaxed", "Standard", "Hard"]
## The difficulty where nobody ever fires at the ship.
const PEACEFUL := 0

const MENU_SCENE := "res://ui/main_menu.tscn"
const LOBBY_SCENE := "res://ui/lobby.tscn"
const GAME_SCENE := "res://game/game.tscn"

## peer id -> { "name": String, "role": int }, in the order people joined.
var crew := {}
## Who has asked to switch with the holder of a station and waits for an answer: peer id -> that station, in the
## order in which they asked.
var requests := {}
## An index into DIFFICULTIES, chosen by the captain in the lobby.
var difficulty := clampi(Config.DIFFICULTY, 0, DIFFICULTIES.size() - 1)
## What the world is made from, as the captain typed it in the lobby. Everyone who
## uses the same one gets the same world.
var world_seed := ""
## True from the moment the captain launches until everyone is back in the lobby.
var mission_running := false
## True on a server that has no player of its own.
var dedicated := false
## Why we were sent back to the main menu, if it was not our own choice.
var last_error := ""
## What has to be there when a mission begins, for testing: patrol, titan, kraken, storm or cluster. See config.gd
## and run_command_line().
var meet := PackedStringArray(Config.MEET)

## Host only: for how many seconds everybody in `requests` still waits.
var _patience := {}
## Whether the captain has chosen the seed. If not, every mission gets a new one.
var _seed_chosen := false
## Station asked for on the command line, taken as soon as we are aboard.
var _first_role := Roles.NONE


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(leave.bind("No answer from that address. Check the IP and that the host is in the lobby."))
	multiplayer.server_disconnected.connect(leave.bind("The connection to the host was lost."))


# ------------------------------------------------------------- connecting

func host(player_name: String, port := DEFAULT_PORT, as_dedicated := false) -> Error:
	var peer := ENetMultiplayerPeer.new()
	# A few spare connections, so that a sixth player can be told the ship is full.
	var error := peer.create_server(port, MAX_CREW + 3)
	if error != OK:
		return error
	_reset()
	dedicated = as_dedicated
	multiplayer.multiplayer_peer = peer
	if not dedicated:
		crew[1] = {"name": _clean_name(player_name), "role": Roles.NONE}
	get_tree().change_scene_to_file(LOBBY_SCENE)
	return OK


func join(player_name: String, address: String, port := DEFAULT_PORT) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address, port)
	if error != OK:
		return error
	_reset()
	Settings.player_name = player_name
	multiplayer.multiplayer_peer = peer
	return OK


## Sets up a crew of one without any network. Used when game.tscn is run on its
## own from the editor (F6).
func start_offline() -> void:
	_reset()
	crew[1] = {"name": _clean_name(Settings.player_name), "role": Roles.PILOT}
	mission_running = true


## Closes the connection and goes back to the main menu.
func leave(reason := "") -> void:
	_reset()
	last_error = reason
	get_tree().change_scene_to_file(MENU_SCENE)


func _reset() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	crew.clear()
	requests.clear()
	_patience.clear()
	mission_running = false
	dedicated = false
	last_error = ""
	_seed_chosen = false
	world_seed = _random_seed()


func _on_connected_to_server() -> void:
	_register.rpc_id(1, _version(), Settings.player_name)


## What has to be the same for everybody in a crew: PROTOCOL, and above its 16 bits a number that is made from all the
## values in config.gd.
static func _version() -> int:
	var config: GDScript = Config
	return PROTOCOL | hash(config.get_script_constant_map()) << 16


## The network library holds back most updates for a few seconds when the other side is
## slow to answer, and it always is while it loads the mission. They are small, so they
## are sent anyway. This goes for both directions.
func _on_peer_connected(id: int) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if multiplayer.is_server() and peer:
		peer.get_peer(id).throttle_configure(5000, 32, 0)


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and crew.has(id):
		crew.erase(id)
		requests.erase(id)
		_fill_stations()
		_publish_crew()
		if crew.is_empty() and mission_running:
			_enter_lobby()  # a dedicated server waits for the next crew


@rpc("any_peer", "reliable")
func _register(version: int, player_name: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if version & 0xFFFF != PROTOCOL:
		_turn_away(id, "The host is running a different version of the game.")
	elif version != _version():
		_turn_away(id, "The host has other values in config.gd.")
	elif crew.size() >= MAX_CREW:
		_turn_away(id, "That ship already has a full crew of %d." % MAX_CREW)
	elif not crew.has(id):
		crew[id] = {"name": _clean_name(player_name), "role": Roles.NONE}
		if mission_running:
			crew[id].role = first_free_role()
		_publish_crew()
		if mission_running:
			_enter_game.rpc_id(id)
		else:
			_enter_lobby.rpc_id(id)


func _turn_away(id: int, reason: String) -> void:
	_refused.rpc_id(id, reason)
	# The client hangs up by itself; this is for one that does not.
	await get_tree().create_timer(1.0, true, false, true).timeout
	if multiplayer.is_server() and id in multiplayer.get_peers() and not crew.has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)


@rpc("authority", "reliable")
func _refused(reason: String) -> void:
	leave.call_deferred(reason)


# ------------------------------------------------------------------- crew

func my_id() -> int:
	return multiplayer.get_unique_id()


func my_role() -> int:
	return role_of(my_id())


func role_of(id: int) -> int:
	return crew[id].role if crew.has(id) else Roles.NONE


func name_of(id: int) -> String:
	return crew[id].name if crew.has(id) else ""


## The peer who holds a station, or 0 if it is empty.
func holder_of(role: int) -> int:
	for id: int in crew:
		if crew[id].role == role:
			return id
	return 0


func first_free_role() -> int:
	for role in Roles.COUNT:
		if holder_of(role) == 0:
			return role
	return Roles.NONE


## The captain is whoever has been aboard longest: the host, unless the server
## is dedicated. Only the captain can launch a mission or end it.
func captain() -> int:
	return crew.keys()[0] if not crew.is_empty() else 0


func am_captain() -> bool:
	return captain() == my_id()


func _publish_crew() -> void:
	for id: int in crew:
		if id != 1:
			_receive_crew.rpc_id(id, crew, requests, difficulty, world_seed)
	crew_changed.emit()


@rpc("authority", "reliable")
func _receive_crew(new_crew: Dictionary, new_requests: Dictionary, new_difficulty: int, new_seed: String) -> void:
	crew = new_crew
	requests = new_requests
	difficulty = new_difficulty
	world_seed = new_seed
	crew_changed.emit()
	_take_first_role()


## Trims a name to something printable and makes it unique among the crew.
func _clean_name(raw: String) -> String:
	var clean := raw.strip_edges().strip_escapes().left(14)
	if clean.is_empty():
		clean = "Crew"
	var taken: Array = crew.values().map(func(member: Dictionary) -> String: return member.name)
	var candidate := clean
	var number := 2
	while candidate in taken:
		candidate = "%s %d" % [clean, number]
		number += 1
	return candidate


# --------------------------------------------------------------- stations

## Asks for a station. Free stations are taken at once. During a mission, asking for an occupied one asks its
## holder to switch, and doing so with the station of somebody who has asked for ours is a "yes".
func request_station(role: int) -> void:
	_request_station.rpc_id(1, role)


## Switches with the holder of the station that we have asked for, whether they like it or not. See Hud.
func force_station() -> void:
	_request_force.rpc_id(1)


## Whoever wants to switch with us, or 0. If there are several, it is the one who asked first.
func asked_by() -> int:
	for id: int in requests:
		if requests[id] == my_role():
			return id
	return 0


## The station that we have asked for, or Roles.NONE.
func asked_for() -> int:
	return requests.get(my_id(), Roles.NONE)


@rpc("any_peer", "call_local", "reliable")
func _request_station(role: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not crew.has(id) or role < Roles.NONE or role >= Roles.COUNT or role == crew[id].role:
		return
	if role == Roles.NONE:
		if not mission_running:
			crew[id].role = role
			_publish_crew()
		return
	var holder := holder_of(role)
	if holder == 0 or requests.get(holder, Roles.NONE) == crew[id].role:
		_give_station(id, role)
		_fill_stations()
	elif mission_running:
		if requests.get(id) != role:
			requests.erase(id)  # to the end of the line
		requests[id] = role
		_patience[id] = ASK_TIME
	else:
		return
	_publish_crew()


@rpc("any_peer", "call_local", "reliable")
func _request_force() -> void:
	var id := multiplayer.get_remote_sender_id()
	if requests.has(id):  # or the other one has said yes in the meantime
		_give_station(id, requests[id])
		_publish_crew()


## Host only: a player gets a station, and whoever is there gets theirs.
func _give_station(id: int, role: int) -> void:
	var holder := holder_of(role)
	if holder != 0:
		crew[holder].role = crew[id].role
		requests.erase(holder)
	crew[id].role = role
	requests.erase(id)


## Host only: when a station becomes free that somebody has asked for, they get it.
func _fill_stations() -> void:
	for id: int in requests:
		if holder_of(requests[id]) == 0:
			_give_station(id, requests[id])
			_fill_stations()  # somebody may have asked for the one that they have left
			return


## Host only: nobody waits for an answer forever.
func _process(delta: float) -> void:
	for id: int in _patience.keys():
		_patience[id] -= delta
		if _patience[id] <= 0.0 or not requests.has(id):
			_patience.erase(id)
			if requests.erase(id):
				_publish_crew()


# ---------------------------------------------------------- changing scene

## Captain only: puts everyone aboard and starts the mission.
func launch() -> void:
	_request_launch.rpc_id(1)


## Captain only: sets how tough everybody else will be in a fight.
func choose_difficulty(level: int) -> void:
	_request_difficulty.rpc_id(1, level)


## Captain only: chooses the world. An empty seed stands for a random one.
func choose_seed(text: String) -> void:
	_request_seed.rpc_id(1, text)


## The world seed as a number. Anything that is not a number is turned into one.
func world_number() -> int:
	return world_seed.to_int() if world_seed.is_valid_int() and world_seed.length() < 19 else world_seed.hash()


func _random_seed() -> String:
	return str(randi() % 1000000000)


## Captain only: takes everyone back to the lobby.
func return_to_lobby() -> void:
	_request_lobby.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _request_launch() -> void:
	if multiplayer.get_remote_sender_id() != captain() or mission_running:
		return
	for id: int in crew:
		if crew[id].role == Roles.NONE:
			crew[id].role = first_free_role()
	mission_running = true
	_publish_crew()
	for id: int in crew:
		if id != 1:
			_enter_game.rpc_id(id)
	_enter_game()


@rpc("any_peer", "call_local", "reliable")
func _request_difficulty(level: int) -> void:
	if multiplayer.get_remote_sender_id() == captain() and not mission_running and level >= 0 and level < DIFFICULTIES.size():
		difficulty = level
		_publish_crew()


@rpc("any_peer", "call_local", "reliable")
func _request_seed(text: String) -> void:
	if multiplayer.get_remote_sender_id() == captain() and not mission_running:
		text = text.strip_edges().strip_escapes().left(MAX_SEED)
		_seed_chosen = not text.is_empty()
		world_seed = text if _seed_chosen else _random_seed()
		_publish_crew()


@rpc("any_peer", "call_local", "reliable")
func _request_lobby() -> void:
	if multiplayer.get_remote_sender_id() != captain() or not mission_running:
		return
	mission_running = false
	requests.clear()
	for id: int in crew:
		if id != 1:
			_enter_lobby.rpc_id(id)
	if Game.current:
		Game.current.stop_sending()
	# Give the others a moment to leave first, so that their last few messages
	# still find the game scene here.
	await get_tree().create_timer(0.3, true, false, true).timeout
	if Game.current and not mission_running:
		_enter_lobby()


@rpc("authority", "reliable")
func _enter_game() -> void:
	mission_running = true
	get_tree().change_scene_to_file(GAME_SCENE)


@rpc("authority", "reliable")
func _enter_lobby() -> void:
	mission_running = false
	if multiplayer.is_server() and not _seed_chosen:
		world_seed = _random_seed()
		_publish_crew()
	get_tree().change_scene_to_file(LOBBY_SCENE)


# ----------------------------------------------------------- command line

## Reads options given after "--", which makes it quick to start several copies
## for testing:
##   godot --path . -- --host --name=Ana --role=pilot --seed=42 --launch
##   godot --path . -- --host --launch --meet=patrol,titan,kraken,storm,cluster
##   godot --path . -- --join=127.0.0.1 --name=Ben --role=gunner
##   godot --path . --headless -- --server
func run_command_line() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var halves := argument.trim_prefix("--").split("=", true, 1)
		options[halves[0]] = halves[1] if halves.size() > 1 else ""
	var port := int(options.get("port", DEFAULT_PORT))
	var player_name: String = options.get("name", Settings.player_name)
	_first_role = Roles.NAMES.find(options.get("role", "").capitalize())
	if options.has("meet"):
		meet = options.meet.split(",", false)
	if options.has("server") or options.has("host"):
		var error := host(player_name, port, options.has("server"))
		if options.has("seed"):
			world_seed = options.seed.left(MAX_SEED)
			_seed_chosen = true
		if error != OK:
			push_error("Could not host on port %d (error %d)." % [port, error])
		elif options.has("server"):
			print("OneShip server is listening on UDP port %d. The first player to join is the captain." % port)
		else:
			_take_first_role()
			if options.has("launch"):
				await get_tree().process_frame
				launch()
	elif options.has("join"):
		join(player_name, options.join, port)


func _take_first_role() -> void:
	if _first_role != Roles.NONE and crew.has(my_id()):
		request_station(_first_role)
		_first_role = Roles.NONE


# ------------------------------------------------------------------- misc

## Addresses that other players on the same network can use to join, likeliest
## first. The 100.x range is what VPNs such as Tailscale hand out.
func lan_addresses() -> PackedStringArray:
	var home := PackedStringArray()
	var other := PackedStringArray()
	for address in IP.get_local_addresses():
		var part := address.split(".")
		if part.size() != 4:
			continue
		var second := part[1].to_int()
		if part[0] == "192" and second == 168:
			home.append(address)
		elif part[0] == "10" or (part[0] == "172" and second >= 16 and second <= 31) or (part[0] == "100" and second >= 64 and second <= 127):
			other.append(address)
	return home + other


## True if this player is sitting at the computer that runs the game: the host,
## or someone who joined through 127.0.0.1, localhost or one of this computer's
## own addresses.
func is_on_this_computer(id: int) -> bool:
	if id == 1:
		return true
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var link := peer.get_peer(id) if peer else null
	if link == null:
		return false
	var address := link.get_remote_address()
	return address.begins_with("127.") or address in ["::1", "0:0:0:0:0:0:0:1"] or address in IP.get_local_addresses()


## Round-trip time to the host in seconds. Zero for the host.
func ping() -> float:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or multiplayer.is_server():
		return 0.0
	var link := peer.get_peer(1)
	return link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) / 1000.0 if link else 0.0
