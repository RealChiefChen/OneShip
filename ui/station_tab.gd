class_name StationTab
extends BaseButton
## One of the five station buttons on the crew panel: who is at that station and how
## much power it gets. Click it (or press its F key) to move there.

var role: int = Roles.PILOT

## Whether the player is at this station.
var _is_mine := false
var _ink := Ink.new()
## The key on a solid panel, and how far it is down, 0 to 1. The one of the player's own station
## stays down.
var _cap: Node3D
var _pushed := 0.0

@onready var _role_label: Label = $Box/Top/Role
@onready var _key_label: Label = $Box/Top/Key
@onready var _holder_label: Label = $Box/Holder
@onready var _pips: PipBar = $Box/Pips


func _ready() -> void:
	_role_label.text = Roles.NAMES[role]
	_role_label.add_theme_color_override(&"font_color", Roles.COLORS[role])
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
	queue_redraw()
	# A solid panel shows this next to the mouse. See Panel3D.
	set_meta(&"hint", "" if is_me else "Ask %s to swap" % Net.name_of(holder) if holder else "Move to this station")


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


func _draw() -> void:
	var tint := Roles.COLORS[role]
	var color := Console.CAP.lerp(tint, 0.30) if _is_mine else Console.CAP.darkened(0.25)
	if is_hovered():
		color = color.lightened(0.07)
	var solid := Console.is_solid(self)
	if _ink.is_outdated([size, color, is_pressed(), solid]):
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
		_ink.rect(Rect2(cap.position + Vector2(5, 6), Vector2(3, cap.size.y - 12)), tint.lightened(0.2) if _is_mine else Color(tint, 0.35))
	_ink.put_on(self)
