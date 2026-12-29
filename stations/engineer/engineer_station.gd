extends Station
## The Engineer's control panel: repairs and the hyperdrive on the left, a hologram of
## the ship and the welding torch in the middle, engines on the right. There is no
## window; the hologram is how the Engineer sees the ship.

const VENT_ACTIONS: Array[StringName] = [&"vent_port", &"vent_starboard"]

var _rows: Array[ConsoleButton] = []
var _vent_open: Array[bool] = [false, false]
## For noticing when the torch moves on by itself: what it was working on a
## moment ago, and what the Engineer picked by hand.
var _last_assigned := -1
var _picked := -1
var _moved_on := 0.0

@onready var _hologram: HologramView = %HologramView
@onready var _heat_dials: Array[DialGauge] = [%PortHeat, %StarboardHeat]
@onready var _lamps: Array[StatusLamp] = [%PortLamp, %StarboardLamp]
@onready var _vents: Array[ConsoleButton] = [%VentPort, %VentStarboard]
@onready var _conditions: Array[Readout] = [%PortCondition, %StarboardCondition]
@onready var _trends: Array[Readout] = [%PortTrend, %StarboardTrend]


func setup() -> void:
	for target in DamageControl.TARGETS.size():
		var row := ConsoleButton.new()
		row.custom_minimum_size = Vector2(0, 45)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.caption = DamageControl.TARGETS[target]
		row.key = str(target + 1)
		row.tint = Roles.COLORS[Roles.ENGINEER]
		row.pressed.connect(_select.bind(target))
		%Targets.add_child(row)
		_rows.append(row)
	%Labels.chosen.connect(_select)
	%WeldBar.welded.connect(_on_welded)
	%WeldBar.missed.connect(_on_missed)
	%Weld.button_down.connect(func() -> void: %WeldBar.strike())
	for engine in 2:
		_vents[engine].button_down.connect(_set_vent.bind(engine, true))
		_vents[engine].button_up.connect(_set_vent.bind(engine, false))
	%Restart.pressed.connect(_restart_engines)
	%Jump.pressed.connect(_press_hyperdrive)
	%JumpRange.text = "10,000 km"


func keys() -> Array:
	return [["W S / 1-6", "Choose what to repair"], ["Space", "Weld"], ["Q E", "Vent an engine (hold)"], ["R", "Restart engines"], ["J", "Hyperdrive"], ["Drag", "Turn the hologram"]]


func _unhandled_input(event: InputEvent) -> void:
	if not is_active() or event.is_echo():
		return
	var assigned := ship.damage_control.assigned
	var count := DamageControl.TARGETS.size()
	if event.is_action_pressed(&"repair_previous"):
		_select(posmod(assigned - 1, count))
	elif event.is_action_pressed(&"repair_next"):
		_select(posmod(assigned + 1, count))
	elif event.is_action_pressed(&"weld"):
		%WeldBar.strike()
	elif event.is_action_pressed(&"restart_engines"):
		_restart_engines()
	elif event.is_action_pressed(&"hyperjump"):
		_press_hyperdrive()
	elif event is InputEventKey and event.pressed and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_6:
		_select(event.physical_keycode - KEY_1)
	for engine in 2:
		if event.is_action_pressed(VENT_ACTIONS[engine]):
			_set_vent(engine, true)
		elif event.is_action_released(VENT_ACTIONS[engine]):
			_set_vent(engine, false)


func update(delta: float, active: bool) -> void:
	if not active:
		_set_vent(0, false)
		_set_vent(1, false)
	_moved_on = maxf(0.0, _moved_on - delta)


func read_instruments() -> void:
	var damage_control := ship.damage_control
	var assigned := damage_control.assigned
	_hologram.selected = assigned
	for target in _rows.size():
		var health := damage_control.health_of(target)
		_rows[target].lit = target == assigned
		_rows[target].level = health / 100.0
		_rows[target].level_color = ShipDiagram.health_color(health)
		_rows[target].reading = "%d%%" % ceili(health)
	var damaged := damage_control.health_of(assigned) < 99.95
	%WeldBar.enabled = damaged
	%WeldBar.speed = damage_control.torch
	%Weld.disabled = not damaged
	if _last_assigned != assigned:
		if _last_assigned >= 0 and _picked != assigned:
			_moved_on = 1.2
			Sfx.play("scan_done", -9.0)
		_last_assigned = assigned
		_picked = -1
	%Working.text = DamageControl.TARGETS[assigned]
	%Working.color = Console.WARNING if fmod(_moved_on, 0.3) > 0.12 else Console.BRIGHT
	%RepairPower.value = ship.power.level(Roles.ENGINEER) * 100.0
	_update_engines()
	_update_hyperdrive()


func _update_hyperdrive() -> void:
	var drive := ship.hyperdrive
	var full := drive.has_full_power()
	%JumpCharge.value = drive.charge * 100.0
	%JumpCharge.override_text = "Ready" if drive.is_ready() else "%d s left" % ceili(drive.seconds_left()) if drive.charge > 0.0 or drive.charging else "Empty"
	var fine := full or drive.is_ready()  # the jump itself takes no power
	%JumpPower.on = fine or drive.charging
	%JumpPower.label = "Ready to jump" if drive.is_ready() else "Full power" if full else "Needs 100% power"
	%JumpPower.color = Console.GOOD if fine else Console.DANGER
	%JumpPower.blinking = not fine
	%Jump.lit = drive.charging or drive.is_ready()
	if drive.is_ready():
		%Jump.caption = "Jump 10,000 km ahead"
	elif drive.charging:
		%Jump.caption = "Stop charging"
	else:
		%Jump.caption = "Charge the hyperdrive"


func _update_engines() -> void:
	var engines := ship.engines
	for engine in 2:
		var running := engines.online[engine] == 1
		_heat_dials[engine].value = engines.heat[engine]
		_heat_dials[engine].override_text = "" if running else "OUT"
		_lamps[engine].on = true
		_lamps[engine].color = Console.GOOD if running else Console.DANGER
		_lamps[engine].blinking = not running
		_vents[engine].lit = engines.venting[engine] == 1
		_conditions[engine].text = "%d%%" % ceili(engines.condition[engine])
		_conditions[engine].color = ShipDiagram.health_color(engines.condition[engine])
		var rate := engines.heat_rate(engine)
		var idle := engines.heat[engine] <= 0.0 and rate < 0.0
		_trends[engine].text = "Cold" if idle else "%+.1f a second" % rate
		_trends[engine].color = Console.WARNING if rate > 0.5 else Console.BRIGHT
	%Coolant.value = engines.coolant
	var restartable := engines.can_restart(0) or engines.can_restart(1)
	var out := engines.online[0] == 0 or engines.online[1] == 0
	%Restart.disabled = not restartable
	%Restart.lit = restartable
	%Restart.caption = "Restart engine" if restartable else "Too hot to restart" if out else "Both engines running"

	%Throttle.value = ship.helm.effort() * 100.0
	%Thrust.value = engines.thrust() * 100.0
	%Boosting.on = ship.helm.boosting
	%CanBoost.on = engines.can_boost()


# --------------------------------------------------------------- controls

func _select(target: int) -> void:
	_picked = target
	ship.damage_control.assign(target)
	Sfx.play("click")


func _restart_engines() -> void:
	ship.engines.restart()
	Sfx.play("click")


func _press_hyperdrive() -> void:
	ship.hyperdrive.press()
	Sfx.play("click")


func _set_vent(engine: int, open: bool) -> void:
	if _vent_open[engine] != open:
		_vent_open[engine] = open
		ship.engines.set_vent(engine, open)


func _on_welded(perfect: bool) -> void:
	%WeldBar.add_note("+%d%%" % roundi(ship.damage_control.weld_amount(perfect)))
	ship.damage_control.weld(perfect)
	# The sounds rise with the speed of the torch.
	var pitch := minf(2.0, 1.0 + 0.12 * (ship.damage_control.torch - 1.0))
	Sfx.play("weld", -2.0, pitch)
	Sfx.play("perfect" if perfect else "good", -7.0, pitch)


func _on_missed() -> void:
	ship.damage_control.miss()
	Sfx.play("deny", -4.0)


func _on_ship_hit(facing: int, shielded: bool, amount: float) -> void:
	super(facing, shielded, amount)
	_hologram.disturb(amount * (0.02 if shielded else 0.06))
