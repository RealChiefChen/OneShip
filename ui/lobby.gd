extends Control
## Where the crew gathers and picks stations before the captain launches.

const CARD := preload("res://ui/role_card.tscn")


func _ready() -> void:
	for role in Roles.COUNT:
		var card: RoleCard = CARD.instantiate()
		card.role = role
		%Cards.add_child(card)
	for level in Net.DIFFICULTIES:
		%Difficulty.add_item(level)
	MenuScale.sharpen_choices(%Difficulty)
	%Difficulty.set_item_tooltip(Net.PEACEFUL, "Nobody ever fires at the ship")
	%Difficulty.item_selected.connect(Net.choose_difficulty)
	%Seed.max_length = Net.MAX_SEED
	%Seed.text_submitted.connect(func(_text: String) -> void: %Seed.release_focus())
	%Seed.focus_exited.connect(_choose_seed)
	%NewSeed.pressed.connect(Net.choose_seed.bind(""))
	%Launch.pressed.connect(_launch)
	%Leave.pressed.connect(func() -> void: Net.leave())
	Net.crew_changed.connect(_update)

	var addresses := Net.lan_addresses()
	if addresses.is_empty():
		addresses.append("127.0.0.1")
	%AddressBox.visible = multiplayer.is_server()
	%Address.text = " or ".join(addresses.slice(0, 2))
	%Copy.pressed.connect(DisplayServer.clipboard_set.bind(addresses[0]))
	_update()


func _choose_seed() -> void:
	if %Seed.text != Net.world_seed:
		Net.choose_seed(%Seed.text)


## Whatever has been typed counts, even without pressing Enter.
func _launch() -> void:
	if %Seed.has_focus():
		%Seed.release_focus()
	Net.launch()


func _update() -> void:
	var parts := PackedStringArray()
	for id: int in Net.crew:
		var member: Dictionary = Net.crew[id]
		var tint := "#" + Roles.color_of(member.role).to_html(false)
		var text := "[color=%s]%s[/color]" % [tint, member.name.replace("[", "[lb]")]
		if id == Net.captain():
			text += " (captain)"
		parts.append(text)
	%Crew.text = "Aboard: %d of %d.  %s" % [Net.crew.size(), Net.MAX_CREW, ",  ".join(parts)]

	var captain := Net.am_captain()
	%Difficulty.select(Net.difficulty)
	%Difficulty.disabled = not captain
	if not %Seed.has_focus():
		%Seed.text = Net.world_seed
	%Seed.editable = captain
	%NewSeed.disabled = not captain
	%Launch.disabled = not captain
	%Launch.text = "Launch" if captain else "Waiting for %s" % Net.name_of(Net.captain())
