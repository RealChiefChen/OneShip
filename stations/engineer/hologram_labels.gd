class_name HologramLabels
extends Control
## The name and health of each part, in a row above and a row below the hologram
## with a line to the part. Click a label or a part to work on it; drag to turn
## the hologram.

signal chosen(target: int)

const BOX := Vector2(116, 34)

@export var window: ViewWindow
@export var hologram: HologramView

var _corners: Array[Vector2] = []
var _hovered := -1
var _dragged := 0.0


func _ready() -> void:
	mouse_exited.connect(func() -> void: _hovered = -1)


## Gives each label the place nearest its part, so that the lines do not cross.
func _slots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var order: Array[int] = []
	for i in HologramView.ANCHORS.size():
		spots.append(window.spot_of(HologramView.ANCHORS[i]) - position)
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return spots[a].x < spots[b].x)
	var places: Array[Vector2] = []
	places.resize(6)
	for column in 3:
		var a := order[column * 2]
		var b := order[column * 2 + 1]
		var x := 7.0 + (size.x - BOX.x - 14.0) * column / 2.0
		places[a if spots[a].y <= spots[b].y else b] = Vector2(x, 7.0)
		places[b if spots[a].y <= spots[b].y else a] = Vector2(x, size.y - BOX.y - 7.0)
	return places


func _process(delta: float) -> void:
	if window.view == null:
		return
	var places := _slots()
	if _corners.is_empty():
		_corners = places
	for i in 6:
		_corners[i] = _corners[i].lerp(places[i], 1.0 - exp(-8.0 * delta))
	queue_redraw()


func _draw() -> void:
	if _corners.is_empty():
		return
	var font := get_theme_default_font()
	var damage_control := Game.current.ship.damage_control
	for i in 6:
		var health := damage_control.health_of(i)
		var tint := ShipDiagram.health_color(health)
		var active := i == hologram.selected
		var box := Rect2(_corners[i], BOX)
		var spot := window.spot_of(HologramView.ANCHORS[i]) - position
		var above := box.position.y < size.y / 2.0
		var from := Vector2(box.get_center().x, box.end.y if above else box.position.y)
		var elbow := from + Vector2(0, 12.0 if above else -12.0)
		draw_polyline(PackedVector2Array([from, elbow, spot]), Color(tint, 0.95 if active else 0.45), 1.5 if active else 1.0, true)
		draw_circle(spot, 3.5 if active else 2.5, tint, true, -1.0, true)
		draw_rect(box, Color(tint.darkened(0.80), 0.92 if active else 0.78))
		draw_rect(box, Color(tint, 1.0 if active or i == _hovered else 0.35), false, 1.5 if active else 1.0)
		draw_string(font, box.position + Vector2(7, 14), DamageControl.TARGETS[i], HORIZONTAL_ALIGNMENT_LEFT, BOX.x - 10.0, 12, Console.BRIGHT if active else Console.ENGRAVED)
		draw_string(font, box.position + Vector2(7, 29), "%d%%" % ceili(health), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
		Console.leds(self, Rect2(box.position + Vector2(48, 20), Vector2(BOX.x - 55.0, 7)), health / 100.0, tint, 6.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hovered = _target_at(event.position)
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_dragged += event.relative.length()
			hologram.turn(Vector2(-event.relative.x, event.relative.y) * 0.009)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragged = 0.0
		elif _dragged < 6.0:
			var target := _target_at(event.position)
			if target >= 0:
				chosen.emit(target)


## The label under the mouse, or else the nearest part of the ship.
func _target_at(at: Vector2) -> int:
	if _corners.is_empty():
		return -1
	for i in 6:
		if Rect2(_corners[i], BOX).has_point(at):
			return i
	var best := -1
	var best_distance := 48.0
	for i in 6:
		var distance := at.distance_to(window.spot_of(HologramView.ANCHORS[i]) - position)
		if distance < best_distance:
			best = i
			best_distance = distance
	return best
