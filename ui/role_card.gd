class_name RoleCard
extends PanelContainer
## One station in the lobby: what the job is and who has taken it.

var role: int = Roles.PILOT

var _style: StyleBoxFlat


func _ready() -> void:
	_style = get_theme_stylebox(&"panel").duplicate()
	_style.border_width_top = 3
	add_theme_stylebox_override(&"panel", _style)
	%Title.text = Roles.NAMES[role]
	%Title.add_theme_color_override(&"font_color", Roles.COLORS[role])
	%Duties.text = Roles.DUTIES[role]
	%Take.pressed.connect(_on_pressed)
	Net.crew_changed.connect(_update)
	_update()


func _update() -> void:
	var holder := Net.holder_of(role)
	var mine := holder != 0 and holder == Net.my_id()
	var tint := Roles.COLORS[role]
	%Holder.text = Net.name_of(holder) if holder else "Empty"
	%Holder.add_theme_color_override(&"font_color", Color.WHITE if holder else Color(0.60, 0.69, 0.78))
	%Take.disabled = holder != 0 and not mine
	%Take.text = "Give it up" if mine else "Taken" if holder else "Take station"
	_style.border_color = Color(tint, 1.0 if holder else 0.4)
	_style.bg_color = Color(tint.darkened(0.84), 0.94) if mine else Color(0.028, 0.045, 0.078, 0.9)


func _on_pressed() -> void:
	Sfx.play("click")
	Net.request_station(Roles.NONE if Net.my_role() == role else role)
