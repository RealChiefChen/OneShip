class_name Ink
extends RefCounted
## Collects shapes and then puts all of them on the screen at once.
##
## Every circle, polygon or soft line that a control draws by itself is a separate order
## to the graphics card, and a control panel has many hundreds of them. With this it is
## only one for each control, and nothing is worked out again until something changes:
##
##     var _ink := Ink.new()
##
##     func _draw() -> void:
##         if _ink.is_outdated([size, color]):
##             _ink.circle(size / 2.0, 20.0, color)
##         _ink.put_on(self)
##
## Edges are as soft as with Godot's own drawing functions and `antialiased` on. Use
## those for things that move all the time; working out shapes takes longer in here.

## How wide the soft edges are. The same as in Godot.
const FEATHER := 1.25

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _corners := PackedInt32Array()
var _state: Array = []


## Pass everything that the shapes depend on. If any of it has changed since the last
## time, this starts with an empty sheet and returns true.
func is_outdated(state: Array) -> bool:
	if state == _state:
		return false
	_state = state
	clear()
	return true


func clear() -> void:
	_points.clear()
	_colors.clear()
	_corners.clear()


## Call this inside _draw(). What is drawn after it, such as text, ends up on top.
func put_on(canvas: CanvasItem) -> void:
	if not _corners.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _corners, _points, _colors)


## A shape without dents. It has hard edges.
func shape(points: PackedVector2Array, color: Color) -> void:
	var colors := PackedColorArray()
	colors.resize(points.size())
	colors.fill(color)
	shade(points, colors)


## A shape without dents, with a color for each of its corners.
func shade(points: PackedVector2Array, colors: PackedColorArray) -> void:
	var first := _points.size()
	_points.append_array(points)
	_colors.append_array(colors)
	for i in range(1, points.size() - 1):
		_corners.append(first)
		_corners.append(first + i)
		_corners.append(first + i + 1)


func rect(area: Rect2, color: Color) -> void:
	shape(_corners_of(area), color)


## A rectangle that changes from one color to another on the way down.
func fade(area: Rect2, top: Color, bottom: Color) -> void:
	shade(_corners_of(area), PackedColorArray([top, top, bottom, bottom]))


## Only the edges of a rectangle.
func frame(area: Rect2, color: Color, width := 1.0) -> void:
	var first := _points.size()
	_points.append_array(_corners_of(area.grow(width / 2.0)))
	_points.append_array(_corners_of(area.grow(-width / 2.0)))
	for i in 8:
		_colors.append(color)
	for i in 4:
		_quad(first + i, first + (i + 1) % 4, first + i + 4, first + (i + 1) % 4 + 4)


## A straight line with hard edges.
func bar(from: Vector2, to: Vector2, color: Color, width := 1.0) -> void:
	var out := (to - from).orthogonal().normalized() * width / 2.0
	shape(PackedVector2Array([from + out, to + out, to - out, from - out]), color)


func circle(at: Vector2, radius: float, color: Color) -> void:
	var steps := clampi(12 + roundi(radius * 1.5), 16, 64)
	var clear_color := Color(color, 0.0)
	var first := _points.size()
	radius = maxf(0.0, radius - FEATHER * 0.25)
	for i in steps:
		var out := Vector2.from_angle(TAU * i / steps)
		_points.append(at + out * radius)
		_points.append(at + out * (radius + FEATHER))
		_colors.append(color)
		_colors.append(clear_color)
		var a := first + i * 2
		var b := first + (i + 1) % steps * 2
		_quad(a, a + 1, b, b + 1)
		if i > 0 and i < steps - 1:
			_corners.append(first)
			_corners.append(a)
			_corners.append(b)


## Part of a circle's edge, or all of it.
func arc(at: Vector2, radius: float, from: float, to: float, steps: int, color: Color, width := 1.0) -> void:
	var points := PackedVector2Array()
	for i in steps + 1:
		points.append(at + Vector2.from_angle(lerpf(from, to, float(i) / steps)) * radius)
	path(points, color, width)


## A straight line.
func line(from: Vector2, to: Vector2, color: Color, width := 1.0) -> void:
	path(PackedVector2Array([from, to]), color, width)


## A line through all of these points. It is closed if it ends where it begins.
func path(points: PackedVector2Array, color: Color, width := 1.0) -> void:
	# Godot takes away some of the width, because the soft edges add to it.
	width = remap(clampf(width, 2.5, 5.0), 2.5, 5.0, width * 0.5, width - FEATHER * 0.5)
	var half := width / 2.0
	var edge := FEATHER * minf(width, 1.0)
	var clear_color := Color(color, 0.0)
	var last := points.size() - 1
	var closed := points[0].is_equal_approx(points[last])
	var begin := points[0].direction_to(points[1])
	var before := points[last - 1].direction_to(points[last]) if closed else begin
	var first := _points.size()
	for i in last + 1:
		var next := points[i].direction_to(points[i + 1]) if i < last else begin if closed else before
		# At a bend the line reaches farther out, but not much farther if it is sharp.
		var straight := next.orthogonal()
		var out := (before.orthogonal() + straight).normalized()
		out /= maxf(out.dot(straight), 0.33)
		if i == 0 and not closed:
			_row(points[0] - next * edge, out, half, edge, clear_color, clear_color)
		_row(points[i], out, half, edge, color, clear_color)
		if i == last and not closed:
			_row(points[last] + before * edge, out, half, edge, clear_color, clear_color)
		before = next
	for i in range(first, _points.size() - 4, 4):
		for side in 3:
			_quad(i + side, i + side + 1, i + side + 4, i + side + 5)


## Four points across a line: where it ends on both sides, and where the soft edges end.
func _row(at: Vector2, out: Vector2, half: float, edge: float, color: Color, clear_color: Color) -> void:
	_points.append(at + out * (half + edge))
	_points.append(at + out * half)
	_points.append(at - out * half)
	_points.append(at - out * (half + edge))
	_colors.append(clear_color)
	_colors.append(color)
	_colors.append(color)
	_colors.append(clear_color)


func _quad(a: int, b: int, c: int, d: int) -> void:
	_corners.append(a)
	_corners.append(b)
	_corners.append(c)
	_corners.append(c)
	_corners.append(b)
	_corners.append(d)


func _corners_of(area: Rect2) -> PackedVector2Array:
	return PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
