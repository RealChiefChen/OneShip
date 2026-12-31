class_name NavArrows
extends SpaceMap
## The arrows on the Pilot's nav screen, one below the other. Each of them is a solid thing that points
## to a place in space, as seen from the Pilot's seat: away from the Pilot is straight ahead. The ring
## around it lies flat, like the wings of the ship. NavPage says when to draw them.

## How long an arrow is, and how wide the ring around it, in rows.
const LENGTH := 0.86
const RING := 0.43

var rows := 5

var _arrows: Array[Node3D] = []
var _paints: Array[ShaderMaterial] = []
var _rings: MapLines


func _init() -> void:
	from_above = 0.50
	can_turn = false
	on_demand = true


func set_up() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = rows
	for i in rows:
		_paints.append(new_hologram(Color.WHITE))
		_arrows.append(new_arrow(_paints[i], 0.17))
		stage.add_child(_arrows[i])
	_rings = new_lines()


## Each of them is [direction as seen from the ship, color, whether it is straight ahead].
func point_to(ways: Array[Array]) -> void:
	_rings.clear()
	aim()
	for i in rows:
		_arrows[i].visible = i < ways.size()
		if i < ways.size():
			var way: Vector3 = ways[i][0]
			var middle := camera.basis.y * ((rows - 1) / 2.0 - i)
			_arrows[i].transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.BACK).scaled(Vector3.ONE * LENGTH), middle)
			_paints[i].set_shader_parameter(&"tint", (ways[i][1] as Color).lightened(0.35))
			var is_ahead_now: bool = ways[i][2]
			_rings.arc(middle, Vector3.RIGHT * RING, Vector3.BACK * RING, Color(ways[i][1], 1.0 if is_ahead_now else 0.5), 3.0 if is_ahead_now else 1.6, 0.0, TAU, 32)
	_rings.finish()
	draw_once()


func glow() -> Color:
	return Color.TRANSPARENT
