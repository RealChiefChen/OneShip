class_name StationTab
extends BaseButton
## One of the five station buttons on the crew panel: who is at that station and how
## much power it gets. Click it (or press its F key) to move there.

var role: int = Roles.PILOT

## Whether the player is at this station.
var _is_mine := false
var _ink := Ink.new()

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
	tooltip_text = "" if is_me else "Ask %s to swap" % Net.name_of(holder) if holder else "Move to this station"


func _process(_delta: float) -> void:
	var power := Game.current.ship.power
	_pips.filled = power.pips[role]
	_pips.tripped = power.is_tripped(role)
	_pips.starved = power.pips[role] * (1.0 - power.coverage())


func _draw() -> void:
	var tint := Roles.COLORS[role]
	var color := Console.CAP.lerp(tint, 0.30) if _is_mine else Console.CAP.darkened(0.25)
	if is_hovered():
		color = color.lightened(0.07)
	if _ink.is_outdated([size, color, is_pressed()]):
		var cap := Rect2(2, 1, size.x - 4, size.y - 4)
		_ink.rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		Console.plate(_ink, cap, 4.0, color, 0.0 if is_pressed() else 1.5)
		_ink.rect(Rect2(cap.position + Vector2(5, 6), Vector2(3, cap.size.y - 12)), tint.lightened(0.2) if _is_mine else Color(tint, 0.35))
	_ink.put_on(self)
