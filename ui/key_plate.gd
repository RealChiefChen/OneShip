@tool
class_name KeyPlate
extends ConsolePlate
## The strip along the bottom of every station that lists its keys. H hides it.

const HEIGHT := 21.0

var _label := RichTextLabel.new()


func _init() -> void:
	padding = 1
	has_battery = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.bbcode_enabled = true
	_label.scroll_active = false
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


## `keys` is a list of [keys, what they do].
func show_keys(keys: Array, tint: Color) -> void:
	var parts := PackedStringArray()
	for item: Array in keys:
		parts.append("[color=#%s]%s[/color] %s" % [tint.to_html(false), item[0], item[1]])
	_label.text = "[font_size=13]%s[/font_size]" % "    ".join(parts)


func build(module: PanelModule) -> void:
	module.add_plate(Console.PLATE.darkened(0.45), false, 6.0)
