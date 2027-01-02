class_name Arcade
extends Control
## The game on the machines in the space bar: Tentacles. Krakens come down in rows, and somebody has to
## stop them. It gets faster until nobody can. The best score of the ship is kept by ShoreLeave.

signal finished(score: int)

## The size of the picture that it is played on. Everything else is measured in these pixels.
const FIELD := Vector2(224, 256)
const SHIP_SPEED := Config.ARCADE_SHIP_SPEED
const SHOT_SPEED := Config.ARCADE_SHOT_SPEED
const SPIT_SPEED := Config.ARCADE_SPIT_SPEED
const ROWS := 4
const COLUMNS := 7
const GAP := Vector2(24, 20)
const POINTS: Array[int] = [40, 30, 20, 10]
const TINTS: Array[Color] = [Color(1.0, 0.35, 0.62), Color(1.0, 0.72, 0.30), Color(0.45, 1.0, 0.65), Color(0.40, 0.85, 1.0)]
## One picture for each of the two poses, in dots.
const KRAKEN: Array[PackedStringArray] = [
	["..####..", ".######.", "##.##.##", "########", ".######.", "#.#..#.#", ".#.##.#.", "#......#"],
	["..####..", ".######.", "##.##.##", "########", ".######.", "..#..#..", ".#.##.#.", "..#..#.."],
]
const SHIP: PackedStringArray = ["....#....", "...###...", "...###...", "..#####..", ".#######.", "#########", "##.###.##"]

enum State { READY, PLAY, OVER }

var state := State.READY
var score := 0
var best := 0
var best_name := ""

var _ship := FIELD.x / 2.0
var _shot := Vector2.INF
var _spits: Array[Vector2] = []
var _alive := {}  # Vector2i(column, row) -> true
var _swarm := Vector2.ZERO
var _way := 1.0
var _wave := 0
var _clock := 0.0
var _lost_at := 0.0
var _step := 0.0
var _pose := 0
var _sparks: Array[Array] = []


## Not right after the last game, because somebody may still be firing.
func can_start() -> bool:
	return state == State.READY or (state == State.OVER and _clock - _lost_at > 1.0)


func start() -> void:
	state = State.PLAY
	score = 0
	_wave = 0
	_ship = FIELD.x / 2.0
	_next_wave()


func _next_wave() -> void:
	_wave += 1
	_swarm = Vector2(20, 26 + mini(_wave - 1, 4) * 8)
	_way = 1.0
	_shot = Vector2.INF
	_spits.clear()
	for row in ROWS:
		for column in COLUMNS:
			_alive[Vector2i(column, row)] = true


func _spot_of(one: Vector2i) -> Vector2:
	return _swarm + Vector2(one) * GAP


## One frame of the game. `steer` runs from -1 to 1.
func play(delta: float, steer: float, fires: bool) -> void:
	_clock += delta
	for spark in _sparks:
		spark[1] -= delta
	_sparks = _sparks.filter(func(s: Array) -> bool: return s[1] > 0.0)
	queue_redraw()
	if state != State.PLAY:
		return
	_ship = clampf(_ship + steer * SHIP_SPEED * delta, 10.0, FIELD.x - 10.0)
	if fires and _shot == Vector2.INF:
		_shot = Vector2(_ship, FIELD.y - 26.0)
		Sfx.play("laser", -17.0, 1.7)
	# The fewer of them there are, the faster they get.
	_step -= delta
	if _step <= 0.0:
		_step = lerpf(0.05, 0.62, float(_alive.size()) / (ROWS * COLUMNS)) / (1.0 + 0.18 * (_wave - 1))
		_pose = 1 - _pose
		var left := INF
		var right := -INF
		for one: Vector2i in _alive:
			left = minf(left, _spot_of(one).x)
			right = maxf(right, _spot_of(one).x)
		if (_way > 0.0 and right > FIELD.x - 16.0) or (_way < 0.0 and left < 16.0):
			_way = -_way
			_swarm.y += 8.0
		else:
			_swarm.x += 4.0 * _way
	if _shot != Vector2.INF:
		_shot.y -= SHOT_SPEED * delta
		if _shot.y < 12.0:
			_shot = Vector2.INF
		for one: Vector2i in _alive.keys():
			var off := _shot - _spot_of(one)
			if absf(off.x) < 9.0 and absf(off.y) < 8.0:
				_alive.erase(one)
				score += POINTS[one.y] * _wave
				_sparks.append([_spot_of(one), 0.25, TINTS[one.y]])
				_shot = Vector2.INF
				Sfx.play("pickup", -16.0, 1.5)
				break
	if randf() < delta * (0.5 + 0.25 * _wave) and not _alive.is_empty():
		_spits.append(_spot_of(_alive.keys()[randi() % _alive.size()]))
	for i in range(_spits.size() - 1, -1, -1):
		_spits[i].y += SPIT_SPEED * (1.0 + 0.1 * _wave) * delta
		if absf(_spits[i].x - _ship) < 9.0 and absf(_spits[i].y - (FIELD.y - 18.0)) < 7.0:
			_lose()
			return
		if _spits[i].y > FIELD.y - 8.0:
			_spits.remove_at(i)
	for one: Vector2i in _alive:
		if _spot_of(one).y > FIELD.y - 34.0:
			_lose()
			return
	if _alive.is_empty():
		Sfx.play("good", -12.0, 1.3)
		_next_wave()


func _lose() -> void:
	state = State.OVER
	_lost_at = _clock
	_sparks.append([Vector2(_ship, FIELD.y - 18.0), 1.2, Color.WHITE])
	Sfx.play("explosion", -14.0, 1.6)
	finished.emit(score)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.012, 0.03))
	var large := minf(size.x / FIELD.x, size.y / FIELD.y)
	draw_set_transform((size - FIELD * large) / 2.0, 0.0, Vector2.ONE * large)
	var font := get_theme_default_font()
	for i in 40:  # stars
		draw_rect(Rect2(fmod(i * 97.3, FIELD.x), fmod(i * 53.7 + _clock * (4.0 + i % 3 * 5.0), FIELD.y), 1, 1), Color(1, 1, 1, 0.15 + 0.1 * (i % 3)))
	draw_string(font, Vector2(6, 13), "%05d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
	draw_string(font, Vector2(0, 13), "Best %05d %s" % [best, best_name] if best else "Best 00000", HORIZONTAL_ALIGNMENT_RIGHT, FIELD.x - 6, 11, TINTS[1])
	for one: Vector2i in _alive:
		_draw_dots(KRAKEN[_pose], _spot_of(one), 1.75, TINTS[one.y])
	for spit in _spits:
		draw_rect(Rect2(spit - Vector2(1, 3), Vector2(2, 6)), Color(0.8, 0.5, 1.0))
	if _shot != Vector2.INF:
		draw_rect(Rect2(_shot - Vector2(1, 4), Vector2(2, 8)), Color.WHITE)
	for spark in _sparks:
		for i in 10:
			draw_rect(Rect2((spark[0] as Vector2) + Vector2.from_angle(i * 0.628) * (1.0 - (spark[1] as float) / 0.4) * 9.0, Vector2(2, 2)), Color(spark[2] as Color, spark[1] * 3.0))
	if state != State.OVER:
		_draw_dots(SHIP, Vector2(_ship, FIELD.y - 18.0), 1.75, Color(0.85, 0.95, 1.0))
	draw_rect(Rect2(0, FIELD.y - 8, FIELD.x, 1), TINTS[2])
	if state != State.PLAY and fmod(_clock, 1.0) < 0.7:
		draw_string(font, Vector2(0, 118), "TENTACLES" if state == State.READY else "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 26, TINTS[0])
	if can_start():
		draw_string(font, Vector2(0, 142), "Space to play", HORIZONTAL_ALIGNMENT_CENTER, FIELD.x, 12, Color.WHITE)
	for y in range(0, int(FIELD.y), 2):  # the lines of an old display
		draw_rect(Rect2(0, y, FIELD.x, 0.7), Color(0, 0, 0, 0.35))


func _draw_dots(picture: PackedStringArray, middle: Vector2, dot: float, tint: Color) -> void:
	var from := middle - Vector2(picture[0].length(), picture.size()) * dot / 2.0
	for y in picture.size():
		var first := -1
		for x in picture[y].length() + 1:  # dots that are next to each other are drawn as one
			var is_on := x < picture[y].length() and picture[y][x] == "#"
			if is_on and first < 0:
				first = x
			elif not is_on and first >= 0:
				draw_rect(Rect2(from + Vector2(first, y) * dot, Vector2((x - first) * dot, dot + 0.1)), tint)
				first = -1
