class_name StationTab
extends Button
## One of the five tabs at the top of the screen: who is at that station and how
## much power it gets. Click it (or press its F key) to move there.

var role: int = Roles.PILOT

@onready var _role_label: Label = $Box/Top/Role
@onready var _key_label: Label = $Box/Top/Key
@onready var _holder_label: Label = $Box/Holder
@onready var _pips: PipBar = $Box/Pips
@onready var _mine: ColorRect = $Mine


func _ready() -> void:
	_role_label.text = Roles.NAMES[role]
	_role_label.add_theme_color_override(&"font_color", Roles.COLORS[role])
	_key_label.text = "F%d" % (role + 1)
	_pips.color = Roles.COLORS[role]
	_mine.color = Roles.COLORS[role]
	pressed.connect(Net.request_station.bind(role))
	Net.crew_changed.connect(update_holder)
	update_holder()


func update_holder() -> void:
	var holder := Net.holder_of(role)
	var is_me := holder == Net.my_id() and holder != 0
	_holder_label.text = "You" if is_me else Net.name_of(holder) if holder else "Empty"
	_holder_label.modulate.a = 1.0 if holder else 0.6
	_mine.visible = is_me
	tooltip_text = "" if is_me else "Ask %s to swap" % Net.name_of(holder) if holder else "Move to this station"


func _process(_delta: float) -> void:
	var power := Game.current.ship.power
	_pips.filled = power.pips[role]
	_pips.tripped = power.is_tripped(role)
	_pips.starved = power.pips[role] * (1.0 - power.coverage())
