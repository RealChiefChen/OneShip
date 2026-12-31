class_name JobBoard
extends Node3D
## The board on the wall of the space bar where the captain can take a job for the ship. See Job for what is on
## it, which is nothing yet, and ShoreLeave.choose_job() for what happens then.
##
## What it shows is drawn in two dimensions, on a screen in the frame that the room has for it.

## The size of the screen in meters and in pixels.
const SIZE := Vector2(3.42, 1.88)
const PIXELS := Vector2i(1368, 752)
const COLUMNS := 3
const INK := Color(0.55, 0.95, 0.72)
const FAINT := Color(0.34, 0.60, 0.47)
const TAKEN := Color(1.0, 0.78, 0.36)
const DARK := Color(0.012, 0.030, 0.024)

var dock: Dock
var jobs: Array[Job] = []
## The card under the mouse, or -1. Only while somebody reads the board.
var hovered := -1:
	set(card):
		if card != hovered:
			hovered = card
			_paper.queue_redraw()

var _view := SubViewport.new()
var _paper := Control.new()
var _shown := []


func _ready() -> void:
	_view.size = PIXELS
	_view.disable_3d = true
	_view.gui_disable_input = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_paper.theme = preload("res://ui/theme.tres")
	_paper.size = PIXELS
	_paper.draw.connect(_draw_paper)
	_view.add_child(_paper)
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = SIZE
	screen.mesh = quad
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/shaders/bar_board.gdshader")
	paint.set_shader_parameter(&"paper", _view.get_texture())
	screen.material_override = paint
	screen.basis = Basis(Vector3.UP, PI / 2.0)  # it hangs on the west wall
	add_child(screen)


## Draws it again if anything on it has changed.
func update() -> void:
	var mission := Game.current.mission
	var now := [mission.job, mission.job_name, Net.captain(), Net.name_of(Net.captain()), dock]
	if now != _shown:
		_shown = now
		_paper.queue_redraw()


## Which card is where a line of sight meets the board, or -1.
func card_at(from: Vector3, way: Vector3) -> int:
	var start := to_local(from)
	var line := global_basis.inverse() * way
	if line.x >= -0.001:
		return -1
	var hit := start - line * (start.x / line.x)
	var spot := Vector2(0.5 - hit.z / SIZE.x, 0.5 - hit.y / SIZE.y) * Vector2(PIXELS)
	for i in jobs.size():
		if _card(i).has_point(spot):
			return i
	return -1


func _card(i: int) -> Rect2:
	var room := Rect2(36, 142, PIXELS.x - 72, PIXELS.y - 230)
	var size := Vector2((room.size.x - 2.0 * 24.0) / COLUMNS, (room.size.y - 24.0) / 2.0)
	return Rect2(room.position + Vector2(i % COLUMNS, floori(float(i) / COLUMNS)) * (size + Vector2(24, 24)), size)


func _draw_paper() -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var font := _paper.get_theme_default_font()
	var mission := Game.current.mission
	var wide := float(PIXELS.x)
	_paper.draw_rect(Rect2(Vector2.ZERO, PIXELS), DARK)
	for y in range(0, PIXELS.y, 4):  # the lines of an old display
		_paper.draw_rect(Rect2(0, y, wide, 1.5), Color(0, 0, 0, 0.22))
	_paper.draw_string(font, Vector2(38, 78), "Jobs", HORIZONTAL_ALIGNMENT_LEFT, -1, 62, INK)
	_paper.draw_string(font, Vector2(0, 74), dock.contact.display_name if dock else "", HORIZONTAL_ALIGNMENT_RIGHT, wide - 38, 34, FAINT)
	_paper.draw_rect(Rect2(36, 104, wide - 72, 3), Color(INK, 0.6))
	for i in jobs.size():
		var job := jobs[i]
		var card := _card(i)
		var is_ours := job.id == mission.job
		var tint := TAKEN if is_ours else INK
		var light := 0.20 if is_ours else 0.13 if i == hovered else 0.055
		_paper.draw_rect(card, Color(tint, light))
		_paper.draw_rect(card, Color(tint, 0.95 if is_ours or i == hovered else 0.40), false, 3.0)
		_paper.draw_string(font, card.position + Vector2(20, 62), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 58, tint)
		_paper.draw_string(font, card.position + Vector2(74, 44), job.title if job.title else "Job %d" % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, card.size.x - 90, 32, tint)
		if is_ours:
			_paper.draw_string(font, card.position + Vector2(74, 74), "Taken by our ship", HORIZONTAL_ALIGNMENT_LEFT, card.size.x - 90, 22, TAKEN)
		if job.details:
			_paper.draw_multiline_string(font, card.position + Vector2(20, 112), job.details, HORIZONTAL_ALIGNMENT_LEFT, card.size.x - 40, 22, 3, FAINT.lightened(0.3))
		else:  # still blank
			for k in 3:
				_paper.draw_rect(Rect2(card.position + Vector2(20, 104 + k * 28), Vector2((card.size.x - 40) * [1.0, 0.92, 0.55][k], 3)), Color(tint, 0.16))
		_paper.draw_string(font, card.position + Vector2(20, card.size.y - 18), job.reward if job.reward else "—", HORIZONTAL_ALIGNMENT_LEFT, card.size.x - 40, 24, Color(tint, 0.7))
	var foot := float(PIXELS.y) - 34.0
	_paper.draw_string(font, Vector2(38, foot), "Our job: %s" % mission.job_name if mission.job else "Our ship has no job", HORIZONTAL_ALIGNMENT_LEFT, wide * 0.6, 28, TAKEN if mission.job else FAINT)
	_paper.draw_string(font, Vector2(0, foot), "Captain: %s" % Net.name_of(Net.captain()), HORIZONTAL_ALIGNMENT_RIGHT, wide - 38, 28, FAINT)
