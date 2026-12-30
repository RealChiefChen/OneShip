@tool
class_name NoPower
extends ConsolePlate
## A plate that comes up in front of a station that has been given no power at all. It offers to
## take some back from the Power station.

## The station behind it.
var station: Station


func _ready() -> void:
	super()
	if Engine.is_editor_hint():
		set_process(false)
		return
	%Take.pressed.connect(func() -> void: station.take_power())


func _process(_delta: float) -> void:
	visible = not station.has_power()
	if not visible:
		return
	%Heading.text = "%s has no power" % Roles.NAMES[station.role]
	var left := station.ship.power.pips[Roles.POWER] > 0
	%Take.disabled = not left
	%Hint.text = "Nothing works here until there is some again." if left else "The Power station has none left either. Ask the crew for some."
	%Heading.modulate.a = 1.0 if fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6 else 0.45
