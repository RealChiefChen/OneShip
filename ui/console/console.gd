class_name Console
## The look of the control panels: shared colors and drawing helpers.
##
## Every part in ui/console draws itself with these, so a change here restyles
## the Gunner, Engineer, Comms and Power screens together. The helpers add to an Ink,
## which then puts everything on the screen at once. See ink.gd.
##
## In the game the panels are solid, see panel_3d.gd. Then plates, caps and frames are real things,
## and all that is still drawn are letters and lights. In the editor, where a panel is only a
## flat layout, plate(), glass() and screw() show what will be there.

const PLATE := Color(0.185, 0.210, 0.248)
const CAP := Color(0.255, 0.288, 0.335)
const EDGE_LIGHT := Color(0.66, 0.74, 0.84, 0.36)
const EDGE_DARK := Color(0.0, 0.0, 0.0, 0.70)
const GLASS := Color(0.010, 0.020, 0.030)
## Text engraved in the metal, dimmer text, and bright text on a display.
const ENGRAVED := Color(0.78, 0.84, 0.91)
const FAINT := Color(0.57, 0.65, 0.73)
const BRIGHT := Color(0.95, 0.98, 1.00)

const GOOD := Color(0.42, 0.90, 0.60)
const WARNING := Color(1.00, 0.76, 0.30)
const DANGER := Color(1.00, 0.36, 0.28)

const DOT := preload("res://ui/console/dot.tres")
const RING := preload("res://ui/console/ring.tres")


## Whether something is on a solid panel. If so, it only has to draw its letters and lights.
static func is_solid(item: CanvasItem) -> bool:
	return Panel3D.of(item) != null


## A rectangle with its corners cut off, clockwise from the top left.
static func outline(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([
		Vector2(a.x + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), Vector2(a.x, a.y + cut)])


## A raised piece of metal, lit from above.
static func plate(ink: Ink, rect: Rect2, cut: float, color := PLATE, shadow := 3.0) -> void:
	if shadow > 0.0:
		ink.shape(outline(Rect2(rect.position + Vector2(0, shadow), rect.size).grow(1.0), cut), Color(0, 0, 0, 0.38))
	var points := outline(rect, cut)
	var shades := PackedColorArray()
	for point in points:
		var down := (point.y - rect.position.y) / maxf(rect.size.y, 1.0)
		shades.append(color.lightened(0.10).lerp(color.darkened(0.30), down))
	ink.shade(points, shades)
	ink.path(PackedVector2Array([points[6], points[7], points[0], points[1], points[2]]), EDGE_LIGHT)
	ink.path(PackedVector2Array([points[2], points[3], points[4], points[5], points[6]]), EDGE_DARK)


## A dark display set into the metal.
static func glass(ink: Ink, rect: Rect2, tint := Color(0.42, 0.60, 0.76)) -> void:
	ink.rect(rect.grow(2.0), Color(0, 0, 0, 0.55))
	ink.bar(Vector2(rect.position.x - 2, rect.end.y + 2.5), rect.end + Vector2(2, 2.5), EDGE_LIGHT)
	ink.rect(rect, GLASS)
	ink.fade(Rect2(rect.position, Vector2(rect.size.x, minf(rect.size.y, 70.0))), Color(tint, 0.10), Color(tint, 0.0))
	ink.frame(rect.grow(-0.5), Color(tint, 0.22))


static func screw(ink: Ink, at: Vector2, angle: float) -> void:
	ink.circle(at, 3.6, Color(0, 0, 0, 0.55))
	ink.circle(at + Vector2(0, -0.4), 2.8, Color(0.46, 0.51, 0.58))
	var slot := Vector2.from_angle(angle) * 2.3
	ink.line(at - slot, at + slot, Color(0.10, 0.12, 0.15))


## A round light. `glow` runs from 0 (off) to 1.
static func lamp(ink: Ink, at: Vector2, radius: float, tint: Color, glow: float, solid := false) -> void:
	if solid:
		if glow > 0.05:  # it shines on the plate around it
			ink.circle(at, radius * 3.4, Color(tint, 0.07 * glow))
			ink.circle(at, radius * 2.4, Color(tint, 0.13 * glow))
		ink.circle(at, radius + 0.5, Color(tint.lightened(0.12), lerpf(0.10, 1.0, glow)))
		return
	if glow > 0.05:
		ink.circle(at, radius * 2.4, Color(tint, 0.10 * glow))
		ink.circle(at, radius * 1.7, Color(tint, 0.18 * glow))
	ink.circle(at, radius + 1.6, Color(0.05, 0.06, 0.08))
	ink.arc(at, radius + 1.4, PI * 0.15, PI * 0.85, 11, EDGE_LIGHT)
	ink.circle(at, radius, tint.darkened(0.78).lerp(tint.lightened(0.15), glow))
	ink.circle(at - Vector2(radius, radius) * 0.30, radius * 0.32, Color(1, 1, 1, 0.16 + 0.55 * glow))


## A row of small lights, `share` of them lit.
static func leds(ink: Ink, rect: Rect2, share: float, tint: Color, cell := 7.0) -> void:
	var places := led_places(rect, cell)
	var lit := clampf(share, 0.0, 1.0) * places.size()
	for i in places.size():
		ink.rect(places[i], Color(tint, lerpf(0.14, 1.0, clampf(lit - i, 0.0, 1.0))))


## Where each of these lights is.
static func led_places(rect: Rect2, cell := 7.0) -> Array[Rect2]:
	var places: Array[Rect2] = []
	var count := maxi(1, floori((rect.size.x + 2.0) / cell))
	var step := (rect.size.x + 2.0) / count
	for i in count:
		places.append(Rect2(rect.position + Vector2(i * step, 0), Vector2(step - 2.0, rect.size.y)))
	return places


## The faint light of a display that is on, for a solid panel. It is brighter at the top.
static func shimmer(ink: Ink, rect: Rect2, tint: Color) -> void:
	ink.fade(Rect2(rect.position, Vector2(rect.size.x, minf(rect.size.y, 90.0))), Color(tint, 0.09), Color(tint, 0.0))


## A small dot for something that moves. All the dots that are drawn one after the other
## are a single order to the graphics card, and so are all the rings.
static func dot(canvas: CanvasItem, at: Vector2, radius: float, tint: Color) -> void:
	radius = radius * 1.1 + 0.5  # for the soft edge
	canvas.draw_texture_rect(DOT, Rect2(at.x - radius, at.y - radius, radius * 2.0, radius * 2.0), false, tint)


## A small ring with a thin line. `squash` makes it look like it is lying down.
static func ring(canvas: CanvasItem, at: Vector2, radius: float, tint: Color, squash := 1.0) -> void:
	var reach := Vector2(radius, radius * squash) * 1.25
	canvas.draw_texture_rect(RING, Rect2(at - reach, reach * 2.0), false, tint)


## A triangle that moves.
static func triangle(canvas: CanvasItem, a: Vector2, b: Vector2, c: Vector2, tint: Color) -> void:
	canvas.draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([tint, tint, tint]), PackedVector2Array())


## A see-through area with a bright edge, for something that covers a part of a screen. It must
## not have dents.
static func area(canvas: CanvasItem, points: PackedVector2Array, tint: Color) -> void:
	var ink := Ink.new()
	ink.shape(points, Color(tint, 0.16))
	points.append(points[0])
	ink.path(points, Color(tint, 0.7), 1.5)
	ink.put_on(canvas)


## Changes the color of a label's text, unless it is that color already. The label would
## be laid out all over again.
static func color_text(label: Label, color: Color) -> void:
	if label.get_theme_color(&"font_color") != color:
		label.add_theme_color_override(&"font_color", color)


## How bright something is that waits for an answer, from 0 to 1. It goes up and down all the time, but never out.
static func pulse() -> float:
	return 0.86 + 0.14 * sin(Time.get_ticks_msec() * 0.006)


## A distance, in kilometers if it is a long one.
static func meters(distance: float) -> String:
	return "%d m" % roundi(distance) if distance < 10000.0 else "%.1f km" % (distance / 1000.0)


## The color for a reading that is fine, or past one of its limits.
static func reading_color(value: float, normal: Color, danger_above: float, danger_below: float) -> Color:
	return DANGER if value > danger_above or value < danger_below else normal
