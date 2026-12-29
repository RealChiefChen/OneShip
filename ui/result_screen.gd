extends Control
## Shown when the crew makes it home, or does not.


func _ready() -> void:
	%Lobby.pressed.connect(Net.return_to_lobby)
	%Leave.pressed.connect(func() -> void: Net.leave())


func open(won: bool, game: Game) -> void:
	var mission := game.mission
	if won:
		%Heading.text = "Home safe"
		%Heading.add_theme_color_override(&"font_color", Color(0.45, 0.89, 0.62))
		%Story.text = "The last gate spits you out in friendly space. The ship is in one piece, more or less, and so is the crew."
	else:
		var lost := game.ship.damage_control.weakest()
		%Heading.text = "Ship lost"
		%Heading.add_theme_color_override(&"font_color", Color(1.0, 0.45, 0.38))
		%Story.text = "The %s gave way in sector %d of %d. Turn the damaged side away from the enemy and put the shields there while the Engineer works." % [DamageControl.TARGETS[lost].to_lower(), mission.sector, Mission.SECTORS]

	for child in %Stats.get_children():
		child.queue_free()
	var minutes := floori(mission.elapsed / 60.0)
	_add_stat("Jumps made", "%d of %d" % [Mission.SECTORS if won else mission.sector - 1, Mission.SECTORS])
	_add_stat("Hostiles destroyed", str(mission.kills))
	_add_stat("Damage repaired", "%d points" % roundi(game.ship.damage_control.repaired))
	_add_stat("Time", "%d:%02d" % [minutes, int(mission.elapsed) % 60])

	%Lobby.visible = Net.am_captain()
	%Waiting.visible = not Net.am_captain()
	show()


func _add_stat(title: String, value: String) -> void:
	var name_label := Label.new()
	name_label.text = title
	name_label.theme_type_variation = &"Caption"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Label.new()
	value_label.text = value
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	%Stats.add_child(name_label)
	%Stats.add_child(value_label)
