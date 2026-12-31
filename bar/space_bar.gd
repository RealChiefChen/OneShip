class_name SpaceBar
extends Control
## The space bar in every station and titan, through the eyes of somebody from the crew who walks around in it.
## Game shows this instead of the view from outside while ShoreLeave says that we are in here.
##
## The room is the same everywhere, see BarPlan. Its name, its guests and their stories come from the
## dock, so every bar has regulars of its own, and they are the same for all players. How they move only
## depends on the time. So all that has to be sent is where the crew walks, and what they order.
##
## Everything is in a world of its own, in `View`, because the one outside goes on in the meantime.

enum Mode { WALK, MENU, BOARD, GAME }

## The music, in beats per minute. See tools/build_bar_sounds.py.
const TEMPO := 120.0
## Seconds between two messages about where we are, while we move and while we do not.
const SEND_EVERY := 0.08
const SEND_ANYWAY := 0.6
## How far away something can be that we want to use, and how far off the middle of the view.
const REACH := 2.3
const AIM := 0.42
## What we are doing, for the others: which drink we hold in the lowest bits, and then these.
const WAVES := 16
const SIPS := 32
## Letters per second of somebody who talks, and seconds that the last words stay.
const TALKS := 34.0
const WORDS_STAY := 5.0
const SIPS_PER_DRINK := 4
## Seconds that the effect of one sip needs to wear off.
const WEARS_OFF := 26.0

const DRINKS: Array[Dictionary] = [
	{"name": "Nebula Fizz", "thing": "Glass", "tint": "c86aff", "taste": "It tastes like purple.", "effect": &"colors"},
	{"name": "Ion Storm", "thing": "Cup", "tint": "6adcff", "taste": "Your teeth are humming.", "effect": &"shock"},
	{"name": "Kraken Ink", "thing": "Mug", "tint": "6a2ad0", "taste": "Something in there has just moved.", "effect": &"dark"},
	{"name": "Reactor Coolant", "thing": "Glass", "tint": "5aff8a", "taste": "Refreshing. Do not touch the glass for too long.", "effect": &"frost"},
	{"name": "Low Gravity", "thing": "Cup", "tint": "ffd95a", "taste": "You feel very light. Try to hop.", "effect": &"light"},
	{"name": "Black Coffee", "thing": "Mug", "tint": "b5713a", "taste": "Everything is clear again.", "effect": &"sober"},
]
## How the voice of each species sounds.
const VOICES := {"Grey": 1.05, "Brute": 0.55, "Toad": 0.75, "Mantis": 1.7, "Mushroom": 1.45, "Squid": 0.65, "Furry": 1.95, "Crystal": 0.42, "Jelly": 2.3, "Robot": 1.3}
## Where the mouth of a musician is, seen from the head.
const MOUTHS := {"Toad": -0.215, "Brute": -0.23, "Grey": -0.135, "Squid": -0.12, "Mantis": -0.12, "Furry": -0.16}


## Somebody who is always here.
class Guest:
	var folk: Folk
	var name := ""
	var lines: Array[String] = []
	var next := 0
	## The table where they sit and talk to each other, or -1.
	var table := -1


## Somebody from our crew.
class Mate:
	var folk: Folk
	var label: Label3D
	var place := Vector3.ZERO
	var turn := Vector2.ZERO
	var doing := 0
	var role := Roles.NONE


## Something that can be used.
class Spot:
	var at := Vector3.ZERO
	var reach := REACH
	var text := ""
	var action: Callable
	## Whether one has to be on the north side of it, like in front of the door.
	var only_from_north := false


## A drink on the counter.
class Order:
	var glass: MeshInstance3D
	var id := 0
	var drink := 0
	var age := 0.0


var game: Game
var dock: Dock

var _mode := Mode.WALK
var _guests: Array[Guest] = []
var _mates := {}  # peer id -> Mate
var _spots: Array[Spot] = []
var _orders: Array[Order] = []
## What we would use right now, and the counter, which can be used from all around.
var _spot: Spot
var _counter := Spot.new()
## Which drink is in our hand, how many sips are left, and how long the one that we take still lasts.
var _drink := -1
var _sips := 0
var _sipping := 0.0
var _waving := 0.0
## How strongly we still feel each of the drinks, from 0 to 1. See bar_eyes.gdshader.
var _effects := {&"colors": 0.0, &"shock": 0.0, &"dark": 0.0, &"frost": 0.0, &"light": 0.0, &"sway": 0.0}
var _send_timer := 0.0
var _quiet := 0.0
var _sent := []
## What is being said, by whom, and since when.
var _words := ""
var _speaker: Folk
var _said := 0.0
var _voice := 1.0
var _syllable := 0
## How far the door is open, whether we have gone through it, and how far the camera is in front of the
## board, all from 0 to 1.
var _door := 0.0
var _has_been_inside := false
var _reading := 0.0
var _title_time := 0.0
## Counts frames, so that those whom nobody sees can take breaks.
var _frame := 0
var _pieces: Array[MeshInstance3D] = []
var _traffic: Array[Node3D] = []
var _in_hand: Node3D
var _sweeper: MeshInstance3D

@onready var view: SubViewport = $View
@onready var walker: Walker = $View/Walker
@onready var bartender: Bartender = $View/Bartender
@onready var board: JobBoard = $View/JobBoard
@onready var _room: Node3D = $View/Room
@onready var _picture: TextureRect = $Picture
@onready var _eyes: ShaderMaterial = $Picture.material
@onready var _environment: Environment = $View/WorldEnvironment.environment


func _ready() -> void:
	game = Game.current
	dock = game.contact(game.mission.dock_id).body as Dock
	_picture.texture = view.get_texture()
	get_tree().root.size_changed.connect(_fit)
	Settings.changed.connect(_follow_settings)
	_build_room()
	_invite_guests()
	_open_menu(false)
	_follow_settings()
	_fit()
	board.dock = dock
	board.jobs = Job.at(dock)
	board.position = BarPlan.spot(BarPlan.PLAN.data.board) + Vector3.RIGHT * 0.045
	var index := maxi(0, game.shore_leave.guests.find(Net.my_id()))
	walker.position = BarPlan.spot(BarPlan.PLAN.data.door) + Vector3([0.0, -0.6, 0.6, -0.3, 0.3][index % 5], 0.0, 1.9 + 0.3 * (index % 2))
	bartender.served.connect(_on_served)
	%Game.finished.connect(func(score: int) -> void: game.shore_leave.report_score(score))
	game.shore_leave.moved.connect(_on_moved)
	game.shore_leave.ordered.connect(_on_ordered)
	_process(0.0)


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.loop("bar_music", false)
	Sfx.loop("bar_crowd", false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Folk.forget_shapes()


func _fit() -> void:
	view.size = get_tree().root.size.max(Vector2i.ONE * 16)


func _follow_settings() -> void:
	Settings.set_up(view)
	view.scaling_3d_scale = Settings.resolution
	_environment.glow_enabled = Settings.glow
	var paint: ShaderMaterial = _room.get_node("Room").material_override
	paint.set_shader_parameter(&"most_reflections", {Settings.LOW: 8, Settings.MEDIUM: 18}.get(Settings.detail, 32))
	%Dust.emitting = Settings.effects > Settings.LOW
	%Dust.visible = Settings.effects > Settings.LOW
	%Keys.visible = Settings.show_help


# ------------------------------------------------------------------ the room

func _build_room() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(dock.key())
	var plan: Dictionary = BarPlan.PLAN.data
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/shaders/bar_room.gdshader")
	BarPlan.light(paint)
	for part: MeshInstance3D in _room.get_children():
		part.material_override = paint
	var tank := ShaderMaterial.new()
	tank.shader = preload("res://assets/shaders/bar_tank.gdshader")
	BarPlan.light(tank)
	(_room.get_node("Tank") as MeshInstance3D).material_override = tank
	for solid in BarPlan.solids():
		_add_solid(solid[0], solid[1])

	# The name of the place hangs over the counter.
	var title := SmallTalk.name_of_bar(dice)
	%Title.text = title
	%Where.text = dock.contact.display_name
	var tint: Color = [Color(1.0, 0.30, 0.55), Color(0.25, 0.95, 0.85), Color(1.0, 0.62, 0.22), Color(0.62, 0.45, 1.0)][dice.randi() % 4]
	for side: float in [0.0, PI]:
		var letters := TextMesh.new()
		letters.text = title
		letters.font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")
		letters.font_size = 96
		letters.pixel_size = 0.0052
		letters.depth = 0.04
		var sign_ := MeshInstance3D.new()
		sign_.mesh = letters
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = tint.lightened(0.25)
		sign_.material_override = glow
		sign_.transform = Transform3D(Basis(Vector3.UP, side), BarPlan.spot(plan.counter) + Vector3(0.0, 4.02, 3.36 * cos(side)))
		view.add_child(sign_)

	# What is outside: the colors of space around here, a planet, our own ship, and some traffic.
	var sky: ShaderMaterial = _environment.sky.sky_material
	var colors := game.universe.background()
	sky.set_shader_parameter(&"near_color", colors[0])
	sky.set_shader_parameter(&"far_color", colors[1])
	sky.set_shader_parameter(&"planet_color", Color.from_hsv(dice.randf(), 0.45, 0.75))
	sky.set_shader_parameter(&"planet_direction", Vector3(dice.randf_range(-0.55, 0.45), dice.randf_range(0.03, 0.16), -1.0).normalized())
	sky.set_shader_parameter(&"planet_size", dice.randf_range(0.10, 0.26))
	sky.set_shader_parameter(&"offset", Vector3(dice.randf(), dice.randf(), dice.randf()) * 40.0)
	var ship: Node3D = $View/OurShip
	ship.position = BarPlan.spot(plan.pad) + Vector3(0.0, 4.3, 0.0)
	ship.rotation.y = 2.45
	for model: String in ["raider", "gunship", "drone"]:
		var other: Node3D = (load("res://assets/models/%s.glb" % model) as PackedScene).instantiate()
		view.add_child(other)
		_traffic.append(other)

	# Light in the smoke, below the lamps and the spots over the stage.
	for spot: Array in plan.spots:
		_add_beam(BarPlan.spot(spot[0]), BarPlan.spot(spot[1]), 0.05, 0.85, BarPlan.spot(spot[2]), 0.34, Vector2(1.0, spot[3]))
	for table: Array in plan.booths:
		_add_beam(BarPlan.spot(table) + Vector3.UP * 2.05, BarPlan.spot(table) + Vector3.UP * 0.2, 0.22, 0.95, Vector3(1.0, 0.55, 0.22), 0.20)
	_add_beam(BarPlan.spot(plan.game) + Vector3.UP * 2.25, BarPlan.spot(plan.game) + Vector3.UP * 0.3, 0.22, 0.9, Vector3(0.45, 1.0, 0.62), 0.18)

	# The game that two of them play all day.
	var grid := ImmediateMesh.new()
	grid.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 7:
		for way: Array in [[Vector3(i / 6.0 - 0.5, 0, -0.5), Vector3(i / 6.0 - 0.5, 0, 0.5)], [Vector3(-0.5, 0, i / 6.0 - 0.5), Vector3(0.5, 0, i / 6.0 - 0.5)]]:
			grid.surface_add_vertex(way[0] * 0.66)
			grid.surface_add_vertex(way[1] * 0.66)
	grid.surface_end()
	var field := MeshInstance3D.new()
	field.mesh = grid
	var light := StandardMaterial3D.new()
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	light.albedo_color = Color(0.35, 1.0, 0.60)
	field.material_override = light
	field.position = BarPlan.spot(plan.game) + Vector3.UP * 0.80
	view.add_child(field)
	for i in 8:
		var piece := Folk.make_thing("PieceA" if i % 2 else "PieceB", ["888888", "888888", "888888", "888888", "ff5a9a" if i < 4 else "5affc8"])
		field.add_child(piece)
		_pieces.append(piece)
	_sweeper = Folk.make_thing("Sweeper", ["c9c4b8", "8a8578", "3a8fb0", "d0a040", "7affe0"])
	view.add_child(_sweeper)

	# Things that can be used, or are worth a look.
	_counter.text = "Order a drink"
	_counter.action = _open_menu.bind(true)
	_add_spot(BarPlan.spot(plan.board) + Vector3.RIGHT * 0.3, "Look at the jobs", func() -> void: _open_board(true), 3.6)
	_add_spot(Vector3(10.6, 1.4, -8.1), "Look into the tank", _say_that.bind("A piece of a kraken. The sign says: please do not tap on the glass. It taps back."), 2.6)
	_add_spot(Vector3(9.4, 1.4, 8.9), "Try the door", _say_that.bind("There are fourteen symbols on this door. None of them looks like you."), 2.2)
	for x: float in [-1.7, -0.6, 0.5]:
		_add_spot(Vector3(x, 1.3, 8.4), "Play Tentacles", _open_game.bind(true), 1.9)
	_add_spot(Vector3(0.6, 1.6, -9.6), "Look out of the window", _say_that.bind("Our ship. It looks small from here."), 2.6)
	# The door from inside, and the far wall of the lock behind it.
	for z: float in [0.0, 2.7]:
		_add_spot(BarPlan.spot(plan.door) + Vector3(0, 1.4, z), "Back to the ship", func() -> void: game.shore_leave.go(false), 2.2).only_from_north = z == 0.0


func _add_solid(shape: Shape3D, at: Transform3D) -> void:
	var solid := CollisionShape3D.new()
	solid.shape = shape
	solid.transform = at
	$View/Solids.add_child(solid)


func _add_beam(from: Vector3, to: Vector3, thin: float, wide: float, tint: Vector3, strength: float, does := Vector2.ZERO) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = thin
	cone.bottom_radius = wide
	cone.height = from.distance_to(to)
	cone.radial_segments = 28
	cone.rings = 4
	cone.cap_top = false
	cone.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = cone
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/shaders/bar_beam.gdshader")
	paint.set_shader_parameter(&"tint", tint)
	paint.set_shader_parameter(&"strength", strength)
	paint.set_shader_parameter(&"does", does)
	beam.material_override = paint
	var up := (from - to).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	beam.transform = Transform3D(Basis(side, up, side.cross(up)), (from + to) / 2.0)
	view.add_child(beam)


func _add_spot(at: Vector3, text: String, action: Callable, reach := REACH) -> Spot:
	var spot := Spot.new()
	spot.at = at
	spot.text = text
	spot.action = action
	spot.reach = reach
	_spots.append(spot)
	return spot


# ---------------------------------------------------------------- the guests

## Fills the seats. Nobody looks like anybody else, and it is always the same crowd in the same bar.
func _invite_guests() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(dock.key() + " guests")
	var deck: Array[Array] = []
	for species in Folk.ALIENS:
		for look in 3:
			deck.append([species, look])
	for i in deck.size():  # shuffled the same way for everybody
		var other := dice.randi_range(i, deck.size() - 1)
		var card := deck[i]
		deck[i] = deck[other]
		deck[other] = card
	var stories := SmallTalk.rumors(game.universe.place_of(dock.global_position))
	var seats: Dictionary = BarPlan.PLAN.data.seats

	# The band first, because not everybody can play everything.
	for part: Array in [["drums", Folk.Doing.DRUMS, ["Squid", "Brute", "Mantis", "Grey"]], ["keys", Folk.Doing.KEYS, ["Grey", "Mantis", "Squid", "Crystal"]], ["horn", Folk.Doing.HORN, ["Toad", "Furry", "Squid", "Grey", "Brute"]]]:
		var seat: Array = seats[part[0]]
		var guest := _seat(_draw_from(deck, part[2]), BarPlan.spot(seat), PI + float(seat[3]), part[1], dice, stories)
		if part[1] == Folk.Doing.DRUMS:
			guest.folk.seat = 0.50
			for hand: int in [Folk.HAND_L, Folk.HAND_R]:
				guest.folk.attach(Folk.make_thing("Stick", ["d8b080", "d8b080", "888888", "888888", "ff5a9a"]), hand, Vector3(0, -0.05, 0), Vector3(-PI / 2.0 + 0.25, 0, 0))
		elif part[1] == Folk.Doing.HORN:
			var mouth: float = MOUTHS.get(guest.folk.species, -0.14)
			guest.folk.attach(Folk.make_thing("Horn", ["d8a040", "d8a040", "888888", "888888", "ffb84a", "e0a03c"]), Folk.HEAD, Vector3(-0.14, -0.01, mouth - 0.15))
		guest.lines.assign(["Not now. We are in the middle of a song.", "We play this one until somebody stops us."])
	for seat: Array in seats.dance:
		_seat(_draw_from(deck, ["Jelly", "Furry", "Mushroom", "Toad", "Crystal", "Grey"]), BarPlan.spot(seat), seat[3], Folk.Doing.DANCE, dice, stories).lines.assign(["Can't talk! Dancing!", "Move your legs! Or whatever you have!"])
	for seat: Array in seats.game:
		var guest := _seat(deck.pop_back(), BarPlan.spot(seat), seat[3], Folk.Doing.STOOL, dice, stories)
		guest.folk.seat = 0.52
		guest.table = 10
		guest.lines.push_front("Shh. I am three moves away from losing.")
	for seat: Array in _some_of(seats.stools, 5, dice):
		_seat(deck.pop_back(), BarPlan.spot(seat), seat[3], Folk.Doing.STOOL, dice, stories).folk.seat = 0.80
	for k in 3:
		for seat: Array in _some_of((seats.booths as Array).filter(func(s: Array) -> bool: return int(s[4]) == k), 2 + dice.randi() % 2, dice):
			var guest := _seat(deck.pop_back(), BarPlan.spot(seat), seat[3], Folk.Doing.BOOTH, dice, stories)
			guest.folk.seat = 0.47
			guest.table = k
	for seat: Array in _some_of(seats.window, 2, dice):
		_seat(deck.pop_back(), BarPlan.spot(seat), seat[3], Folk.Doing.STAND, dice, stories)


## The next card with one of these species on it, or the next one of all.
static func _draw_from(deck: Array[Array], wanted: Array) -> Array:
	for i in range(deck.size() - 1, -1, -1):
		if deck[i][0] in wanted:
			return deck.pop_at(i)
	return deck.pop_back()


static func _some_of(all: Array, count: int, dice: RandomNumberGenerator) -> Array:
	var left := all.duplicate()
	var picked := []
	for i in count:
		picked.append(left.pop_at(dice.randi() % left.size()))
	return picked


func _seat(card: Array, at: Vector3, turn: float, doing: Folk.Doing, dice: RandomNumberGenerator, stories: Array[String]) -> Guest:
	var guest := Guest.new()
	guest.folk = Folk.make(card[0], card[1])
	guest.folk.number = _guests.size() * 3 + dice.randi() % 3
	guest.folk.doing = doing
	guest.name = SmallTalk.name_for(card[0], dice)
	guest.folk.position = at if doing in [Folk.Doing.KEYS, Folk.Doing.HORN, Folk.Doing.STAND, Folk.Doing.DANCE] else Vector3(at.x, 0.30 if doing == Folk.Doing.DRUMS else 0.0, at.z)
	guest.folk.rotation.y = turn
	$View/Folk.add_child(guest.folk)
	var lines: Array = SmallTalk.LINES[card[0]].duplicate()
	for i in lines.size():
		var other := dice.randi_range(i, lines.size() - 1)
		var line: String = lines[i]
		lines[i] = lines[other]
		lines[other] = line
	guest.lines.assign(lines)
	if not stories.is_empty() and dice.randf() < 0.6:
		guest.lines.insert(dice.randi() % 2, "%s %s" % [SmallTalk.OPENERS[dice.randi() % SmallTalk.OPENERS.size()], stories[_guests.size() % stories.size()]])
	if doing in [Folk.Doing.STAND, Folk.Doing.STOOL, Folk.Doing.BOOTH] and card[0] != "Jelly":
		var drink := DRINKS[dice.randi() % DRINKS.size()]
		guest.folk.hold(_glass(drink))
	if doing != Folk.Doing.BOOTH:
		var room := CylinderShape3D.new()
		room.radius = 0.30
		room.height = 1.6
		_add_solid(room, Transform3D(Basis.IDENTITY, Vector3(at.x, 0.8, at.z)))
	_guests.append(guest)
	var high := 1.0 if doing == Folk.Doing.BOOTH else 1.2
	var spot := _add_spot(Vector3(at.x, high, at.z), "Talk to %s" % guest.name, _talk_to.bind(guest), 2.6)
	spot.at.y += guest.folk.position.y
	return guest


static func _glass(drink: Dictionary) -> MeshInstance3D:
	return Folk.make_thing(drink.thing, ["c8d8e4", "a8b8c4", "888888", "ffe27a", drink.tint])


# ------------------------------------------------------------- every frame

func _process(delta: float) -> void:
	_frame += 1
	var time := game.shown_time()
	var beat := time * TEMPO / 60.0
	RenderingServer.global_shader_parameter_set(&"bar_beat", fmod(beat, 4096.0))
	var is_free := not game.input_blocked and (get_window().has_focus() or Settings.is_headless())
	var mouse := Input.MOUSE_MODE_CAPTURED if is_free and _mode == Mode.WALK else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mouse:
		Input.mouse_mode = mouse
	walker.can_move = is_free and _mode == Mode.WALK
	walker.move(delta)
	_place_camera(delta)
	_move_guests(time, beat, delta)
	_move_mates(time, beat, delta)
	var customer := _nearest_visitor(bartender.global_position)
	bartender.visitor = customer if customer.distance_to(bartender.global_position) < 4.5 else Vector3.INF
	bartender.update(delta, time)
	_move_things(time, delta)
	_move_door(delta)
	_find_spot()
	_talk(delta)
	_drink_up(delta)
	_send(delta)
	board.update()
	if _mode == Mode.GAME:
		%Game.best = game.shore_leave.best_score
		%Game.best_name = game.shore_leave.best_player
		%Game.play(delta, Input.get_axis(&"walk_left", &"walk_right") if is_free else 0.0, is_free and Input.is_action_pressed(&"hop"))
	var away := Vector2(walker.position.x + 8.6, walker.position.z + 5.6).length()
	Sfx.loop("bar_music", true, -9.0 - away * 0.42 - 16.0 * (1.0 - _door) * float(walker.position.z > 9.0), 1.0, time)
	Sfx.loop("bar_crowd", true, -19.0 - 16.0 * (1.0 - _door) * float(walker.position.z > 9.0))
	_title_time += delta
	%Titles.modulate.a = smoothstep(0.6, 1.6, _title_time) * (1.0 - smoothstep(5.0, 6.5, _title_time)) * (1.0 - _reading)
	%Keys.modulate.a = 1.0 - _reading if _mode != Mode.GAME else 0.0


## The camera is in our head, or in front of the board while we read it.
func _place_camera(delta: float) -> void:
	_reading = move_toward(_reading, float(_mode == Mode.BOARD), delta * 2.6)
	if _reading > 0.0:
		var spot := BarPlan.spot(BarPlan.PLAN.data.board)
		var narrow := maxf(1.0, 1.72 * size.y / maxf(size.x, 1.0))
		var there := Transform3D(Basis(Vector3.UP, PI / 2.0), spot + Vector3.RIGHT * 1.78 * narrow)
		walker.camera.global_transform = walker.camera.global_transform.interpolate_with(there, smoothstep(0.0, 1.0, _reading))


## The head of whoever of the crew is closest to a place.
func _nearest_visitor(to: Vector3) -> Vector3:
	var best := walker.position + Vector3.UP * Walker.EYES
	for mate: Mate in _mates.values():
		if mate.folk.position.distance_squared_to(to) < best.distance_squared_to(to):
			best = mate.folk.position + Vector3.UP * Walker.EYES
	return best


func _move_guests(time: float, beat: float, delta: float) -> void:
	var camera := walker.camera
	for i in _guests.size():
		var guest := _guests[i]
		var folk := guest.folk
		# Those whom nobody sees do not have to move all the time.
		var middle := folk.global_position + Vector3.UP
		var is_seen := camera.is_position_in_frustum(middle) or middle.distance_to(camera.global_position) < 2.0
		var pause := (1 if middle.distance_to(camera.global_position) < 9.0 else 2) if is_seen else 12
		if (_frame + i) % pause != 0 and delta > 0.0:
			continue
		folk.is_talking = folk == _speaker and _said < _words.length()
		folk.looks_at = Vector3.INF
		if guest.table >= 0:
			_join_in(guest, time)
		folk.visitor = _nearest_visitor(folk.global_position)
		folk.pose(time, beat, delta * pause)


## At every table somebody talks and the others listen. After a while it is somebody else's turn.
func _join_in(guest: Guest, time: float) -> void:
	var circle := _guests.filter(func(other: Guest) -> bool: return other.table == guest.table)
	if guest.table == 10:  # they only look at the board
		guest.folk.looks_at = BarPlan.spot(BarPlan.PLAN.data.game) + Vector3.UP * 0.85
		return
	var turn := floori(time / 4.7 + guest.table * 0.37)
	var speaker: Guest = circle[hash(turn * 31 + guest.table) % circle.size()]
	if guest == speaker:
		guest.folk.is_talking = guest.folk.is_talking or fmod(time / 4.7 + guest.table * 0.37, 1.0) < 0.85
		var other: Guest = circle[(circle.find(guest) + 1) % circle.size()]
		guest.folk.looks_at = other.folk.global_position + Vector3.UP * 1.0
	else:
		guest.folk.looks_at = speaker.folk.global_position + Vector3.UP * 1.0


func _move_things(time: float, delta: float) -> void:
	# The game: every few seconds one of the pieces moves.
	const TURN := 3.4
	var step := floori(time / TURN)
	for i in _pieces.size():
		var turn := floori(float(step - i) / _pieces.size())
		var is_moving := posmod(step, _pieces.size()) == i
		var share := smoothstep(0.0, 0.7, fmod(time, TURN)) if is_moving else 1.0
		var from := _square(i, turn - 1)
		var to := _square(i, turn)
		_pieces[i].position = from.lerp(to, share) + Vector3.UP * 0.10 * sin(share * PI)
	# The little machine goes around the counter.
	var way: Array = BarPlan.PLAN.data.sweep
	var length := 0.0
	for i in way.size():
		length += BarPlan.spot(way[i]).distance_to(BarPlan.spot(way[(i + 1) % way.size()]))
	var at := fmod(time * 0.55, length)
	for i in way.size():
		var a := BarPlan.spot(way[i])
		var b := BarPlan.spot(way[(i + 1) % way.size()])
		var long_ := a.distance_to(b)
		if at <= long_:
			_sweeper.position = a.lerp(b, at / long_)
			var goal := atan2(-(b - a).x, -(b - a).z)
			_sweeper.rotation.y = lerp_angle(_sweeper.rotation.y, goal + 0.25 * sin(time * 1.7), 1.0 - exp(-3.0 * delta)) if delta > 0.0 else goal
			break
		at -= long_
	# Ships that pass by outside.
	for i in _traffic.size():
		var period := 46.0 + 17.0 * i
		var share := fmod(time + 13.0 * i, period) / period
		var side := 1.0 if i % 2 == 0 else -1.0
		_traffic[i].position = Vector3(lerpf(-190.0, 190.0, share) * side, 14.0 + 11.0 * i + 6.0 * sin(share * 5.0), -110.0 - 46.0 * i)
		_traffic[i].rotation = Vector3(0.05 * cos(share * 5.0), -PI / 2.0 * side, 0.12 * sin(share * 7.0))


static func _square(piece: int, turn: int) -> Vector3:
	var number := hash(piece * 131 + turn * 17)
	return Vector3((number % 6) - 2.5, 0.0, (floori(number / 6.0) % 6) - 2.5) * 0.11


func _move_door(delta: float) -> void:
	var door := BarPlan.spot(BarPlan.PLAN.data.door)
	var is_near := Vector2(walker.position.x - door.x, walker.position.z - door.z).length() < 2.5
	for mate: Mate in _mates.values():
		is_near = is_near or Vector2(mate.folk.position.x - door.x, mate.folk.position.z - door.z).length() < 2.5
	var goal := float(is_near)
	if goal != _door and (_door == 0.0 or _door == 1.0):
		Sfx.play("doors", -14.0, 1.7)
	_door = move_toward(_door, goal, delta * 1.9)
	var open := smoothstep(0.0, 1.0, _door) * 1.06
	_room.get_node("DoorLeft").position.x = -open
	_room.get_node("DoorRight").position.x = open
	# Whoever walks back into the lock goes back to the ship.
	if walker.position.z < door.z - 0.9:
		_has_been_inside = true
	elif _has_been_inside and walker.position.z > door.z + 1.5:
		_has_been_inside = false
		game.shore_leave.go(false)


# --------------------------------------------------------------- using things

## What we would use right now: the thing that is closest to the middle of the view.
func _find_spot() -> void:
	_spot = null
	if _mode == Mode.WALK and not game.input_blocked:
		var eye := walker.camera.global_position
		var ahead := -walker.camera.global_basis.z
		var best := AIM
		for spot in _spots:
			var way := spot.at - eye
			var off := ahead.angle_to(way)
			if way.length() < spot.reach and off < best and not (spot.only_from_north and eye.z > spot.at.z):
				best = off
				_spot = spot
		var counter := BarPlan.spot(BarPlan.PLAN.data.counter)
		var to_counter := Vector2(counter.x - eye.x, counter.z - eye.z)
		if _spot == null and to_counter.length() < 4.6 and absf(Vector2(ahead.x, ahead.z).angle_to(to_counter)) < 0.8:
			_spot = _counter
	%Prompt.visible = _spot != null
	if _spot:
		%PromptText.text = _spot.text
	%Dot.modulate.a = 0.0 if _mode != Mode.WALK else 0.9 if _spot else 0.35


func _input(event: InputEvent) -> void:
	if game == null or game.input_blocked:
		return
	if _mode != Mode.WALK and event.is_action_pressed(&"pause"):
		_close()
		get_viewport().set_input_as_handled()
	elif _mode == Mode.WALK and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		walker.look(event.screen_relative)


func _unhandled_input(event: InputEvent) -> void:
	if game.input_blocked:
		return
	var number := -1
	if event is InputEventKey and event.pressed and not event.echo:
		number = event.physical_keycode - KEY_1
		if event.is_action_pressed(&"toggle_help"):
			_follow_settings.call_deferred()
	match _mode:
		Mode.WALK:
			if event.is_action_pressed(&"use") and _spot:
				Sfx.play("click", -6.0)
				_spot.action.call()
			elif event.is_action_pressed(&"wave"):
				_waving = 1.6
			elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_sip()
		Mode.GAME:
			if event.is_action_pressed(&"use"):
				_close()
			elif event.is_action_pressed(&"hop") and %Game.can_start():
				Sfx.play("perfect", -14.0, 1.4)
				%Game.start()
		Mode.MENU:
			if event.is_action_pressed(&"use"):
				_close()
			elif number >= 0 and number < DRINKS.size():
				_order(number)
		Mode.BOARD:
			if event is InputEventMouseMotion:
				board.hovered = _card_under(event.position)
			elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_choose(_card_under(event.position))
			elif event.is_action_pressed(&"use"):
				_close()
			elif number >= 0 and number < board.jobs.size():
				_choose(number)


func _close() -> void:
	_open_menu(false)
	_open_board(false)
	_open_game(false)


## One of the machines at the south wall. The picture of its screen fills ours.
func _open_game(on: bool) -> void:
	%Machine.visible = on
	if on:
		_mode = Mode.GAME
		_words = ""
		%Game.state = Arcade.State.READY
	elif _mode == Mode.GAME:
		_mode = Mode.WALK


func _open_menu(on: bool) -> void:
	%Menu.visible = on
	if on:
		_mode = Mode.MENU
		if %Drinks.get_child_count() == 0:
			for i in DRINKS.size():
				var button := Button.new()
				button.text = "%d   %s" % [i + 1, DRINKS[i].name]
				button.alignment = HORIZONTAL_ALIGNMENT_LEFT
				button.focus_mode = Control.FOCUS_NONE
				button.custom_minimum_size = Vector2(250, 40)
				button.add_theme_color_override(&"font_color", Color(DRINKS[i].tint as String).lightened(0.35))
				button.pressed.connect(_order.bind(i))
				%Drinks.add_child(button)
		_say(Bartender.LINES[randi() % Bartender.LINES.size()], "The bartender", null, VOICES.Robot)
	elif _mode == Mode.MENU:
		_mode = Mode.WALK


func _order(drink: int) -> void:
	Sfx.play("click")
	game.shore_leave.order(drink)
	_close()
	_say("One %s, coming up." % DRINKS[drink].name, "The bartender", null, VOICES.Robot)


# ------------------------------------------------------------- the job board

func _open_board(on: bool) -> void:
	if on:
		_mode = Mode.BOARD
		_words = ""
	elif _mode == Mode.BOARD:
		_mode = Mode.WALK
	board.hovered = -1
	%BoardHint.visible = _mode == Mode.BOARD
	%BoardText.text = "Click a job to take it, and once more to give it back.     E  Step back" if Net.am_captain() else "Only the captain can take a job. That is %s.     E  Step back" % Net.name_of(Net.captain())


func _card_under(at: Vector2) -> int:
	if _reading < 0.9:
		return -1
	var pixel := at * Vector2(view.size) / size
	return board.card_at(walker.camera.project_ray_origin(pixel), walker.camera.project_ray_normal(pixel))


func _choose(card: int) -> void:
	if card < 0:
		return
	if not Net.am_captain():
		Sfx.play("deny", -6.0)
		return
	var job := board.jobs[card]
	Sfx.play("message", -4.0)
	game.shore_leave.choose_job("" if game.mission.job == job.id else job.id)


# ------------------------------------------------------------------- talking

func _talk_to(guest: Guest) -> void:
	_say(guest.lines[guest.next % guest.lines.size()], guest.name, guest.folk, VOICES[guest.folk.species])
	guest.next += 1


## Something that we think ourselves.
func _say_that(text: String) -> void:
	_say(text, "", null, 0.0)


func _say(text: String, who: String, folk: Folk, voice: float) -> void:
	_words = text
	_speaker = folk
	_voice = voice
	_said = 0.0 if voice > 0.0 else float(text.length())
	_quiet = 0.0
	_syllable = 0
	%Speaker.text = who
	%Speaker.visible = not who.is_empty()


func _talk(delta: float) -> void:
	%Speech.visible = not _words.is_empty() and _mode != Mode.BOARD
	if _words.is_empty():
		return
	if _said < _words.length():
		_said += delta * TALKS
		var syllable := floori(_said / 3.2)
		if syllable != _syllable and _voice > 0.0:
			_syllable = syllable
			Sfx.play("voice_%d" % (hash(_words.substr(syllable * 3, 3)) % 3 + 1), -13.0, _voice * randf_range(0.88, 1.14))
	else:
		_quiet += delta
	%Words.text = _words
	%Words.visible_characters = ceili(_said)
	var is_gone := _speaker != null and _speaker.global_position.distance_to(walker.global_position) > 4.5
	if _quiet > WORDS_STAY or is_gone:
		_words = ""
		_speaker = null


# ------------------------------------------------------------------ drinking

func _on_ordered(id: int, drink: int) -> void:
	var place := walker.position
	if id != Net.my_id():
		if not _mates.has(id):
			return
		place = (_mates[id] as Mate).folk.position
	bartender.take_order(id, drink, place)


## The bartender has put a drink on the counter.
func _on_served(id: int, drink: int, place: Vector3) -> void:
	var order := Order.new()
	order.id = id
	order.drink = drink
	order.glass = _glass(DRINKS[drink])
	order.glass.position = place
	view.add_child(order.glass)
	_orders.append(order)
	if id == Net.my_id():
		var spot := _add_spot(place + Vector3.UP * 0.1, "Take the %s" % DRINKS[drink].name, func() -> void: pass, 2.8)
		spot.action = func() -> void:
			_spots.erase(spot)
			_forget_order(order)
			_take(drink)


func _forget_order(order: Order) -> void:
	order.glass.queue_free()
	_orders.erase(order)


func _take(drink: int) -> void:
	_drink = drink
	_sips = SIPS_PER_DRINK
	if _in_hand:
		_in_hand.queue_free()
	_in_hand = Node3D.new()
	_in_hand.add_child(_glass(DRINKS[drink]))
	var arm := Folk.make_thing("Arm", ["8a7a70", "8a7a70", "c8ccd2", Roles.COLORS[maxi(Net.my_role(), 0)].to_html(false), "9fe8ff"])
	_in_hand.add_child(arm)
	walker.camera.add_child(_in_hand)
	_say_that("%s. Click to drink." % DRINKS[drink].name)


func _sip() -> void:
	if _drink >= 0 and _sipping <= 0.0:
		_sipping = 1.5
		# Cheers!
		for mate: Mate in _mates.values():
			if mate.doing & SIPS and mate.folk.position.distance_to(walker.position) < 2.4:
				Sfx.play("glass", -7.0, 1.2)


func _drink_up(delta: float) -> void:
	for order in _orders.duplicate():  # others have taken theirs by then
		order.age += delta
		if order.id != Net.my_id() and order.age > 2.2:
			_forget_order(order)
	if _sipping > 0.0:
		var before := _sipping
		_sipping -= delta
		if before > 0.75 and _sipping <= 0.75:
			var drink := DRINKS[_drink]
			Sfx.play("sip", -7.0)
			_say_that(drink.taste)
			if drink.effect == &"sober":
				for effect: StringName in _effects:
					_effects[effect] = 0.0
			else:
				_effects[drink.effect] = minf(1.0, _effects[drink.effect] + 0.6)
				_effects[&"sway"] = minf(1.0, _effects[&"sway"] + 0.16)
			_sips -= 1
		if _sipping <= 0.0 and _sips <= 0:
			_drink = -1
			_in_hand.queue_free()
			_in_hand = null
	if _in_hand:
		var lift := smoothstep(1.5, 1.0, _sipping) * smoothstep(0.0, 0.45, _sipping)
		var swing := Vector3(sin(game.shown_time() * 1.1) * 0.004, sin(game.shown_time() * 1.7) * 0.004 - 0.012 * walker.speed() / Walker.RUN, 0.0)
		_in_hand.position = Vector3(0.25, -0.27, -0.46).lerp(Vector3(0.02, -0.155, -0.235), lift) + swing
		_in_hand.rotation = Vector3(0.95 * smoothstep(0.55, 1.0, lift), 0.0, 0.0)
	_waving = maxf(0.0, _waving - delta)
	for effect: StringName in _effects:
		_effects[effect] = maxf(0.0, _effects[effect] - delta / WEARS_OFF)
		if effect != &"light":
			_eyes.set_shader_parameter(effect, smoothstep(0.0, 0.5, _effects[effect] as float))
	walker.weight = lerpf(1.0, 0.22, smoothstep(0.0, 0.4, _effects[&"light"] as float))


# --------------------------------------------------------------- the others

func _send(delta: float) -> void:
	_send_timer += delta
	var doing := (_drink + 1) + (WAVES if _waving > 0.0 else 0) + (SIPS if _sipping > 0.0 else 0)
	var now := [walker.position.snappedf(0.01), walker.turn.snappedf(0.02), doing]
	if (_send_timer > SEND_EVERY and now != _sent) or _send_timer > SEND_ANYWAY:
		_send_timer = 0.0
		_sent = now
		game.shore_leave.walk(now[0], now[1], doing)


func _on_moved(id: int, place: Vector3, turn: Vector2, doing: int) -> void:
	var mate: Mate = _mates.get(id)
	if mate == null:
		mate = Mate.new()
		mate.folk = Folk.make("Crew")
		mate.folk.number = id % 97
		mate.folk.position = place
		mate.label = Label3D.new()
		mate.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		mate.label.font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")
		mate.label.font_size = 44
		mate.label.outline_size = 12
		mate.label.pixel_size = 0.0030
		mate.label.position.y = 2.06
		mate.folk.add_child(mate.label)
		$View/Folk.add_child(mate.folk)
		_mates[id] = mate
	if (doing & 15) != (mate.doing & 15):
		var drink := (doing & 15) - 1
		mate.folk.hold(_glass(DRINKS[drink]) if drink >= 0 and drink < DRINKS.size() else null)
	if doing & SIPS and not mate.doing & SIPS and _sipping > 0.0 and mate.folk.position.distance_to(walker.position) < 2.4:
		Sfx.play("glass", -7.0, 1.2)
	mate.place = place
	mate.turn = turn
	mate.doing = doing


func _move_mates(time: float, beat: float, delta: float) -> void:
	for id: int in _mates.keys():
		var mate: Mate = _mates[id]
		if not game.shore_leave.guests.has(id):
			mate.folk.queue_free()
			_mates.erase(id)
			continue
		var role := Net.role_of(id)
		if role != mate.role or mate.label.text.is_empty():
			mate.role = role
			mate.label.text = Net.name_of(id)
			mate.label.modulate = Roles.color_of(role).lightened(0.3)
			mate.folk.tint(3, Roles.color_of(role))
		var before := mate.folk.position
		mate.folk.position = before.lerp(mate.place, 1.0 - exp(-11.0 * delta))
		mate.folk.rotation.y = lerp_angle(mate.folk.rotation.y, mate.turn.x, 1.0 - exp(-12.0 * delta))
		var went := Vector2(mate.folk.position.x - before.x, mate.folk.position.z - before.z).length()
		mate.folk.pace = lerpf(mate.folk.pace, went / maxf(delta, 0.001), 1.0 - exp(-10.0 * delta))
		# Whoever stands on the dance floor dances.
		var floor_ := BarPlan.spot(BarPlan.PLAN.data.dance)
		var is_dancing := mate.folk.pace < 0.25 and maxf(absf(mate.folk.position.x - floor_.x), absf(mate.folk.position.z - floor_.z)) < 2.0
		mate.folk.doing = Folk.Doing.DANCE if is_dancing else Folk.Doing.WALK if mate.folk.pace > 0.12 else Folk.Doing.STAND
		mate.folk.looks_up = mate.turn.y
		mate.folk.faces_ahead = true
		mate.folk.waving = move_toward(mate.folk.waving, float(mate.doing & WAVES > 0), delta * 4.0)
		mate.folk.sips = mate.doing & SIPS > 0
		mate.folk.pose(time, beat, delta)
