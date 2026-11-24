class_name StasisEffect
extends Node2D
## Icy, translucent-blue overlay for anything frozen by a stasis projectile. The whole frozen object gets
## a faint blue body fill and its collision box (the one-way platform it can be stood on) is drawn as a
## brighter, beveled block of ice with a slow sheen and twinkling sparkles. Rects are in this node's local
## pixels. Call freeze() when the object freezes, pulse() when the freeze restarts and thaw() when it ends.

const FADE_IN_TIME := 0.12
const FADE_OUT_TIME := 0.25
const PULSE_TIME := 0.25
const BODY_FILL := Color(0.35, 0.65, 1.0, 0.3)
const BODY_EDGE := Color(0.6, 0.85, 1.0, 0.55)
const COLLISION_FILL := Color(0.6, 0.88, 1.0, 0.5)
const EDGE_LIGHT := Color(0.92, 0.99, 1.0, 0.95)
const EDGE_DARK := Color(0.3, 0.55, 0.95, 0.9)
const CRYSTAL_FILL := Color(0.6, 0.88, 1.0, 0.75)
const CRYSTAL_TIP := Color(0.92, 0.99, 1.0, 0.95)
# Teeth are this many pixels wide and alternate between these heights (odd widths keep the tip centered).
const CRYSTAL_TOOTH_WIDTH := 5
const CRYSTAL_HEIGHTS: Array[int] = [3, 2]
const SHEEN := Color(1.0, 1.0, 1.0, 0.45)
const SHEEN_PERIOD := 1.4
const SHEEN_WIDTH := 3.0
const SHEEN_LEAN := 0.75
const SPARKLE_SPEED := 3.0
const SPARKLE_THRESHOLD := 0.55
# Sparkle spots as fractions of the body rect.
const SPARKLE_SPOTS: Array[Vector2] = [Vector2(0.2, 0.3), Vector2(0.7, 0.55), Vector2(0.45, 0.85)]

var _body_rect := Rect2()
var _collision_rect := Rect2()
var _active := false
var _alpha := 0.0
var _time := 0.0
var _pulse := 0.0


func _init() -> void:
	z_index = 0
	visible = false
	set_process(false)


## Shows the effect over `body_rect`, with `collision_rect` (optional) drawn as the solid ice block.
func freeze(body_rect: Rect2, collision_rect := Rect2()) -> void:
	_body_rect = _snapped(body_rect)
	_collision_rect = _snapped(collision_rect)
	if not _active:
		_time = 0.0
	_active = true
	visible = true
	set_process(true)


## A quick bright flash, for when a frozen object is hit again and its freeze restarts.
func pulse() -> void:
	_pulse = PULSE_TIME


func thaw() -> void:
	_active = false


func _process(delta: float) -> void:
	_time += delta
	_pulse = maxf(_pulse - delta, 0.0)
	var fade_step := delta / (FADE_IN_TIME if _active else FADE_OUT_TIME)
	_alpha = clampf(_alpha + (fade_step if _active else -fade_step), 0.0, 1.0)
	if _alpha == 0.0 and not _active:
		visible = false
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var outer := _body_rect if _body_rect.has_area() else _collision_rect
	if _body_rect.has_area():
		draw_rect(_body_rect, _tint(BODY_FILL))
		_draw_outline(_body_rect, _tint(BODY_EDGE), _tint(BODY_EDGE))
	if _collision_rect.has_area():
		draw_rect(_collision_rect, _tint(COLLISION_FILL))
		_draw_outline(_collision_rect, _tint(EDGE_LIGHT), _tint(EDGE_DARK))
		_draw_crystals(_collision_rect)
	var shine := _collision_rect if _collision_rect.has_area() else _body_rect
	if shine.has_area():
		_draw_sheen(shine)
	if outer.has_area():
		_draw_sparkles(outer)
		if _pulse > 0.0:
			draw_rect(outer, _tint(Color.WHITE, 0.6 * _pulse / PULSE_TIME))


# A 1px bevel: light along the top and left edges, dark along the bottom and right.
func _draw_outline(rect: Rect2, light: Color, dark: Color) -> void:
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 1.0)), light)
	draw_rect(Rect2(rect.position, Vector2(1.0, rect.size.y)), light)
	draw_rect(Rect2(rect.position.x, rect.end.y - 1.0, rect.size.x, 1.0), dark)
	draw_rect(Rect2(rect.end.x - 1.0, rect.position.y, 1.0, rect.size.y), dark)


# A sawtooth of ice crystals hanging below the bottom edge, as wide as the collision box.
func _draw_crystals(rect: Rect2) -> void:
	var tooth_count := ceili(rect.size.x / CRYSTAL_TOOTH_WIDTH)
	for tooth in tooth_count:
		var left := rect.position.x + tooth * CRYSTAL_TOOTH_WIDTH
		var height := CRYSTAL_HEIGHTS[tooth % CRYSTAL_HEIGHTS.size()]
		for row in height:
			var width := CRYSTAL_TOOTH_WIDTH - 2 * row
			var span := Rect2(left + row, rect.end.y + row, width, 1.0)
			# The last tooth is cut off at the right edge of the collision box.
			span = span.intersection(Rect2(rect.position.x, span.position.y, rect.size.x, 1.0))
			if span.has_area():
				draw_rect(span, _tint(CRYSTAL_TIP if row == height - 1 else CRYSTAL_FILL))


# A slanted highlight that sweeps across the ice, drawn one pixel row at a time.
func _draw_sheen(rect: Rect2) -> void:
	var sweep := fposmod(_time / SHEEN_PERIOD, 1.0) * (rect.size.x + rect.size.y * SHEEN_LEAN + SHEEN_WIDTH * 2.0) - SHEEN_WIDTH
	for row in int(rect.size.y):
		var band := Rect2(sweep - row * SHEEN_LEAN - SHEEN_WIDTH * 0.5, row, SHEEN_WIDTH, 1.0)
		var visible_band := band.intersection(Rect2(0.0, row, rect.size.x, 1.0))
		if visible_band.has_area():
			visible_band.position += rect.position
			draw_rect(visible_band, _tint(SHEEN))


func _draw_sparkles(rect: Rect2) -> void:
	for i in SPARKLE_SPOTS.size():
		if sin(_time * SPARKLE_SPEED + i * 2.1) < SPARKLE_THRESHOLD:
			continue
		var center := rect.position + (rect.size * SPARKLE_SPOTS[i]).floor()
		var color := _tint(EDGE_LIGHT)
		draw_rect(Rect2(center, Vector2.ONE), color)
		for offset in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_rect(Rect2(center + offset, Vector2.ONE), _tint(EDGE_LIGHT, 0.5))


func _tint(color: Color, strength := 1.0) -> Color:
	color.a = clampf(color.a * _alpha * strength, 0.0, 1.0)
	return color


func _snapped(rect: Rect2) -> Rect2:
	return Rect2(rect.position.round(), rect.size.round())
