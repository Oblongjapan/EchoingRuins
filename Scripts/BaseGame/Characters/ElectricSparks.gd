extends Node2D
## Electricity left crackling on a shocked character: short zigzag arcs that crawl over the body in
## irregular bursts, flash white as they strike, break up into loose pixels and throw off a few sparks.
## It is drawn pixel by pixel in the Lightning Trap's two electricity colors and dies down over its duration.

const STRIKE_COLOR := Color("fdfff2")
const ARC_COLOR := Color("14e1ff")
## The arcs redraw in steps, like the frames of the trap's animation.
const STEP_TIME := 0.05
## Length of one tooth of an arc's zigzag, in pixels.
const TOOTH_LENGTH := 2.5
const SPARK_GRAVITY := 220.0
## No new arcs start this close to the end, so nothing is cut off mid-strike.
const LAST_ARC_TIME := 0.2

class Arc:
	var start: Vector2
	var end: Vector2
	var age := 0
	var life := 3
	var forked := false

class Spark:
	## Global, so a spark stays behind when the character is thrown away.
	var position: Vector2
	var velocity: Vector2
	var age := 0.0
	var life := 0.3

## While true the charge never drains, so the electricity crackles at full strength until stop().
var looping := false

var _half_size := Vector2(6.0, 8.0)
var _duration := 0.0
var _remaining := 0.0
var _step_elapsed := 0.0
var _burst_wait := 0.0
var _arcs: Array[Arc] = []
var _sparks: Array[Spark] = []
var _arc_pixels := {}

func _ready() -> void:
	set_process(_remaining > 0.0)

## Crackles for `duration` seconds over a body that reaches `half_size` pixels from this node's origin.
func start(duration: float, half_size: Vector2) -> void:
	if duration <= 0.0:
		return
	_half_size = half_size
	_duration = duration
	_remaining = duration
	_step_elapsed = 0.0
	_burst_wait = 0.0
	set_process(true)
	_step()
	queue_redraw()

## Crackles over a body that reaches `half_size` pixels from this node's origin until stop() is called.
func start_looping(half_size: Vector2) -> void:
	looping = true
	start(1.0, half_size)

func stop() -> void:
	looping = false
	_remaining = 0.0
	_arcs.clear()
	_sparks.clear()
	_arc_pixels.clear()
	set_process(false)
	queue_redraw()

func _process(delta: float) -> void:
	if not looping:
		_remaining -= delta
	if _remaining <= 0.0:
		stop()
		return
	for index in range(_sparks.size() - 1, -1, -1):
		var spark := _sparks[index]
		spark.age += delta
		if spark.age >= spark.life:
			_sparks.remove_at(index)
			continue
		spark.velocity.y += SPARK_GRAVITY * delta
		spark.position += spark.velocity * delta
	_step_elapsed += delta
	while _step_elapsed >= STEP_TIME:
		_step_elapsed -= STEP_TIME
		_step()
	queue_redraw()

func _draw() -> void:
	for cell: Vector2i in _arc_pixels:
		draw_rect(Rect2(Vector2(cell), Vector2.ONE), _arc_pixels[cell])
	for spark in _sparks:
		var color := STRIKE_COLOR if spark.age < spark.life * 0.4 else ARC_COLOR
		draw_rect(Rect2(to_local(spark.position).floor(), Vector2.ONE), color)

# One animation frame: old arcs age out, a new burst may strike, and every arc takes a new path.
func _step() -> void:
	for index in range(_arcs.size() - 1, -1, -1):
		_arcs[index].age += 1
		if _arcs[index].age >= _arcs[index].life:
			_arcs.remove_at(index)
	_burst_wait -= STEP_TIME
	if _burst_wait <= 0.0 and _remaining > LAST_ARC_TIME:
		# Bursts come one after another at first and thin out as the charge drains.
		var charge := _remaining / _duration
		_spawn_arc()
		if randf() < charge * 0.6:
			_spawn_arc()
		_burst_wait = lerpf(0.3, 0.05, charge) * randf_range(0.6, 1.5)
	_arc_pixels.clear()
	for arc in _arcs:
		_plot_arc(arc)

func _spawn_arc() -> void:
	var arc := Arc.new()
	var angle := randf() * TAU
	arc.start = _edge_point(angle)
	var kind := randf()
	if kind < 0.55:
		# Crawls along the outline of the body.
		arc.end = _edge_point(angle + randf_range(0.7, 1.6) * _random_side())
	elif kind < 0.8:
		# Jumps across the body.
		arc.end = _edge_point(angle + PI + randf_range(-0.7, 0.7))
	else:
		# Leaps off into the air.
		arc.end = arc.start + Vector2.from_angle(angle + randf_range(-0.5, 0.5)) * randf_range(3.0, 6.0)
	arc.life = randi_range(3, 4)
	arc.forked = randf() < 0.35
	_arcs.append(arc)
	if randf() < 0.6:
		_spawn_spark(arc.end)

func _spawn_spark(from: Vector2) -> void:
	var spark := Spark.new()
	spark.position = to_global(from)
	var away := Vector2.UP if from.is_zero_approx() else from.normalized()
	spark.velocity = away.rotated(randf_range(-0.6, 0.6)) * randf_range(25.0, 60.0) + Vector2(0.0, -20.0)
	spark.life = minf(randf_range(0.18, 0.4), _remaining)
	_sparks.append(spark)

func _edge_point(angle: float) -> Vector2:
	return Vector2.from_angle(angle) * _half_size

func _random_side() -> float:
	return 1.0 if randf() < 0.5 else -1.0

func _plot_arc(arc: Arc) -> void:
	var color := STRIKE_COLOR if arc.age == 0 else ARC_COLOR
	# An arc breaks up into loose pixels on its last frame.
	var keep := 0.5 if arc.age == arc.life - 1 else 1.0
	var points := _zigzag(arc.start, arc.end)
	for index in points.size() - 1:
		_plot_line(points[index], points[index + 1], color, keep)
	if arc.forked:
		var from := points[randi_range(1, points.size() - 2)]
		var direction := (arc.end - arc.start).normalized().rotated(randf_range(0.6, 1.2) * _random_side())
		_plot_line(from, from + direction * randf_range(2.0, 4.0), ARC_COLOR, keep)

# A path from `from` to `to` whose corners alternate from side to side, like the arcs of the trap.
func _zigzag(from: Vector2, to: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array([from])
	var span := to - from
	var teeth := maxi(2, roundi(span.length() / TOOTH_LENGTH))
	var normal := span.orthogonal().normalized()
	var side := _random_side()
	for index in range(1, teeth):
		points.append(from + span * (float(index) / teeth) + normal * side * randf_range(0.8, 2.2))
		if randf() < 0.8:
			side = -side
	points.append(to)
	return points

# Marks the pixels of a 1 px line. `keep` is the chance for each pixel to be drawn.
func _plot_line(from: Vector2, to: Vector2, color: Color, keep: float) -> void:
	var cell := Vector2i(from.floor())
	var last := Vector2i(to.floor())
	var distance := (last - cell).abs()
	var direction := (last - cell).sign()
	var error := distance.x - distance.y
	while true:
		if keep >= 1.0 or randf() < keep:
			# The white of a fresh strike shows over older arcs.
			if color == STRIKE_COLOR or not _arc_pixels.has(cell):
				_arc_pixels[cell] = color
		if cell == last:
			break
		var doubled := error * 2
		if doubled > -distance.y:
			error -= distance.y
			cell.x += direction.x
		if doubled < distance.x:
			error += distance.x
			cell.y += direction.y
