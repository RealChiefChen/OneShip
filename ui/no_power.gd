class_name NoPower
extends Control
## Covers a station that has been given no power at all, and offers to take some
## back from the Power station.

## The station underneath.
var station: Station


func _ready() -> void:
	%Take.pressed.connect(func() -> void: station.take_power())


func _process(_delta: float) -> void:
	visible = not station.has_power()
	if not visible:
		return
	$Shade.color.a = station.blackout
	%Heading.text = "%s has no power" % Roles.NAMES[station.role]
	var left := station.ship.power.pips[Roles.POWER] > 0
	%Take.disabled = not left
	%Hint.text = "Nothing works here until there is some again." if left else "The Power station has none left either. Ask for some on the intercom."
	%Heading.modulate.a = 1.0 if fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.6 else 0.45
