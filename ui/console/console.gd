class_name Console
## The look of the control panels: shared colors and drawing helpers.
##
## Every part in ui/console draws itself with these, so a change here restyles
## the Gunner, Engineer, Comms and Power screens together.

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


## A rectangle with its corners cut off, clockwise from the top left.
static func outline(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([
		Vector2(a.x + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), Vector2(a.x, a.y + cut)])


## A raised piece of metal, lit from above.
static func plate(canvas: CanvasItem, rect: Rect2, cut: float, color := PLATE, shadow := 3.0) -> void:
	if shadow > 0.0:
		canvas.draw_colored_polygon(outline(Rect2(rect.position + Vector2(0, shadow), rect.size).grow(1.0), cut), Color(0, 0, 0, 0.38))
	var points := outline(rect, cut)
	var shades := PackedColorArray()
	for point in points:
		var down := (point.y - rect.position.y) / maxf(rect.size.y, 1.0)
		shades.append(color.lightened(0.10).lerp(color.darkened(0.30), down))
	canvas.draw_polygon(points, shades)
	canvas.draw_polyline(PackedVector2Array([points[6], points[7], points[0], points[1], points[2]]), EDGE_LIGHT, 1.0, true)
	canvas.draw_polyline(PackedVector2Array([points[2], points[3], points[4], points[5], points[6]]), EDGE_DARK, 1.0, true)


## A dark display set into the metal.
static func glass(canvas: CanvasItem, rect: Rect2, tint := Color(0.42, 0.60, 0.76)) -> void:
	canvas.draw_rect(rect.grow(2.0), Color(0, 0, 0, 0.55))
	canvas.draw_line(Vector2(rect.position.x - 2, rect.end.y + 2.5), rect.end + Vector2(2, 2.5), EDGE_LIGHT, 1.0)
	canvas.draw_rect(rect, GLASS)
	var sheen := Rect2(rect.position, Vector2(rect.size.x, minf(rect.size.y, 70.0)))
	var top := Color(tint, 0.10)
	var none := Color(tint, 0.0)
	canvas.draw_polygon(PackedVector2Array([sheen.position, Vector2(sheen.end.x, sheen.position.y), sheen.end, Vector2(sheen.position.x, sheen.end.y)]), PackedColorArray([top, top, none, none]))
	canvas.draw_rect(rect.grow(-0.5), Color(tint, 0.22), false, 1.0)


static func screw(canvas: CanvasItem, at: Vector2, angle: float) -> void:
	canvas.draw_circle(at, 3.6, Color(0, 0, 0, 0.55), true, -1.0, true)
	canvas.draw_circle(at + Vector2(0, -0.4), 2.8, Color(0.46, 0.51, 0.58), true, -1.0, true)
	var slot := Vector2.from_angle(angle) * 2.3
	canvas.draw_line(at - slot, at + slot, Color(0.10, 0.12, 0.15), 1.0, true)


## A round light. `glow` runs from 0 (off) to 1.
static func lamp(canvas: CanvasItem, at: Vector2, radius: float, tint: Color, glow: float) -> void:
	if glow > 0.05:
		canvas.draw_circle(at, radius * 2.4, Color(tint, 0.10 * glow), true, -1.0, true)
		canvas.draw_circle(at, radius * 1.7, Color(tint, 0.18 * glow), true, -1.0, true)
	canvas.draw_circle(at, radius + 1.6, Color(0.05, 0.06, 0.08), true, -1.0, true)
	canvas.draw_arc(at, radius + 1.4, PI * 0.15, PI * 0.85, 12, EDGE_LIGHT, 1.0, true)
	canvas.draw_circle(at, radius, tint.darkened(0.78).lerp(tint.lightened(0.15), glow), true, -1.0, true)
	canvas.draw_circle(at - Vector2(radius, radius) * 0.30, radius * 0.32, Color(1, 1, 1, 0.16 + 0.55 * glow), true, -1.0, true)


## A row of small lights, `share` of them lit.
static func leds(canvas: CanvasItem, rect: Rect2, share: float, tint: Color, cell := 7.0) -> void:
	var count := maxi(1, floori((rect.size.x + 2.0) / cell))
	var step := (rect.size.x + 2.0) / count
	var lit := clampf(share, 0.0, 1.0) * count
	for i in count:
		var part := clampf(lit - i, 0.0, 1.0)
		canvas.draw_rect(Rect2(rect.position + Vector2(i * step, 0), Vector2(step - 2.0, rect.size.y)), Color(tint, lerpf(0.14, 1.0, part)))


## A distance, in kilometers if it is a long one.
static func meters(distance: float) -> String:
	return "%d m" % roundi(distance) if distance < 10000.0 else "%.1f km" % (distance / 1000.0)


## The color for a reading that is fine, or past one of its limits.
static func reading_color(value: float, normal: Color, danger_above: float, danger_below: float) -> Color:
	return DANGER if value > danger_above or value < danger_below else normal
