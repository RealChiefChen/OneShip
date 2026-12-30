@tool
class_name PowerChannel
extends ConsoleModule
## One role's column on the Power panel: its units of power, how well it is
## working, and the reset code when its breaker has tripped.

signal chosen

var role: int = Roles.PILOT
var selected := false:
	set(new_selected):
		if new_selected != selected:
			selected = new_selected
			queue_redraw()
## How much of the reset code has been typed.
var typed := 0

## Fades from 1 to 0 when somebody takes or hands out power.
var _flash := 0.0
var _shown_pips := -1
var _ink := Ink.new()


func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		return
	var tint := Roles.COLORS[role]
	%Title.text = Roles.NAMES[role]
	%Title.add_theme_color_override(&"font_color", tint)
	%Feeds.text = Roles.POWER_FEEDS[role]
	%Pips.color = tint
	%Add.tint = tint
	%Remove.tint = tint
	%Add.pressed.connect(change.bind(1))
	%Remove.pressed.connect(change.bind(-1))


func _process(delta: float) -> void:
	var power := Game.current.ship.power
	var tripped := power.is_tripped(role)
	if power.pips[role] != _shown_pips:
		_flash = 1.0 if _shown_pips >= 0 else 0.0
		_shown_pips = power.pips[role]
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 2.5)
		queue_redraw()
	%Pips.filled = power.pips[role]
	%Pips.tripped = tripped
	%Pips.starved = power.pips[role] * (1.0 - power.coverage())
	%Level.text = "Off" if power.is_off(role) else "Tripped" if tripped else "%d%%" % roundi(power.level(role) * 100.0)
	Console.color_text(%Level, Console.DANGER if tripped or power.level(role) < 0.3 else Console.WARNING if power.level(role) > 1.01 else Console.BRIGHT)
	%Strain.visible = not tripped
	%Strain.value = power.strain[role]
	%Code.visible = tripped
	%Code.code = power.codes[role]
	%Code.typed = typed


func build(module: PanelModule) -> void:
	module.solid.block(Rect2(module.area_of(self).position + Vector2(14, 3.5), Vector2(size.x - 28, 3)), 0.0, 2.0, Console.GLASS, Solid.GLOSS, 0.6)
	module.add_plate(Console.PLATE)


func _draw() -> void:
	var solid := Console.is_solid(self)
	if _ink.is_outdated([size, selected, _flash, solid]):
		var tint := Roles.COLORS[role]
		var area := Rect2(Vector2.ZERO, size)
		if solid:
			_ink.rect(area, Color(tint, (0.075 if selected else 0.0) + 0.16 * _flash))
			_ink.rect(Rect2(14, 3, size.x - 28, 4), Color(tint, 1.0 if selected else 0.34))
			_ink.put_on(self)
			return
		if selected:
			_ink.shape(Console.outline(area.grow(3.0), 9.0), Color(tint, 0.20))
		Console.plate(_ink, area, 8.0, Console.PLATE.lerp(tint, 0.10 + 0.25 * _flash) if selected or _flash > 0.0 else Console.PLATE)
		_ink.rect(Rect2(14, 0, size.x - 28, 3), Color(tint, 1.0 if selected else 0.40))
		for i in 2:
			Console.screw(_ink, Vector2(size.x - 8.0 if i else 8.0, size.y - 8.0), 0.8 + i)
	_ink.put_on(self)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			chosen.emit()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			change(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			change(-1)


## Asks for one unit of power more or less.
func change(step: int) -> void:
	chosen.emit()
	var power := Game.current.ship.power
	if step > 0 and (power.demand() >= power.supply() or power.pips[role] >= PowerGrid.MAX_PIPS):
		Sfx.play("deny", -8.0)
		return
	Sfx.play("click")
	if step > 0:
		power.add_pip(role)
	else:
		power.remove_pip(role)
