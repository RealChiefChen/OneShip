extends Station
## The Comms control panel: every contact on the left, the sensor scope in the
## middle, and on the right the receiver that scans the selected contact, with
## buttons that send it to the Pilot and the Gunner. There is no window; the scope
## is how Comms sees what is out there.

const TUNE_SPEED := 0.34
const MAX_ROWS := 14

var _selected := 0
var _controls := ControlSender.new(1.0 / 15.0)
var _list_timer := 0.0
var _rows: Array[ContactButton] = []


func setup() -> void:
	for i in MAX_ROWS:
		var row := ContactButton.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.tint = Roles.COLORS[Roles.COMMS]
		row.pressed.connect(func() -> void: _select(row.id))
		%Contacts.add_child(row)
		_rows.append(row)
	%Scope.contact_clicked.connect(_select)
	%Knob.turned.connect(func(amount: float) -> void: %Tuner.turn(amount))
	%ToHelm.pressed.connect(_send_to_helm)
	%ToGunner.pressed.connect(_send_to_gunner)


func keys() -> Array:
	return [["W S", "Choose a contact"], ["A D / Wheel", "Tune the receiver"], ["1", "Send to helm"], ["2", "Send to gunner"]]


func _unhandled_input(event: InputEvent) -> void:
	if not is_active():
		return
	if event.is_action_pressed(&"contact_previous"):
		_step(-1)
	elif event.is_action_pressed(&"contact_next"):
		_step(1)
	elif event.is_action_pressed(&"send_to_helm"):
		_send_to_helm()
	elif event.is_action_pressed(&"send_to_gunner"):
		_send_to_gunner()
	elif event.is_action_pressed(&"tune_up_step"):
		%Tuner.turn(0.02)
	elif event.is_action_pressed(&"tune_down_step"):
		%Tuner.turn(-0.02)


func update(delta: float, active: bool) -> void:
	var turning := 0.0
	if active:
		turning = Input.get_axis(&"tune_down", &"tune_up") + float(%Higher.button_pressed) - float(%Lower.button_pressed)
		%Tuner.turn(clampf(turning, -1.0, 1.0) * TUNE_SPEED * delta)
	%Lower.lit = turning < 0.0
	%Higher.lit = turning > 0.0
	%Knob.value = %Tuner.dial

	_list_timer -= delta
	if _list_timer <= 0.0:
		_list_timer = 0.15
		_update_list()
		_update_gauges()
	if _controls.is_due([_selected, %Tuner.dial], delta):
		ship.sensors.tune(_selected, %Tuner.dial)


# --------------------------------------------------------------- contacts

## What the sensors can see: huge things first, then beacons, then everything else. The nearest
## come first.
func _visible_contacts() -> Array[Contact]:
	var found := game.contacts().filter(func(c: Contact) -> bool:
		return c.kind != Contact.Kind.FRIENDLY and ship.sensors.can_detect(c))
	found.sort_custom(func(a: Contact, b: Contact) -> bool:
		if a.is_huge() != b.is_huge():
			return a.is_huge()
		if a.is_beacon() != b.is_beacon():
			return a.is_beacon()
		return a.gap_to_ship() < b.gap_to_ship())
	return found


func _update_list() -> void:
	var found := _visible_contacts()
	var still_there := found.any(func(c: Contact) -> bool: return c.id == _selected)
	if not still_there:
		_selected = found[0].id if not found.is_empty() else 0
	for i in MAX_ROWS:
		if i < found.size():
			_rows[i].show_contact(found[i], found[i].id == _selected)
		else:
			_rows[i].show_nothing()
	%Scope.selected = _selected
	%Count.text = str(found.size())
	var hostiles := found.filter(ship.sensors.on_tracker).size()
	%Hostiles.text = str(hostiles)
	%Hostiles.color = Console.DANGER if hostiles > 0 else Console.BRIGHT


func _update_gauges() -> void:
	var sensors := ship.sensors
	var known := game.contacts().filter(sensors.is_identified)
	%SensorPower.value = ship.power.level(Roles.COMMS) * 100.0
	var here := game.universe.place_of(ship.global_position).cell
	%Screen.caption = "Position  %d, %d, %d km" % [here.x, here.y, here.z]
	%Range.text = "%.1f km" % (sensors.detection_range() / 1000.0)
	var storm := game.storms.edge_distance()
	%Storm.text = "Inside" if storm < 0.0 else "None" if storm == INF else "%d km" % ceili(storm)
	%Storm.color = IonStorms.TINT if storm < 0.0 else Console.BRIGHT
	%GateFound.on = known.any(func(c: Contact) -> bool: return c.kind == Contact.Kind.GATE)
	%StationFound.on = known.any(func(c: Contact) -> bool: return c.kind == Contact.Kind.STATION)
	%HelmMarker.on = not sensors.nav_targets.is_empty()
	%HelmMarker.label = "Helm: %d" % sensors.nav_targets.size()
	%GunnerTarget.on = not sensors.fire_targets.is_empty()
	%GunnerTarget.label = "Gunner: %d" % sensors.fire_targets.size()


func read_instruments() -> void:
	var contact := game.contact(_selected)
	var sensors := ship.sensors
	var known := contact != null and sensors.is_identified(contact)
	var scanning := contact != null and not known
	# A beacon can be heard from far away, but only the scan shows where it is.
	var located := known or (scanning and not contact.is_beacon())
	%ToHelm.disabled = not located
	%ToGunner.disabled = contact == null or not sensors.can_send_to_gunner(contact)
	%ToHelm.lit = contact != null and sensors.nav_targets.has(contact.id)
	%ToGunner.lit = contact != null and sensors.fire_targets.has(contact.id)
	%ToHelm.caption = "Clear marker" if %ToHelm.lit else "Send to helm"
	%ToGunner.caption = "Clear target" if %ToGunner.lit else "Send to gunner"

	%Tuner.enabled = scanning
	%Tuner.message = "No signal" if contact == null else "Scan complete"
	var quality := sensors.match_quality(%Tuner.dial) if scanning else 0.0
	%Match.color = Console.WARNING.lerp(Console.GOOD, quality)
	%Match.value = quality * 100.0
	%Match.override_text = "" if scanning else "-"
	%Scan.value = sensors.progress_of(contact) * 100.0 if contact else 0.0
	%Scan.override_text = "Done" if known else "" if contact else "-"

	if contact == null:
		%ContactName.text = "No contacts"
		%ContactInfo.text = "Nothing in range. More power extends the sensors."
	else:
		%ContactName.text = sensors.label_of(contact)
		%ContactInfo.text = contact.description if known else _how_to_scan(contact)
	Console.color_text(%ContactName, SensorScope.color_of(contact) if contact else Console.BRIGHT)
	_update_position(contact if located else null)


func _how_to_scan(contact: Contact) -> String:
	var text := "Match the waves to scan it."
	if contact.is_huge():
		text = "The echo is %.1f km long. " % (contact.length() / Place.KILOMETER) + text
	if game.storms.is_inside():
		text += " It takes twice as long in an ion storm."
	return text


## Where the contact is, in the same terms as the scales in the Gunner's window.
func _update_position(contact: Contact) -> void:
	if contact == null:
		for readout: Readout in [%Distance, %Closing, %Bearing, %Elevation]:
			readout.text = "-"
		return
	var away := ship.sensors.whereabouts(contact) - ship.global_position
	var local := ship.global_basis.inverse() * away.normalized()
	%Distance.text = Console.meters(contact.gap_to_ship())
	%Closing.text = "%d m/s" % roundi((ship.velocity - contact.velocity()).dot(away.normalized()))
	%Bearing.text = "%03d°" % posmod(roundi(rad_to_deg(atan2(local.x, -local.z))), 360)
	%Elevation.text = "%+d°" % roundi(rad_to_deg(asin(clampf(local.y, -1.0, 1.0))))


func _select(id: int) -> void:
	if id != 0:
		_selected = id
		_list_timer = 0.0
		Sfx.play("click")


func _step(direction: int) -> void:
	var ids := _visible_contacts().map(func(c: Contact) -> int: return c.id)
	if not ids.is_empty():
		_select(ids[posmod(ids.find(_selected) + direction, ids.size())])


func _send_to_helm() -> void:
	if not %ToHelm.disabled:
		ship.sensors.send_to_helm(_selected)
		Sfx.play("message", -6.0)


func _send_to_gunner() -> void:
	if not %ToGunner.disabled:
		ship.sensors.send_to_gunner(_selected)
		Sfx.play("message", -6.0)


func _on_ship_hit(facing: int, shielded: bool, amount: float) -> void:
	super(facing, shielded, amount)
	%Scope.disturb(amount * (0.02 if shielded else 0.06))
