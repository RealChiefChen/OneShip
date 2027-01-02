extends Station
## The Power control panel: a window onto the reactor, its gauges, a column for
## each role that shares out its output, and a keypad for the codes that reset
## whatever has tripped.

const CHANNEL := preload("res://stations/power/power_channel.tscn")
const CODE_KEYS := {&"code_up": "U", &"code_down": "D", &"code_left": "L", &"code_right": "R"}
## The reactor's own restart code, as opposed to a role's breaker.
const REACTOR := -1

## The role whose bar is chosen. It is still the same when the player comes back to the station.
static var _selected: int = Roles.PILOT

var _channels: Array[PowerChannel] = []
var _code_target := Roles.NONE - 1
var _typed := ""

@onready var _breaker_lamps: Array[StatusLamp] = [%Breaker0, %Breaker1, %Breaker2, %Breaker3, %Breaker4]
@onready var _arrows: Array[ConsoleButton] = [%Left, %Up, %Down, %Right]


func setup() -> void:
	for channel_role in Roles.COUNT:
		var channel: PowerChannel = CHANNEL.instantiate()
		channel.role = channel_role
		channel.chosen.connect(_choose.bind(channel_role))
		%Channels.add_child(channel)
		_channels.append(channel)
	%Output.min_value = PowerGrid.OUTPUT_MIN
	%Output.max_value = PowerGrid.OUTPUT_MAX
	%Less.pressed.connect(_change_output.bind(-1))
	%More.pressed.connect(_change_output.bind(1))
	for i in 4:
		_breaker_lamps[i].label = Roles.POWER_FEEDS[i]
		_arrows[i].pressed.connect(_type.bind("LUDR"[i]))
	_breaker_lamps[4].label = Roles.POWER_FEEDS[4]


func keys() -> Array:
	return [["A D", "Choose a role"], ["W S", "More or less power"], ["Q E", "Reactor output"], ["Arrows", "Type a reset code"]]


func _unhandled_input(event: InputEvent) -> void:
	if not is_active():
		return
	if event.is_action_pressed(&"channel_previous"):
		_choose(posmod(_selected - 1, Roles.COUNT))
	elif event.is_action_pressed(&"channel_next"):
		_choose(posmod(_selected + 1, Roles.COUNT))
	elif event.is_action_pressed(&"pips_up", true):
		_channels[_selected].change(1)
	elif event.is_action_pressed(&"pips_down", true):
		_channels[_selected].change(-1)
	elif event.is_action_pressed(&"output_up", true):
		_change_output(1)
	elif event.is_action_pressed(&"output_down", true):
		_change_output(-1)
	else:
		for action: StringName in CODE_KEYS:
			if event.is_action_pressed(action):
				_type(CODE_KEYS[action])


func read_instruments() -> void:
	var power := ship.power
	for channel in _channels:
		channel.selected = channel.role == _selected
		channel.typed = _typed.length() if channel.role == _code_target else 0

	%Output.value = 0.0 if power.scrammed else float(power.output)
	%Output.override_text = "Offline" if power.scrammed else ""
	%Less.disabled = power.scrammed or power.output <= PowerGrid.OUTPUT_MIN
	%More.disabled = power.scrammed or power.output >= PowerGrid.OUTPUT_MAX
	%Heat.value = power.heat
	var spare := power.supply() - power.demand()
	%Made.text = "%d units" % power.supply()
	%Used.text = "%d units" % power.demand()
	%Used.color = Console.DANGER if spare < 0 else Console.BRIGHT
	%Spare.text = "%d short" % -spare if spare < 0 else str(spare)
	%Spare.color = Console.DANGER if spare < 0 else Console.GOOD if spare > 0 else Console.BRIGHT
	var rate := power.heat_rate()
	var heating := rate > 0.05
	%Trend.text = "Steady" if absf(rate) < 0.05 else "%+.1f a second" % rate
	%Trend.color = Console.WARNING if heating else Console.BRIGHT
	if heating and power.heat > 40.0:
		%Trend.text += ", %d s left" % ceili((100.0 - power.heat) / rate)

	%Online.on = not power.scrammed
	%Hot.on = power.heat > 75.0
	%Hot.blinking = true
	%Brownout.on = spare < 0
	%ShutDown.on = power.scrammed
	%ShutDown.blinking = true
	_update_breakers()


func _update_breakers() -> void:
	var power := ship.power
	for channel_role in Roles.COUNT:
		var lamp := _breaker_lamps[channel_role]
		var tripped := power.is_tripped(channel_role)
		lamp.on = true
		lamp.color = Console.DANGER if tripped else Console.GOOD
		lamp.blinking = tripped

	var target := _find_code_target()
	var code := ""
	if target == REACTOR:
		%CodeHint.text = "Type this to restart the reactor"
		code = power.restart_code
	elif target >= 0:
		%CodeHint.text = "Type this to reset %s" % Roles.POWER_FEEDS[target].to_lower()
		code = power.codes[target]
	elif power.scrammed:
		%CodeHint.text = "Reactor cooling to %d before restart" % roundi(PowerGrid.RESTART_BELOW)
	else:
		%CodeHint.text = "All breakers closed"
	%CodeDisplay.code = code
	%CodeDisplay.typed = _typed.length() if target == _code_target else 0
	for button in _arrows:
		button.disabled = code.is_empty()


# --------------------------------------------------------------- controls

func _choose(channel_role: int) -> void:
	if _selected != channel_role:
		_selected = channel_role
		Sfx.play("click")


func _change_output(steps: int) -> void:
	ship.power.change_output(steps)
	Sfx.play("click")


## Works out which code the arrow keys are for: the reactor first, then the
## selected role, then any other tripped breaker.
func _find_code_target() -> int:
	var power := ship.power
	if power.scrammed and power.heat < PowerGrid.RESTART_BELOW:
		return REACTOR
	if power.is_tripped(_selected):
		return _selected
	for channel_role in Roles.COUNT:
		if power.is_tripped(channel_role):
			return channel_role
	return REACTOR - 1


func _type(letter: String) -> void:
	var target := _find_code_target()
	if target != _code_target:
		_code_target = target
		_typed = ""
	if target < REACTOR:
		return
	var code: String = ship.power.restart_code if target == REACTOR else ship.power.codes[target]
	if _typed.length() < code.length() and code[_typed.length()] == letter:
		_typed += letter
		Sfx.play("click", 2.0, 1.0 + 0.12 * _typed.length())
	else:
		_typed = ""
		Sfx.play("deny", -5.0)
	if _typed == code and not code.is_empty():
		ship.power.enter_code(target, _typed)
		Sfx.play("perfect", -6.0)
		_typed = ""
		_code_target = REACTOR - 1
