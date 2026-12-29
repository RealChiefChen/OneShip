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
	%Difficulty.set_item_tooltip(Net.PEACEFUL, "Enemies never fire")
	%Difficulty.item_selected.connect(Net.choose_difficulty)
	%Launch.pressed.connect(Net.launch)
	%Leave.pressed.connect(func() -> void: Net.leave())
	Net.crew_changed.connect(_update)

	var addresses := Net.lan_addresses()
	if addresses.is_empty():
		addresses.append("127.0.0.1")
	%AddressBox.visible = multiplayer.is_server()
	%Address.text = " or ".join(addresses.slice(0, 2))
	%Copy.pressed.connect(DisplayServer.clipboard_set.bind(addresses[0]))
	_update()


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
	%Launch.disabled = not captain
	%Launch.text = "Launch" if captain else "Waiting for %s" % Net.name_of(Net.captain())
