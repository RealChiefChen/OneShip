class_name StationTab
extends BaseButton
## One of the five station buttons on the crew panel: who is at that station and how
## much power it gets. Click it (or press its F key) to move there.
##
## It lights up while whoever is there wants to switch with us. While we want to switch with them, it is
## only dimly lit, and fills with light from the left while we hold V down.

## How strongly the station that we have asked for is lit, and how much more where the light has filled it.
const DIM := 0.16
const FILLED := 0.5

var role: int = Roles.PILOT

## Whether the player is at this station.
var _is_mine := false
## Whether somebody there wants to switch with us, and whether we want to switch with them. See Net.requests.
var _asks := false
var _is_wanted := false
var _ink := Ink.new()
## The key on a solid panel, and how far it is down, 0 to 1. The one of the player's own station
## stays down.
var _cap: Node3D
var _pushed := 0.0

@onready var _role_label: Label = $Box/Top/Role
@onready var _key_label: Label = $Box/Top/Key
@onready var _holder_label: Label = $Box/Middle/Holder
@onready var _ask_label: Label = $Box/Middle/Ask
@onready var _pips: PipBar = $Box/Pips
@onready var _hud := Game.current.hud


func _ready() -> void:
	_role_label.text = Roles.NAMES[role]
	_key_label.text = "F%d" % (role + 1)
	_pips.color = Roles.COLORS[role]
	pressed.connect(Net.request_station.bind(role))
	Net.crew_changed.connect(update_holder)
	for event: Signal in [button_down, button_up, mouse_entered, mouse_exited]:
		event.connect(queue_redraw)
	update_holder()


func update_holder() -> void:
	var holder := Net.holder_of(role)
	var is_me := holder == Net.my_id() and holder != 0
	_holder_label.text = "You" if is_me else Net.name_of(holder) if holder else "Empty"
	_holder_label.modulate.a = 1.0 if holder else 0.6
	_is_mine = is_me
	_asks = holder != 0 and holder == Net.asked_by()
	_is_wanted = role == Net.asked_for()
	_ask_label.text = _hud.switch_label(role)
	_role_label.add_theme_color_override(&"font_color", Console.GLASS if _asks else Roles.COLORS[role].lightened(0.5) if _is_wanted else Roles.COLORS[role])
	for label: Label in [_key_label, _holder_label, _ask_label]:
		if _asks or _is_wanted:  # dark letters on a bright key
			label.add_theme_color_override(&"font_color", Console.GLASS if _asks else Console.BRIGHT)
		else:
			label.remove_theme_color_override(&"font_color")
	queue_redraw()
	# A solid panel shows this next to the mouse. See Panel3D.
	set_meta(&"hint", "" if is_me else "Switch with %s" % Net.name_of(holder) if _asks else "Ask %s to switch" % Net.name_of(holder) if holder else "Move to this station")


## A large key that is lit from inside.
func build(module: PanelModule) -> void:
	var area := module.area_of(self)
	module.solid.drawn = 0.0
	module.solid.block(area.grow(-0.5), 0.0, 0.5, Color(0.012, 0.014, 0.018), Solid.RUBBER)
	module.solid.drawn = 1.0
	module.shade.shadow(area.grow(-0.5), 5.0, 0.3, 0.5)
	var shape := module.new_part()
	shape.block(area.grow(-2.0), 0.6, 11.0, Console.CAP, Solid.PLASTIC, 2.8, 5.0)
	shape.block(Rect2(area.position + Vector2(6.5, 7), Vector2(3.5, size.y - 16)), 10.0, 12.0, Console.GLASS, Solid.GLOSS, 0.7)
	_pips.add_to(shape, module.area_of(_pips).position, 10.0, 12.2)
	_cap = module.add_part(shape)
	_cap.position.z = -_pushed * 6.0 * Solid.UNIT


func _process(delta: float) -> void:
	var goal := 1.0 if is_pressed() else 0.45 if _is_mine else 0.0
	if is_instance_valid(_cap) and _pushed != goal:
		_pushed = move_toward(_pushed, goal, delta * 14.0)
		_cap.position.z = -_pushed * 6.0 * Solid.UNIT
	var power := Game.current.ship.power
	_pips.filled = power.pips[role]
	_pips.tripped = power.is_tripped(role)
	_pips.starved = power.pips[role] * (1.0 - power.coverage())
	if _asks or _is_wanted:
		queue_redraw()


func _draw() -> void:
	var tint := Roles.COLORS[role]
	var light := Console.pulse() if _asks else DIM if _is_wanted else 0.0
	var filled := _hud.force_share() if _is_wanted else 0.0
	var color := Console.CAP.lerp(tint, 0.30) if _is_mine else Console.CAP.darkened(0.25)
	if is_hovered():
		color = color.lightened(0.07)
	var solid := Console.is_solid(self)
	if _ink.is_outdated([size, color, is_pressed(), solid, light, filled]):
		var cap := Rect2(2, 1, size.x - 4, size.y - 4)
		if solid:
			if _is_mine:
				_ink.rect(Rect2(Vector2.ZERO, size), Color(tint, 0.26))
				_ink.fade(Rect2(Vector2(0, size.y * 0.3), Vector2(size.x, size.y * 0.7)), Color(tint, 0.0), Color(tint, 0.20))
			else:
				_ink.rect(Rect2(Vector2.ZERO, size), Color(0.75, 0.85, 1.0, 0.08) if is_hovered() else Color(0, 0, 0, 0.22))
		else:
			_ink.rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
			Console.plate(_ink, cap, 4.0, color, 0.0 if is_pressed() else 1.5)
		if light > 0.0:
			_ink.rect(Rect2(Vector2.ZERO, size), Color(tint, light))
			_ink.rect(Rect2(Vector2.ZERO, Vector2(size.x * filled, size.y)), Color(tint, FILLED))
			# The bars of power have the same color, so they need something dark behind them.
			_ink.rect(Rect2($Box.position + _pips.position, _pips.size).grow(3.0), Color(Console.GLASS, 0.9))
		_ink.rect(Rect2(cap.position + Vector2(5, 6), Vector2(3, cap.size.y - 12)), tint.lightened(0.2) if _is_mine else Color(tint, 0.35))
	_ink.put_on(self)
